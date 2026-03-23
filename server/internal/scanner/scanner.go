package scanner

import (
	"context"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"

	"lenswebaudit/internal/apidiscovery"
	"lenswebaudit/internal/checks"
	"lenswebaudit/internal/crawler"
	"lenswebaudit/internal/httpclient"
	"lenswebaudit/internal/models"
	"lenswebaudit/internal/utils"
)

func utcNowISO() string {
	return time.Now().UTC().Truncate(time.Second).Format(time.RFC3339)
}

func fallbackHTTP(u string) string {
	pu, err := url.Parse(u)
	if err != nil {
		return u
	}
	if strings.EqualFold(pu.Scheme, "https") {
		pu.Scheme = "http"
	} else if pu.Scheme == "" {
		pu.Scheme = "http"
	}
	return pu.String()
}

func tryOpen(ctx context.Context, c *httpclient.Client, u string) (string, int, http.Header, error) {
	resp, err := c.GetWithContext(ctx, u)
	if err != nil {
		return "", 0, nil, err
	}
	return resp.URL, resp.StatusCode, resp.Header, nil
}

// Scan — основной сценарий аудита.
func Scan(ctx context.Context, inputURL string, cfg models.ScanConfig) models.ScanResult {
	start := utcNowISO()
	res := models.ScanResult{
		InputURL:    inputURL,
		FinalURL:    inputURL,
		StartUTC:    start,
		EndUTC:      start,
		Config:      cfg,
		RootHeaders: map[string]string{},
		TLS:         map[string]any{},
		Pages:       []models.PageInfo{},
		Forms:       []models.FormInfo{},
		Issues:      []models.Issue{},
	}
	if ctx.Err() != nil {
		return res
	}

	norm, err := utils.NormalizeURL(inputURL)
	if err != nil {
		res.Issues = append(res.Issues, models.Issue{
			Code:           "BAD_URL",
			Title:          "Некорректный URL",
			Severity:       models.SeverityHigh,
			Description:    "Не удалось разобрать URL. Проверьте формат адреса.",
			Recommendation: "Укажите адрес в виде example.com или https://example.com.",
			Evidence:       map[string]any{"error": err.Error()},
		})
		res.EndUTC = utcNowISO()
		return res
	}
	if ctx.Err() != nil {
		res.EndUTC = utcNowISO()
		return res
	}

	client := httpclient.New(time.Duration(cfg.TimeoutSec)*time.Second, cfg.MaxResponseBytes, cfg.UserAgent, cfg.VerifyTLS)

	// определить доступный вариант (https -> http fallback)
	finalURL, rootStatus, rootHeader, err := tryOpen(ctx, client, norm)
	if err != nil {
		finalURL, rootStatus, rootHeader, err = tryOpen(ctx, client, fallbackHTTP(norm))
	}
	if err != nil {
		res.FinalURL = norm
		res.Issues = append(res.Issues, models.Issue{
			Code:           "UNREACHABLE",
			Title:          "Сайт недоступен или не отвечает",
			Severity:       models.SeverityHigh,
			Description:    "Не удалось получить корректный HTTP-ответ от указанного ресурса (таймаут/ошибка соединения).",
			Recommendation: "Проверьте URL, доступность сайта и сетевое соединение. Попробуйте увеличить timeout.",
			Evidence:       map[string]any{"error": err.Error()},
		})
		res.EndUTC = utcNowISO()
		return res
	}
	if ctx.Err() != nil {
		res.EndUTC = utcNowISO()
		return res
	}

	res.FinalURL = finalURL
	res.RootStatusCode = rootStatus
	res.RootHeaders = headerToMap(rootHeader)
	res.ServerBanner = strings.TrimSpace(rootHeader.Get("Server"))

	// HTTPS / redirect checks
	res.Issues = append(res.Issues, checks.CheckHTTPSAndRedirects(norm, res.FinalURL, rootStatus)...)

	finalParsedURL, _ := url.Parse(res.FinalURL)
	finalHost := ""
	if finalParsedURL != nil {
		finalHost = finalParsedURL.Hostname()
	}
	isHTTPS := strings.HasPrefix(strings.ToLower(res.FinalURL), "https://")

	// TLS certificate info
	if isHTTPS {
		fu, _ := url.Parse(res.FinalURL)
		host := ""
		port := 443
		if fu != nil {
			host = fu.Hostname()
			if rawPort := fu.Port(); rawPort != "" {
				if p, err := strconv.Atoi(rawPort); err == nil {
					port = p
				}
			}
		}
		if host != "" {
			t, err := checks.GetTLSCertificateInfo(host, port, time.Duration(minInt(cfg.TimeoutSec, 10))*time.Second)
			if err == nil {
				res.TLS = t.Info
				res.Issues = append(res.Issues, checks.CheckTLSVerified(t)...)
				res.Issues = append(res.Issues, checks.CheckCertificate(t.Info)...)
				protocols := checks.ProbeTLSVersions(host, port, time.Duration(minInt(cfg.TimeoutSec, 10))*time.Second)
				if res.TLS == nil {
					res.TLS = map[string]any{}
				}
				res.TLS["protocols"] = protocols
				res.Issues = append(res.Issues, checks.CheckTLSProtocols(protocols)...)
			} else {
				res.Issues = append(res.Issues, models.Issue{
					Code:           "TLS_INFO_FAILED",
					Title:          "Не удалось получить сведения о TLS-сертификате",
					Severity:       models.SeverityInfo,
					Description:    "Сертификат не удалось прочитать через TLS-соединение (возможны нестандартные настройки/порт/блокировки).",
					Recommendation: "Проверьте доступность 443 порта и настройки TLS. При необходимости проверяйте сертификат вручную.",
					Evidence:       map[string]any{"error": err.Error()},
				})
			}
		}
	}
	if ctx.Err() != nil {
		res.EndUTC = utcNowISO()
		return res
	}

	// Security headers
	res.Issues = append(res.Issues, checks.CheckSecurityHeaders(rootHeader, isHTTPS, finalHost)...)
	if ctx.Err() != nil {
		res.EndUTC = utcNowISO()
		return res
	}

	// Crawl
	crawlOut := crawler.Crawl(ctx, res.FinalURL, client, cfg)
	res.Pages = crawlOut.Pages
	res.Forms = crawlOut.Forms
	res.DiscoveredPaths = crawlOut.DiscoveredPaths
	if ctx.Err() != nil {
		res.EndUTC = utcNowISO()
		return res
	}

	apiDiscovery := apidiscovery.Discover(ctx, res.FinalURL, client, res.DiscoveredPaths, 12)
	res.DiscoveredPaths = utils.UniqPreserveOrder(append(res.DiscoveredPaths, apiDiscovery.Paths...))
	res.APIOperations = apiDiscovery.Operations
	if ctx.Err() != nil {
		res.EndUTC = utcNowISO()
		return res
	}

	// Common files
	res.Issues = append(res.Issues, checks.CheckCommonFiles(ctx, res.FinalURL, client, cfg.MaxFilesToCheck)...)
	if ctx.Err() != nil {
		res.EndUTC = utcNowISO()
		return res
	}

	// Directory listing
	res.Issues = append(res.Issues, checks.CheckDirectoryListing(ctx, crawlOut.DiscoveredDirs, client, cfg.MaxDirsToCheck)...)

	res.EndUTC = utcNowISO()
	return res
}

func headerToMap(h http.Header) map[string]string {
	out := map[string]string{}
	if h == nil {
		return out
	}
	for k, vs := range h {
		if len(vs) == 0 {
			continue
		}
		// Set-Cookie не комбайним для удобства, но в карте всё равно будет первая строка.
		if strings.EqualFold(k, "Set-Cookie") {
			out[http.CanonicalHeaderKey(k)] = vs[0]
			continue
		}
		out[http.CanonicalHeaderKey(k)] = strings.Join(vs, ", ")
	}
	return out
}

func minInt(a, b int) int {
	if a < b {
		return a
	}
	return b
}
