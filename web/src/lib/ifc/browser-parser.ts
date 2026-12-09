export interface ParsedWorkElement {
  nodeId: string;
  title: string;
  ifcGuid: string;
  ifcType: string;
  discipline: "STRUCTURAL" | "MEP" | "ELECTRICAL" | "DIGEST_ONLY";
  params: number[];
  paramsCsv: string;
  parentIds: string[];
  paramDigest: string;
}

function encodeStringWithLen(chunks: Uint8Array[], s: string): void {
  const utf8 = new TextEncoder().encode(s);
  const lenBuf = new Uint8Array(4);
  new DataView(lenBuf.buffer).setUint32(0, utf8.byteLength, false);
  chunks.push(lenBuf, utf8);
}

export async function computeParamDigestHex(
  discipline: string,
  ifcGuid: string,
  params: number[],
  salt = ""
): Promise<string> {
  const chunks: Uint8Array[] = [];
  encodeStringWithLen(chunks, "TAINTDAG_V1");
  encodeStringWithLen(chunks, discipline);
  encodeStringWithLen(chunks, ifcGuid);

  const countBuf = new Uint8Array(4);
  new DataView(countBuf.buffer).setUint32(0, params.length, false);
  chunks.push(countBuf);

  for (const p of params) {
    const valBuf = new Uint8Array(8);
    new DataView(valBuf.buffer).setBigInt64(0, BigInt(Math.trunc(p)), false);
    chunks.push(valBuf);
  }

  encodeStringWithLen(chunks, salt);

  const totalLen = chunks.reduce((acc, c) => acc + c.byteLength, 0);
  const payload = new Uint8Array(totalLen);
  let offset = 0;
  for (const c of chunks) {
    payload.set(c, offset);
    offset += c.byteLength;
  }

  const hashBuf = await crypto.subtle.digest("SHA-256", payload);
  return Array.from(new Uint8Array(hashBuf))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export async function parseScheduleOrIfcFile(
  fileName: string,
  content: string,
  salt = ""
): Promise<ParsedWorkElement[]> {
  if (fileName.toLowerCase().endsWith(".csv")) {
    return parseScheduleCsvText(content, salt);
  }
  return parseStepIfcText(content, salt);
}

export async function parseScheduleCsvText(content: string, salt = ""): Promise<ParsedWorkElement[]> {
  const lines = content
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean);
  if (lines.length < 2) {
    throw new Error("CSV schedule must contain header and at least one element row.");
  }

  const results: ParsedWorkElement[] = [];
  for (let i = 1; i < lines.length; i++) {
    const cols = lines[i].split(",").map((c) => c.trim());
    if (cols.length < 5) {
      throw new Error(`Row ${i + 1} has fewer than 5 columns.`);
    }
    const discipline = cols[2].toUpperCase() as ParsedWorkElement["discipline"];
    const params = cols[4] ? cols[4].split("|").map((n) => Number(n.trim())) : [];
    const parentIds = cols[5]
      ? cols[5]
          .split("|")
          .map((p) => p.trim())
          .filter(Boolean)
      : [];

    const paramDigest = await computeParamDigestHex(discipline, cols[3], params, salt);
    results.push({
      nodeId: cols[0],
      title: cols[1],
      ifcGuid: cols[3],
      ifcType: "CSV_SCHEDULE",
      discipline,
      params,
      paramsCsv: params.join(","),
      parentIds,
      paramDigest,
    });
  }
  return results;
}

export async function parseStepIfcText(content: string, salt = ""): Promise<ParsedWorkElement[]> {
  const statements: string[] = [];
  let acc = "";
  for (const rawLine of content.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (
      !line ||
      line.startsWith("/*") ||
      line.startsWith("ISO-10303") ||
      line === "HEADER;" ||
      line === "DATA;" ||
      line === "ENDSEC;" ||
      line.startsWith("END-ISO")
    ) {
      continue;
    }
    acc += (acc ? " " : "") + line;
    if (line.endsWith(";")) {
      statements.push(acc);
      acc = "";
    }
  }

  const entityMap = new Map<string, { type: string; args: string }>();
  const entityOrder: string[] = [];
  const entityRe = /^#(\d+)\s*=\s*([A-Z0-9_]+)\s*\((.*)\)\s*;$/;

  for (const stmt of statements) {
    const m = stmt.match(entityRe);
    if (!m) continue;
    const id = `#${m[1]}`;
    entityMap.set(id, { type: m[2].toUpperCase(), args: m[3] });
    entityOrder.push(id);
  }

  const propVals = new Map<string, { name: string; val: number }>();
  for (const id of entityOrder) {
    const ent = entityMap.get(id)!;
    if (ent.type !== "IFCPROPERTYSINGLEVALUE") continue;
    const fields = splitStepArgs(ent.args);
    if (fields.length < 3) continue;
    const name = unquoteStep(fields[0]).toLowerCase();
    const numMatch = fields[2].match(/[-+]?\d+(?:\.\d+)?/);
    if (!numMatch) continue;
    propVals.set(id, { name, val: Math.round(Number(numMatch[0])) });
  }

  const psetProps = new Map<string, Record<string, number>>();
  for (const id of entityOrder) {
    const ent = entityMap.get(id)!;
    if (ent.type !== "IFCPROPERTYSET") continue;
    const fields = splitStepArgs(ent.args);
    if (fields.length < 5) continue;
    const props: Record<string, number> = {};
    for (const ref of fields[4].match(/#\d+/g) || []) {
      const pv = propVals.get(ref);
      if (pv) props[pv.name] = pv.val;
    }
    psetProps.set(id, props);
  }

  const elemProps = new Map<string, Record<string, number>>();
  for (const id of entityOrder) {
    const ent = entityMap.get(id)!;
    if (ent.type !== "IFCRELDEFINESBYPROPERTIES") continue;
    const fields = splitStepArgs(ent.args);
    if (fields.length < 6) continue;
    const pset = psetProps.get(fields[5].trim());
    if (!pset) continue;
    for (const targetRef of fields[4].match(/#\d+/g) || []) {
      elemProps.set(targetRef, { ...(elemProps.get(targetRef) || {}), ...pset });
    }
  }

  const childToParentStep = new Map<string, string[]>();
  for (const id of entityOrder) {
    const ent = entityMap.get(id)!;
    if (ent.type === "IFCRELAGGREGATES") {
      const fields = splitStepArgs(ent.args);
      if (fields.length >= 6) {
        const parentRef = fields[4].trim();
        for (const childRef of fields[5].match(/#\d+/g) || []) {
          childToParentStep.set(childRef, [...(childToParentStep.get(childRef) || []), parentRef]);
        }
      }
    }
    if (ent.type === "IFCRELCONNECTSELEMENTS") {
      const fields = splitStepArgs(ent.args);
      if (fields.length >= 7) {
        const parentRef = fields[5].trim();
        const childRef = fields[6].trim();
        if (parentRef && childRef) {
          childToParentStep.set(childRef, [...(childToParentStep.get(childRef) || []), parentRef]);
        }
      }
    }
  }

  const stepToNodeId = new Map<string, string>();
  const prelim: Array<{ stepId: string; el: ParsedWorkElement }> = [];

  for (const id of entityOrder) {
    const ent = entityMap.get(id)!;
    const disc = mapIfcDiscipline(ent.type);
    if (!disc) continue;
    const fields = splitStepArgs(ent.args);
    if (fields.length < 3) continue;
    const ifcGuid = unquoteStep(fields[0]);
    const title = unquoteStep(fields[2]) || `${ent.type}_${id.slice(1)}`;
    const nodeId = title.toUpperCase().replace(/[^A-Z0-9_.-]+/g, "_").slice(0, 64);
    stepToNodeId.set(id, nodeId);

    const props = elemProps.get(id) || {};
    const params = extractVector(ent.type, disc, props);
    const paramDigest = await computeParamDigestHex(disc, ifcGuid, params, salt);

    prelim.push({
      stepId: id,
      el: {
        nodeId,
        title,
        ifcGuid,
        ifcType: ent.type,
        discipline: disc,
        params,
        paramsCsv: params.join(","),
        parentIds: [],
        paramDigest,
      },
    });
  }

  const out: ParsedWorkElement[] = prelim.map(({ stepId, el }) => {
    const parentIds = Array.from(
      new Set(
        (childToParentStep.get(stepId) || [])
          .map((pStep) => stepToNodeId.get(pStep))
          .filter((x): x is string => Boolean(x))
      )
    );
    return { ...el, parentIds };
  });

  if (out.length === 0) {
    throw new Error("No supported IFCSLAB/IFCBEAM/IFCCHILLER/IFCELECTRICDISTRIBUTIONBOARD elements found.");
  }
  return out;
}

function mapIfcDiscipline(ifcType: string): ParsedWorkElement["discipline"] | null {
  if (["IFCSLAB", "IFCBEAM", "IFCCOLUMN", "IFCFOOTING"].includes(ifcType)) return "STRUCTURAL";
  if (["IFCCHILLER", "IFCAIRTERMINALBOX", "IFCPIPEFITTING", "IFCPUMP"].includes(ifcType)) return "MEP";
  if (["IFCELECTRICDISTRIBUTIONBOARD", "IFCTRANSFORMER", "IFCJUNCTIONBOX"].includes(ifcType)) return "ELECTRICAL";
  return null;
}

function extractVector(ifcType: string, disc: string, props: Record<string, number>): number[] {
  const get = (...keys: string[]) => {
    for (const k of keys) {
      if (props[k.toLowerCase()] !== undefined) return props[k.toLowerCase()];
    }
    return 0;
  };
  if (disc === "STRUCTURAL") {
    if (ifcType === "IFCBEAM") {
      return [
        get("reactionkn", "reaction_kn", "loadkn"),
        get("minslabmm", "min_slab_mm") || 300,
        get("minconcretempa", "min_concrete_mpa") || 35,
        get("safetyfactorbps", "safety_factor_bps") || 15000,
      ];
    }
    return [
      get("slabthicknessmm", "slab_thickness_mm", "thicknessmm"),
      get("maxshearkn", "max_shear_kn", "shearkn"),
      get("deadloadkn", "dead_load_kn"),
      get("concretempa", "concrete_mpa"),
    ];
  }
  if (disc === "MEP") {
    return [
      get("supplyflowlpm", "demandflowlpm", "flowlpm"),
      get("maxheadlosspa", "branchheadlosspa", "headlosspa"),
      get("availablethermalkw", "requiredthermalkw", "thermalkw"),
    ];
  }
  return [
    get("busratingamps", "demandamps", "amps"),
    get("faultcapacityka", "branchfaultka", "faultka"),
    get("nominalvoltagev", "linevoltagev", "voltagev"),
    get("maxvoltagedropbps", "estimateddropbps", "voltagedropbps"),
  ];
}

function splitStepArgs(raw: string): string[] {
  const out: string[] = [];
  let cur = "";
  let depth = 0;
  let inQuote = false;
  for (let i = 0; i < raw.length; i++) {
    const c = raw[i];
    if (c === "'") inQuote = !inQuote;
    if (!inQuote) {
      if (c === "(") depth++;
      else if (c === ")" && depth > 0) depth--;
      else if (c === "," && depth === 0) {
        out.push(cur.trim());
        cur = "";
        continue;
      }
    }
    cur += c;
  }
  if (cur.trim()) out.push(cur.trim());
  return out;
}

function unquoteStep(s: string): string {
  const t = s.trim();
  if (t.startsWith("'") && t.endsWith("'") && t.length >= 2) {
    return t.slice(1, -1).trim();
  }
  return t === "$" ? "" : t;
}
