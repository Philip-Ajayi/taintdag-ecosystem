import { describe, expect, it } from "vitest";
import { detectLazyTaint, parseDagSnapshotQEval, unwrapQEvalString, type WorkNodeView } from "../lib/gno/codecs";

describe("Gno vm/qeval codecs & lazy taint detector", () => {
  it("unwraps vm/qeval string return tuple", () => {
    const raw = `("{\\"coordinator\\":\\"g1abc\\",\\"totalNodes\\":0,\\"totalDossiers\\":0,\\"historySize\\":0,\\"scavengeQueue\\":0,\\"nodes\\":[],\\"dossiers\\":[],\\"history\\":[]}" string)`;
    const snap = parseDagSnapshotQEval(raw);
    expect(snap.coordinator).toBe("g1abc");
    expect(snap.nodes).toEqual([]);
    expect(unwrapQEvalString(`("hello" string)`)).toBe("hello");
  });

  it("flags stale pinned epochs and unapproved parents lazily", () => {
    const slab: WorkNodeView = {
      id: "SLAB",
      title: "Slab",
      discipline: "STRUCTURAL",
      ifcGuid: "G1",
      leadPE: "g1pe",
      subcontractor: "g1sub",
      paramDigest: "a".repeat(64),
      sealedVaultUri: "",
      specEpoch: 3,
      lastHeight: 10,
      status: "DRAFT",
      holdReason: "NONE",
      activeDossierId: 0,
      cumulativePrimary: 0,
      cumulativeSecondary: 0,
      params: [350, 1200, 200, 40],
      parents: [],
    };
    const beam: WorkNodeView = {
      ...slab,
      id: "BEAM",
      specEpoch: 1,
      status: "APPROVED",
      parents: [
        {
          parentId: "SLAB",
          edgeDiscipline: "STRUCTURAL",
          pinnedEpoch: 1,
          requiredAdapter: "",
          accountedPrimary: 200,
          accountedSecondary: 0,
          demandParams: [100, 300, 35, 15000],
        },
      ],
    };

    const issues = detectLazyTaint(beam, new Map([["SLAB", slab], ["BEAM", beam]]));
    expect(issues).toContain("Stale SLAB: pinned e1 != live e3");
    expect(issues).toContain("Upstream SLAB is DRAFT");
  });
});
