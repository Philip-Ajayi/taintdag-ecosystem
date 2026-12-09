"use client";

import React, { useEffect, useState } from "react";
import { FileCode2, GitBranch, Lock, Upload } from "lucide-react";
import { parseScheduleOrIfcFile, type ParsedWorkElement } from "@/lib/ifc/browser-parser";
import { sealBrowserSpecPayload } from "@/lib/ifc/sealed-crypto";
import { buildAddDependencyCall, buildRegisterNodeCall } from "@/lib/gno/tx-builder";
import type { RealmCallRequest } from "@/lib/wallet/types";

const SAMPLE_IFC = `ISO-10303-21;
HEADER;
FILE_DESCRIPTION(('ViewDefinition [CoordinationView]'),'2;1');
FILE_NAME('tower_podium.ifc','2026-12-01T10:00:00',('PE'),('TaintDAG'),'IFC2X3','','');
ENDSEC;
DATA;
#10=IFCSLAB('2O2Fr$t4X79910',#1,'PODIUM_SLAB_L5',$,'Slab',#2,#3,'S-501',.ROOF.);
#11=IFCPROPERTYSINGLEVALUE('SlabThicknessMM',$,IFCLENGTHMEASURE(380),$);
#12=IFCPROPERTYSINGLEVALUE('MaxShearKN',$,IFCFORCEMEASURE(1450),$);
#13=IFCPROPERTYSINGLEVALUE('DeadLoadKN',$,IFCFORCEMEASURE(220),$);
#14=IFCPROPERTYSINGLEVALUE('ConcreteMPa',$,IFCPRESSUREMEASURE(45),$);
#15=IFCPROPERTYSET('PSET_501',#1,'TaintStructural',$,(#11,#12,#13,#14));
#16=IFCRELDEFINESBYPROPERTIES('REL_501',#1,$,$,(#10),#15);
#20=IFCCHILLER('4N7Rt$x5K11042',#1,'ROOF_CHILLER_L5',$,'Chiller',#2,#4,'M-501',.WATERCOOLED.);
#21=IFCPROPERTYSINGLEVALUE('SupplyFlowLPM',$,IFCVOLUMETRICFLOWRATEMEASURE(600),$);
#22=IFCPROPERTYSINGLEVALUE('MaxHeadLossPa',$,IFCPRESSUREMEASURE(32000),$);
#23=IFCPROPERTYSINGLEVALUE('AvailableThermalKW',$,IFCPOWERMEASURE(320),$);
#24=IFCPROPERTYSET('PSET_502',#1,'TaintMEP',$,(#21,#22,#23));
#25=IFCRELDEFINESBYPROPERTIES('REL_502',#1,$,$,(#20),#24);
#30=IFCRELAGGREGATES('5R5Iu$w7A00001',#1,'SlabSupportsChiller',$,#10,(#20));
ENDSEC;
END-ISO-10303-21;`;

interface BimDropzoneProps {
  namespace: string;
  signerAddress: string | null;
  onExecuteTx: (req: RealmCallRequest) => Promise<void>;
}

export function BimDropzone({ namespace, signerAddress, onExecuteTx }: BimDropzoneProps) {
  const [elements, setElements] = useState<ParsedWorkElement[]>([]);
  const [passphrase, setPassphrase] = useState("");
  const [leadPE, setLeadPE] = useState("");
  const [subcontractor, setSubcontractor] = useState("g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj");
  const [edgeDisciplineMap, setEdgeDisciplineMap] = useState<Record<string, string>>({});
  const [edgeDemandMap, setEdgeDemandMap] = useState<Record<string, string>>({});
  const [sealedMap, setSealedMap] = useState<Record<string, string>>({});
  const [err, setErr] = useState("");

  useEffect(() => {
    if (signerAddress && !leadPE) {
      setLeadPE(signerAddress);
    }
  }, [signerAddress, leadPE]);

  async function processFileText(fileName: string, text: string) {
    setErr("");
    try {
      const parsed = await parseScheduleOrIfcFile(fileName, text);
      const discById = new Map(parsed.map((p) => [p.nodeId, p.discipline]));
      const nextDisc: Record<string, string> = {};
      const nextDemand: Record<string, string> = {};
      for (const el of parsed) {
        for (const pId of el.parentIds) {
          const k = `${el.nodeId}->${pId}`;
          const pDisc = discById.get(pId) || "STRUCTURAL";
          nextDisc[k] = pDisc;
          nextDemand[k] =
            pDisc === "MEP"
              ? "300,25000,180"
              : pDisc === "ELECTRICAL"
              ? "250,42,480,200"
              : "220,300,35,15000";
        }
      }
      setEdgeDisciplineMap(nextDisc);
      setEdgeDemandMap(nextDemand);
      setElements(parsed);
    } catch (e) {
      setErr(e instanceof Error ? e.message : "Failed to parse engineering file");
    }
  }

  return (
    <div className="rounded-2xl border border-slate-800 bg-[#0d1420] p-5">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div>
          <h3 className="flex items-center gap-2 text-sm font-semibold text-white">
            <FileCode2 className="h-4 w-4 text-sky-400" />
            Zero-Upload Browser IFC / CSV Canonicalizer
          </h3>
          <p className="mt-0.5 text-xs text-slate-400">
            Extracts fixed-point tolerances and STEP aggregation links locally without uploading proprietary BIM files.
          </p>
        </div>

        <button
          onClick={() => processFileText("tower_podium.ifc", SAMPLE_IFC)}
          className="rounded-lg border border-slate-700 bg-slate-900 px-3 py-1.5 text-xs text-sky-300 hover:border-sky-400"
        >
          Load Sample Tower .ifc
        </button>
      </div>

      <label className="mt-4 flex cursor-pointer flex-col items-center justify-center rounded-xl border border-dashed border-slate-700 bg-slate-900/40 px-4 py-6 text-center transition hover:border-amber-400/60">
        <Upload className="h-6 w-6 text-slate-400" />
        <span className="mt-2 text-xs text-slate-300">
          Drop ISO 16739 <code className="text-amber-300">.ifc</code> STEP file or engineering <code className="text-amber-300">.csv</code> schedule
        </span>
        <input
          type="file"
          accept=".ifc,.csv"
          className="hidden"
          onChange={async (e) => {
            const file = e.target.files?.[0];
            if (!file) return;
            await processFileText(file.name, await file.text());
          }}
        />
      </label>

      {err && (
        <p className="mt-3 rounded-lg border border-red-500/40 bg-red-950/40 px-3 py-2 text-xs text-red-200">{err}</p>
      )}

      {elements.length > 0 && (
        <div className="mt-4 space-y-3">
          <div className="grid gap-2 sm:grid-cols-2">
            <input
              value={leadPE}
              onChange={(e) => setLeadPE(e.target.value)}
              placeholder="Assigned Lead PE g1 address"
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-1.5 font-mono text-xs text-white"
            />
            <input
              value={subcontractor}
              onChange={(e) => setSubcontractor(e.target.value)}
              placeholder="Assigned Subcontractor g1 address"
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-1.5 font-mono text-xs text-white"
            />
          </div>
          <div className="flex items-center gap-2">
            <Lock className="h-3.5 w-3.5 text-amber-400" />
            <input
              type="password"
              value={passphrase}
              onChange={(e) => setPassphrase(e.target.value)}
              placeholder="Optional AES-256-GCM passphrase (>=8 chars) to seal off-chain vault..."
              className="flex-1 rounded-lg border border-slate-700 bg-slate-950 px-3 py-1.5 text-xs text-white"
            />
          </div>

          {elements.map((el) => (
            <div key={el.nodeId} className="rounded-xl border border-slate-800 bg-slate-900/60 p-3 text-xs">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <div>
                  <span className="font-mono font-bold text-white">{el.nodeId}</span>{" "}
                  <span className="rounded bg-slate-800 px-1.5 py-0.5 text-[10px] text-sky-300">{el.discipline}</span>
                </div>
                <div className="flex gap-2">
                  {passphrase.length >= 8 && (
                    <button
                      onClick={async () => {
                        const env = await sealBrowserSpecPayload(passphrase, el.paramDigest, el);
                        setSealedMap((m) => ({ ...m, [el.nodeId]: env }));
                      }}
                      className="rounded border border-amber-500/40 px-2 py-1 text-[11px] text-amber-300 hover:bg-amber-500/15"
                    >
                      Seal AES-GCM
                    </button>
                  )}
                  <button
                    disabled={!signerAddress}
                    onClick={() =>
                      onExecuteTx(
                        buildRegisterNodeCall(namespace, {
                          nodeId: el.nodeId,
                          title: el.title,
                          discipline: el.discipline,
                          ifcGuid: el.ifcGuid,
                          leadPE: (leadPE || signerAddress!).trim(),
                          subcontractor: (subcontractor || signerAddress!).trim(),
                          paramDigest: el.paramDigest,
                          sealedVaultUri: sealedMap[el.nodeId] ? `vault://${el.nodeId}.enc` : "",
                          paramsCsv: el.paramsCsv,
                        })
                      )
                    }
                    className="rounded bg-amber-500 px-2.5 py-1 text-[11px] font-semibold text-slate-950 hover:bg-amber-400 disabled:opacity-45"
                  >
                    Register on Gno
                  </button>
                </div>
              </div>
              <p className="mt-1 font-mono text-[11px] text-slate-400">
                Vector: [{el.paramsCsv}] · Digest: {el.paramDigest.slice(0, 20)}…
              </p>

              {el.parentIds.length > 0 && (
                <div className="mt-2 space-y-1.5 border-t border-slate-800 pt-2">
                  {el.parentIds.map((pId) => {
                    const edgeKey = `${el.nodeId}->${pId}`;
                    return (
                      <div key={edgeKey} className="flex flex-wrap items-center gap-2">
                        <span className="inline-flex items-center gap-1 font-mono text-[11px] text-sky-300">
                          <GitBranch className="h-3 w-3" /> {pId}
                        </span>
                        <select
                          value={edgeDisciplineMap[edgeKey] || "STRUCTURAL"}
                          onChange={(e) => setEdgeDisciplineMap((m) => ({ ...m, [edgeKey]: e.target.value }))}
                          className="rounded border border-slate-700 bg-slate-950 px-2 py-0.5 text-[11px] text-white"
                        >
                          <option value="STRUCTURAL">STRUCTURAL</option>
                          <option value="MEP">MEP</option>
                          <option value="ELECTRICAL">ELECTRICAL</option>                        </select>
                        <input
                          value={edgeDemandMap[edgeKey] || "220,300,35,15000"}
                          onChange={(e) => setEdgeDemandMap((m) => ({ ...m, [edgeKey]: e.target.value }))}
                          className="w-36 rounded border border-slate-700 bg-slate-950 px-2 py-0.5 font-mono text-[11px] text-white"
                        />
                        <button
                          disabled={!signerAddress}
                          onClick={() =>
                            onExecuteTx(
                              buildAddDependencyCall(namespace, {
                                childId: el.nodeId,
                                parentId: pId,
                                edgeDiscipline: edgeDisciplineMap[edgeKey] || "STRUCTURAL",
                                requiredAdapter: "",
                                demandParamsCsv: edgeDemandMap[edgeKey] || "220,300,35,15000",
                              })
                            )
                          }
                          className="rounded border border-sky-500/40 bg-sky-500/15 px-2 py-0.5 text-[11px] text-sky-200 hover:bg-sky-500/25 disabled:opacity-45"
                        >
                          Link Edge
                        </button>
                      </div>
                    );
                  })}
                </div>
              )}

              {sealedMap[el.nodeId] && (
                <pre className="mt-2 max-h-24 overflow-auto rounded bg-black/50 p-2 font-mono text-[10px] text-emerald-300">
                  {sealedMap[el.nodeId]}
                </pre>
              )}
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
