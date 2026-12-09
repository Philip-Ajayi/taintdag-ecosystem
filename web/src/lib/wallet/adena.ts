import type { GnoNetwork } from "../config/networks";
import type { RealmCallRequest, TxReceipt, WalletSession } from "./types";

interface AdenaAPI {
  AddEstablish(name: string): Promise<{ status: string; message?: string }>;
  GetAccount(): Promise<{ status: string; data?: { address: string } }>;
  SwitchNetwork(chainId: string): Promise<{ status: string; message?: string }>;
  AddNetwork(network: { chainId: string; chainName: string; rpcUrl: string }): Promise<{ status: string; message?: string }>;
  DoContract(params: {
    messages: Array<{
      type: "/vm.m_call";
      value: {
        caller: string;
        send: string;
        pkg_path: string;
        func: string;
        args: string[];
      };
    }>;
    gasFee?: number;
    gasWanted?: number;
    memo?: string;
  }): Promise<{ status: string; message?: string; data?: { hash?: string; height?: string } }>;
}

export function getAdenaExtension(): AdenaAPI | null {
  if (typeof window === "undefined") return null;
  const w = window as unknown as { adena?: AdenaAPI };
  return w.adena ?? null;
}

export async function switchOrAddAdenaNetwork(ext: AdenaAPI, network: GnoNetwork): Promise<void> {
  const sw = await ext.SwitchNetwork(network.chainId);
  if (sw.status === "success") return;

  const added = await ext.AddNetwork({
    chainId: network.chainId,
    chainName: network.label,
    rpcUrl: network.rpcUrl,
  });
  if (added.status === "success") {
    await ext.SwitchNetwork(network.chainId);
  }
}

export async function connectAdenaWallet(network: GnoNetwork): Promise<WalletSession> {
  const ext = getAdenaExtension();
  if (!ext) {
    throw new Error("Adena Wallet extension not installed in this browser.");
  }
  await ext.AddEstablish("TaintDAG Engineering Studio");
  const acct = await ext.GetAccount();
  if (!acct.data?.address) {
    throw new Error("Adena did not return an unlocked account.");
  }
  await switchOrAddAdenaNetwork(ext, network);
  return {
    kind: "adena",
    label: "Adena Wallet",
    address: acct.data.address,
  };
}

export async function callWithAdena(
  session: WalletSession,
  network: GnoNetwork,
  req: RealmCallRequest
): Promise<TxReceipt> {
  const ext = getAdenaExtension();
  if (!ext) throw new Error("Adena Wallet unavailable");
  await switchOrAddAdenaNetwork(ext, network);

  const resp = await ext.DoContract({
    messages: [
      {
        type: "/vm.m_call",
        value: {
          caller: session.address,
          send: req.sendCoins || "",
          pkg_path: req.pkgPath,
          func: req.funcName,
          args: req.args,
        },
      },
    ],
    gasFee: 100000,
    gasWanted: 4000000,
    memo: `TaintDAG:${req.funcName}`,
  });

  if (resp.status !== "success") {
    throw new Error(resp.message || "Adena transaction rejected");
  }
  return {
    hash: resp.data?.hash || "adena-committed",
    height: resp.data?.height,
  };
}
