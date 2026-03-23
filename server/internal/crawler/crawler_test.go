package crawler

import "testing"

func TestExtractCandidatePathsFromJS(t *testing.T) {
	content := []byte(`
		const a = "/api/v1/users";
		const b = "https://example.com/graphql";
		const c = "/static/app.css";
	`)

	got := extractCandidatePathsFromJS("https://example.com/assets/app.js", content)

	if !contains(got, "https://example.com/api/v1/users") {
		t.Fatal("expected /api/v1/users to be discovered")
	}
	if !contains(got, "https://example.com/graphql") {
		t.Fatal("expected /graphql to be discovered")
	}
	if contains(got, "https://example.com/static/app.css") {
		t.Fatal("did not expect static asset path to be discovered")
	}
}

func contains(items []string, expected string) bool {
	for _, item := range items {
		if item == expected {
			return true
		}
	}
	return false
}
