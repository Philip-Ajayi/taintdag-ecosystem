"use client";

import React from "react";
import { Trash2 } from "lucide-react";
import type { HistoryRecordView } from "@/lib/gno/codecs";
import { buildMarkResolvedCall, buildScavengeCall } from "@/lib/gno/tx-builder";
import type { RealmCallRequest } from "@/lib/wallet/types";

interface ScavengeBarProps {
  history: HistoryRecordView[];
  scavengeQueue: number;
  namespace: string;
  signerAddress: string | null;
  onExecuteTx: (req: RealmCallRequest) => Promise<void>;
}

export function ScavengeBar({
  history,
  scavengeQueue,
  namespace,
  signerAddress,
  onExecuteTx,
}: ScavengeBarProps) {
  return (
    <div className="rounded-2xl border border-slate-800 bg-[#0d1420] p-5">
      <div className="flex flex-wrap items-center justify-between gap-2 border-b border-slate-800 pb-3">
        <div>
          <h3 className="text-sm font-semibold text-white">Revision History & O(k) Storage Reclamation</h3>
          <p className="text-xs text-slate-400">
            Indexed queue ready to prune: <span className="font-mono text-amber-300">{scavengeQueue}</span> records (reclaims 100 ugnot/byte AVL deposit headroom).
          </p>
        </div>
        <button
          disabled={!signerAddress || scavengeQueue === 0}
          onClick={() => onExecuteTx(buildScavengeCall(namespace, 16))}
          className="inline-flex items-center gap-1.5 rounded-lg border border-amber-500/40 bg-amber-500/15 px-3 py-1.5 text-xs font-medium text-amber-200 hover:bg-amber-500/25 disabled:opacity-40"
        >
          <Trash2 className="h-3.5 w-3.5" /> Scavenge Batch (16)
        </button>
      </div>

      <div className="mt-3 max-h-56 space-y-1.5 overflow-y-auto">
        {history.map((h) => (
          <div
            key={h.seqId}
            className="flex flex-wrap items-center justify-between gap-2 rounded-lg border border-slate-800/80 bg-slate-900/40 px-3 py-2 text-xs"
          >
            <div>
              <span className="font-mono text-slate-400">#{h.seqId}</span>{" "}
              <span className="font-mono font-semibold text-white">{h.nodeId}</span>{" "}
              <span className="text-sky-300">e{h.epoch}</span> ·{" "}
              <span className="text-slate-300">{h.kind}</span> —{" "}
              <span className="text-slate-400">{h.summary}</span>
            </div>
            {!h.resolved ? (
              <button
                disabled={!signerAddress}
                onClick={() => onExecuteTx(buildMarkResolvedCall(namespace, h.seqId))}
                className="rounded border border-slate-700 px-2 py-0.5 text-[11px] text-slate-300 hover:border-teal-400 hover:text-teal-300 disabled:opacity-40"
              >
                Mark Settled
              </button>
            ) : (
              <span className="font-mono text-[10px] text-emerald-400">QUEUED_FOR_SCAVENGE</span>
            )}
          </div>
        ))}
      </div>
    </div>
  );
}
