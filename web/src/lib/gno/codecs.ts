export interface ParentEdgeView {
  parentId: string;
  edgeDiscipline: string;
  pinnedEpoch: number;
  requiredAdapter: string;
  accountedPrimary: number;
  accountedSecondary: number;
  demandParams: number[];
}

export interface WorkNodeView {
  id: string;
  title: string;
  discipline: string;
  ifcGuid: string;
  leadPE: string;
  subcontractor: string;
  paramDigest: string;
  sealedVaultUri: string;
  specEpoch: number;
  lastHeight: number;
  status: "DRAFT" | "APPROVED" | "CHANGE_ORDER_HOLD";
  holdReason: string;
  activeDossierId: number;
  cumulativePrimary: number;
  cumulativeSecondary: number;
  params: number[];
  parents: ParentEdgeView[];
}

export interface HoldDossierView {
  dossierId: number;
  nodeId: string;
  blockerParentId: string;
  reasonCode: string;
  utilBps: number;
  margin: number;
  height: number;
  resolved: boolean;
  resolutionNote: string;
}

export interface HistoryRecordView {
  seqId: number;
  nodeId: string;
  epoch: number;
  kind: string;
  summary: string;
  height: number;
  resolved: boolean;
}

export interface DagSnapshot {
  coordinator: string;
  totalNodes: number;
  totalDossiers: number;
  historySize: number;
  scavengeQueue: number;
  nodes: WorkNodeView[];
  dossiers: HoldDossierView[];
  history: HistoryRecordView[];
}

export interface EscrowItemView {
  escrowId: number;
  nodeId: string;
  depositor: string;
  recipient: string;
  arbiter: string;
  amountUgnot: number;
  deadlineH: number;
  status: string;
  disputeNote: string;
  settledReason: string;
}

export interface EscrowSnapshot {
  totalLockedUgnot: number;
  totalCount: number;
  escrows: EscrowItemView[];
}

// Decodes Gno vm/qeval string return tuple e.g. `("{\"coordinator\":...}" string)` into raw string value.
export function unwrapQEvalString(raw: string): string {
  const trimmed = raw.trim();
  const match = trimmed.match(/^\((".*")\s+string\)$/s);
  if (match) {
    return JSON.parse(match[1]) as string;
  }
  if (trimmed.startsWith('"') && trimmed.endsWith('"')) {
    return JSON.parse(trimmed) as string;
  }
  return trimmed;
}

export function parseDagSnapshotQEval(raw: string): DagSnapshot {
  const unwrapped = unwrapQEvalString(raw);
  return JSON.parse(unwrapped) as DagSnapshot;
}

export function parseEscrowSnapshotQEval(raw: string): EscrowSnapshot {
  const unwrapped = unwrapQEvalString(raw);
  return JSON.parse(unwrapped) as EscrowSnapshot;
}

// Client-side read-only upward BFS mirroring taintdag's SpecEpoch + approval invariant without gas cost.
export function detectLazyTaint(node: WorkNodeView, byId: Map<string, WorkNodeView>): string[] {
  const issues: string[] = [];
  const visited = new Set<string>([node.id]);
  const queue: WorkNodeView[] = [node];

  while (queue.length > 0) {
    const curr = queue.shift()!;
    for (const edge of curr.parents) {
      const parent = byId.get(edge.parentId);
      if (!parent) {
        issues.push(`Missing parent ${edge.parentId}`);
        continue;
      }
      if (parent.specEpoch !== edge.pinnedEpoch) {
        issues.push(`Stale ${parent.id}: pinned e${edge.pinnedEpoch} != live e${parent.specEpoch}`);
      }
      if (parent.status !== "APPROVED") {
        issues.push(`Upstream ${parent.id} is ${parent.status}`);
      }
      if (!visited.has(parent.id)) {
        visited.add(parent.id);
        queue.push(parent);
      }
    }
  }
  return issues;
}
