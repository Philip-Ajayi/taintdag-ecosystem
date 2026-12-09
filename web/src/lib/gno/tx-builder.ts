import type { RealmCallRequest } from "../wallet/types";
import { realmPaths } from "../config/networks";

export function buildRegisterNodeCall(
  ns: string,
  p: {
    nodeId: string;
    title: string;
    discipline: string;
    ifcGuid: string;
    leadPE: string;
    subcontractor: string;
    paramDigest: string;
    sealedVaultUri: string;
    paramsCsv: string;
  }
): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintdag,
    funcName: "RegisterNode",
    args: [
      p.nodeId,
      p.title,
      p.discipline,
      p.ifcGuid,
      p.leadPE,
      p.subcontractor,
      p.paramDigest,
      p.sealedVaultUri,
      p.paramsCsv,
    ],
  };
}

export function buildAddDependencyCall(
  ns: string,
  p: {
    childId: string;
    parentId: string;
    edgeDiscipline: string;
    requiredAdapter: string;
    demandParamsCsv: string;
  }
): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintdag,
    funcName: "AddDependency",
    args: [p.childId, p.parentId, p.edgeDiscipline, p.requiredAdapter, p.demandParamsCsv],
  };
}

export function buildRemoveDependencyCall(ns: string, childId: string, parentId: string): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintdag,
    funcName: "RemoveDependency",
    args: [childId, parentId],
  };
}

export function buildApproveRootCall(ns: string, nodeId: string): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintdag,
    funcName: "ApproveRootNode",
    args: [nodeId],
  };
}

export function buildPublishAddendumCall(
  ns: string,
  nodeId: string,
  newDigest: string,
  newVaultUri: string,
  newParamsCsv: string
): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintdag,
    funcName: "PublishUpstreamAddendum",
    args: [nodeId, newDigest, newVaultUri, newParamsCsv],
  };
}

export function buildVerifyAndAdvanceCall(
  ns: string,
  nodeId: string,
  ackNewEpochs: boolean,
  forceHoldOnFail: boolean
): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintdag,
    funcName: "VerifyAndAdvance",
    args: [nodeId, String(ackNewEpochs), String(forceHoldOnFail)],
  };
}

export function buildResolveHoldCall(ns: string, dossierId: number, note: string): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintdag,
    funcName: "ResolveChangeOrderHold",
    args: [String(dossierId), note],
  };
}

export function buildMarkResolvedCall(ns: string, seqId: number): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintdag,
    funcName: "MarkHistoryResolved",
    args: [String(seqId)],
  };
}

export function buildScavengeCall(ns: string, maxSteps: number): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintdag,
    funcName: "ScavengeResolvedHistory",
    args: [String(maxSteps)],
  };
}

export function buildCreateEscrowCall(
  ns: string,
  nodeId: string,
  arbiter: string,
  durationBlocks: number,
  amountUgnot: number
): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintescrow,
    funcName: "CreateDrawEscrow",
    args: [nodeId, arbiter, String(durationBlocks)],
    sendCoins: `${amountUgnot}ugnot`,
  };
}

export function buildReleaseEscrowCall(ns: string, escrowId: number): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintescrow,
    funcName: "ReleaseApprovedDraw",
    args: [String(escrowId)],
  };
}

export function buildFlagDisputeCall(ns: string, escrowId: number, reason: string): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintescrow,
    funcName: "FlagHoldDispute",
    args: [String(escrowId), reason],
  };
}

export function buildResolveDisputeCall(
  ns: string,
  escrowId: number,
  recipientShareBps: number,
  note: string
): RealmCallRequest {
  return {
    pkgPath: realmPaths(ns).taintescrow,
    funcName: "ResolveDispute",
    args: [String(escrowId), String(recipientShareBps), note],
  };
}
