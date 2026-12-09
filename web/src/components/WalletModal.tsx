"use client";

import React, { useState } from "react";
import { motion, AnimatePresence } from "framer-motion";
import {
  Check,
  Copy,
  Eye,
  EyeOff,
  Flame,
  KeyRound,
  RefreshCw,
  Server,
  ShieldCheck,
  Wallet,
  X,
} from "lucide-react";
import type { GnoNetwork } from "@/lib/config/networks";
import { connectAdenaWallet, getAdenaExtension } from "@/lib/wallet/adena";
import {
  createOrLoadBurnerWallet,
  importMnemonicSession,
  regenerateBurnerWallet,
  transferFromMnemonicWallet,
} from "@/lib/wallet/burner";
import { connectGnodevTest1, GNODEV_TEST1_PRESET } from "@/lib/wallet/dev-accounts";
import type { WalletSession } from "@/lib/wallet/types";

interface WalletModalProps {
  open: boolean;
  onClose: () => void;
  network: GnoNetwork;
  networks: GnoNetwork[];
  namespace: string;
  onChangeNamespace: (ns: string) => void;
  onSelectNetwork: (net: GnoNetwork) => void;
  session: WalletSession | null;
  balanceUgnot: string;
  onConnected: (session: WalletSession) => void;
  onDisconnect: () => void;
  onRefreshState: () => void;
}

export function WalletModal({
  open,
  onClose,
  network,
  networks,
  namespace,
  onChangeNamespace,
  onSelectNetwork,
  session,
  balanceUgnot,
  onConnected,
  onDisconnect,
  onRefreshState,
}: WalletModalProps) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [showMnemonic, setShowMnemonic] = useState(false);
  const [customMnemonic, setCustomMnemonic] = useState("");
  const [copied, setCopied] = useState(false);
  const [fundTarget, setFundTarget] = useState("");
  const [fundStatus, setFundStatus] = useState("");

  const [hasAdena, setHasAdena] = React.useState(false);
  React.useEffect(() => {
    setHasAdena(Boolean(getAdenaExtension()));
  }, [open]);

  async function runAction(fn: () => Promise<void>) {
    setError("");
    setBusy(true);
    try {
      await fn();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Wallet operation failed");
    } finally {
      setBusy(false);
    }
  }

  function copyAddress(addr: string) {
    navigator.clipboard.writeText(addr);
    setCopied(true);
    setTimeout(() => setCopied(false), 1500);
  }

  return (
    <AnimatePresence>
      {open && (
        <motion.div
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm"
        >
          <motion.div
            initial={{ scale: 0.96, y: 14, opacity: 0 }}
            animate={{ scale: 1, y: 0, opacity: 1 }}
            exit={{ scale: 0.96, y: 14, opacity: 0 }}
            transition={{ type: "spring", stiffness: 320, damping: 28 }}
            className="max-h-[92vh] w-full max-w-2xl overflow-y-auto rounded-2xl border border-slate-700/80 bg-[#0d1420] p-6 shadow-2xl"
          >
            <div className="flex items-start justify-between border-b border-slate-800 pb-4">
              <div>
                <h2 className="flex items-center gap-2 text-lg font-semibold text-white">
                  <Wallet className="h-5 w-5 text-amber-400" />
                  Gno.land Signer & Network Console
                </h2>
                <p className="mt-1 text-xs text-slate-400">
                  Switch chains, configure your deployer namespace, or sign with Adena, an in-browser burner, or local gnodev test1.
                </p>
              </div>
              <button
                onClick={onClose}
                className="rounded-lg p-1.5 text-slate-400 hover:bg-slate-800 hover:text-white"
                aria-label="Close wallet dialog"
              >
                <X className="h-5 w-5" />
              </button>
            </div>

            {error && (
              <div className="mt-4 rounded-lg border border-red-500/40 bg-red-950/40 px-3 py-2 text-xs text-red-200">
                {error}
              </div>
            )}

            {/* Chain + Namespace selector */}
            <div className="mt-5 grid gap-4 sm:grid-cols-2">
              <div>
                <label className="mb-1.5 flex items-center gap-1.5 text-xs font-medium text-slate-300">
                  <Server className="h-3.5 w-3.5 text-sky-400" />
                  Target Gno.land Network
                </label>
                <select
                  value={network.id}
                  onChange={(e) => {
                    const next = networks.find((n) => n.id === e.target.value);
                    if (next) onSelectNetwork(next);
                  }}
                  className="w-full rounded-lg border border-slate-700 bg-slate-900 px-3 py-2 text-xs text-slate-100 focus:border-amber-400 focus:outline-none"
                >
                  {networks.map((n) => (
                    <option key={n.id} value={n.id}>
                      {n.label} ({n.chainId})
                    </option>
                  ))}
                </select>
                {network.faucetUrl && (
                  <a
                    href={network.faucetUrl}
                    target="_blank"
                    rel="noreferrer"
                    className="mt-1.5 inline-block text-[11px] text-amber-400 underline-offset-2 hover:underline"
                  >
                    Request testnet GNOT from Faucet Hub ↗
                  </a>
                )}
              </div>

              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  Deployed Realm Namespace (g1 address or namereg)
                </label>
                <input
                  value={namespace}
                  onChange={(e) => onChangeNamespace(e.target.value)}
                  placeholder="g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5"
                  className="w-full rounded-lg border border-slate-700 bg-slate-900 px-3 py-2 font-mono text-xs text-slate-100 focus:border-amber-400 focus:outline-none"
                />
                <p className="mt-1 text-[11px] text-slate-500">
                  Queries <code className="text-slate-300">gno.land/r/&lt;ns&gt;/taintdag/...</code>
                </p>
              </div>
            </div>

            {/* Active Session Banner */}
            {session && (
              <div className="mt-5 rounded-xl border border-emerald-500/30 bg-emerald-950/20 p-4">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div>
                    <span className="inline-flex items-center gap-1.5 rounded-full bg-emerald-500/15 px-2.5 py-0.5 text-[11px] font-medium text-emerald-300">
                      <ShieldCheck className="h-3.5 w-3.5" /> {session.label}
                    </span>
                    <div className="mt-2 flex items-center gap-2 font-mono text-xs text-white">
                      <span>{session.address}</span>
                      <button
                        onClick={() => copyAddress(session.address)}
                        className="rounded p-1 text-slate-400 hover:bg-slate-800 hover:text-white"
                      >
                        {copied ? <Check className="h-3.5 w-3.5 text-emerald-400" /> : <Copy className="h-3.5 w-3.5" />}
                      </button>
                    </div>
                    <p className="mt-1 text-xs text-slate-400">
                      Balance: <span className="font-mono text-amber-300">{balanceUgnot}</span>
                    </p>
                  </div>
                  <div className="flex items-center gap-2">
                    {session.kind === "burner" && (
                      <button
                        disabled={busy}
                        onClick={() =>
                          runAction(async () => {
                            const fresh = await regenerateBurnerWallet();
                            onConnected(fresh);
                          })
                        }
                        className="inline-flex items-center gap-1 rounded-lg border border-slate-700 bg-slate-900 px-2.5 py-1.5 text-xs text-slate-200 hover:border-amber-500/50"
                      >
                        <RefreshCw className="h-3.5 w-3.5" /> New Burner
                      </button>
                    )}
                    <button
                      onClick={onDisconnect}
                      className="rounded-lg border border-red-500/30 bg-red-950/30 px-2.5 py-1.5 text-xs text-red-200 hover:bg-red-900/40"
                    >
                      Disconnect
                    </button>
                  </div>
                </div>

                {session.mnemonic && (
                  <div className="mt-3 border-t border-emerald-500/20 pt-3">
                    <button
                      onClick={() => setShowMnemonic((v) => !v)}
                      className="inline-flex items-center gap-1.5 text-[11px] text-slate-300 hover:text-white"
                    >
                      {showMnemonic ? <EyeOff className="h-3.5 w-3.5" /> : <Eye className="h-3.5 w-3.5" />}
                      {showMnemonic ? "Hide BIP39 Recovery Phrase" : "Reveal BIP39 Recovery Phrase"}
                    </button>
                    {showMnemonic && (
                      <p className="mt-2 rounded-lg border border-slate-800 bg-black/50 p-2.5 font-mono text-[11px] leading-relaxed text-amber-200">
                        {session.mnemonic}
                      </p>
                    )}
                  </div>
                )}
              </div>
            )}

            {/* Signer Options */}
            <div className="mt-5 grid gap-3 sm:grid-cols-3">
              <button
                disabled={busy}
                onClick={() =>
                  runAction(async () => {
                    const s = await connectAdenaWallet(network);
                    onConnected(s);
                  })
                }
                className="flex flex-col items-start rounded-xl border border-slate-700 bg-slate-900/70 p-3.5 text-left transition hover:border-sky-400/70"
              >
                <span className="flex items-center gap-1.5 text-sm font-semibold text-white">
                  <ShieldCheck className="h-4 w-4 text-sky-400" /> Adena Wallet
                </span>
                <span className="mt-1 text-[11px] text-slate-400">
                  {hasAdena ? "Extension ready. Auto-adds/switches network." : "Install Adena browser extension."}
                </span>
              </button>

              <button
                disabled={busy}
                onClick={() =>
                  runAction(async () => {
                    const s = await createOrLoadBurnerWallet();
                    onConnected(s);
                  })
                }
                className="flex flex-col items-start rounded-xl border border-slate-700 bg-slate-900/70 p-3.5 text-left transition hover:border-amber-400/70"
              >
                <span className="flex items-center gap-1.5 text-sm font-semibold text-white">
                  <Flame className="h-4 w-4 text-amber-400" /> In-Browser Burner
                </span>
                <span className="mt-1 text-[11px] text-slate-400">
                  Zero extension. Local Secp256k1 24-word key stored in browser.
                </span>
              </button>

              <button
                disabled={busy || network.chainId !== "dev"}
                onClick={() =>
                  runAction(async () => {
                    const s = await connectGnodevTest1();
                    onConnected(s);
                  })
                }
                className="flex flex-col items-start rounded-xl border border-slate-700 bg-slate-900/70 p-3.5 text-left transition hover:border-emerald-400/70 disabled:opacity-45"
              >
                <span className="flex items-center gap-1.5 text-sm font-semibold text-white">
                  <KeyRound className="h-4 w-4 text-emerald-400" /> Local gnodev test1
                </span>
                <span className="mt-1 text-[11px] text-slate-400">
                  Pre-funded local coordinator key ({GNODEV_TEST1_PRESET.address.slice(0, 10)}…).
                </span>
              </button>
            </div>

            {/* gnodev test1 -> Peer / Burner Funding Helper */}
            {network.chainId === "dev" && session?.kind === "local-dev" && (
              <div className="mt-5 rounded-xl border border-slate-800 bg-slate-900/50 p-4">
                <h3 className="text-xs font-semibold text-slate-200">
                  Fund Peer / Burner / Subcontractor Address on Local gnodev
                </h3>
                <div className="mt-2 flex gap-2">
                  <input
                    value={fundTarget}
                    onChange={(e) => setFundTarget(e.target.value)}
                    placeholder="g1... target address (e.g. your Burner or Adena address)"
                    className="flex-1 rounded-lg border border-slate-700 bg-slate-950 px-3 py-1.5 font-mono text-xs text-slate-100"
                  />
                  <button
                    disabled={busy || !fundTarget.startsWith("g1")}
                    onClick={() =>
                      runAction(async () => {
                        const rcpt = await transferFromMnemonicWallet(
                          session,
                          network,
                          fundTarget.trim(),
                          25_000_000
                        );
                        setFundStatus(`Sent 25 GNOT (${rcpt.hash})`);
                        onRefreshState();
                      })
                    }
                    className="rounded-lg bg-emerald-600 px-3 py-1.5 text-xs font-medium text-white hover:bg-emerald-500 disabled:opacity-50"
                  >
                    Send 25 GNOT
                  </button>
                </div>
                {fundStatus && <p className="mt-1.5 text-[11px] text-emerald-300">{fundStatus}</p>}
              </div>
            )}

            {/* Import custom 12/24-word mnemonic */}
            <div className="mt-5 rounded-xl border border-slate-800 bg-slate-900/40 p-4">
              <label className="block text-xs font-medium text-slate-300">
                Or Import Existing 12 / 24-Word Gno Mnemonic (PE / Subcontractor / Arbiter Role)
              </label>
              <div className="mt-2 flex gap-2">
                <input
                  type="password"
                  value={customMnemonic}
                  onChange={(e) => setCustomMnemonic(e.target.value)}
                  placeholder="Enter 12 or 24 space-separated BIP39 words..."
                  className="flex-1 rounded-lg border border-slate-700 bg-slate-950 px-3 py-1.5 text-xs text-slate-100"
                />
                <button
                  disabled={busy || !customMnemonic.trim()}
                  onClick={() =>
                    runAction(async () => {
                      const s = await importMnemonicSession(customMnemonic, "burner", "Imported Signer");
                      setCustomMnemonic("");
                      onConnected(s);
                    })
                  }
                  className="rounded-lg border border-slate-600 bg-slate-800 px-3 py-1.5 text-xs font-medium text-white hover:bg-slate-700 disabled:opacity-50"
                >
                  Import
                </button>
              </div>
            </div>
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
