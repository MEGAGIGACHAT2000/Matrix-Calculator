package session

import (
	"encoding/base64"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"
)

const testSecret = "test-secret-key-1234567890"

func TestEnsureIDThenGetID(t *testing.T) {
	m := NewManager(testSecret, 2*time.Hour, false)

	w := httptest.NewRecorder()
	r := httptest.NewRequest("GET", "/", nil)

	sid := m.EnsureID(w, r)
	if sid == "" {
		t.Fatal("empty sid")
	}

	cookies := w.Result().Cookies()
	if len(cookies) != 1 {
		t.Fatalf("expected 1 cookie, got %d", len(cookies))
	}

	// имитируем второй запрос с этим cookie
	r2 := httptest.NewRequest("GET", "/", nil)
	r2.AddCookie(cookies[0])

	if got := m.GetID(r2); got != sid {
		t.Fatalf("sid mismatch: got %q want %q", got, sid)
	}
}

func TestGetIDNoCookie(t *testing.T) {
	m := NewManager(testSecret, time.Hour, false)
	r := httptest.NewRequest("GET", "/", nil)
	if m.GetID(r) != "" {
		t.Fatal("expected empty sid")
	}
}

func TestGetIDTampered(t *testing.T) {
	m := NewManager(testSecret, time.Hour, false)
	r := httptest.NewRequest("GET", "/", nil)
	r.AddCookie(&http.Cookie{Name: CookieName, Value: "garbage.xyz"})
	if m.GetID(r) != "" {
		t.Fatal("expected empty sid for tampered cookie")
	}
}

func TestGetIDWrongSecret(t *testing.T) {
	m1 := NewManager(testSecret, time.Hour, false)
	m2 := NewManager("different-secret-9876543210", time.Hour, false)

	w := httptest.NewRecorder()
	r := httptest.NewRequest("GET", "/", nil)
	m1.EnsureID(w, r)

	c := w.Result().Cookies()[0]
	r2 := httptest.NewRequest("GET", "/", nil)
	r2.AddCookie(c)
	if m2.GetID(r2) != "" {
		t.Fatal("expected empty sid: cookie signed by different secret")
	}
}

func TestGetIDExpired(t *testing.T) {
	m := NewManager(testSecret, time.Hour, false)

	//собираем cookie вручную с прошедшим expiry
	past := time.Now().Add(-time.Hour).Unix()
	payload := "abc123:" + strconv.FormatInt(past, 10)
	sig := m.computeSig([]byte(payload))
	value := base64.RawURLEncoding.EncodeToString([]byte(payload)) +
		"." +
		base64.RawURLEncoding.EncodeToString(sig)

	r := httptest.NewRequest("GET", "/", nil)
	r.AddCookie(&http.Cookie{Name: CookieName, Value: value})

	if m.GetID(r) != "" {
		t.Fatal("expected empty sid for expired cookie")
	}
}

func TestClearID(t *testing.T) {
	m := NewManager(testSecret, time.Hour, false)
	w := httptest.NewRecorder()
	m.ClearID(w)

	cookies := w.Result().Cookies()
	if len(cookies) != 1 {
		t.Fatalf("expected 1 cookie, got %d", len(cookies))
	}
	if cookies[0].MaxAge >= 0 {
		t.Fatalf("expected negative MaxAge, got %d", cookies[0].MaxAge)
	}
}

func TestCookieFlags(t *testing.T) {
	m := NewManager(testSecret, time.Hour, true)
	w := httptest.NewRecorder()
	r := httptest.NewRequest("GET", "/", nil)
	m.EnsureID(w, r)

	c := w.Result().Cookies()[0]
	if !c.HttpOnly {
		t.Fatal("HttpOnly must be true")
	}
	if !c.Secure {
		t.Fatal("Secure must be true when secure=true")
	}
	if c.SameSite != http.SameSiteLaxMode {
		t.Fatalf("SameSite must be Lax, got %v", c.SameSite)
	}
	if !strings.HasPrefix(c.Value, "") || c.Value == "" {
		t.Fatal("cookie value must not be empty")
	}
}
