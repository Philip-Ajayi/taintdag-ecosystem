export type WalletKind = "adena" | "burner" | "local-dev";

export interface RealmCallRequest {
  pkgPath: string;
  funcName: string;
  args: string[];
  sendCoins?: string;
}

export interface TxReceipt {
  hash: string;
  height?: string;
  rawLog?: string;
}

export interface WalletSession {
  kind: WalletKind;
  label: string;
  address: string;
  mnemonic?: string;
}
