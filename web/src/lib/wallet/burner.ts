import { GnoJSONRPCProvider, GnoWallet } from "@gnolang/gno-js-client";
import { TransactionEndpoint } from "@gnolang/tm2-js-client";
import { generateMnemonic, validateMnemonic } from "@scure/bip39";
import { wordlist } from "@scure/bip39/wordlists/english";
import type { GnoNetwork } from "../config/networks";
import type { RealmCallRequest, TxReceipt, WalletSession } from "./types";

const STORAGE_KEY = "taintdag_burner_mnemonic_v1";

interface CommitErrorShape {
  hash?: string;
  height?: string;
  check_tx?: { ResponseBase?: { Error?: { message?: string }; Log?: string } };
  deliver_tx?: { ResponseBase?: { Error?: { message?: string }; Log?: string } };
}

function assertCommitSucceeded(txResp: unknown): CommitErrorShape {
  const res = (txResp || {}) as CommitErrorShape;
  const checkErr = res.check_tx?.ResponseBase?.Error?.message;
  if (checkErr) {
    throw new Error(`CheckTx rejected: ${checkErr} (${res.check_tx?.ResponseBase?.Log || ""})`);
  }
  const deliverErr = res.deliver_tx?.ResponseBase?.Error?.message;
  if (deliverErr) {
    throw new Error(`DeliverTx aborted: ${deliverErr} (${res.deliver_tx?.ResponseBase?.Log || ""})`);
  }
  return res;
}

function getProxiedRpcUrl(network: GnoNetwork): string {
  if (typeof window !== "undefined") {
    return `${window.location.origin}/api/rpc?target=${encodeURIComponent(network.rpcUrl)}`;
  }
  return network.rpcUrl;
}

export async function createOrLoadBurnerWallet(): Promise<WalletSession> {
  if (typeof window !== "undefined") {
    const saved = window.localStorage.getItem(STORAGE_KEY);
    if (saved && validateMnemonic(saved, wordlist)) {
      return hydrateMnemonicSession(saved, "burner", "Browser Burner Wallet");
    }
  }
  return regenerateBurnerWallet();
}

export async function regenerateBurnerWallet(): Promise<WalletSession> {
  const mnemonic = generateMnemonic(wordlist, 256);
  if (typeof window !== "undefined") {
    window.localStorage.setItem(STORAGE_KEY, mnemonic);
  }
  return hydrateMnemonicSession(mnemonic, "burner", "Browser Burner Wallet");
}

export async function importMnemonicSession(
  mnemonic: string,
  kind: WalletSession["kind"],
  label: string
): Promise<WalletSession> {
  const clean = mnemonic.trim().toLowerCase().replace(/\s+/g, " ");
  if (!validateMnemonic(clean, wordlist)) {
    throw new Error("Invalid BIP39 mnemonic checksum.");
  }
  if (kind === "burner" && typeof window !== "undefined") {
    window.localStorage.setItem(STORAGE_KEY, clean);
  }
  return hydrateMnemonicSession(clean, kind, label);
}

async function hydrateMnemonicSession(
  mnemonic: string,
  kind: WalletSession["kind"],
  label: string
): Promise<WalletSession> {
  const wallet = await GnoWallet.fromMnemonic(mnemonic);
  const address = await wallet.getAddress();
  return { kind, label, address, mnemonic };
}

export async function callWithMnemonicWallet(
  session: WalletSession,
  network: GnoNetwork,
  req: RealmCallRequest
): Promise<TxReceipt> {
  if (!session.mnemonic) {
    throw new Error("Mnemonic signer missing from wallet session");
  }
  if (network.readOnly) {
    throw new Error(`Network ${network.chainId} is configured for read-only audit.`);
  }

  const provider = await GnoJSONRPCProvider.create(getProxiedRpcUrl(network));
  const wallet = await GnoWallet.fromMnemonic(session.mnemonic);
  wallet.connect(provider);

  const rawResp = await wallet.callMethod(
    req.pkgPath,
    req.funcName,
    req.args,
    TransactionEndpoint.BROADCAST_TX_COMMIT,
    req.sendCoins ? parseCoinsMap(req.sendCoins) : undefined,
    undefined,
    {
      gas_fee: "100000ugnot",
      gas_wanted: 20000000n,
    }
  );

  const res = assertCommitSucceeded(rawResp);
  return {
    hash: res.hash || "tx-committed",
    height: res.height,
    rawLog: JSON.stringify(rawResp),
  };
}

export async function transferFromMnemonicWallet(
  session: WalletSession,
  network: GnoNetwork,
  recipientAddress: string,
  amountUgnot: number
): Promise<TxReceipt> {
  if (!session.mnemonic) {
    throw new Error("Mnemonic signer missing from wallet session");
  }
  const provider = await GnoJSONRPCProvider.create(getProxiedRpcUrl(network));
  const wallet = await GnoWallet.fromMnemonic(session.mnemonic);
  wallet.connect(provider);

  const rawResp = await wallet.transferFunds(
    recipientAddress,
    new Map([["ugnot", amountUgnot]]),
    TransactionEndpoint.BROADCAST_TX_COMMIT,
    {
      gas_fee: "100000ugnot",
      gas_wanted: 2000000n,
    }
  );

  const res = assertCommitSucceeded(rawResp);
  return {
    hash: res.hash || "transfer-committed",
    height: res.height,
    rawLog: JSON.stringify(rawResp),
  };
}

function parseCoinsMap(raw: string): Map<string, number> {
  const m = new Map<string, number>();
  const match = raw.trim().match(/^([0-9]+)([a-zA-Z]+)$/);
  if (match) {
    m.set(match[2], Number(match[1]));
  }
  return m;
}
