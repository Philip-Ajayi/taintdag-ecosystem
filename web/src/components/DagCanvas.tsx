"use client";

import React, { useMemo } from "react";
import { motion } from "framer-motion";
import { AlertTriangle, CheckCircle2, Clock, GitBranch, Lock } from "lucide-react";
import { detectLazyTaint, type WorkNodeView } from "@/lib/gno/codecs";

interface DagCanvasProps {
  nodes: WorkNodeView[];
  selectedId: string | null;
  onSelect: (nodeId: string) => void;
}

interface PositionedNode {
  node: WorkNodeView;
  x: number;
  y: number;
  lazyIssues: string[];
}

const NODE_W = 246;
const NODE_H = 104;
const COL_GAP = 320;
const ROW_GAP = 142;

export function DagCanvas({ nodes, selectedId, onSelect }: DagCanvasProps) {
  const { positioned, edges, canvasW, canvasH } = useMemo(() => {
    const byId = new Map<string, WorkNodeView>();
    for (const n of nodes) byId.set(n.id, n);

    // Compute longest-path topological layer depth so upstream parents always render left of dependents.
    const depthMemo = new Map<string, number>();
    const computeDepth = (id: string, visiting = new Set<string>()): number => {
      if (depthMemo.has(id)) return depthMemo.get(id)!;
      if (visiting.has(id)) return 0;
      visiting.add(id);
      const n = byId.get(id);
      if (!n || n.parents.length === 0) {
        depthMemo.set(id, 0);
        return 0;
      }
      let maxP = 0;
      for (const e of n.parents) {
        maxP = Math.max(maxP, computeDepth(e.parentId, visiting) + 1);
      }
      depthMemo.set(id, maxP);
      return maxP;
    };

    const byLayer = new Map<number, WorkNodeView[]>();
    let maxDepth = 0;
    for (const n of nodes) {
      const d = computeDepth(n.id);
      maxDepth = Math.max(maxDepth, d);
      const bucket = byLayer.get(d) || [];
      bucket.push(n);
      byLayer.set(d, bucket);
    }

    const posMap = new Map<string, PositionedNode>();
    let maxRows = 1;
    for (let layer = 0; layer <= maxDepth; layer++) {
      const bucket = (byLayer.get(layer) || []).sort((a, b) => a.id.localeCompare(b.id));
      maxRows = Math.max(maxRows, bucket.length);
      bucket.forEach((node, rowIdx) => {
        posMap.set(node.id, {
          node,
          x: 36 + layer * COL_GAP,
          y: 36 + rowIdx * ROW_GAP,
          lazyIssues: detectLazyTaint(node, byId),
        });
      });
    }

    const edgeList: Array<{
      key: string;
      from: PositionedNode;
      to: PositionedNode;
      stale: boolean;
      discipline: string;
      pinnedEpoch: number;
      liveEpoch: number;
    }> = [];

    for (const childPos of posMap.values()) {
      for (const edge of childPos.node.parents) {
        const parentPos = posMap.get(edge.parentId);
        if (!parentPos) continue;
        edgeList.push({
          key: `${parentPos.node.id}->${childPos.node.id}`,
          from: parentPos,
          to: childPos,
          stale: parentPos.node.specEpoch !== edge.pinnedEpoch || parentPos.node.status !== "APPROVED",
          discipline: edge.edgeDiscipline,
          pinnedEpoch: edge.pinnedEpoch,
          liveEpoch: parentPos.node.specEpoch,
        });
      }
    }

    return {
      positioned: Array.from(posMap.values()),
      edges: edgeList,
      canvasW: Math.max(760, (maxDepth + 1) * COL_GAP + 60),
      canvasH: Math.max(360, maxRows * ROW_GAP + 60),
    };
  }, [nodes]);

  if (nodes.length === 0) {
    return (
      <div className="flex h-[360px] flex-col items-center justify-center rounded-2xl border border-dashed border-slate-700/80 bg-[#0b111c]/80 p-8 text-center">
        <GitBranch className="h-10 w-10 text-slate-600" />
        <p className="mt-3 text-sm font-medium text-slate-200">No Work Packages Loaded on This Namespace</p>
        <p className="mt-1 max-w-md text-xs text-slate-400">
          Connect a wallet and drop an <code className="text-amber-300">.ifc</code> / <code className="text-amber-300">.csv</code> schedule below or run <code className="text-sky-300">./scripts/seed-local.sh</code> to populate your tower DAG.
        </p>
      </div>
    );
  }

  return (
    <div className="relative overflow-auto rounded-2xl border border-slate-800 bg-[#0b111c]/90 shadow-inner">
      <div className="relative" style={{ width: canvasW, height: canvasH }}>
        <svg width={canvasW} height={canvasH} className="pointer-events-none absolute inset-0">
          <defs>
            <marker id="arrow-ok" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto">
              <path d="M0,0 L8,4 L0,8 Z" fill="#14b8a6" />
            </marker>
            <marker id="arrow-stale" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto">
              <path d="M0,0 L8,4 L0,8 Z" fill="#f59e0b" />
            </marker>
          </defs>

          {edges.map((e) => {
            const x1 = e.from.x + NODE_W;
            const y1 = e.from.y + NODE_H / 2;
            const x2 = e.to.x;
            const y2 = e.to.y + NODE_H / 2;
            const cx1 = x1 + (x2 - x1) * 0.45;
            const cx2 = x2 - (x2 - x1) * 0.45;
            const d = `M ${x1} ${y1} C ${cx1} ${y1}, ${cx2} ${y2}, ${x2} ${y2}`;
            const stroke = e.stale ? "#f59e0b" : "#14b8a6";

            return (
              <g key={e.key}>
                <motion.path
                  d={d}
                  fill="none"
                  stroke={stroke}
                  strokeWidth={e.stale ? 2.5 : 2}
                  strokeDasharray={e.stale ? "7 5" : undefined}
                  markerEnd={e.stale ? "url(#arrow-stale)" : "url(#arrow-ok)"}
                  initial={{ pathLength: 0, opacity: 0.3 }}
                  animate={{ pathLength: 1, opacity: 0.9 }}
                  transition={{ duration: 0.55 }}
                />
                <text
                  x={(x1 + x2) / 2}
                  y={(y1 + y2) / 2 - 7}
                  textAnchor="middle"
                  className="fill-slate-400 font-mono text-[10px]"
                >
                  {e.discipline.slice(0, 6)} · e{e.pinnedEpoch}→e{e.liveEpoch}
                </text>
              </g>
            );
          })}
        </svg>

        {positioned.map(({ node, x, y, lazyIssues }) => {
          const isSelected = selectedId === node.id;
          const isHold = node.status === "CHANGE_ORDER_HOLD";
          const isApproved = node.status === "APPROVED";
          const hasLazyTaint = lazyIssues.length > 0;

          const borderCls = isSelected
            ? "border-sky-400 ring-2 ring-sky-400/30"
            : isHold
            ? "border-red-500/80"
            : hasLazyTaint
            ? "border-amber-400/80"
            : isApproved
            ? "border-teal-500/60"
            : "border-slate-700";

          return (
            <motion.button
              key={node.id}
              onClick={() => onSelect(node.id)}
              style={{ left: x, top: y, width: NODE_W, height: NODE_H }}
              whileHover={{ y: -2 }}
              whileTap={{ scale: 0.98 }}
              className={`absolute flex flex-col justify-between rounded-xl border bg-[#101827]/95 p-3 text-left shadow-lg transition-colors ${borderCls}`}
            >
              <div className="flex items-start justify-between gap-2">
                <div className="min-w-0">
                  <div className="flex items-center gap-1.5">
                    <span className="truncate font-mono text-xs font-bold text-white">{node.id}</span>
                    {node.sealedVaultUri && <Lock className="h-3 w-3 shrink-0 text-amber-400" />}
                  </div>
                  <p className="truncate text-[11px] text-slate-400">{node.title}</p>
                </div>

                <span className="shrink-0 rounded bg-slate-800 px-1.5 py-0.5 font-mono text-[10px] text-sky-300">
                  e{node.specEpoch}
                </span>
              </div>

              <div className="flex items-center justify-between gap-1.5">
                <span className="rounded bg-slate-900 px-1.5 py-0.5 font-mono text-[10px] text-slate-300">
                  {node.discipline}
                </span>

                {isHold ? (
                  <span className="inline-flex items-center gap-1 rounded-full bg-red-500/20 px-2 py-0.5 text-[10px] font-semibold text-red-300">
                    <AlertTriangle className="h-3 w-3" /> HOLD
                  </span>
                ) : hasLazyTaint ? (
                  <motion.span
                    animate={{ opacity: [1, 0.55, 1] }}
                    transition={{ duration: 1.8, repeat: Infinity }}
                    className="inline-flex items-center gap-1 rounded-full bg-amber-500/20 px-2 py-0.5 text-[10px] font-semibold text-amber-300"
                  >
                    <Clock className="h-3 w-3" /> STALE ({lazyIssues.length})
                  </motion.span>
                ) : isApproved ? (
                  <span className="inline-flex items-center gap-1 rounded-full bg-teal-500/20 px-2 py-0.5 text-[10px] font-semibold text-teal-300">
                    <CheckCircle2 className="h-3 w-3" /> APPROVED
                  </span>
                ) : (
                  <span className="rounded-full bg-slate-800 px-2 py-0.5 text-[10px] font-medium text-slate-300">
                    DRAFT
                  </span>
                )}
              </div>
            </motion.button>
          );
        })}
      </div>
    </div>
  );
}
