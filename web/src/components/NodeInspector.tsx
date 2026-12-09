"use client";

import React, { useEffect, useState } from "react";
import { motion } from "framer-motion";
import { AlertOctagon, CheckCircle2, FileWarning, Plus, RefreshCw, ShieldAlert, Unlink } from "lucide-react";
import { realmPaths, type GnoNetwork } from "@/lib/config/networks";
import { detectLazyTaint, type HoldDossierView, type WorkNodeView } from "@/lib/gno/codecs";
import {
  buildAddDependencyCall,
  buildApproveRootCall,
  buildPublishAddendumCall,
  buildRegisterNodeCall,
  buildRemoveDependencyCall,
  buildResolveHoldCall,
  buildVerifyAndAdvanceCall,
} from "@/lib/gno/tx-builder";
import { computeParamDigestHex } from "@/lib/ifc/browser-parser";
import type { RealmCallRequest } from "@/lib/wallet/types";

interface NodeInspectorProps {
  selectedNode: WorkNodeView | null;
  allNodes: WorkNodeView[];
  dossiers: HoldDossierView[];
  namespace: string;
  network: GnoNetwork;
  signerAddress: string | null;
  onExecuteTx: (req: RealmCallRequest) => Promise<void>;
}

export function NodeInspector({
  selectedNode,
  allNodes,
  dossiers,
  namespace,
  signerAddress,
  onExecuteTx,
}: NodeInspectorProps) {
  const [tab, setTab] = useState<"inspect" | "addendum" | "create">("inspect");
  const [paramsInput, setParamsInput] = useState("");
  const [vaultUri, setVaultUri] = useState("");
  const [ackEpochs, setAckEpochs] = useState(false);
  const [holdOnFail, setHoldOnFail] = useState(true);
  const [resolveNote, setResolveNote] = useState("Remediation sealed by Structural EOR");
  const [busy, setBusy] = useState(false);
  const [actionErr, setActionErr] = useState("");

  const [newNodeId, setNewNodeId] = useState("BEAM_B14");
  const [newTitle, setNewTitle] = useState("Transfer Girder B14");
  const [newDisc, setNewDisc] = useState("STRUCTURAL");
  const [newGuid, setNewGuid] = useState("3X9Pq$m1K44211");
  const [newLeadPE, setNewLeadPE] = useState("");
  const [newSubAddr, setNewSubAddr] = useState("g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj");
  const [newParamsCsv, setNewParamsCsv] = useState("350,1200,200,40");

  const [edgeParentId, setEdgeParentId] = useState("");
  const [edgeAdapter, setEdgeAdapter] = useState("");
  const [edgeDemandCsv, setEdgeDemandCsv] = useState("240,300,35,15000");

  useEffect(() => {
    if (selectedNode) {
      setParamsInput(selectedNode.params.join(","));
      setVaultUri(selectedNode.sealedVaultUri || "");
    }
  }, [selectedNode]);

  useEffect(() => {
    if (signerAddress && !newLeadPE) {
      setNewLeadPE(signerAddress);
    }
  }, [signerAddress, newLeadPE]);

  const nodeMap = new Map(allNodes.map((n) => [n.id, n]));
  const lazyIssues = selectedNode ? detectLazyTaint(selectedNode, nodeMap) : [];
  const activeDossier = selectedNode
    ? dossiers.find((d) => d.dossierId === selectedNode.activeDossierId)
    : undefined;
  const paths = realmPaths(namespace);

  async function runTx(builder: () => Promise<RealmCallRequest> | RealmCallRequest) {
    setActionErr("");
    setBusy(true);
    try {
      const req = await builder();
      await onExecuteTx(req);
    } catch (e) {
      setActionErr(e instanceof Error ? e.message : "Transaction failed");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="flex flex-col rounded-2xl border border-slate-800 bg-[#0d1420] p-5">
      <div className="flex items-center justify-between border-b border-slate-800 pb-3">
        <div className="flex gap-1.5">
          {(["inspect", "addendum", "create"] as const).map((t) => (
            <button
              key={t}
              onClick={() => setTab(t)}
              className={`rounded-lg px-3 py-1.5 text-xs font-medium transition ${
                tab === t ? "bg-amber-500/20 text-amber-300" : "text-slate-400 hover:bg-slate-800 hover:text-white"
              }`}
            >
              {t === "inspect" ? "Inspect & Verify" : t === "addendum" ? "O(1) Addendum" : "Register / Link"}
            </button>
          ))}
        </div>
      </div>

      {actionErr && (
        <div className="mt-3 rounded-lg border border-red-500/40 bg-red-950/40 px-3 py-2 text-xs text-red-200">
          {actionErr}
        </div>
      )}

      {tab === "create" ? (
        <div className="mt-4 space-y-4">
          <div className="space-y-2.5 rounded-xl border border-slate-800 bg-slate-900/50 p-3.5">
            <h3 className="flex items-center gap-1.5 text-xs font-semibold text-white">
              <Plus className="h-3.5 w-3.5 text-amber-400" /> Register Work Package
            </h3>
            <div className="grid grid-cols-2 gap-2">
              <input
                value={newNodeId}
                onChange={(e) => setNewNodeId(e.target.value)}
                placeholder="Node ID"
                className="rounded border border-slate-700 bg-slate-950 px-2.5 py-1.5 font-mono text-xs text-white"
              />
              <select
                value={newDisc}
                onChange={(e) => setNewDisc(e.target.value)}
                className="rounded border border-slate-700 bg-slate-950 px-2.5 py-1.5 text-xs text-white"
              >
                <option value="STRUCTURAL">STRUCTURAL</option>
                <option value="MEP">MEP</option>
                <option value="ELECTRICAL">ELECTRICAL</option>
                <option value="DIGEST_ONLY">DIGEST_ONLY</option>
              </select>
            </div>
            <input
              value={newTitle}
              onChange={(e) => setNewTitle(e.target.value)}
              placeholder="Title"
              className="w-full rounded border border-slate-700 bg-slate-950 px-2.5 py-1.5 text-xs text-white"
            />
            <div className="grid grid-cols-2 gap-2">
              <input
                value={newLeadPE}
                onChange={(e) => setNewLeadPE(e.target.value)}
                placeholder="Lead PE g1 address"
                className="rounded border border-slate-700 bg-slate-950 px-2.5 py-1.5 font-mono text-xs text-white"
              />
              <input
                value={newSubAddr}
                onChange={(e) => setNewSubAddr(e.target.value)}
                placeholder="Subcontractor g1 address"
                className="rounded border border-slate-700 bg-slate-950 px-2.5 py-1.5 font-mono text-xs text-white"
              />
            </div>
            <div className="grid grid-cols-2 gap-2">
              <input
                value={newGuid}
                onChange={(e) => setNewGuid(e.target.value)}
                placeholder="IFC GlobalId"
                className="rounded border border-slate-700 bg-slate-950 px-2.5 py-1.5 font-mono text-xs text-white"
              />
              <input
                value={newParamsCsv}
                onChange={(e) => setNewParamsCsv(e.target.value)}
                placeholder="350,1200,200,40"
                className="rounded border border-slate-700 bg-slate-950 px-2.5 py-1.5 font-mono text-xs text-white"
              />
            </div>
            <button
              disabled={busy || !signerAddress}
              onClick={() =>
                runTx(async () => {
                  const vec = newParamsCsv
                    .split(",")
                    .filter((x) => x.trim() !== "")
                    .map((n) => Number(n.trim()));
                  const digest = await computeParamDigestHex(newDisc, newGuid, vec);
                  return buildRegisterNodeCall(namespace, {
                    nodeId: newNodeId.trim(),
                    title: newTitle.trim(),
                    discipline: newDisc,
                    ifcGuid: newGuid.trim(),
                    leadPE: (newLeadPE || signerAddress!).trim(),
                    subcontractor: (newSubAddr || signerAddress!).trim(),
                    paramDigest: digest,
                    sealedVaultUri: "",
                    paramsCsv: newParamsCsv.trim(),
                  });
                })
              }
              className="w-full rounded-lg bg-amber-500 px-3 py-2 text-xs font-semibold text-slate-950 hover:bg-amber-400 disabled:opacity-45"
            >
              Broadcast RegisterNode
            </button>
          </div>

          {selectedNode && allNodes.length > 1 && (
            <div className="space-y-2.5 rounded-xl border border-slate-800 bg-slate-900/50 p-3.5">
              <h3 className="text-xs font-semibold text-white">
                Add Upstream Dependency to <span className="font-mono text-sky-300">{selectedNode.id}</span>
              </h3>
              <select
                value={edgeParentId}
                onChange={(e) => setEdgeParentId(e.target.value)}
                className="w-full rounded border border-slate-700 bg-slate-950 px-2.5 py-1.5 text-xs text-white"
              >
                <option value="">Select upstream parent node…</option>
                {allNodes
                  .filter((n) => n.id !== selectedNode.id)
                  .map((n) => (
                    <option key={n.id} value={n.id}>
                      {n.id} ({n.discipline})
                    </option>
                  ))}
              </select>
              <select
                value={edgeAdapter}
                onChange={(e) => setEdgeAdapter(e.target.value)}
                className="w-full rounded border border-slate-700 bg-slate-950 px-2.5 py-1.5 text-xs text-white"
              >
                <option value="">Direct /p/taintmath evaluation (no adapter realm)</option>
                <option value={paths.structuralAdapter}>Require Structural Adapter Realm</option>
                <option value={paths.mepAdapter}>Require MEP Adapter Realm</option>
              </select>
              <input
                value={edgeDemandCsv}
                onChange={(e) => setEdgeDemandCsv(e.target.value)}
                placeholder="Demand CSV (e.g. 240,300,35,15000)"
                className="w-full rounded border border-slate-700 bg-slate-950 px-2.5 py-1.5 font-mono text-xs text-white"
              />
              <button
                disabled={busy || !signerAddress || !edgeParentId}
                onClick={() =>
                  runTx(() => {
                    const p = nodeMap.get(edgeParentId)!;
                    return buildAddDependencyCall(namespace, {
                      childId: selectedNode.id,
                      parentId: p.id,
                      edgeDiscipline: p.discipline,
                      requiredAdapter: edgeAdapter,
                      demandParamsCsv: edgeDemandCsv.trim(),
                    });
                  })
                }
                className="w-full rounded-lg border border-sky-500/40 bg-sky-500/15 px-3 py-2 text-xs font-semibold text-sky-200 hover:bg-sky-500/25 disabled:opacity-45"
              >
                Link Dependency Edge
              </button>
            </div>
          )}
        </div>
      ) : !selectedNode ? (
        <div className="py-12 text-center text-xs text-slate-400">
          Select any node in the topology canvas to inspect tolerances, lazy taint, or execute transactions.
        </div>
      ) : tab === "addendum" ? (
        <div className="mt-4 space-y-3">
          <div className="rounded-xl border border-amber-500/30 bg-amber-950/15 p-3 text-xs text-amber-200">
            <strong>O(1) Gas Addendum:</strong> Updating <code className="font-mono">{selectedNode.id}</code> increments{" "}
            <code className="font-mono">SpecEpoch</code> from <strong>e{selectedNode.specEpoch}</strong> to{" "}
            <strong>e{selectedNode.specEpoch + 1}</strong> without touching downstream records.
          </div>
          <div>
            <label className="mb-1 block text-xs text-slate-300">Supply Parameter Vector CSV</label>
            <input
              value={paramsInput}
              onChange={(e) => setParamsInput(e.target.value)}
              className="w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2 font-mono text-xs text-white"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs text-slate-300">Sealed Vault URI (Optional)</label>
            <input
              value={vaultUri}
              onChange={(e) => setVaultUri(e.target.value)}
              placeholder="vault://tower-floor40.enc"
              className="w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2 font-mono text-xs text-white"
            />
          </div>
          <button
            disabled={busy || !signerAddress}
            onClick={() =>
              runTx(async () => {
                const vec = paramsInput
                  .split(",")
                  .filter((x) => x.trim() !== "")
                  .map((n) => Number(n.trim()));
                const digest = await computeParamDigestHex(selectedNode.discipline, selectedNode.ifcGuid, vec);
                return buildPublishAddendumCall(namespace, selectedNode.id, digest, vaultUri.trim(), paramsInput.trim());
              })
            }
            className="inline-flex w-full items-center justify-center gap-1.5 rounded-lg bg-amber-500 px-3 py-2 text-xs font-semibold text-slate-950 hover:bg-amber-400 disabled:opacity-45"
          >
            <RefreshCw className="h-3.5 w-3.5" /> Publish O(1) Addendum (Signer must be LeadPE)
          </button>
        </div>
      ) : (
        <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} className="mt-4 space-y-4">
          <div>
            <div className="flex items-center justify-between">
              <h3 className="font-mono text-sm font-bold text-white">{selectedNode.id}</h3>
              <span className="rounded bg-slate-800 px-2 py-0.5 font-mono text-[11px] text-sky-300">
                Epoch {selectedNode.specEpoch}
              </span>
            </div>
            <p className="text-xs text-slate-400">{selectedNode.title}</p>
          </div>

          {lazyIssues.length > 0 && (
            <div className="rounded-xl border border-amber-500/40 bg-amber-950/25 p-3">
              <p className="flex items-center gap-1.5 text-xs font-semibold text-amber-300">
                <ShieldAlert className="h-4 w-4" /> Lazy Upstream Taint Detected (0 Gas Query)
              </p>
              <ul className="mt-1.5 list-disc space-y-0.5 pl-4 text-[11px] text-amber-200/90">
                {lazyIssues.map((iss) => (
                  <li key={iss}>{iss}</li>
                ))}
              </ul>
            </div>
          )}

          {activeDossier && (
            <div className="rounded-xl border border-red-500/40 bg-red-950/30 p-3">
              <p className="flex items-center gap-1.5 text-xs font-semibold text-red-300">
                <FileWarning className="h-4 w-4" /> Active Hold Dossier #{activeDossier.dossierId}
              </p>
              <p className="mt-1 font-mono text-[11px] text-red-200">{activeDossier.reasonCode}</p>
              <p className="mt-1 text-[11px] text-slate-300">
                Utilization: <strong>{(activeDossier.utilBps / 100).toFixed(2)}%</strong> · Margin:{" "}
                <strong className="text-red-300">{activeDossier.margin}</strong>
              </p>
              {!activeDossier.resolved && (
                <div className="mt-2.5 flex gap-2">
                  <input
                    value={resolveNote}
                    onChange={(e) => setResolveNote(e.target.value)}
                    className="flex-1 rounded border border-red-500/40 bg-slate-950 px-2 py-1 text-[11px] text-white"
                  />
                  <button
                    disabled={busy || !signerAddress}
                    onClick={() => runTx(() => buildResolveHoldCall(namespace, activeDossier.dossierId, resolveNote))}
                    className="rounded bg-red-600 px-2.5 py-1 text-[11px] font-medium text-white hover:bg-red-500 disabled:opacity-45"
                  >
                    Resolve Dossier
                  </button>
                </div>
              )}
            </div>
          )}

          <div className="grid grid-cols-2 gap-2 rounded-xl border border-slate-800 bg-slate-900/40 p-3 text-[11px]">
            <div>
              <span className="text-slate-500">Supply Vector</span>
              <p className="font-mono text-slate-200">[{selectedNode.params.join(", ")}]</p>
            </div>
            <div>
              <span className="text-slate-500">Cumulative Used</span>
              <p className="font-mono text-teal-300">
                {selectedNode.cumulativePrimary} / {selectedNode.cumulativeSecondary}
              </p>
            </div>
            <div>
              <span className="text-slate-500">Lead PE</span>
              <p className="truncate font-mono text-slate-300">{selectedNode.leadPE}</p>
            </div>
            <div>
              <span className="text-slate-500">Subcontractor</span>
              <p className="truncate font-mono text-slate-300">{selectedNode.subcontractor}</p>
            </div>
            <div className="col-span-2">
              <span className="text-slate-500">SHA-256 ParamDigest</span>
              <p className="truncate font-mono text-slate-300">{selectedNode.paramDigest}</p>
            </div>
          </div>

          {selectedNode.parents.length > 0 && (
            <div className="space-y-1.5 rounded-xl border border-slate-800 bg-slate-900/30 p-3">
              <span className="block text-[11px] font-semibold text-slate-300">Upstream Edges</span>
              {selectedNode.parents.map((edge) => (
                <div key={edge.parentId} className="flex items-center justify-between gap-2 text-[11px]">
                  <span className="font-mono text-slate-300">
                    {edge.parentId} (e{edge.pinnedEpoch}, used={edge.accountedPrimary})
                  </span>
                  <button
                    disabled={busy || !signerAddress}
                    onClick={() => runTx(() => buildRemoveDependencyCall(namespace, selectedNode.id, edge.parentId))}
                    className="inline-flex items-center gap-1 rounded border border-slate-700 px-1.5 py-0.5 text-[10px] text-slate-300 hover:border-red-400 hover:text-red-300 disabled:opacity-40"
                  >
                    <Unlink className="h-3 w-3" /> Detach
                  </button>
                </div>
              ))}
            </div>
          )}

          {selectedNode.parents.length === 0 ? (
            <button
              disabled={busy || !signerAddress}
              onClick={() => runTx(() => buildApproveRootCall(namespace, selectedNode.id))}
              className="inline-flex w-full items-center justify-center gap-1.5 rounded-lg bg-teal-600 px-3 py-2 text-xs font-semibold text-white hover:bg-teal-500 disabled:opacity-45"
            >
              <CheckCircle2 className="h-4 w-4" /> Approve Root Package
            </button>
          ) : (
            <div className="space-y-2.5 rounded-xl border border-slate-800 bg-slate-900/40 p-3">
              <label className="flex items-center gap-2 text-xs text-slate-300">
                <input
                  type="checkbox"
                  checked={ackEpochs}
                  onChange={(e) => setAckEpochs(e.target.checked)}
                  className="rounded border-slate-600 bg-slate-950"
                />
                Acknowledge shifted upstream epochs (LeadPE/Coordinator)
              </label>
              <label className="flex items-center gap-2 text-xs text-slate-300">
                <input
                  type="checkbox"
                  checked={holdOnFail}
                  onChange={(e) => setHoldOnFail(e.target.checked)}
                  className="rounded border-slate-600 bg-slate-950"
                />
                Open quantified CHANGE_ORDER_HOLD dossier if verification fails
              </label>
              <button
                disabled={busy || !signerAddress}
                onClick={() => runTx(() => buildVerifyAndAdvanceCall(namespace, selectedNode.id, ackEpochs, holdOnFail))}
                className="inline-flex w-full items-center justify-center gap-1.5 rounded-lg bg-sky-500 px-3 py-2 text-xs font-semibold text-slate-950 hover:bg-sky-400 disabled:opacity-45"
              >
                <AlertOctagon className="h-4 w-4" /> Run Bounded VerifyAndAdvance
              </button>
            </div>
          )}
        </motion.div>
      )}
    </div>
  );
}
