package vault

import (
	"bytes"
	"strings"
	"testing"
)

func TestAES256GCMRoundTripAndTamperRejection(t *testing.T) {
	key := strings.Repeat("ab", 32)
	plain := []byte(`{"slabThicknessMM":350,"maxShearKN":1200}`)

	sealed, digest, err := SealPayload(plain, key)
	if err != nil {
		t.Fatalf("SealPayload: %v", err)
	}
	if len(digest) != 64 {
		t.Fatalf("expected 64-char sha256, got %q", digest)
	}

	opened, err := OpenPayload(sealed, key)
	if err != nil {
		t.Fatalf("OpenPayload: %v", err)
	}
	if !bytes.Equal(opened, plain) {
		t.Fatalf("plaintext mismatch: %s", string(opened))
	}

	wrongKey := strings.Repeat("cd", 32)
	if _, err := OpenPayload(sealed, wrongKey); err == nil {
		t.Fatalf("expected decryption failure with wrong key")
	}
}
