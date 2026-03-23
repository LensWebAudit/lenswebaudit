package checks

import (
	"net/http"
	"testing"

	"lenswebaudit/internal/models"
)

func TestCheckSecurityHeadersDetectsWeakPolicies(t *testing.T) {
	headers := http.Header{}
	headers.Set("Strict-Transport-Security", "max-age=31536000")
	headers.Set("Content-Security-Policy", "default-src *; script-src 'unsafe-inline' 'unsafe-eval'")
	headers.Set("X-Frame-Options", "ALLOWALL")
	headers.Set("Referrer-Policy", "unsafe-url")
	headers.Add("Set-Cookie", "__Host-session=abc; Secure; Domain=example.com; Path=/")

	issues := CheckSecurityHeaders(headers, true, "example.com")

	for _, code := range []string{
		"HSTS_NO_INCLUDE_SUBDOMAINS",
		"WEAK_CSP",
		"WEAK_X_FRAME_OPTIONS",
		"WEAK_REFERRER_POLICY",
		"COOKIE_PREFIX_MISUSE",
	} {
		if !hasIssueCode(issues, code) {
			t.Fatalf("expected issue %s", code)
		}
	}
}

func TestCheckSecurityHeadersDetectsCookieFlagsOnHTTP(t *testing.T) {
	headers := http.Header{}
	headers.Add("Set-Cookie", "sessionid=demo-session; Path=/")

	issues := CheckSecurityHeaders(headers, false, "example.com")

	for _, code := range []string{
		"COOKIE_NO_SECURE",
		"COOKIE_NO_HTTPONLY",
		"COOKIE_NO_SAMESITE",
	} {
		if !hasIssueCode(issues, code) {
			t.Fatalf("expected issue %s", code)
		}
	}
}

func TestCheckSecurityHeadersSkipsServerBannerForLoopbackHost(t *testing.T) {
	headers := http.Header{}
	headers.Set("Server", "LensWebAuditDemo/1.0 Python/3.12")

	issues := CheckSecurityHeaders(headers, false, "127.0.0.1")
	if hasIssueCode(issues, "SERVER_BANNER") {
		t.Fatal("did not expect SERVER_BANNER for loopback host")
	}
}

func TestCheckSecurityHeadersReportsServerBannerForPublicHost(t *testing.T) {
	headers := http.Header{}
	headers.Set("Server", "Apache/2.4.58")

	issues := CheckSecurityHeaders(headers, true, "example.com")
	if !hasIssueCode(issues, "SERVER_BANNER") {
		t.Fatal("expected SERVER_BANNER for public host")
	}
}

func hasIssueCode(issues []models.Issue, code string) bool {
	for _, issue := range issues {
		if issue.Code == code {
			return true
		}
	}
	return false
}
