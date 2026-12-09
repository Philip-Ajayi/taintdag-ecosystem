import { GnoJSONRPCProvider, GnoWallet } from "@gnolang/gno-js-client";
import { TransactionEndpoint } from "@gnolang/tm2-js-client";
import { generateMnemonic, validateMnemonic } from "@scure/bip39";
import { wordlist } from "@scure/bip39/wordlists/english";
import type { GnoNetwork } from "../config/networks";
import type { RealmCallRequest, TxReceipt, WalletSession } from "./types";

const STORAGE_KEY = "taintdag_burner_mnemonic_v1";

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

  const txResp = await wallet.callMethod(
    req.pkgPath,
    req.funcName,
    req.args,
    TransactionEndpoint.BROADCAST_TX_COMMIT,
    req.sendCoins ? parseCoinsMap(req.sendCoins) : undefined,
    {
      gas_fee: "100000ugnot",
      gas_wanted: 4000000n,
    }
  );

  return {
    hash: (txResp as unknown as { hash?: string })?.hash || "tx-committed",
    rawLog: JSON.stringify(txResp),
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

  const txResp = await wallet.transfer(
    recipientAddress,
    new Map([["ugnot", amountUgnot]]),
    TransactionEndpoint.BROADCAST_TX_COMMIT,
    {
      gas_fee: "100000ugnot",
      gas_wanted: 2000000n,
    }
  );

  return {
    hash: (txResp as unknown as { hash?: string })?.hash || "transfer-committed",
    rawLog: JSON.stringify(txResp),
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
