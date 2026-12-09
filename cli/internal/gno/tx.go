package gno

import (
	"bytes"
	"fmt"
	"os/exec"
)

type TxConfig struct {
	RPCURL    string
	ChainID   string
	KeyName   string
	GasFee    string
	GasWanted string
	SendCoins string
	Broadcast bool
}

// CallRealm executes `gnokey maketx call` with repeated `-args` flags matching Gno CLI requirements.
func CallRealm(cfg TxConfig, pkgPath, fnName string, args []string) (string, error) {
	if cfg.GasFee == "" {
		cfg.GasFee = "100000ugnot"
	}
	if cfg.GasWanted == "" {
		cfg.GasWanted = "3000000"
	}
	cmdArgs := []string{
		"maketx", "call",
		"-pkgpath", pkgPath,
		"-func", fnName,
		"-gas-fee", cfg.GasFee,
		"-gas-wanted", cfg.GasWanted,
		"-chainid", cfg.ChainID,
		"-remote", cfg.RPCURL,
	}
	if cfg.SendCoins != "" {
		cmdArgs = append(cmdArgs, "-send", cfg.SendCoins)
	}
	if cfg.Broadcast {
		cmdArgs = append(cmdArgs, "-broadcast")
	}
	for _, a := range args {
		cmdArgs = append(cmdArgs, "-args", a)
	}
	cmdArgs = append(cmdArgs, cfg.KeyName)

	cmd := exec.Command("gnokey", cmdArgs...)
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		return "", fmt.Errorf("gnokey call %s.%s failed: %w\n%s", pkgPath, fnName, err, stderr.String())
	}
	return stdout.String(), nil
}
