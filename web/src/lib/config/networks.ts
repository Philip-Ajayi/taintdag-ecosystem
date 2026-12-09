export interface GnoNetwork {
  id: string;
  chainId: string;
  label: string;
  rpcUrl: string;
  faucetUrl?: string;
  explorerBase?: string;
  readOnly?: boolean;
  defaultNamespace: string;
}

export const DEFAULT_DEPLOYER_NAMESPACE =
  process.env.NEXT_PUBLIC_GNO_NAMESPACE || "g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5";

export const GNO_NETWORKS: GnoNetwork[] = [
  {
    id: "gnodev-local",
    chainId: "dev",
    label: "Local gnodev (127.0.0.1:26657)",
    rpcUrl: process.env.NEXT_PUBLIC_LOCAL_RPC_URL || "http://127.0.0.1:26657",
    explorerBase: "http://127.0.0.1:8888",
    defaultNamespace: DEFAULT_DEPLOYER_NAMESPACE,
  },
  {
    id: "onyx-testnet",
    chainId: "onyx-1",
    label: "Gno.land Onyx Testnet (onyx-1)",
    rpcUrl: process.env.NEXT_PUBLIC_ONYX_RPC_URL || "https://rpc.onyx.testnets.gno.land:443",
    faucetUrl: "https://faucet.gno.land",
    explorerBase: "https://gnoscan.io",
    defaultNamespace: DEFAULT_DEPLOYER_NAMESPACE,
  },
  {
    id: "latest-testnet",
    chainId: "test6",
    label: "Gno.land Latest Testnet",
    rpcUrl: "https://rpc.latest.testnets.gno.land:443",
    faucetUrl: "https://faucet.gno.land",
    defaultNamespace: DEFAULT_DEPLOYER_NAMESPACE,
  },
  {
    id: "gnoland-mainnet",
    chainId: "gnoland-1",
    label: "Gno.land Mainnet (Read-Only Audit)",
    rpcUrl: "https://rpc.gno.land:443",
    readOnly: true,
    defaultNamespace: DEFAULT_DEPLOYER_NAMESPACE,
  },
];

export function realmPaths(namespace: string) {
  const ns = namespace.trim() || DEFAULT_DEPLOYER_NAMESPACE;
  return {
    taintmath: `gno.land/p/${ns}/taintdag/taintmath/v0`,
    taintcodec: `gno.land/p/${ns}/taintdag/taintcodec/v0`,
    taintdag: `gno.land/r/${ns}/taintdag/taintdag/v0`,
    taintescrow: `gno.land/r/${ns}/taintdag/taintescrow/v0`,
    structuralAdapter: `gno.land/r/${ns}/taintdag/adapters/structural/v0`,
    mepAdapter: `gno.land/r/${ns}/taintdag/adapters/mep/v0`,
  };
}
