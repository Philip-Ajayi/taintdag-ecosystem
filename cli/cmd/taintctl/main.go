package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/taintdag/taintctl/internal/gno"
	"github.com/taintdag/taintctl/internal/ifc"
	"github.com/taintdag/taintctl/internal/vault"
)

const defaultNS = "g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5"

func main() {
	if len(os.Args) < 2 {
		printUsage()
		os.Exit(1)
	}

	sub := os.Args[1]
	var err error
	switch sub {
	case "extract":
		err = cmdExtract(os.Args[2:])
	case "encrypt":
		err = cmdEncrypt(os.Args[2:])
	case "decrypt":
		err = cmdDecrypt(os.Args[2:])
	case "audit":
		err = cmdAudit(os.Args[2:])
	case "snapshot":
		err = cmdSnapshot(os.Args[2:])
	case "publish":
		err = cmdPublish(os.Args[2:])
	case "verify":
		err = cmdVerify(os.Args[2:])
	default:
		printUsage()
		os.Exit(1)
	}

	if err != nil {
		fmt.Fprintf(os.Stderr, "taintctl error: %v\n", err)
		os.Exit(1)
	}
}

func printUsage() {
	fmt.Println(`taintctl — TaintDAG BIM/IFC Extraction, Source Auditor & Gno Transaction CLI

Subcommands:
  extract   Parse .ifc STEP or .csv schedules into canonical fixed-point JSON & SHA-256 digests
  encrypt   Seal engineering parameters offline with AES-256-GCM for DigestOnly privacy
  decrypt   Open and authenticate an AES-256-GCM sealed parameter envelope
  audit     Verify on-chain /p/ and /r/ source code against local files via vm/qfile
  snapshot  Fetch live JSON project graph from r/taintdag via ABCI vm/qeval
  publish   Broadcast PublishUpstreamAddendum to r/taintdag via gnokey
  verify    Broadcast VerifyAndAdvance to r/taintdag via gnokey`)
}

func cmdExtract(args []string) error {
	fs := flag.NewFlagSet("extract", flag.ContinueOnError)
	inPath := fs.String("in", "", "Input .ifc or .csv file path")
	salt := fs.String("salt", "", "Optional digest commitment salt")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if *inPath == "" {
		return fmt.Errorf("-in path is required")
	}

	f, err := os.Open(*inPath)
	if err != nil {
		return err
	}
	defer f.Close()

	var nodes []ifc.ExtractedNode
	ext := strings.ToLower(filepath.Ext(*inPath))
	if ext == ".csv" {
		nodes, err = ifc.ParseScheduleCSV(f, *salt)
	} else {
		nodes, err = ifc.ParseSTEP(f, *salt)
	}
	if err != nil {
		return err
	}
	enc, err := json.MarshalIndent(nodes, "", "  ")
	if err != nil {
		return err
	}
	fmt.Println(string(enc))
	return nil
}

func cmdEncrypt(args []string) error {
	fs := flag.NewFlagSet("encrypt", flag.ContinueOnError)
	inPath := fs.String("in", "", "Input plaintext JSON/spec file")
	outPath := fs.String("out", "", "Output sealed JSON envelope path")
	keyHex := fs.String("key", "", "64-hex-char AES-256 key")
	if err := fs.Parse(args); err != nil {
		return err
	}
	raw, err := os.ReadFile(*inPath)
	if err != nil {
		return err
	}
	sealed, digest, err := vault.SealPayload(raw, *keyHex)
	if err != nil {
		return err
	}
	if *outPath != "" {
		if err := os.WriteFile(*outPath, sealed, 0600); err != nil {
			return err
		}
		fmt.Printf("Sealed %s (sha256=%s)\n", *outPath, digest)
		return nil
	}
	fmt.Println(string(sealed))
	return nil
}

func cmdDecrypt(args []string) error {
	fs := flag.NewFlagSet("decrypt", flag.ContinueOnError)
	inPath := fs.String("in", "", "Sealed envelope JSON file")
	keyHex := fs.String("key", "", "64-hex-char AES-256 key")
	if err := fs.Parse(args); err != nil {
		return err
	}
	raw, err := os.ReadFile(*inPath)
	if err != nil {
		return err
	}
	plain, err := vault.OpenPayload(raw, *keyHex)
	if err != nil {
		return err
	}
	fmt.Println(string(plain))
	return nil
}

func cmdAudit(args []string) error {
	fs := flag.NewFlagSet("audit", flag.ContinueOnError)
	rpcURL := fs.String("rpc", "http://127.0.0.1:26657", "Gno RPC endpoint")
	ns := fs.String("ns", defaultNS, "Deployer namespace or g1 address")
	rootDir := fs.String("repo", ".", "Repository root path")
	if err := fs.Parse(args); err != nil {
		return err
	}

	client := gno.NewClient(*rpcURL)
	targets := [][2]string{
		{fmt.Sprintf("gno.land/p/%s/taintdag/taintmath/v0/structural.gno", *ns), filepath.Join(*rootDir, "gno/p/taintmath/structural.gno")},
		{fmt.Sprintf("gno.land/p/%s/taintdag/taintmath/v0/mep.gno", *ns), filepath.Join(*rootDir, "gno/p/taintmath/mep.gno")},
		{fmt.Sprintf("gno.land/p/%s/taintdag/taintmath/v0/electrical.gno", *ns), filepath.Join(*rootDir, "gno/p/taintmath/electrical.gno")},
		{fmt.Sprintf("gno.land/r/%s/taintdag/taintdag/v0/verify.gno", *ns), filepath.Join(*rootDir, "gno/r/taintdag/verify.gno")},
		{fmt.Sprintf("gno.land/r/%s/taintdag/taintescrow/v0/escrow.gno", *ns), filepath.Join(*rootDir, "gno/r/taintescrow/escrow.gno")},
	}
	for _, pair := range targets {
		ok, rHash, lHash, err := client.AuditLocalFile(pair[0], pair[1])
		if err != nil {
			return err
		}
		if !ok {
			return fmt.Errorf("hash mismatch on %s: remote=%s local=%s", pair[0], rHash, lHash)
		}
		fmt.Printf("OK  %s  sha256=%s\n", pair[0], rHash)
	}
	return nil
}

func cmdSnapshot(args []string) error {
	fs := flag.NewFlagSet("snapshot", flag.ContinueOnError)
	rpcURL := fs.String("rpc", "http://127.0.0.1:26657", "Gno RPC endpoint")
	ns := fs.String("ns", defaultNS, "Deployer namespace")
	page := fs.Int("page", 1, "Page number")
	limit := fs.Int("limit", 25, "Page size")
	if err := fs.Parse(args); err != nil {
		return err
	}

	client := gno.NewClient(*rpcURL)
	expr := fmt.Sprintf("gno.land/r/%s/taintdag/taintdag/v0.GetSnapshotJSON(%d, %d)", *ns, *page, *limit)
	res, err := client.QueryEval(expr)
	if err != nil {
		return err
	}
	fmt.Println(res)
	return nil
}

func cmdPublish(args []string) error {
	fs := flag.NewFlagSet("publish", flag.ContinueOnError)
	rpcURL := fs.String("rpc", "http://127.0.0.1:26657", "Gno RPC endpoint")
	chainID := fs.String("chainid", "dev", "Gno chain ID")
	keyName := fs.String("key", "test1", "gnokey key name")
	ns := fs.String("ns", defaultNS, "Deployer namespace")
	nodeID := fs.String("node", "", "Target nodeID")
	digest := fs.String("digest", "", "64-hex ParamDigest")
	vaultURI := fs.String("vault", "", "Optional sealed vault URI")
	paramsCSV := fs.String("params", "", "Comma-separated int64 supply vector")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if *nodeID == "" || len(*digest) != 64 {
		return fmt.Errorf("-node and 64-char -digest are required")
	}

	pkg := fmt.Sprintf("gno.land/r/%s/taintdag/taintdag/v0", *ns)
	out, err := gno.CallRealm(gno.TxConfig{
		RPCURL:    *rpcURL,
		ChainID:   *chainID,
		KeyName:   *keyName,
		Broadcast: true,
	}, pkg, "PublishUpstreamAddendum", []string{*nodeID, *digest, *vaultURI, *paramsCSV})
	if err != nil {
		return err
	}
	fmt.Println(out)
	return nil
}

func cmdVerify(args []string) error {
	fs := flag.NewFlagSet("verify", flag.ContinueOnError)
	rpcURL := fs.String("rpc", "http://127.0.0.1:26657", "Gno RPC endpoint")
	chainID := fs.String("chainid", "dev", "Gno chain ID")
	keyName := fs.String("key", "test1", "gnokey key name")
	ns := fs.String("ns", defaultNS, "Deployer namespace")
	nodeID := fs.String("node", "", "Target nodeID")
	ack := fs.String("ack", "false", "Acknowledge new upstream epochs (true/false)")
	hold := fs.String("hold", "true", "Enter CHANGE_ORDER_HOLD on failure (true/false)")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if *nodeID == "" {
		return fmt.Errorf("-node is required")
	}

	pkg := fmt.Sprintf("gno.land/r/%s/taintdag/taintdag/v0", *ns)
	out, err := gno.CallRealm(gno.TxConfig{
		RPCURL:    *rpcURL,
		ChainID:   *chainID,
		KeyName:   *keyName,
		Broadcast: true,
	}, pkg, "VerifyAndAdvance", []string{*nodeID, *ack, *hold})
	if err != nil {
		return err
	}
	fmt.Println(out)
	return nil
}
