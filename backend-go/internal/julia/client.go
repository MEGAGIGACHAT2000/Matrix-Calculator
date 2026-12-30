package julia

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

type ComputeRequest struct {
	SID        string `json:"sid"`
	Expression string `json:"expression"`
	Stateful   bool   `json:"stateful"`
}

type Result struct {
	Type   string `json:"type"`
	Shape  []int  `json:"shape,omitempty"`
	Value  any    `json:"value"`
	Pretty string `json:"pretty"`
}

type HistoryItem struct {
	Expr   string `json:"expr"`
	Pretty string `json:"pretty"`
}

type ComputeResponse struct {
	OK        bool              `json:"ok"`
	Result    *Result           `json:"result,omitempty"`
	History   []HistoryItem     `json:"history,omitempty"`
	Variables map[string]string `json:"variables,omitempty"`
	Error     string            `json:"error,omitempty"`
	ErrorType string            `json:"error_type,omitempty"`
}

type Client struct {
	baseURL string
	http    *http.Client
}

func New(baseURL string, timeout time.Duration) *Client {
	return &Client{
		baseURL: strings.TrimRight(baseURL, "/"),
		http: &http.Client{
			Timeout: timeout,
			Transport: &http.Transport{
				MaxIdleConns:        100,
				MaxIdleConnsPerHost: 100,
				IdleConnTimeout:     90 * time.Second,
			},
		},
	}
}

func (c *Client) Compute(ctx context.Context, req ComputeRequest) (*ComputeResponse, error) {
	body, err := json.Marshal(req)
	if err != nil {
		return nil, fmt.Errorf("marshal compute request: %w", err)
	}

	httpReq, err := http.NewRequestWithContext(
		ctx, http.MethodPost, c.baseURL+"/compute", bytes.NewReader(body),
	)
	if err != nil {
		return nil, fmt.Errorf("create request: %w", err)
	}
	httpReq.Header.Set("Content-Type", "application/json")

	resp, err := c.http.Do(httpReq)
	if err != nil {
		return nil, fmt.Errorf("call julia /compute: %w", err)
	}
	defer resp.Body.Close()

	respBody, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20)) // 1 MB
	if err != nil {
		return nil, fmt.Errorf("read julia response: %w", err)
	}

	var out ComputeResponse
	if err := json.Unmarshal(respBody, &out); err != nil {
		return nil, fmt.Errorf(
			"decode julia response (status %d, body %q): %w",
			resp.StatusCode, truncate(string(respBody), 200), err,
		)
	}

	if resp.StatusCode >= 500 {
		msg := out.Error
		if msg == "" {
			msg = fmt.Sprintf("HTTP %d", resp.StatusCode)
		}
		return nil, fmt.Errorf("julia server error: %s", msg)
	}

	return &out, nil
}

func (c *Client) Reset(ctx context.Context, sid string) error {
	body, err := json.Marshal(map[string]string{"sid": sid})
	if err != nil {
		return fmt.Errorf("marshal reset request: %w", err)
	}
	httpReq, err := http.NewRequestWithContext(
		ctx, http.MethodPost, c.baseURL+"/reset", bytes.NewReader(body),
	)
	if err != nil {
		return fmt.Errorf("create reset request: %w", err)
	}
	httpReq.Header.Set("Content-Type", "application/json")

	resp, err := c.http.Do(httpReq)
	if err != nil {
		return fmt.Errorf("call julia /reset: %w", err)
	}
	defer resp.Body.Close()
	_, _ = io.Copy(io.Discard, resp.Body)

	if resp.StatusCode >= 400 {
		return fmt.Errorf("julia /reset failed: HTTP %d", resp.StatusCode)
	}
	return nil
}

func (c *Client) Health(ctx context.Context) error {
	httpReq, err := http.NewRequestWithContext(
		ctx, http.MethodGet, c.baseURL+"/health", nil,
	)
	if err != nil {
		return err
	}
	resp, err := c.http.Do(httpReq)
	if err != nil {
		return fmt.Errorf("call julia /health: %w", err)
	}
	defer resp.Body.Close()
	_, _ = io.Copy(io.Discard, resp.Body)
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("julia /health: HTTP %d", resp.StatusCode)
	}
	return nil
}

func truncate(s string, n int) string {
	if len(s) <= n {
		return s
	}
	return s[:n] + "..."
}
