import type { WalletSession } from "./types";
import { importMnemonicSession } from "./burner";

export interface DevAccountPreset {
  id: string;
  role: string;
  address: string;
  mnemonic: string;
}

// Authentic gnodev pre-mined test1 account (10,000,000 GNOT on local gnodev only; public key, never use for real funds).
export const GNODEV_TEST1_PRESET: DevAccountPreset = {
  id: "test1",
  role: "gnodev test1 (Pre-funded Coordinator / Structural PE)",
  address: "g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5",
  mnemonic:
    "source bonus chronic canvas draft south burst lottery vacant surface solve popular case indicate oppose farm nothing bullet exhibit title speed wink action roast",
};

export async function connectGnodevTest1(): Promise<WalletSession> {
  return importMnemonicSession(GNODEV_TEST1_PRESET.mnemonic, "local-dev", GNODEV_TEST1_PRESET.role);
}
