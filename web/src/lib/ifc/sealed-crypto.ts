function toBase64(bytes: Uint8Array): string {
  let bin = "";
  for (let i = 0; i < bytes.length; i++) {
    bin += String.fromCharCode(bytes[i]);
  }
  return btoa(bin);
}

export async function sealBrowserSpecPayload(
  passphrase: string,
  paramDigest: string,
  payload: unknown
): Promise<string> {
  if (passphrase.length < 8) {
    throw new Error("Vault passphrase must be at least 8 characters.");
  }
  const keyMat = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(`TAINTDAG_VAULT_KDF_V1:${passphrase}`)
  );
  const key = await crypto.subtle.importKey("raw", keyMat, "AES-GCM", false, ["encrypt"]);
  const nonce = crypto.getRandomValues(new Uint8Array(12));
  const encrypted = await crypto.subtle.encrypt(
    {
      name: "AES-GCM",
      iv: nonce,
      additionalData: new TextEncoder().encode(paramDigest),
    },
    key,
    new TextEncoder().encode(JSON.stringify(payload))
  );

  return JSON.stringify(
    {
      version: "AES-256-GCM-V1",
      paramDigest,
      nonceB64: toBase64(nonce),
      cipherB64: toBase64(new Uint8Array(encrypted)),
    },
    null,
    2
  );
}
