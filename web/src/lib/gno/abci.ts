import type { GnoNetwork } from "../config/networks";
import { realmPaths } from "../config/networks";
import {
  parseDagSnapshotQEval,
  parseEscrowSnapshotQEval,
  type DagSnapshot,
  type EscrowSnapshot,
} from "./codecs";

function toBase64UTF8(input: string): string {
  const bytes = new TextEncoder().encode(input);
  let bin = "";
  for (let i = 0; i < bytes.length; i++) {
    bin += String.fromCharCode(bytes[i]);
  }
  return btoa(bin);
}

function fromBase64UTF8(b64: string): string {
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) {
    bytes[i] = bin.charCodeAt(i);
  }
  return new TextDecoder().decode(bytes);
}

export async function abciQuery(
  network: GnoNetwork,
  path: string,
  data: string
): Promise<string> {
  const rpcPayload = {
    jsonrpc: "2.0",
    id: Date.now(),
    method: "abci_query",
    params: {
      path,
      data: toBase64UTF8(data),
    },
  };

  const useProxy = typeof window !== "undefined";
  const res = await fetch(useProxy ? "/api/rpc" : network.rpcUrl, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(useProxy ? { targetRpc: network.rpcUrl, rpcPayload } : rpcPayload),
    cache: "no-store",
  });

  if (!res.ok) {
    throw new Error(`RPC HTTP ${res.status}`);
  }
  const json = await res.json();
  if (json.error?.message) {
    throw new Error(json.error.message);
  }

  const rawResp = json?.result?.response;
  const rb = rawResp?.ResponseBase || rawResp;
  const errMsg = rb?.Error?.message || (rb?.code && rb.code !== 0 ? rb.log || `ABCI code ${rb.code}` : "");
  if (errMsg) {
    throw new Error(errMsg + (rb?.Log ? `: ${rb.Log}` : ""));
  }

  const b64 = rb?.Data || rb?.value || "";
  if (!b64) {
    return rb?.Log || rb?.log || "";
  }
  return fromBase64UTF8(b64);
}

export async function fetchDagSnapshot(
  network: GnoNetwork,
  namespace: string,
  page = 1,
  limit = 50
): Promise<DagSnapshot> {
  const { taintdag } = realmPaths(namespace);
  const raw = await abciQuery(network, "vm/qeval", `${taintdag}.GetSnapshotJSON(${page},${limit})`);
  return parseDagSnapshotQEval(raw);
}

export async function fetchEscrowSnapshot(
  network: GnoNetwork,
  namespace: string,
  page = 1,
  limit = 50
): Promise<EscrowSnapshot> {
  const { taintescrow } = realmPaths(namespace);
  const raw = await abciQuery(network, "vm/qeval", `${taintescrow}.GetEscrowsJSON(${page},${limit})`);
  return parseEscrowSnapshotQEval(raw);
}

export async function fetchQFileSource(network: GnoNetwork, filePkgPath: string): Promise<string> {
  return abciQuery(network, "vm/qfile", filePkgPath);
}

export async function fetchQRender(
  network: GnoNetwork,
  realmPath: string,
  subPath = ""
): Promise<string> {
  const target = subPath ? `${realmPath}:${subPath}` : realmPath;
  return abciQuery(network, "vm/qrender", target);
}

export async function fetchAccountCoins(network: GnoNetwork, address: string): Promise<string> {
  if (!address) return "0ugnot";
  try {
    const raw = await abciQuery(network, `auth/accounts/${address}`, "");
    const parsed = JSON.parse(raw);
    const coins =
      parsed?.value?.coins ||
      parsed?.BaseAccount?.coins ||
      parsed?.value?.BaseAccount?.coins ||
      parsed?.coins ||
      "";
    return typeof coins === "string" && coins ? coins : "0ugnot";
  } catch {
    return "0ugnot";
  }
}
