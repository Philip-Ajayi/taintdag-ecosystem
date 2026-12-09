"use client";

import React, { useCallback, useEffect, useState } from "react";
import { motion } from "framer-motion";
import { Activity, Layers, RefreshCw, ShieldCheck, Wallet } from "lucide-react";
import { BimDropzone } from "@/components/BimDropzone";
import { DagCanvas } from "@/components/DagCanvas";
import { EscrowPanel } from "@/components/EscrowPanel";
import { NodeInspector } from "@/components/NodeInspector";
import { QFileAuditor } from "@/components/QFileAuditor";
import { ScavengeBar } from "@/components/ScavengeBar";
import { WalletModal } from "@/components/WalletModal";
import { DEFAULT_DEPLOYER_NAMESPACE, GNO_NETWORKS, type GnoNetwork } from "@/lib/config/networks";
import { fetchAccountCoins, fetchDagSnapshot, fetchEscrowSnapshot } from "@/lib/gno/abci";
import type { DagSnapshot, EscrowSnapshot } from "@/lib/gno/codecs";
import { callWithAdena } from "@/lib/wallet/adena";
import { callWithMnemonicWallet } from "@/lib/wallet/burner";
import type { RealmCallRequest, WalletSession } from "@/lib/wallet/types";

export default function TaintDagStudioPage() {
  const [network, setNetwork] = useState<GnoNetwork>(GNO_NETWORKS[0]);
  const [namespace, setNamespace] = useState(DEFAULT_DEPLOYER_NAMESPACE);
  const [session, setSession] = useState<WalletSession | null>(null);
  const [balance, setBalance] = useState("0ugnot");
  const [walletOpen, setWalletOpen] = useState(false);

  const [dag, setDag] = useState<DagSnapshot | null>(null);
  const [escrows, setEscrows] = useState<EscrowSnapshot | null>(null);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  const [statusNotice, setStatusNotice] = useState<{ kind: "ok" | "err"; msg: string } | null>(null);

  const refreshChainState = useCallback(async () => {
    setLoading(true);
    try {
      const [dagSnap, escSnap] = await Promise.all([
        fetchDagSnapshot(network, namespace, 1, 50),
        fetchEscrowSnapshot(network, namespace, 1, 50).catch(() => null),
      ]);
      setDag(dagSnap);
      setEscrows(escSnap);
      setSelectedId((prev) => prev || dagSnap.nodes[0]?.id || null);
      if (session?.address) {
        setBalance(await fetchAccountCoins(network, session.address));
      }
      setStatusNotice(null);
    } catch (e) {
      setDag(null);
      setEscrows(null);
      setStatusNotice({
        kind: "err",
        msg:
          e instanceof Error
            ? `Waiting for Gno realm state on ${network.chainId}: ${e.message}`
            : "Unable to query realm state",
      });
    } finally {
      setLoading(false);
    }
  }, [network, namespace, session?.address]);

  useEffect(() => {
    refreshChainState();
  }, [refreshChainState]);

  async function executeRealmTx(req: RealmCallRequest) {
    if (!session) {
      setWalletOpen(true);
      throw new Error("Connect Adena, Burner, or gnodev test1 before signing.");
    }
    const receipt =
      session.kind === "adena"
        ? await callWithAdena(session, network, req)
        : await callWithMnemonicWallet(session, network, req);

    setStatusNotice({
      kind: "ok",
      msg: `Committed ${req.funcName} · tx ${receipt.hash}`,
    });
    await refreshChainState();
  }

  const nodes = dag?.nodes || [];
  const selectedNode = nodes.find((n) => n.id === selectedId) || null;
  const holdCount = nodes.filter((n) => n.status === "CHANGE_ORDER_HOLD").length;
  const approvedCount = nodes.filter((n) => n.status === "APPROVED").length;

  return (
    <main className="mx-auto max-w-[1440px] px-4 py-6 sm:px-6 lg:px-8">
      {/* Top Command Header */}
      <header className="flex flex-wrap items-center justify-between gap-4 rounded-2xl border border-slate-800 bg-[#0d1420]/90 px-5 py-4 backdrop-blur">
        <div>
          <div className="flex items-center gap-2.5">
            <span className="inline-flex h-8 w-8 items-center justify-center rounded-lg bg-amber-500/20 text-amber-400">
              <Layers className="h-4 w-4" />
            </span>
            <h1 className="text-lg font-bold tracking-tight text-white">TaintDAG Engineering Ledger</h1>
            <span className="rounded-full border border-slate-700 bg-slate-900 px-2.5 py-0.5 font-mono text-[11px] text-sky-300">
              {network.chainId}
            </span>
          </div>
          <p className="mt-1 text-xs text-slate-400">
            O(1) upstream specification epochs · bounded upward constraint proofs · ugnot surety draw gates
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2.5">
          <button
            onClick={refreshChainState}
            disabled={loading}
            className="inline-flex items-center gap-1.5 rounded-xl border border-slate-700 bg-slate-900 px-3.5 py-2 text-xs font-medium text-slate-200 hover:border-slate-500"
          >
            <RefreshCw className={`h-3.5 w-3.5 ${loading ? "animate-spin text-amber-400" : ""}`} />
            Sync Chain
          </button>

          <button
            onClick={() => setWalletOpen(true)}
            className="inline-flex items-center gap-2 rounded-xl bg-amber-500 px-4 py-2 text-xs font-semibold text-slate-950 shadow-lg shadow-amber-500/15 hover:bg-amber-400"
          >
            <Wallet className="h-4 w-4" />
            {session ? `${session.address.slice(0, 8)}…${session.address.slice(-4)}` : "Connect Signer"}
          </button>
        </div>
      </header>

      {/* Intuitive 3-Step Flow Ribbon */}
      <section className="mt-4 grid gap-3 sm:grid-cols-3">
        {[
          {
            step: "01",
            title: "Extract & Commit Off-Chain",
            desc: "Drop an .ifc / .csv schedule locally to hash fixed-point tolerances into a SHA-256 ParamDigest.",
          },
          {
            step: "02",
            title: "Bump Upstream in O(1) Gas",
            desc: "Lead PE increments SpecEpoch once. Downstream dependents immediately flash lazy taint at zero gas.",
          },
          {
            step: "03",
            title: "Verify Cone & Unlock Escrow",
            desc: "VerifyAndAdvance audits all ancestors atomically—passing work unlocks ugnot draws; violations open a Hold Dossier.",
          },
        ].map((item) => (
          <motion.div
            key={item.step}
            initial={{ opacity: 0, y: 8 }}
            animate={{ opacity: 1, y: 0 }}
            className="rounded-xl border border-slate-800/90 bg-[#0d1420]/75 px-4 py-3"
          >
            <div className="flex items-center gap-2 text-xs font-semibold text-white">
              <span className="font-mono text-amber-400">{item.step}</span>
              <span>{item.title}</span>
            </div>
            <p className="mt-1 text-[11px] leading-relaxed text-slate-400">{item.desc}</p>
          </motion.div>
        ))}
      </section>

      {statusNotice && (
        <div
          className={`mt-4 flex items-center gap-2 rounded-xl border px-4 py-2.5 text-xs ${
            statusNotice.kind === "ok"
              ? "border-emerald-500/35 bg-emerald-950/30 text-emerald-200"
              : "border-amber-500/35 bg-amber-950/30 text-amber-200"
          }`}
        >
          <Activity className="h-4 w-4 shrink-0" />
          <span>{statusNotice.msg}</span>
        </div>
      )}

      {/* Telemetry Counters */}
      <section className="mt-4 grid grid-cols-2 gap-3 sm:grid-cols-4">
        <div className="rounded-xl border border-slate-800 bg-[#0d1420] p-3.5">
          <span className="text-[11px] text-slate-400">Work Packages</span>
          <p className="mt-1 font-mono text-xl font-bold text-white">{dag?.totalNodes ?? 0}</p>
        </div>
        <div className="rounded-xl border border-slate-800 bg-[#0d1420] p-3.5">
          <span className="text-[11px] text-slate-400">Approved & Unblocked</span>
          <p className="mt-1 font-mono text-xl font-bold text-teal-400">{approvedCount}</p>
        </div>
        <div className="rounded-xl border border-slate-800 bg-[#0d1420] p-3.5">
          <span className="text-[11px] text-slate-400">Change Order Holds</span>
          <p className="mt-1 font-mono text-xl font-bold text-red-400">{holdCount}</p>
        </div>
        <div className="rounded-xl border border-slate-800 bg-[#0d1420] p-3.5">
          <span className="flex items-center gap-1 text-[11px] text-slate-400">
            <ShieldCheck className="h-3.5 w-3.5 text-emerald-400" /> Escrow Locked
          </span>
          <p className="mt-1 font-mono text-xl font-bold text-emerald-300">
            {escrows ? `${(escrows.totalLockedUgnot / 1_000_000).toFixed(2)} GNOT` : "0.00 GNOT"}
          </p>
        </div>
      </section>

      {/* Main DAG + Inspector Workspace */}
      <section className="mt-5 grid gap-5 lg:grid-cols-12">
        <div className="lg:col-span-8">
          <DagCanvas nodes={nodes} selectedId={selectedId} onSelect={setSelectedId} />
        </div>
        <div className="lg:col-span-4">
          <NodeInspector
            selectedNode={selectedNode}
            allNodes={nodes}
            dossiers={dag?.dossiers || []}
            namespace={namespace}
            network={network}
            signerAddress={session?.address || null}
            onExecuteTx={executeRealmTx}
          />
        </div>
      </section>

      {/* Secondary Engineering & Surety Panels */}
      <section className="mt-5 grid gap-5 lg:grid-cols-2">
        <BimDropzone
          namespace={namespace}
          signerAddress={session?.address || null}
          onExecuteTx={executeRealmTx}
        />
        <EscrowPanel
          snapshot={escrows}
          nodes={nodes}
          namespace={namespace}
          signerAddress={session?.address || null}
          onExecuteTx={executeRealmTx}
        />
      </section>

      <section className="mt-5 grid gap-5 lg:grid-cols-2">
        <ScavengeBar
          history={dag?.history || []}
          scavengeQueue={dag?.scavengeQueue || 0}
          namespace={namespace}
          signerAddress={session?.address || null}
          onExecuteTx={executeRealmTx}
        />
        <QFileAuditor network={network} namespace={namespace} />
      </section>

      <WalletModal
        open={walletOpen}
        onClose={() => setWalletOpen(false)}
        network={network}
        networks={GNO_NETWORKS}
        namespace={namespace}
        onChangeNamespace={setNamespace}
        onSelectNetwork={setNetwork}
        session={session}
        balanceUgnot={balance}
        onConnected={setSession}
        onDisconnect={() => {
          setSession(null);
          setBalance("0ugnot");
        }}
        onRefreshState={refreshChainState}
      />
    </main>
  );
}
