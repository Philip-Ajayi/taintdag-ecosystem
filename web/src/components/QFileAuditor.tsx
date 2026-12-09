"use client";

import React, { useState } from "react";
import { Code2, ShieldCheck } from "lucide-react";
import { realmPaths, type GnoNetwork } from "@/lib/config/networks";
import { fetchQFileSource } from "@/lib/gno/abci";

interface QFileAuditorProps {
  network: GnoNetwork;
  namespace: string;
}

export function QFileAuditor({ network, namespace }: QFileAuditorProps) {
  const paths = realmPaths(namespace);
  const targets = [
    `${paths.taintmath}/structural.gno`,
    `${paths.taintmath}/mep.gno`,
    `${paths.taintmath}/electrical.gno`,
    `${paths.taintdag}/verify.gno`,
    `${paths.taintescrow}/escrow.gno`,
  ];

  const [selectedFile, setSelectedFile] = useState(targets[0]);
  const [source, setSource] = useState("");
  const [sha256Hex, setSha256Hex] = useState("");
  const [err, setErr] = useState("");
  const [loading, setLoading] = useState(false);

  async function inspectSource(path: string) {
    setSelectedFile(path);
    setLoading(true);
    setErr("");
    try {
      const code = await fetchQFileSource(network, path);
      setSource(code);
      const digestBuf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(code));
      setSha256Hex(
        Array.from(new Uint8Array(digestBuf))
          .map((b) => b.toString(16).padStart(2, "0"))
          .join("")
      );
    } catch (e) {
      setErr(e instanceof Error ? e.message : "Failed to fetch vm/qfile");
      setSource("");
      setSha256Hex("");
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="rounded-2xl border border-slate-800 bg-[#0d1420] p-5">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div>
          <h3 className="flex items-center gap-2 text-sm font-semibold text-white">
            <Code2 className="h-4 w-4 text-sky-400" />
            PE On-Chain Source Auditor (<code className="font-mono text-xs text-sky-300">vm/qfile</code>)
          </h3>
          <p className="text-xs text-slate-400">
            Inspect the immutable plaintext Go constraint equations directly from GnoVM state—no opaque bytecode.
          </p>
        </div>

        <button
          onClick={() => inspectSource(selectedFile)}
          disabled={loading}
          className="rounded-lg border border-sky-500/40 bg-sky-500/15 px-3 py-1.5 text-xs font-medium text-sky-200 hover:bg-sky-500/25"
        >
          {loading ? "Fetching…" : "Audit On-Chain Source"}
        </button>
      </div>

      <div className="mt-3 flex flex-wrap gap-1.5">
        {targets.map((t) => (
          <button
            key={t}
            onClick={() => inspectSource(t)}
            className={`rounded-md px-2.5 py-1 font-mono text-[11px] transition ${
              selectedFile === t ? "bg-sky-500/25 text-sky-200" : "bg-slate-900 text-slate-400 hover:text-white"
            }`}
          >
            {t.split("/").slice(-2).join("/")}
          </button>
        ))}
      </div>

      {err && <p className="mt-3 text-xs text-red-300">{err}</p>}
      {sha256Hex && (
        <p className="mt-3 flex items-center gap-1.5 font-mono text-[11px] text-emerald-300">
          <ShieldCheck className="h-3.5 w-3.5" /> On-Chain SHA-256: {sha256Hex}
        </p>
      )}
      {source && (
        <pre className="mt-2 max-h-72 overflow-auto rounded-xl border border-slate-800 bg-black/60 p-3 font-mono text-[11px] leading-relaxed text-slate-200">
          {source}
        </pre>
      )}
    </div>
  );
}
