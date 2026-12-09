package vault

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
)

// SealedEnvelope stores encrypted engineering parameter payloads off-chain so proprietary
// building tolerances remain confidential while their ParamDigest anchors on Gno.land.
type SealedEnvelope struct {
	Version       int    `json:"version"`
	Cipher        string `json:"cipher"`
	NonceHex      string `json:"nonceHex"`
	CiphertextHex string `json:"ciphertextHex"`
	PlainSHA256   string `json:"plainSha256"`
}

// SealPayload encrypts plaintext JSON/IFC payloads using AES-256-GCM with a 32-byte hex key.
func SealPayload(plaintext []byte, hexKey string) ([]byte, string, error) {
	key, err := decodeAES256Key(hexKey)
	if err != nil {
		return nil, "", err
	}
	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, "", err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return nil, "", err	}

	nonce := make([]byte, gcm.NonceSize())
	if _, err := io.ReadFull(rand.Reader, nonce); err != nil {
		return nil, "", err
	}
	ciphertext := gcm.Seal(nil, nonce, plaintext, nil)
	plainHash := sha256.Sum256(plaintext)
	hashHex := hex.EncodeToString(plainHash[:])

	env := SealedEnvelope{
		Version:       1,
		Cipher:        "AES-256-GCM",
		NonceHex:      hex.EncodeToString(nonce),
		CiphertextHex: hex.EncodeToString(ciphertext),
		PlainSHA256:   hashHex,
	}
	encoded, err := json.MarshalIndent(env, "", "  ")
	if err != nil {
		return nil, "", err
	}
	return encoded, hashHex, nil
}

// OpenPayload decrypts and authenticates an AES-256-GCM SealedEnvelope.
func OpenPayload(envelopeBytes []byte, hexKey string) ([]byte, error) {
	key, err := decodeAES256Key(hexKey)
	if err != nil {
		return nil, err
	}
	var env SealedEnvelope
	if err := json.Unmarshal(envelopeBytes, &env); err != nil {
		return nil, err
	}
	if env.Cipher != "AES-256-GCM" {
		return nil, fmt.Errorf("unsupported cipher %q", env.Cipher)
	}
	nonce, err := hex.DecodeString(env.NonceHex)
	if err != nil {
		return nil, err
	}
	ciphertext, err := hex.DecodeString(env.CiphertextHex)
	if err != nil {
		return nil, err
	}

	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return nil, err
	}
	plaintext, err := gcm.Open(nil, nonce, ciphertext, nil)
	if err != nil {
		return nil, fmt.Errorf("GCM authentication failed: %w", err)
	}
	actualHash := sha256.Sum256(plaintext)
	if hex.EncodeToString(actualHash[:]) != env.PlainSHA256 {
		return nil, fmt.Errorf("plaintext SHA-256 mismatch")
	}
	return plaintext, nil
}

func decodeAES256Key(hexKey string) ([]byte, error) {
	raw, err := hex.DecodeString(hexKey)
	if err != nil || len(raw) != 32 {
		return nil, fmt.Errorf("AES-256 key must be 64 hex characters (32 bytes)")
	}
	return raw, nil
}
