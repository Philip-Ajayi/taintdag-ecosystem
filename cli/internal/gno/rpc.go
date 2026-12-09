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

type abciRPCRequest struct {
	JSONRPC string         `json:"jsonrpc"`
	ID      int            `json:"id"`
	Method  string         `json:"method"`
	Params  map[string]any `json:"params"`
}

type abciRPCResponse struct {
	Result struct {
		Response struct {
			Code  int    `json:"code"`
			Log   string `json:"log"`
			Value string `json:"value"`
		} `json:"response"`
	} `json:"result"`
	Error *struct {
		Code    int    `json:"code"`
		Message string `json:"message"`
		Data    string `json:"data"`
	} `json:"error"`
}

// Client executes read-only Tendermint ABCI queries against Gno.land vm/qeval, vm/qrender, and vm/qfile.
type Client struct {
	RPCURL string
	HTTP   *http.Client
}

func NewClient(rpcURL string) *Client {
	return &Client{
		RPCURL: strings.TrimRight(rpcURL, "/"),
		HTTP:   &http.Client{Timeout: 15 * time.Second},
	}
}

func (c *Client) ABCIQuery(path, data string) (string, error) {
	reqBody := abciRPCRequest{
		JSONRPC: "2.0",
		ID:      1,
		Method:  "abci_query",
		Params: map[string]any{
			"path": path,
			"data": base64.StdEncoding.EncodeToString([]byte(data)),
		},
	}
	payload, err := json.Marshal(reqBody)
	if err != nil {
		return "", err
	}

	resp, err := c.HTTP.Post(c.RPCURL, "application/json", bytes.NewReader(payload))
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()

	raw, err := io.ReadAll(resp.Body)
	if err != nil {
		return "", err
	}
	var rpcResp abciRPCResponse
	if err := json.Unmarshal(raw, &rpcResp); err != nil {
		return "", fmt.Errorf("invalid RPC JSON: %w", err)
	}
	if rpcResp.Error != nil {
		return "", fmt.Errorf("RPC error %d: %s (%s)", rpcResp.Error.Code, rpcResp.Error.Message, rpcResp.Error.Data)
	}
	if rpcResp.Result.Response.Code != 0 {
		return "", fmt.Errorf("ABCI code %d: %s", rpcResp.Result.Response.Code, rpcResp.Result.Response.Log)
	}
	decoded, err := base64.StdEncoding.DecodeString(rpcResp.Result.Response.Value)
	if err != nil {
		return "", err
	}
	return string(decoded), nil
}

// QueryEval invokes a read-only vm/qeval expression such as `gno.land/r/.../taintdag/v0.GetSnapshotJSON(1, 25)`.
func (c *Client) QueryEval(expr string) (string, error) {
	return c.ABCIQuery("vm/qeval", expr)
}

// QueryFile fetches exact on-chain Go source code via vm/qfile.
func (c *Client) QueryFile(remotePath string) (string, error) {
	return c.ABCIQuery("vm/qfile", remotePath)
}

// AuditLocalFile compares SHA-256 of on-chain vm/qfile source against a local file.
func (c *Client) AuditLocalFile(remotePath, localFile string) (bool, string, string, error) {
	remoteSrc, err := c.QueryFile(remotePath)
	if err != nil {
		return false, "", "", err
	}
	localBytes, err := os.ReadFile(localFile)
	if err != nil {
		return false, "", "", err
	}
	rSum := sha256.Sum256([]byte(remoteSrc))
	lSum := sha256.Sum256(localBytes)
	rHex := hex.EncodeToString(rSum[:])
	lHex := hex.EncodeToString(lSum[:])
	return rHex == lHex, rHex, lHex, nil
}
