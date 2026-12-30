package config

import (
	"errors"
	"os"
	"strconv"
	"time"
)

const devSecretKey = "dev-secret-key-change-me"

type Config struct {
	SecretKey           string
	Debug               bool
	SessionLifetime     time.Duration
	SessionCookieSecure bool

	MaxExpressionLength int
	MaxHistoryItems     int
	MaxSessions         int

	JuliaURL     string
	JuliaTimeout time.Duration

	ServerAddr string
}

func Load() (*Config, error) {
	debug := getBool("DEBUG", getBool("FLASK_DEBUG", true))

	cfg := &Config{
		SecretKey:           getStr("SECRET_KEY", devSecretKey),
		Debug:               debug,
		SessionLifetime:     getDuration("SESSION_LIFETIME", 2*time.Hour),
		SessionCookieSecure: !debug,

		MaxExpressionLength: getInt("MAX_EXPRESSION_LENGTH", 5000),
		MaxHistoryItems:     getInt("MAX_HISTORY_ITEMS", 20),
		MaxSessions:         getInt("MAX_SESSIONS", 1000),

		JuliaURL:     getStr("JULIA_URL", "http://127.0.0.1:5001"),
		JuliaTimeout: getDuration("JULIA_TIMEOUT", 5*time.Second),

		ServerAddr: getStr("SERVER_ADDR", "127.0.0.1:5000"),
	}

	if err := cfg.Validate(); err != nil {
		return nil, err
	}
	return cfg, nil
}

func (c *Config) Validate() error {
	if !c.Debug && c.SecretKey == devSecretKey {
		return errors.New("SECRET_KEY не установлен; задайте переменную окружения SECRET_KEY в production-режиме")
	}
	if !c.Debug && len(c.SecretKey) < 16 {
		return errors.New("SECRET_KEY слишком короткий (минимум 16 символов)")
	}
	if c.MaxExpressionLength <= 0 {
		return errors.New("MAX_EXPRESSION_LENGTH должен быть > 0")
	}
	if c.JuliaURL == "" {
		return errors.New("JULIA_URL не задан")
	}
	return nil
}

//хелперы для env

func getStr(key, def string) string {
	if v, ok := os.LookupEnv(key); ok && v != "" {
		return v
	}
	return def
}

func getBool(key string, def bool) bool {
	v, ok := os.LookupEnv(key)
	if !ok || v == "" {
		return def
	}
	switch v {
	case "1", "true", "True", "TRUE", "yes", "on":
		return true
	case "0", "false", "False", "FALSE", "no", "off":
		return false
	}
	return def
}

func getInt(key string, def int) int {
	v, ok := os.LookupEnv(key)
	if !ok || v == "" {
		return def
	}
	n, err := strconv.Atoi(v)
	if err != nil {
		return def
	}
	return n
}

func getDuration(key string, def time.Duration) time.Duration {
	v, ok := os.LookupEnv(key)
	if !ok || v == "" {
		return def
	}
	d, err := time.ParseDuration(v)
	if err != nil {
		return def
	}
	return d
}
