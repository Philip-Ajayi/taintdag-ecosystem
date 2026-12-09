import { describe, expect, it } from "vitest";
import { createOrLoadBurnerWallet, importMnemonicSession } from "../lib/wallet/burner";
import { GNODEV_TEST1_PRESET } from "../lib/wallet/dev-accounts";

describe("Gno Secp256k1 burner & test1 hydration", () => {
  it("hydrates exact gnodev test1 address from mnemonic", async () => {
    const sess = await importMnemonicSession(GNODEV_TEST1_PRESET.mnemonic, "local-dev", "test1");
    expect(sess.address).toBe(GNODEV_TEST1_PRESET.address);
  });

  it("generates a valid g1 address via @scure/bip39 + GnoWallet", async () => {
    const burner = await createOrLoadBurnerWallet();
    expect(burner.address.startsWith("g1")).toBe(true);
    expect(burner.mnemonic?.split(" ").length).toBe(24);
  });
});
