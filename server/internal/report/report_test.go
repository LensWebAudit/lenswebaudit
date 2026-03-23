package report

import (
	"strings"
	"testing"

	"lenswebaudit/internal/models"
)

func TestRenderTextIncludesCoreArtifacts(t *testing.T) {
	result := models.ScanResult{
		InputURL:       "https://example.com",
		FinalURL:       "https://example.com/",
		StartUTC:       "2026-03-21T10:00:00Z",
		EndUTC:         "2026-03-21T10:00:05Z",
		RootStatusCode: 200,
		ServerBanner:   "nginx/1.25.5",
		RootHeaders:    map[string]string{"Content-Type": "text/html; charset=utf-8"},
		DiscoveredPaths: []string{
			"/admin",
			"/api/openapi.json",
		},
		APIOperations: []models.APIOperation{
			{Method: "GET", URL: "https://example.com/api/openapi.json", Source: "openapi"},
		},
		Issues: []models.Issue{
			{Code: "NO_HTTPS", Title: "HTTPS отключён", Severity: models.SeverityHigh, Description: "desc", Recommendation: "fix"},
		},
	}

	text := RenderText(result)

	for _, part := range []string{
		"Корневой ответ:    HTTP 200",
		"Server:            nginx/1.25.5",
		"Найденные пути (до 50):",
		"API-операции (до 50):",
		"https://example.com/api/openapi.json",
	} {
		if !strings.Contains(text, part) {
			t.Fatalf("text report should contain %q, got:\n%s", part, text)
		}
	}
}

func TestRenderHTMLIncludesCoreArtifacts(t *testing.T) {
	result := models.ScanResult{
		InputURL:       "https://example.com",
		FinalURL:       "https://example.com/",
		StartUTC:       "2026-03-21T10:00:00Z",
		EndUTC:         "2026-03-21T10:00:05Z",
		RootStatusCode: 200,
		RootHeaders:    map[string]string{"Content-Type": "text/html; charset=utf-8"},
		DiscoveredPaths: []string{
			"/admin",
		},
		APIOperations: []models.APIOperation{
			{Method: "GET", URL: "https://example.com/api/openapi.json", Source: "openapi"},
		},
	}

	html := RenderHTML(result)

	for _, part := range []string{
		"<h2>Корневые заголовки</h2>",
		"<h2>Найденные пути (до 100)</h2>",
		"<h2>API-операции (до 100)</h2>",
		"https://example.com/api/openapi.json",
	} {
		if !strings.Contains(html, part) {
			t.Fatalf("html report should contain %q, got:\n%s", part, html)
		}
	}
}
