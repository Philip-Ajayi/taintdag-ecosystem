import { describe, expect, it } from "vitest";
import { computeParamDigestHex, parseScheduleCsvText, parseStepIfcText } from "../lib/ifc/browser-parser";

describe("browser-parser cross-chain parity", () => {
  it("computes exact deterministic SHA-256 ParamDigest", async () => {
    const d1 = await computeParamDigestHex("STRUCTURAL", "2O2Fr$t4X799", [320, 1200, 200, 40], "saltA");
    const d2 = await computeParamDigestHex("STRUCTURAL", "2O2Fr$t4X799", [320, 1200, 200, 40], "saltA");
    const dShift = await computeParamDigestHex("STRUCTURA", "L2O2Fr$t4X799", [320, 1200, 200, 40], "saltA");

    expect(d1).toHaveLength(64);
    expect(d1).toBe(d2);
    expect(d1).not.toBe(dShift);
  });

  it("parses STEP .ifc property sets and IFCRELAGGREGATES dependencies accurately", async () => {
    const sample = `ISO-10303-21;
DATA;
#10=IFCSLAB('GUID_SLAB_1',#1,'ROOF_SLAB',$,'Slab',#2,#3,'S1',.ROOF.);
#11=IFCPROPERTYSINGLEVALUE('SlabThicknessMM',$,IFCLENGTHMEASURE(350),$);
#12=IFCPROPERTYSINGLEVALUE('MaxShearKN',$,IFCFORCEMEASURE(1200),$);
#13=IFCPROPERTYSINGLEVALUE('DeadLoadKN',$,IFCFORCEMEASURE(200),$);
#14=IFCPROPERTYSINGLEVALUE('ConcreteMPa',$,IFCPRESSUREMEASURE(40),$);
#15=IFCPROPERTYSET('PS1',#1,'Props',$,(#11,#12,#13,#14));
#16=IFCRELDEFINESBYPROPERTIES('R1',#1,$,$,(#10),#15);
#20=IFCCHILLER('GUID_CH_1',#1,'ROOF_CHILLER',$,'Chiller',#2,#4,'M1',.WATERCOOLED.);
#21=IFCPROPERTYSINGLEVALUE('SupplyFlowLPM',$,IFCVOLUMETRICFLOWRATEMEASURE(600),$);
#22=IFCPROPERTYSINGLEVALUE('MaxHeadLossPa',$,IFCPRESSUREMEASURE(32000),$);
#23=IFCPROPERTYSINGLEVALUE('AvailableThermalKW',$,IFCPOWERMEASURE(320),$);
#24=IFCPROPERTYSET('PS2',#1,'Props2',$,(#21,#22,#23));
#25=IFCRELDEFINESBYPROPERTIES('R2',#1,$,$,(#20),#24);
#30=IFCRELAGGREGATES('REL_AGG',#1,'Supports',$,#10,(#20));
ENDSEC;`;

    const elems = await parseStepIfcText(sample);
    expect(elems).toHaveLength(2);
    expect(elems[0].nodeId).toBe("ROOF_SLAB");
    expect(elems[0].paramsCsv).toBe("350,1200,200,40");
    expect(elems[1].nodeId).toBe("ROOF_CHILLER");
    expect(elems[1].parentIds).toEqual(["ROOF_SLAB"]);
  });

  it("parses pipe-separated CSV schedule rows", async () => {
    const csv = `nodeId,title,discipline,ifcGuid,paramsPipeSep,parentsPipeSep
ROOT_SLAB,Roof Slab,STRUCTURAL,GUID-1,350|1200|200|40,
CHILLER_1,Chiller,MEP,GUID-2,600|32000|320,ROOT_SLAB`;

    const rows = await parseScheduleCsvText(csv);
    expect(rows).toHaveLength(2);
    expect(rows[1].parentIds).toEqual(["ROOT_SLAB"]);
  });
});
