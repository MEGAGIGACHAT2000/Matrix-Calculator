package julia

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestComputeSuccess(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/compute" {
			t.Errorf("unexpected path: %s", r.URL.Path)
		}
		if r.Header.Get("Content-Type") != "application/json" {
			t.Errorf("unexpected content-type: %s", r.Header.Get("Content-Type"))
		}
		var req ComputeRequest
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			t.Errorf("bad request: %v", err)
		}
		if req.SID != "s1" || req.Expression != "2+3" || !req.Stateful {
			t.Errorf("unexpected request: %+v", req)
		}
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(ComputeResponse{
			OK:      true,
			Result:  &Result{Type: "scalar", Value: "5", Pretty: "5"},
			History: []HistoryItem{{Expr: "2+3", Pretty: "5"}},
		})
	}))
	defer srv.Close()

	c := New(srv.URL, 5*time.Second)
	resp, err := c.Compute(context.Background(), ComputeRequest{
		SID: "s1", Expression: "2+3", Stateful: true,
	})
	if err != nil {
		t.Fatal(err)
	}
	if !resp.OK {
		t.Fatalf("expected ok, got %+v", resp)
	}
	if resp.Result == nil || resp.Result.Pretty != "5" {
		t.Fatalf("unexpected result: %+v", resp.Result)
	}
	if len(resp.History) != 1 || resp.History[0].Expr != "2+3" {
		t.Fatalf("unexpected history: %+v", resp.History)
	}
}

func TestComputeClientError(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusBadRequest)
		_ = json.NewEncoder(w).Encode(ComputeResponse{
			OK:        false,
			Error:     "Неизвестная переменная: X",
			ErrorType: "ParserError",
		})
	}))
	defer srv.Close()

	c := New(srv.URL, 5*time.Second)
	resp, err := c.Compute(context.Background(), ComputeRequest{
		SID: "s1", Expression: "X", Stateful: true,
	})
	if err != nil {
		t.Fatalf("expected nil err for business error, got %v", err)
	}
	if resp.OK {
		t.Fatal("expected OK=false")
	}
	if resp.ErrorType != "ParserError" {
		t.Fatalf("unexpected error_type: %s", resp.ErrorType)
	}
	if !strings.Contains(resp.Error, "Неизвестная переменная") {
		t.Fatalf("unexpected error: %s", resp.Error)
	}
}

func TestComputeServerError(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusInternalServerError)
		_, _ = w.Write([]byte("boom"))
	}))
	defer srv.Close()

	c := New(srv.URL, 5*time.Second)
	_, err := c.Compute(context.Background(), ComputeRequest{
		SID: "s1", Expression: "1+1", Stateful: true,
	})
	if err == nil {
		t.Fatal("expected error for 500")
	}
}

func TestComputeMalformedJSON(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("this is not json"))
	}))
	defer srv.Close()

	c := New(srv.URL, 5*time.Second)
	_, err := c.Compute(context.Background(), ComputeRequest{
		SID: "s1", Expression: "1+1", Stateful: true,
	})
	if err == nil {
		t.Fatal("expected error for malformed JSON")
	}
}

func TestComputeTimeout(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		time.Sleep(500 * time.Millisecond)
		_, _ = w.Write([]byte(`{"ok":true}`))
	}))
	defer srv.Close()

	c := New(srv.URL, 50*time.Millisecond)
	_, err := c.Compute(context.Background(), ComputeRequest{
		SID: "s1", Expression: "1+1", Stateful: true,
	})
	if err == nil {
		t.Fatal("expected timeout error")
	}
}

func TestReset(t *testing.T) {
	called := false
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		called = true
		if r.URL.Path != "/reset" {
			t.Errorf("unexpected path: %s", r.URL.Path)
		}
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"ok":true,"message":"reset"}`))
	}))
	defer srv.Close()

	c := New(srv.URL, 5*time.Second)
	if err := c.Reset(context.Background(), "s1"); err != nil {
		t.Fatal(err)
	}
	if !called {
		t.Fatal("reset endpoint was not called")
	}
}

func TestHealth(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/health" {
			t.Errorf("unexpected path: %s", r.URL.Path)
		}
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"ok":true}`))
	}))
	defer srv.Close()

	c := New(srv.URL, 5*time.Second)
	if err := c.Health(context.Background()); err != nil {
		t.Fatal(err)
	}
}

func TestHealthFailure(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusServiceUnavailable)
	}))
	defer srv.Close()

	c := New(srv.URL, 5*time.Second)
	if err := c.Health(context.Background()); err == nil {
		t.Fatal("expected error for 503")
	}
}
