package checks

import (
	"context"
	"crypto/ecdsa"
	"crypto/rsa"
	"crypto/tls"
	"crypto/x509"
	"fmt"
	"net"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"time"

	"lenswebaudit/internal/httpclient"
	"lenswebaudit/internal/models"
)

func CheckHTTPSAndRedirects(inputURL string, finalURL string, rootStatus int) []models.Issue {
	issues := make([]models.Issue, 0, 2)
	inU, _ := url.Parse(inputURL)
	finU, _ := url.Parse(finalURL)

	if finU == nil || finU.Scheme == "" {
		return issues
	}
	if strings.ToLower(finU.Scheme) != "https" {
		issues = append(issues, models.Issue{
			Code:           "NO_HTTPS",
			Title:          "Сайт доступен без HTTPS",
			Severity:       models.SeverityHigh,
			Description:    "Ресурс доступен по HTTP (без шифрования). Это повышает риск перехвата и подмены трафика, особенно при работе с логинами/паролями и персональными данными.",
			Recommendation: "Настройте HTTPS (TLS-сертификат) и сделайте принудительный редирект с http:// на https:// (например, 301/308).",
			Evidence: map[string]any{
				"input_scheme": schemeOrEmpty(inU),
				"final_scheme": finU.Scheme,
				"status":       rootStatus,
			},
		})
	}
	return issues
}

func schemeOrEmpty(u *url.URL) string {
	if u == nil {
		return ""
	}
	return u.Scheme
}

type TLSInfo struct {
	Info      map[string]any
	Verified  bool
	VerifyErr string
}

// GetTLSCertificateInfo пытается получить сертификат. Сначала с проверкой, затем (если не удалось) — без проверки,
// чтобы хотя бы прочитать поля сертификата (и показать пользователю, что он невалиден/самоподписан/просрочен).
func GetTLSCertificateInfo(host string, port int, timeout time.Duration) (TLSInfo, error) {
	addr := fmt.Sprintf("%s:%d", host, port)
	d := &net.Dialer{Timeout: timeout}

	// 1) с проверкой
	cfg1 := &tls.Config{ServerName: host}
	if conn, err := tls.DialWithDialer(d, "tcp", addr, cfg1); err == nil {
		defer conn.Close()
		return TLSInfo{Info: tlsInfoFromConn(conn), Verified: true}, nil
	} else {
		// 2) без проверки
		cfg2 := &tls.Config{ServerName: host, InsecureSkipVerify: true} // #nosec G402
		conn2, err2 := tls.DialWithDialer(d, "tcp", addr, cfg2)
		if err2 != nil {
			return TLSInfo{}, err // возвращаем первичную ошибку
		}
		defer conn2.Close()
		return TLSInfo{Info: tlsInfoFromConn(conn2), Verified: false, VerifyErr: err.Error()}, nil
	}
}

func tlsInfoFromConn(conn *tls.Conn) map[string]any {
	st := conn.ConnectionState()
	out := map[string]any{}
	if len(st.PeerCertificates) == 0 {
		return out
	}
	cert := st.PeerCertificates[0]
	out["subject"] = cert.Subject.String()
	out["issuer"] = cert.Issuer.String()
	out["notBefore"] = cert.NotBefore.UTC().Format(time.RFC3339)
	out["notAfter"] = cert.NotAfter.UTC().Format(time.RFC3339)
	out["serialNumber"] = cert.SerialNumber.String()
	out["version"] = cert.Version
	if len(cert.DNSNames) > 0 {
		out["dnsNames"] = cert.DNSNames
	}
	out["signatureAlgorithm"] = cert.SignatureAlgorithm.String()
	out["publicKeyAlgorithm"] = cert.PublicKeyAlgorithm.String()
	if bits := publicKeyBits(cert); bits > 0 {
		out["publicKeyBits"] = bits
	}
	return out
}

func publicKeyBits(cert *x509.Certificate) int {
	if cert == nil || cert.PublicKey == nil {
		return 0
	}
	switch pk := cert.PublicKey.(type) {
	case *rsa.PublicKey:
		return pk.N.BitLen()
	case *ecdsa.PublicKey:
		return pk.Params().BitSize
	default:
		return 0
	}
}

func ProbeTLSVersions(host string, port int, timeout time.Duration) map[string]bool {
	addr := fmt.Sprintf("%s:%d", host, port)
	d := &net.Dialer{Timeout: timeout}
	versions := []struct {
		Name string
		ID   uint16
	}{
		{Name: "tls1.0", ID: tls.VersionTLS10},
		{Name: "tls1.1", ID: tls.VersionTLS11},
		{Name: "tls1.2", ID: tls.VersionTLS12},
		{Name: "tls1.3", ID: tls.VersionTLS13},
	}
	supported := make(map[string]bool, len(versions))
	for _, version := range versions {
		cfg := &tls.Config{
			ServerName:         host,
			MinVersion:         version.ID,
			MaxVersion:         version.ID,
			InsecureSkipVerify: true, // #nosec G402
		}
		conn, err := tls.DialWithDialer(d, "tcp", addr, cfg)
		if err == nil {
			supported[version.Name] = true
			_ = conn.Close()
			continue
		}
		supported[version.Name] = false
	}
	return supported
}

func CheckCertificate(tlsInfo map[string]any) []models.Issue {
	issues := []models.Issue{}
	na, ok := tlsInfo["notAfter"].(string)
	if !ok || strings.TrimSpace(na) == "" {
		return issues
	}
	dt, err := time.Parse(time.RFC3339, na)
	if err != nil {
		return issues
	}
	days := int(time.Until(dt).Hours() / 24)

	if days < 0 {
		issues = append(issues, models.Issue{
			Code:           "TLS_CERT_EXPIRED",
			Title:          "TLS-сертификат просрочен",
			Severity:       models.SeverityHigh,
			Description:    "Сертификат HTTPS просрочен. Браузеры будут показывать предупреждение, возможна потеря доверия и безопасности.",
			Recommendation: "Обновите/перевыпустите сертификат и проверьте корректность цепочки сертификатов.",
			Evidence:       map[string]any{"notAfter": na, "days_to_expire": days},
		})
	} else if days <= 30 {
		issues = append(issues, models.Issue{
			Code:           "TLS_CERT_SOON_EXPIRE",
			Title:          "TLS-сертификат скоро истечёт",
			Severity:       models.SeverityMedium,
			Description:    "Сертификат HTTPS истечёт в ближайшие 30 дней — есть риск внезапной недоступности HTTPS.",
			Recommendation: "Запланируйте продление сертификата заранее (автоматизируйте выпуск/продление при возможности).",
			Evidence:       map[string]any{"notAfter": na, "days_to_expire": days},
		})
	}

	if signature, ok := tlsInfo["signatureAlgorithm"].(string); ok && strings.Contains(strings.ToUpper(signature), "SHA1") {
		issues = append(issues, models.Issue{
			Code:           "TLS_WEAK_SIGNATURE",
			Title:          "Сертификат использует устаревший алгоритм подписи",
			Severity:       models.SeverityMedium,
			Description:    "Подпись сертификата использует SHA-1 или другой устаревший алгоритм.",
			Recommendation: "Перевыпустите сертификат с современным алгоритмом подписи, например SHA-256.",
			Evidence:       map[string]any{"signature_algorithm": signature},
		})
	}
	if bits, ok := tlsInfo["publicKeyBits"].(int); ok && bits > 0 && bits < 2048 {
		issues = append(issues, models.Issue{
			Code:           "TLS_WEAK_KEY",
			Title:          "Слабый публичный ключ сертификата",
			Severity:       models.SeverityMedium,
			Description:    "Размер публичного ключа сертификата меньше рекомендуемого уровня.",
			Recommendation: "Используйте RSA 2048+ или современную ECDSA-конфигурацию.",
			Evidence:       map[string]any{"public_key_bits": bits},
		})
	}
	return issues
}

func CheckTLSVerified(t TLSInfo) []models.Issue {
	if t.Verified {
		return nil
	}
	if len(t.Info) == 0 {
		return nil
	}
	// Это не обязательно "уязвимость", но важно сообщить, что сертификат не прошёл проверку.
	return []models.Issue{{
		Code:           "TLS_NOT_VERIFIED",
		Title:          "TLS-сертификат не прошёл проверку доверия",
		Severity:       models.SeverityMedium,
		Description:    "При TLS-подключении проверка сертификата завершилась ошибкой. Возможны самоподписанный сертификат, неверная цепочка или несоответствие имени хоста.",
		Recommendation: "Проверьте валидность сертификата, цепочку доверия и соответствие доменному имени (SAN/CN).",
		Evidence:       map[string]any{"verify_error": t.VerifyErr},
	}}
}

func CheckTLSProtocols(supported map[string]bool) []models.Issue {
	issues := []models.Issue{}
	if supported["tls1.0"] {
		issues = append(issues, models.Issue{
			Code:           "TLS_LEGACY_TLS10",
			Title:          "Сервер поддерживает TLS 1.0",
			Severity:       models.SeverityHigh,
			Description:    "TLS 1.0 считается устаревшим и не должен использоваться на внешних веб-приложениях.",
			Recommendation: "Отключите TLS 1.0 и оставьте только TLS 1.2+.",
			Evidence:       map[string]any{"protocol": "TLS 1.0"},
		})
	}
	if supported["tls1.1"] {
		issues = append(issues, models.Issue{
			Code:           "TLS_LEGACY_TLS11",
			Title:          "Сервер поддерживает TLS 1.1",
			Severity:       models.SeverityMedium,
			Description:    "TLS 1.1 считается устаревшим и должен быть отключён.",
			Recommendation: "Отключите TLS 1.1 и оставьте только TLS 1.2+.",
			Evidence:       map[string]any{"protocol": "TLS 1.1"},
		})
	}
	if !supported["tls1.2"] && !supported["tls1.3"] {
		issues = append(issues, models.Issue{
			Code:           "TLS_MODERN_UNAVAILABLE",
			Title:          "Сервер не поддерживает современные версии TLS",
			Severity:       models.SeverityHigh,
			Description:    "Не удалось подтвердить поддержку TLS 1.2 или TLS 1.3.",
			Recommendation: "Настройте современный TLS-стек с поддержкой TLS 1.2/1.3.",
		})
	}
	return issues
}

func hasHeader(h http.Header, name string) bool {
	return strings.TrimSpace(h.Get(name)) != ""
}

func cookieHasAttr(setCookie string, attr string) bool {
	return strings.Contains(strings.ToLower(setCookie), strings.ToLower(attr))
}

func cookieAttrValue(setCookie string, attr string) string {
	parts := strings.Split(setCookie, ";")
	prefix := strings.ToLower(attr) + "="
	for _, part := range parts[1:] {
		part = strings.TrimSpace(part)
		if strings.HasPrefix(strings.ToLower(part), prefix) {
			return strings.TrimSpace(part[len(prefix):])
		}
	}
	return ""
}

func cookieName(setCookie string) string {
	parts := strings.SplitN(strings.TrimSpace(setCookie), ";", 2)
	if len(parts) == 0 {
		return ""
	}
	kv := strings.SplitN(parts[0], "=", 2)
	return strings.TrimSpace(kv[0])
}

func weakCSPReasons(csp string) []string {
	lower := strings.ToLower(csp)
	reasons := []string{}
	if strings.Contains(lower, "'unsafe-inline'") {
		reasons = append(reasons, "unsafe-inline")
	}
	if strings.Contains(lower, "'unsafe-eval'") {
		reasons = append(reasons, "unsafe-eval")
	}
	if strings.Contains(lower, "script-src *") || strings.Contains(lower, "default-src *") {
		reasons = append(reasons, "wildcard")
	}
	return reasons
}

func invalidXFrameOptions(value string) bool {
	switch strings.ToUpper(strings.TrimSpace(value)) {
	case "DENY", "SAMEORIGIN", "ALLOW-FROM":
		return false
	default:
		return strings.TrimSpace(value) != ""
	}
}

func weakReferrerPolicy(value string) bool {
	switch strings.ToLower(strings.TrimSpace(value)) {
	case "", "unsafe-url", "no-referrer-when-downgrade":
		return true
	default:
		return false
	}
}

func CheckSecurityHeaders(h http.Header, isHTTPS bool, host string) []models.Issue {
	issues := []models.Issue{}

	if isHTTPS {
		if !hasHeader(h, "Strict-Transport-Security") {
			issues = append(issues, models.Issue{
				Code:           "MISSING_HSTS",
				Title:          "Отсутствует заголовок Strict-Transport-Security (HSTS)",
				Severity:       models.SeverityMedium,
				Description:    "При использовании HTTPS рекомендуется включать HSTS, чтобы браузер автоматически запрещал переход по незащищённому HTTP при последующих посещениях.",
				Recommendation: "Добавьте заголовок вида: Strict-Transport-Security: max-age=31536000; includeSubDomains (подбирайте параметры под ваш сайт и протестируйте).",
			})
		} else {
			hsts := h.Get("Strict-Transport-Security")
			re := regexp.MustCompile(`(?i)max-age\s*=\s*(\d+)`)
			m := re.FindStringSubmatch(hsts)
			if len(m) == 2 {
				// max-age < 180d
				if v, err := parseInt(m[1]); err == nil && v < 15552000 {
					issues = append(issues, models.Issue{
						Code:           "WEAK_HSTS",
						Title:          "HSTS настроен с малым max-age",
						Severity:       models.SeverityLow,
						Description:    "HSTS присутствует, но время действия (max-age) небольшое — защита может быть менее эффективной.",
						Recommendation: "Рассмотрите увеличение max-age (например, до 31536000) после тестирования.",
						Evidence:       map[string]any{"Strict-Transport-Security": hsts},
					})
				}
			}
			if !strings.Contains(strings.ToLower(hsts), "includesubdomains") {
				issues = append(issues, models.Issue{
					Code:           "HSTS_NO_INCLUDE_SUBDOMAINS",
					Title:          "HSTS не включает includeSubDomains",
					Severity:       models.SeverityLow,
					Description:    "HSTS включён, но не распространяется на поддомены.",
					Recommendation: "Если это безопасно для инфраструктуры, добавьте includeSubDomains в HSTS.",
					Evidence:       map[string]any{"Strict-Transport-Security": hsts},
				})
			}
		}
	}

	headerChecks := []struct {
		Name string
		Sev  models.Severity
		Desc string
		Rec  string
	}{
		{"Content-Security-Policy", models.SeverityMedium, "CSP снижает риск XSS и ряда инъекций, ограничивая источники загрузки скриптов/ресурсов.", "Настройте Content-Security-Policy под ваш фронтенд (начните с report-only, затем включите enforce)."},
		{"X-Frame-Options", models.SeverityLow, "Защита от clickjacking: запрет/ограничение встраивания страниц во фреймы других сайтов.", "Добавьте X-Frame-Options: DENY или SAMEORIGIN (или используйте frame-ancestors в CSP)."},
		{"X-Content-Type-Options", models.SeverityLow, "Защита от MIME-sniffing (в т.ч. для старых браузеров).", "Добавьте X-Content-Type-Options: nosniff."},
		{"Referrer-Policy", models.SeverityLow, "Управление тем, какие данные о реферере отправляются на сторонние сайты.", "Добавьте Referrer-Policy: strict-origin-when-cross-origin (или другой подходящий режим)."},
		{"Permissions-Policy", models.SeverityInfo, "Ограничение доступа к возможностям браузера (камера, микрофон и т.п.).", "При необходимости добавьте Permissions-Policy, отключив неиспользуемые возможности."},
	}

	for _, hc := range headerChecks {
		if !hasHeader(h, hc.Name) {
			issues = append(issues, models.Issue{
				Code:           "MISSING_" + strings.ToUpper(strings.ReplaceAll(hc.Name, "-", "_")),
				Title:          "Не задан заголовок " + hc.Name,
				Severity:       hc.Sev,
				Description:    hc.Desc,
				Recommendation: hc.Rec,
			})
		}
	}

	if csp := strings.TrimSpace(h.Get("Content-Security-Policy")); csp != "" {
		if reasons := weakCSPReasons(csp); len(reasons) > 0 {
			issues = append(issues, models.Issue{
				Code:           "WEAK_CSP",
				Title:          "CSP настроен слишком слабо",
				Severity:       models.SeverityMedium,
				Description:    "В CSP обнаружены небезопасные директивы, которые ослабляют защиту от XSS.",
				Recommendation: "Уберите unsafe-inline/unsafe-eval и wildcard-источники из CSP, оставив минимально необходимые разрешения.",
				Evidence:       map[string]any{"csp": csp, "reasons": reasons},
			})
		}
	}
	if xfo := strings.TrimSpace(h.Get("X-Frame-Options")); invalidXFrameOptions(xfo) {
		issues = append(issues, models.Issue{
			Code:           "WEAK_X_FRAME_OPTIONS",
			Title:          "X-Frame-Options имеет некорректное значение",
			Severity:       models.SeverityLow,
			Description:    "Значение X-Frame-Options не соответствует ожидаемым безопасным вариантам.",
			Recommendation: "Используйте X-Frame-Options: DENY или SAMEORIGIN.",
			Evidence:       map[string]any{"X-Frame-Options": xfo},
		})
	}
	if rp := strings.TrimSpace(h.Get("Referrer-Policy")); rp != "" && weakReferrerPolicy(rp) {
		issues = append(issues, models.Issue{
			Code:           "WEAK_REFERRER_POLICY",
			Title:          "Referrer-Policy задан в небезопасном режиме",
			Severity:       models.SeverityLow,
			Description:    "Текущий режим Referrer-Policy может раскрывать лишние данные о навигации.",
			Recommendation: "Используйте strict-origin-when-cross-origin или более строгий режим.",
			Evidence:       map[string]any{"Referrer-Policy": rp},
		})
	}

	if srv := strings.TrimSpace(h.Get("Server")); shouldReportServerBanner(srv, host) {
		issues = append(issues, models.Issue{
			Code:           "SERVER_BANNER",
			Title:          "Сервер раскрывает информацию о ПО (Server)",
			Severity:       models.SeverityInfo,
			Description:    "Заголовок Server может раскрывать тип/версию веб-сервера. Сам по себе это не уязвимость, но облегчает подбор эксплойтов под известные версии.",
			Recommendation: "По возможности отключите или минимизируйте информацию в Server (зависит от веб-сервера).",
			Evidence:       map[string]any{"Server": srv},
		})
	}

	// Cookie flags: смотрим Set-Cookie (могут быть множественные)
	setCookies := h.Values("Set-Cookie")
	if len(setCookies) > 0 {
		// ищем хотя бы один cookie без флагов
		if c0 := firstCookieWithout(setCookies, "secure"); c0 != "" {
			issues = append(issues, models.Issue{
				Code:           "COOKIE_NO_SECURE",
				Title:          "Cookie без флага Secure",
				Severity:       models.SeverityMedium,
				Description:    "Обнаружен Set-Cookie без Secure. При ошибочной выдаче по HTTP cookie может утечь.",
				Recommendation: "Выставляйте Secure для cookie, которые должны передаваться только по HTTPS.",
				Evidence:       map[string]any{"example_set_cookie": c0},
			})
		}
		if c0 := firstCookieWithout(setCookies, "httponly"); c0 != "" {
			issues = append(issues, models.Issue{
				Code:           "COOKIE_NO_HTTPONLY",
				Title:          "Cookie без флага HttpOnly",
				Severity:       models.SeverityLow,
				Description:    "Обнаружен Set-Cookie без HttpOnly. При XSS cookie может быть доступно через JavaScript.",
				Recommendation: "Выставляйте HttpOnly для cookie сессии/аутентификации (если это совместимо с логикой сайта).",
				Evidence:       map[string]any{"example_set_cookie": c0},
			})
		}
		if c0 := firstCookieWithout(setCookies, "samesite"); c0 != "" {
			issues = append(issues, models.Issue{
				Code:           "COOKIE_NO_SAMESITE",
				Title:          "Cookie без атрибута SameSite",
				Severity:       models.SeverityInfo,
				Description:    "Обнаружен Set-Cookie без SameSite. Атрибут помогает снизить риск CSRF в ряде случаев.",
				Recommendation: "Рассмотрите добавление SameSite=Lax/Strict (или None; Secure) при необходимости.",
				Evidence:       map[string]any{"example_set_cookie": c0},
			})
		}
		for _, cookie := range setCookies {
			name := strings.ToLower(cookieName(cookie))
			if strings.HasPrefix(name, "__secure-") && !cookieHasAttr(cookie, "secure") {
				issues = append(issues, models.Issue{
					Code:           "COOKIE_PREFIX_MISUSE",
					Title:          "Cookie с префиксом __Secure- задан некорректно",
					Severity:       models.SeverityMedium,
					Description:    "Cookie с префиксом __Secure- должен передаваться только с атрибутом Secure.",
					Recommendation: "Добавьте Secure или откажитесь от префикса __Secure-.",
					Evidence:       map[string]any{"example_set_cookie": cookie},
				})
				break
			}
			if strings.HasPrefix(name, "__host-") {
				if !cookieHasAttr(cookie, "secure") || cookieAttrValue(cookie, "path") != "/" || cookieAttrValue(cookie, "domain") != "" {
					issues = append(issues, models.Issue{
						Code:           "COOKIE_PREFIX_MISUSE",
						Title:          "Cookie с префиксом __Host- задан некорректно",
						Severity:       models.SeverityMedium,
						Description:    "Cookie с префиксом __Host- должен иметь Secure, Path=/ и не должен содержать Domain.",
						Recommendation: "Исправьте атрибуты cookie или уберите префикс __Host-.",
						Evidence:       map[string]any{"example_set_cookie": cookie},
					})
					break
				}
			}
		}
	}

	return issues
}

func shouldReportServerBanner(serverHeader string, host string) bool {
	if strings.TrimSpace(serverHeader) == "" {
		return false
	}
	return !isLocalOrPrivateHost(host)
}

func isLocalOrPrivateHost(host string) bool {
	value := strings.TrimSpace(strings.ToLower(host))
	if value == "" {
		return false
	}
	if value == "localhost" || value == "::1" {
		return true
	}
	if ip := net.ParseIP(value); ip != nil {
		return ip.IsLoopback() || ip.IsPrivate() || ip.IsLinkLocalMulticast() || ip.IsLinkLocalUnicast()
	}
	return strings.HasSuffix(value, ".local")
}

func firstCookieWithout(cookies []string, token string) string {
	token = strings.ToLower(token)
	for _, c := range cookies {
		if !strings.Contains(strings.ToLower(c), token) {
			return c
		}
	}
	return ""
}

func parseInt(s string) (int, error) {
	n := 0
	for _, r := range s {
		if r < '0' || r > '9' {
			return 0, fmt.Errorf("not int")
		}
		n = n*10 + int(r-'0')
	}
	return n, nil
}

// --- Common sensitive files ---

type fileCheck struct {
	Path  string
	Sev   models.Severity
	Title string
	Rec   string
}

func CommonFilesToCheck() []fileCheck {
	return []fileCheck{
		{"/backup.zip", models.SeverityHigh, "Доступен архив резервной копии", "Удалите файл из web-root и храните бэкапы вне публичного каталога."},
		{"/backup.tar.gz", models.SeverityHigh, "Доступен архив резервной копии", "Удалите файл из web-root и храните бэкапы вне публичного каталога."},
		{"/site-backup.zip", models.SeverityHigh, "Доступен архив резервной копии", "Удалите файл из web-root и храните бэкапы вне публичного каталога."},
		{"/backup.sql.gz", models.SeverityHigh, "Доступен архив дампа БД", "Удалите дамп из web-root и храните резервные копии вне публичной области."},
		{"/db.sql", models.SeverityHigh, "Доступен SQL-дамп", "Удалите дамп из web-root. Ограничьте доступ и храните дампы вне публичной области."},
		{"/dump.sql", models.SeverityHigh, "Доступен SQL-дамп", "Удалите дамп из web-root. Ограничьте доступ и храните дампы вне публичной области."},
		{"/.env", models.SeverityHigh, "Доступен файл .env", "Немедленно удалите .env из web-root (может содержать секреты)."},
		{"/.env.local", models.SeverityHigh, "Доступен файл .env.local", "Удалите секреты из web-root и закройте доступ к конфигурации окружения."},
		{"/.env.production", models.SeverityHigh, "Доступен файл .env.production", "Удалите секреты из web-root и закройте доступ к конфигурации окружения."},
		{"/.git/HEAD", models.SeverityHigh, "Доступен каталог .git", "Запретите доступ к .git на уровне веб-сервера; удалите репозиторий из web-root."},
		{"/.git/config", models.SeverityHigh, "Доступен файл .git/config", "Запретите доступ к .git на уровне веб-сервера; удалите репозиторий из web-root."},
		{"/.svn/entries", models.SeverityHigh, "Доступен каталог .svn", "Удалите служебные каталоги VCS из web-root."},
		{"/wp-config.php.bak", models.SeverityHigh, "Доступен резервный конфиг приложения", "Удалите резервные копии конфигов из публичного каталога."},
		{"/config.php.bak", models.SeverityHigh, "Доступен резервный конфиг приложения", "Удалите резервные копии конфигов из публичного каталога."},
		{"/phpinfo.php", models.SeverityMedium, "Доступен phpinfo.php", "Удалите phpinfo.php на боевом сервере или закройте доступ."},
		{"/composer.json", models.SeverityInfo, "Доступен composer.json", "Убедитесь, что публикация этого файла допустима и не раскрывает лишнюю структуру проекта."},
		{"/composer.lock", models.SeverityInfo, "Доступен composer.lock", "При необходимости закройте доступ к lock-файлам, если они раскрывают стек и версии зависимостей."},
		{"/package.json", models.SeverityInfo, "Доступен package.json", "Оцените, допустимо ли раскрытие стеков и зависимостей через package.json."},
		{"/package-lock.json", models.SeverityInfo, "Доступен package-lock.json", "Оцените, допустимо ли раскрытие стеков и зависимостей через lock-файл."},
		{"/server-status", models.SeverityMedium, "Доступен server-status", "Отключите или ограничьте доступ к диагностическим эндпоинтам веб-сервера."},
		{"/actuator", models.SeverityInfo, "Найден путь /actuator", "Проверьте, не опубликованы ли служебные Spring Boot endpoints."},
		{"/swagger", models.SeverityInfo, "Найден путь /swagger", "Проверьте, должен ли быть доступен интерфейс документации API."},
		{"/swagger-ui/", models.SeverityInfo, "Найден путь /swagger-ui/", "Проверьте, должен ли быть доступен интерфейс документации API."},
		{"/graphql", models.SeverityInfo, "Найден путь /graphql", "Проверьте, не доступна ли GraphQL endpoint без ограничений."},
		{"/admin/", models.SeverityInfo, "Найден типичный путь /admin/", "Убедитесь, что /admin/ защищён аутентификацией и не раскрывает лишнее."},
		{"/.DS_Store", models.SeverityInfo, "Доступен .DS_Store", "Удалите служебные файлы из web-root (могут раскрывать структуру каталогов)."},
		{"/.well-known/security.txt", models.SeverityInfo, "Доступен security.txt", "Проверьте содержимое security.txt и корректность публикуемой информации."},
	}
}

func CheckCommonFiles(ctx context.Context, baseURL string, c *httpclient.Client, maxFiles int) []models.Issue {
	issues := []models.Issue{}
	checks := CommonFilesToCheck()
	if maxFiles > 0 && maxFiles < len(checks) {
		checks = checks[:maxFiles]
	}
	if ctx.Err() != nil {
		return issues
	}

	bu, err := url.Parse(baseURL)
	if err != nil {
		return issues
	}

	for _, chk := range checks {
		if ctx.Err() != nil {
			break
		}
		target := bu.ResolveReference(&url.URL{Path: chk.Path}).String()
		finalU, status, _, err := c.HeadWithContext(ctx, target)
		if err == nil && status == http.StatusMethodNotAllowed {
			resp, getErr := c.GetWithContext(ctx, target)
			if getErr == nil {
				finalU = resp.URL
				status = resp.StatusCode
			} else {
				err = getErr
			}
		}
		if err != nil {
			continue
		}
		if status == 200 {
			issues = append(issues, models.Issue{
				Code:           "SENSITIVE_FILE",
				Title:          chk.Title + ": " + chk.Path,
				Severity:       chk.Sev,
				Description:    "Обнаружен доступный по HTTP ресурс. Он может раскрывать конфиденциальную информацию или облегчать атаку.",
				Recommendation: chk.Rec,
				Evidence:       map[string]any{"url": finalU, "status": status},
			})
		}
	}
	return issues
}

// --- Directory listing ---

var dirListingPatterns = []*regexp.Regexp{
	regexp.MustCompile(`(?i)<title>\s*Index of\s*/`),
	regexp.MustCompile(`(?i)Index of\s*/`),
	regexp.MustCompile(`(?i)Directory listing for\s*/`),
	regexp.MustCompile(`(?i)Parent Directory`),
}

func looksLikeDirListing(b []byte) bool {
	// ограничим анализ
	if len(b) > 200000 {
		b = b[:200000]
	}
	s := string(b)
	for _, re := range dirListingPatterns {
		if re.FindStringIndex(s) != nil {
			return true
		}
	}
	return false
}

func CheckDirectoryListing(ctx context.Context, dirURLs []string, c *httpclient.Client, maxDirs int) []models.Issue {
	issues := []models.Issue{}
	if len(dirURLs) == 0 {
		return issues
	}
	if maxDirs > 0 && maxDirs < len(dirURLs) {
		dirURLs = dirURLs[:maxDirs]
	}
	if ctx.Err() != nil {
		return issues
	}

	for _, u := range dirURLs {
		if ctx.Err() != nil {
			break
		}
		if !strings.HasSuffix(u, "/") {
			u += "/"
		}
		resp, err := c.GetWithContext(ctx, u)
		if err != nil {
			continue
		}
		if resp.StatusCode == 200 && strings.Contains(strings.ToLower(resp.ContentType), "text/html") {
			if looksLikeDirListing(resp.Content) {
				issues = append(issues, models.Issue{
					Code:           "DIR_LISTING",
					Title:          "Возможен листинг файлов в директории",
					Severity:       models.SeverityMedium,
					Description:    "Ответ страницы похож на автоматический список файлов (directory listing). Это может раскрывать структуру и содержимое каталогов.",
					Recommendation: "Отключите autoindex/директори-листинг на веб-сервере или закройте доступ к директории. Проверьте права и наличие служебных файлов.",
					Evidence:       map[string]any{"url": resp.URL, "status": resp.StatusCode},
				})
			}
		}
	}
	return issues
}
