package handlers

import (
	"Matrix/backend-go/internal/config"
	"Matrix/backend-go/internal/julia"
	"Matrix/backend-go/internal/session"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
)

type Handler struct {
	Cfg    *config.Config
	Sess   *session.Manager
	Julia  *julia.Client
	Logger *slog.Logger
}

func New(cfg *config.Config, sess *session.Manager, jul *julia.Client, logger *slog.Logger) *Handler {
	if logger == nil {
		logger = slog.Default()
	}
	return &Handler{Cfg: cfg, Sess: sess, Julia: jul, Logger: logger}
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	enc := json.NewEncoder(w)
	enc.SetEscapeHTML(false)
	_ = enc.Encode(v)
}

func writeError(w http.ResponseWriter, status int, msg, errType string) {
	writeJSON(w, status, map[string]any{
		"ok":         false,
		"error":      msg,
		"error_type": errType,
	})
}

func decodeJSON(r *http.Request, dst any) (tooLarge bool, err error) {
	if r.Body == nil {
		return false, nil
	}
	dec := json.NewDecoder(r.Body)
	err = dec.Decode(dst)
	if err == nil {
		return false, nil
	}
	if errors.Is(err, io.EOF) {
		return false, nil
	}
	var maxErr *http.MaxBytesError
	if errors.As(err, &maxErr) {
		return true, nil
	}
	return false, err
}
