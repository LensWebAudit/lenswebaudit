package main

import (
	"testing"

	"lenswebaudit/internal/models"
)

func TestDefaultConfigMatchesStandardProfile(t *testing.T) {
	cfg := defaultConfig()

	if cfg.MaxDepth != 2 || cfg.MaxPages != 40 || cfg.TimeoutSec != 10 {
		t.Fatalf("unexpected base profile: depth=%d pages=%d timeout=%d", cfg.MaxDepth, cfg.MaxPages, cfg.TimeoutSec)
	}
	if !cfg.RespectRobots || !cfg.VerifyTLS {
		t.Fatal("standard profile should keep robots.txt and TLS checks enabled")
	}
	if !cfg.Active.Enabled {
		t.Fatal("standard profile should keep limited active checks enabled")
	}
	if cfg.Active.MaxRequests != 120 || cfg.Active.RateLimitMs != 250 {
		t.Fatalf("unexpected active profile: max_requests=%d rate_limit_ms=%d", cfg.Active.MaxRequests, cfg.Active.RateLimitMs)
	}
	if cfg.Active.MaxFormTests != 6 || cfg.Active.MaxParamTests != 20 {
		t.Fatalf("unexpected active limits: forms=%d params=%d", cfg.Active.MaxFormTests, cfg.Active.MaxParamTests)
	}
	if len(cfg.Active.SQLPayloads) == 0 {
		t.Fatal("standard profile should include default SQL payloads")
	}
}

func TestNormalizeConfigUsesDefaultsForEmptyPayload(t *testing.T) {
	cfg, err := normalizeConfig(models.ScanConfig{})
	if err != nil {
		t.Fatalf("normalizeConfig returned error for empty payload: %v", err)
	}
	defaults := defaultConfig()
	if cfg.MaxDepth != defaults.MaxDepth ||
		cfg.MaxPages != defaults.MaxPages ||
		cfg.TimeoutSec != defaults.TimeoutSec ||
		cfg.Active.MaxRequests != defaults.Active.MaxRequests ||
		cfg.Active.MaxFormTests != defaults.Active.MaxFormTests ||
		cfg.Active.MaxParamTests != defaults.Active.MaxParamTests ||
		len(cfg.Active.SQLPayloads) != len(defaults.Active.SQLPayloads) {
		t.Fatalf("empty payload did not resolve to default config: %#v", cfg)
	}
}

func TestNormalizeConfigRejectsInvalidNumbers(t *testing.T) {
	cfg := defaultConfig()
	cfg.MaxPages = 0

	if _, err := normalizeConfig(cfg); err == nil {
		t.Fatal("expected normalizeConfig to reject max_pages=0")
	}
}
