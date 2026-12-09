"use client";

import React, { useState } from "react";
import { Banknote, Gavel, Lock, ShieldAlert } from "lucide-react";
import type { EscrowSnapshot, WorkNodeView } from "@/lib/gno/codecs";
import {
  buildCreateEscrowCall,
  buildFlagDisputeCall,
  buildReleaseEscrowCall,
  buildResolveDisputeCall,
} from "@/lib/gno/tx-builder";
import type { RealmCallRequest } from "@/lib/wallet/types";

interface EscrowPanelProps {
  snapshot: EscrowSnapshot | null;
  nodes: WorkNodeView[];
  namespace: string;
  signerAddress: string | null;
  onExecuteTx: (req: RealmCallRequest) => Promise<void>;
}

export function EscrowPanel({
  snapshot,
  nodes,
  namespace,
  signerAddress,
  onExecuteTx,
}: EscrowPanelProps) {
  const [nodeId, setNodeId] = useState("");
  const [arbiter, setArbiter] = useState("g1vh7krmmzfua5xjmkatvmx09z37w34lsvd2mxa5");
  const [amountUgnot, setAmountUgnot] = useState("1000000");
  const [shareBps, setShareBps] = useState("6000");

  const selectedBindNode = nodes.find((n) => n.id === nodeId);
  const selfFundBlocked = Boolean(
    selectedBindNode && signerAddress && selectedBindNode.subcontractor === signerAddress
  );

  return (
    <div className="rounded-2xl border border-slate-800 bg-[#0d1420] p-5">
      <div className="flex flex-wrap items-center justify-between gap-2 border-b border-slate-800 pb-3">
        <div>
          <h3 className="flex items-center gap-2 text-sm font-semibold text-white">
            <Banknote className="h-4 w-4 text-emerald-400" />
            Surety Progress-Draw Escrows (<code className="font-mono text-xs text-emerald-300">r/taintescrow</code>)
          </h3>
          <p className="text-xs text-slate-400">
            Funds lock in <code className="text-slate-300">ugnot</code> and automatically refuse release while the bound package is DRAFT or CHANGE_ORDER_HOLD.
          </p>
        </div>
        <div className="rounded-lg border border-emerald-500/30 bg-emerald-950/25 px-3 py-1.5 font-mono text-xs text-emerald-300">
          Locked: {snapshot ? `${(snapshot.totalLockedUgnot / 1_000_000).toFixed(3)} GNOT` : "—"}
        </div>
      </div>

      <div className="mt-4 grid gap-2 sm:grid-cols-4">
        <select
          value={nodeId}
          onChange={(e) => setNodeId(e.target.value)}
          className="rounded-lg border border-slate-700 bg-slate-950 px-2.5 py-2 text-xs text-white"
        >
          <option value="">Bind Work Package…</option>
          {nodes.map((n) => (
            <option key={n.id} value={n.id}>
              {n.id} ({n.status})
            </option>
          ))}
        </select>
        <input
          value={arbiter}
          onChange={(e) => setArbiter(e.target.value)}
          placeholder="Arbiter g1 address"
          className="rounded-lg border border-slate-700 bg-slate-950 px-2.5 py-2 font-mono text-xs text-white"
        />
        <input
          value={amountUgnot}
          onChange={(e) => setAmountUgnot(e.target.value)}
          placeholder="Amount ugnot"
          className="rounded-lg border border-slate-700 bg-slate-950 px-2.5 py-2 font-mono text-xs text-white"
        />
        <button
          disabled={!signerAddress || !nodeId || selfFundBlocked}
          onClick={() =>
            onExecuteTx(buildCreateEscrowCall(namespace, nodeId, arbiter.trim(), 2500, Number(amountUgnot)))
          }
          className="rounded-lg bg-emerald-600 px-3 py-2 text-xs font-semibold text-white hover:bg-emerald-500 disabled:opacity-45"
        >
          {selfFundBlocked ? "Sub Cannot Self-Fund" : "Fund Draw Escrow"}
        </button>
      </div>
      {selfFundBlocked && (
        <p className="mt-2 text-[11px] text-amber-300">
          Signer matches this node&apos;s Subcontractor address; switch to the Owner/Coordinator signer to fund this draw.
        </p>
      )}

      <div className="mt-4 space-y-2.5">
        {!snapshot || snapshot.escrows.length === 0 ? (
          <p className="py-6 text-center text-xs text-slate-500">No milestone escrows recorded yet.</p>
        ) : (
          snapshot.escrows.map((esc) => {
            const boundNode = nodes.find((n) => n.id === esc.nodeId);
            const isApproved = boundNode?.status === "APPROVED";
            return (
              <div
                key={esc.escrowId}
                className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-800 bg-slate-900/50 p-3.5 text-xs"
              >
                <div>
                  <div className="flex items-center gap-2">
                    <span className="font-mono font-bold text-white">Escrow #{esc.escrowId}</span>
                    <span className="font-mono text-sky-300">{esc.nodeId}</span>
                    <span className="rounded bg-slate-800 px-2 py-0.5 font-mono text-[10px] text-amber-300">
                      {esc.status}
                    </span>
                  </div>
                  <p className="mt-1 font-mono text-[11px] text-slate-400">
                    {(esc.amountUgnot / 1_000_000).toFixed(4)} GNOT · Arbiter {esc.arbiter.slice(0, 12)}…
                  </p>
                </div>

                <div className="flex flex-wrap items-center gap-2">
                  {esc.status === "FUNDED" && (
                    <>
                      <button
                        disabled={!signerAddress || !isApproved}
                        onClick={() => onExecuteTx(buildReleaseEscrowCall(namespace, esc.escrowId))}
                        className="inline-flex items-center gap-1 rounded-lg bg-teal-600 px-2.5 py-1.5 text-[11px] font-semibold text-white hover:bg-teal-500 disabled:opacity-40"
                      >
                        {isApproved ? "Release Draw" : <><Lock className="h-3 w-3" /> Blocked ({boundNode?.status})</>}
                      </button>
                      <button
                        disabled={!signerAddress}
                        onClick={() =>
                          onExecuteTx(
                            buildFlagDisputeCall(namespace, esc.escrowId, "Change order variance escalated")
                          )
                        }
                        className="inline-flex items-center gap-1 rounded-lg border border-amber-500/40 px-2.5 py-1.5 text-[11px] text-amber-300 hover:bg-amber-500/15 disabled:opacity-45"
                      >
                        <ShieldAlert className="h-3 w-3" /> Escalate Dispute
                      </button>
                    </>
                  )}
                  {(esc.status === "DISPUTED" || esc.status === "FUNDED") && signerAddress === esc.arbiter && (
                    <div className="flex items-center gap-1.5">
                      <input
                        value={shareBps}
                        onChange={(e) => setShareBps(e.target.value)}
                        className="w-16 rounded border border-slate-700 bg-slate-950 px-2 py-1 font-mono text-[11px] text-white"
                        title="Recipient bps (0..10000)"
                      />
                      <button
                        onClick={() =>
                          onExecuteTx(
                            buildResolveDisputeCall(
                              namespace,
                              esc.escrowId,
                              Number(shareBps),
                              "Arbiter split award"
                            )
                          )
                        }
                        className="inline-flex items-center gap-1 rounded-lg bg-purple-600 px-2.5 py-1.5 text-[11px] font-semibold text-white hover:bg-purple-500"
                      >
                        <Gavel className="h-3 w-3" /> Arbitrate
                      </button>
                    </div>
                  )}
                </div>
              </div>
            );
          })
        )}
      </div>
    </div>
  );
}
