package main

import (
	"Matrix/backend-go/internal/config"
	"Matrix/backend-go/internal/handlers"
	"Matrix/backend-go/internal/julia"
	"Matrix/backend-go/internal/middleware"
	"Matrix/backend-go/internal/session"
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"
)

func main() {
	logger := slog.New(slog.NewTextHandler(os.Stdout, &slog.HandlerOptions{
		Level: slog.LevelInfo,
	}))
	slog.SetDefault(logger)

	cfg, err := config.Load()
	if err != nil {
		logger.Error("config error", "error", err)
		os.Exit(1)
	}

	sessMgr := session.NewManager(cfg.SecretKey, cfg.SessionLifetime, cfg.SessionCookieSecure)
	juliaClient := julia.New(cfg.JuliaURL, cfg.JuliaTimeout)
	h := handlers.New(cfg, sessMgr, juliaClient, logger)

	mux := http.NewServeMux()

	mux.HandleFunc("GET /{$}", h.Index)
	mux.Handle("GET /static/", http.StripPrefix("/static/", handlers.StaticHandler()))
	mux.HandleFunc("POST /calculate", h.Calculate)
	mux.HandleFunc("POST /reset", h.Reset)
	mux.HandleFunc("GET /api/version", h.Version)
	mux.HandleFunc("GET /api/capabilities", h.Capabilities)
	mux.HandleFunc("GET /api/reference", h.Reference)
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		_, _ = w.Write([]byte(`{"ok":true}`))
	})
	mux.HandleFunc("GET /readyz", func(w http.ResponseWriter, r *http.Request) {
		ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
		defer cancel()
		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		if err := juliaClient.Health(ctx); err != nil {
			w.WriteHeader(http.StatusServiceUnavailable)
			_, _ = w.Write([]byte(`{"ok":false,"error":"julia unavailable"}`))
			return
		}
		_, _ = w.Write([]byte(`{"ok":true}`))
	})
	mux.HandleFunc("/", h.NotFound)

	handler := middleware.Chain(
		mux,
		middleware.SecurityHeaders,
		middleware.Logger(logger),
		middleware.Recoverer(logger),
		middleware.MaxBytes(1<<20),
	)

	srv := &http.Server{
		Addr:              cfg.ServerAddr,
		Handler:           handler,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       15 * time.Second,
		WriteTimeout:      15 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	go func() {
		logger.Info("starting Go backend",
			"addr", cfg.ServerAddr,
			"julia_url", cfg.JuliaURL,
			"debug", cfg.Debug,
		)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			logger.Error("server error", "error", err)
			os.Exit(1)
		}
	}()

	<-ctx.Done()
	logger.Info("shutdown signal received")

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := srv.Shutdown(shutdownCtx); err != nil {
		logger.Error("graceful shutdown failed", "error", err)
	} else {
		logger.Info("server stopped gracefully")
	}
}
