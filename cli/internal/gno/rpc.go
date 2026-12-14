package gno

import (
	"bytes"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"strings"
	"time"
)

type RPCClient struct {
	Endpoint string
	HTTP     *http.Client
}

func NewRPCClient(endpoint string) *RPCClient {
	return &RPCClient{
		Endpoint: strings.TrimRight(endpoint, "/"),
		HTTP:     &http.Client{Timeout: 15 * time.Second},
	}
}

// NewClient is an alias for NewRPCClient used by taintctl.
func NewClient(endpoint string) *RPCClient {
	return NewRPCClient(endpoint)
}

type abciResp struct {
	Result struct {
		Response struct {
			Code         int    `json:"code"`
			Log          string `json:"log"`
			Value        string `json:"value"`
			ResponseBase *struct {
				Error *struct {
					Message string `json:"message"`
				} `json:"Error"`
				Data string `json:"Data"`
				Log  string `json:"Log"`
			} `json:"ResponseBase"`
		} `json:"response"`
	} `json:"result"`
	Error *struct {
		Message string `json:"message"`
	} `json:"error"`
}

func (c *RPCClient) ABCIQuery(path, data string) (string, error) {
	payload := map[string]any{
		"jsonrpc": "2.0",
		"id":      1,
		"method":  "abci_query",
		"params": map[string]any{
			"path": path,
			"data": base64.StdEncoding.EncodeToString([]byte(data)),
		},
	}
	body, err := json.Marshal(payload)
	if err != nil {
		return "", err
	}

	resp, err := c.HTTP.Post(c.Endpoint, "application/json", bytes.NewReader(body))
	if err != nil {
		return "", fmt.Errorf("rpc post %s: %w", c.Endpoint, err)
	}
	defer resp.Body.Close()

	raw, err := io.ReadAll(resp.Body)
	if err != nil {
		return "", err
	}

	var parsed abciResp
	if err := json.Unmarshal(raw, &parsed); err != nil {
		return "", fmt.Errorf("decode rpc response: %w", err)
	}
	if parsed.Error != nil {
		return "", fmt.Errorf("rpc error: %s", parsed.Error.Message)
	}

	r := parsed.Result.Response
	if r.ResponseBase != nil {
		if r.ResponseBase.Error != nil {
			return "", fmt.Errorf("abci error: %s (%s)", r.ResponseBase.Error.Message, r.ResponseBase.Log)
		}
		if r.ResponseBase.Data != "" {
			dec, err := base64.StdEncoding.DecodeString(r.ResponseBase.Data)
			if err != nil {
				return "", err
			}
			return string(dec), nil
		}
		return r.ResponseBase.Log, nil
	}

	if r.Code != 0 {
		return "", fmt.Errorf("abci code %d: %s", r.Code, r.Log)
	}
	if r.Value == "" {
		return r.Log, nil
	}
	decoded, err := base64.StdEncoding.DecodeString(r.Value)
	if err != nil {
		return "", err
	}
	return string(decoded), nil
}

func (c *RPCClient) QEval(expr string) (string, error) {
	return c.ABCIQuery("vm/qeval", expr)
}

func (c *RPCClient) QueryEval(expr string) (string, error) {
	return c.QEval(expr)
}

func (c *RPCClient) QFile(pkgFile string) (string, error) {
	return c.ABCIQuery("vm/qfile", pkgFile)
}

func (c *RPCClient) AuditLocalFile(remotePath, localPath string) (bool, string, string, error) {
	remoteSrc, err := c.QFile(remotePath)
	if err != nil {
		return false, "", "", fmt.Errorf("fetch remote %s: %w", remotePath, err)
	}
	localSrc, err := os.ReadFile(localPath)
	if err != nil {
		return false, "", "", fmt.Errorf("read local %s: %w", localPath, err)
	}
	rSum := sha256.Sum256([]byte(remoteSrc))
	lSum := sha256.Sum256(localSrc)
	rHash := hex.EncodeToString(rSum[:])
	lHash := hex.EncodeToString(lSum[:])
	return rHash == lHash, rHash, lHash, nil
}
