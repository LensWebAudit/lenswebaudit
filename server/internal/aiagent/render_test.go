package aiagent

import (
	"strings"
	"testing"

	"lenswebaudit/internal/models"
)

func TestRenderersIncludeSeverityBreakdownAndSummaryBranding(t *testing.T) {
	report := AIReport{
		GeneratedUTC:    "2026-03-13T12:00:00Z",
		Mode:            "local",
		Context:         "demo",
		Summary:         "Найдено проблем: 2 (high=1, medium=1, low=0, info=0).",
		Score:           70,
		ProtectionLevel: "средний",
		SeverityCount: map[string]int{
			"high":   1,
			"medium": 1,
			"low":    0,
			"info":   0,
		},
		Roadmap: []RoadmapItem{
			{Priority: "P1", Title: "Исправить TLS"},
		},
	}

	text := RenderText(report)
	if !strings.Contains(text, "LensAI Summary") {
		t.Fatalf("text report should use updated title: %q", text)
	}
	if !strings.Contains(text, "Severity: high=1, medium=1, low=0, info=0") {
		t.Fatalf("text report should include severity breakdown: %q", text)
	}
	if !strings.Contains(text, "План действий:") {
		t.Fatalf("text report should use updated roadmap heading: %q", text)
	}
	if strings.Contains(text, "Р ") {
		t.Fatalf("text report should not contain mojibake markers: %q", text)
	}

	markdown := RenderMarkdown(report)
	if !strings.Contains(markdown, "## Топ-приоритеты LensAI") {
		t.Fatalf("markdown report should use LensAI priorities heading: %q", markdown)
	}
	if !strings.Contains(markdown, "## План действий") {
		t.Fatalf("markdown report should use updated roadmap heading: %q", markdown)
	}
	if strings.Contains(markdown, "remediation") {
		t.Fatalf("markdown report should not use remediation heading: %q", markdown)
	}
	if strings.Contains(markdown, "Р ") {
		t.Fatalf("markdown report should not contain mojibake markers: %q", markdown)
	}

	html := RenderHTML(report)
	if !strings.Contains(html, "<title>LensAI Summary</title>") {
		t.Fatalf("html report should use updated title: %q", html)
	}
}

func TestGenerateUsesDemoFacingLensAINote(t *testing.T) {
	result := models.ScanResult{
		Issues: []models.Issue{
			{Code: "MISSING_HSTS", Severity: models.SeverityMedium},
		},
	}

	report := Generate(result, Config{})
	if len(report.Notes) == 0 {
		t.Fatalf("expected LensAI note to be present")
	}
	if !strings.Contains(report.Notes[0], "findings и evidence") {
		t.Fatalf("expected updated LensAI positioning note, got %q", report.Notes[0])
	}
	if strings.Contains(report.Notes[0], "Р ") {
		t.Fatalf("expected note to avoid mojibake, got %q", report.Notes[0])
	}
}
