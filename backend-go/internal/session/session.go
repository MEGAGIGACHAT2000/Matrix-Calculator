package session

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"net/http"
	"strconv"
	"strings"
	"time"
)

const CookieName = "sid"

// создает и проверяет подписанные cookie с идентификатором сессии
type Manager struct {
	secret   []byte
	lifetime time.Duration
	secure   bool
}

func NewManager(secret string, lifetime time.Duration, secure bool) *Manager {
	return &Manager{
		secret:   []byte(secret),
		lifetime: lifetime,
		secure:   secure,
	}
}

// возвращает sid из cookie или ""
func (m *Manager) GetID(r *http.Request) string {
	c, err := r.Cookie(CookieName)
	if err != nil {
		return ""
	}
	return m.verify(c.Value)
}

// возвращает sid из существующего cookie либо генерирует новый и устанавливает cookie в ответ
func (m *Manager) EnsureID(w http.ResponseWriter, r *http.Request) string {
	if sid := m.GetID(r); sid != "" {
		return sid
	}
	sid := m.newID()
	m.SetID(w, sid)
	return sid
}

// записывает в ответ подписанный cookie с указнным sid
func (m *Manager) SetID(w http.ResponseWriter, sid string) {
	expiry := time.Now().Add(m.lifetime).Unix()
	payload := sid + ":" + strconv.FormatInt(expiry, 10)
	sig := m.computeSig([]byte(payload))
	value := base64.RawURLEncoding.EncodeToString([]byte(payload)) +
		"." +
		base64.RawURLEncoding.EncodeToString(sig)

	http.SetCookie(w, &http.Cookie{
		Name:     CookieName,
		Value:    value,
		Path:     "/",
		HttpOnly: true,
		SameSite: http.SameSiteLaxMode,
		Secure:   m.secure,
		MaxAge:   int(m.lifetime.Seconds()),
	})
}

// удаляет cookie
func (m *Manager) ClearID(w http.ResponseWriter) {
	http.SetCookie(w, &http.Cookie{
		Name:     CookieName,
		Value:    "",
		Path:     "/",
		HttpOnly: true,
		SameSite: http.SameSiteLaxMode,
		Secure:   m.secure,
		MaxAge:   -1,
	})
}

func (m *Manager) newID() string {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		panic("session: crypto/rand failed: " + err.Error())
	}
	return hex.EncodeToString(b)
}

func (m *Manager) computeSig(payload []byte) []byte {
	h := hmac.New(sha256.New, m.secret)
	h.Write(payload)
	return h.Sum(nil)
}

func (m *Manager) verify(value string) string {
	parts := strings.SplitN(value, ".", 2)
	if len(parts) != 2 {
		return ""
	}

	payloadBytes, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return ""
	}
	sigBytes, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return ""
	}

	expected := m.computeSig(payloadBytes)
	if !hmac.Equal(sigBytes, expected) {
		return ""
	}

	payload := string(payloadBytes)
	colonIdx := strings.LastIndex(payload, ":")
	if colonIdx <= 0 {
		return ""
	}
	sid := payload[:colonIdx]
	expiryStr := payload[colonIdx+1:]
	expiry, err := strconv.ParseInt(expiryStr, 10, 64)
	if err != nil || expiry < time.Now().Unix() {
		return ""
	}
	return sid
}
