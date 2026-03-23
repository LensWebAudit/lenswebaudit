package active

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"mime/multipart"
	"net/http"
	"net/textproto"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"

	"lenswebaudit/internal/httpclient"
	"lenswebaudit/internal/models"
)

var pathParamPattern = regexp.MustCompile(`\{[^}/]+\}`)

type Runner struct {
	client     *httpclient.Client
	cfg        models.ActiveConfig
	timeoutSec int
	requests   int
	lastSleep  time.Time
	ctx        context.Context
}

type target struct {
	URL           string
	Param         string
	Source        string
	Method        string
	Encoding      string
	IsFile        bool
	DefaultValues map[string]any
	FileFields    []string
}

type uploadPayload struct {
	Filename    string
	ContentType string
	Content     []byte
}

func Run(
	ctx context.Context,
	baseURL string,
	pages []models.PageInfo,
	forms []models.FormInfo,
	discoveredPaths []string,
	apiOperations []models.APIOperation,
	cfg models.ScanConfig,
) []models.Issue {
	if !cfg.Active.Enabled {
		return nil
	}

	r := &Runner{
		client: httpclient.New(
			time.Duration(cfg.TimeoutSec)*time.Second,
			cfg.MaxResponseBytes,
			cfg.UserAgent,
			cfg.VerifyTLS,
		),
		cfg:        cfg.Active,
		timeoutSec: cfg.TimeoutSec,
		ctx:        ctx,
	}

	issues := []models.Issue{}
	if r.cfg.EnableMethodTests {
		issues = append(issues, r.checkMethods(baseURL)...)
	}

	pathCandidates := mergePathCandidates(r.cfg.Paths, discoveredPaths)
	if len(pathCandidates) > 0 {
		issues = append(issues, r.checkPaths(baseURL, pathCandidates)...)
	}

	targets := collectTargets(pages, forms, apiOperations, r.cfg.MaxParamTests, r.cfg.MaxFormTests)
	if len(targets) == 0 {
		return issues
	}
	valueTargets := filterTargets(targets, false)
	fileTargets := filterTargets(targets, true)

	if r.cfg.EnableXSS {
		issues = append(issues, r.checkXSS(valueTargets)...)
	}
	if r.cfg.EnableSQLi {
		issues = append(issues, r.checkSQLi(valueTargets)...)
		issues = append(issues, r.checkTimeBasedSQLi(valueTargets)...)
	}
	issues = append(issues, r.checkOpenRedirect(valueTargets)...)
	issues = append(issues, r.checkTraversal(valueTargets)...)
	issues = append(issues, r.checkMultipartUploads(fileTargets)...)

	return issues
}

func (r *Runner) checkMethods(baseURL string) []models.Issue {
	issues := []models.Issue{}
	if !r.allowRequest() {
		return issues
	}
	resp, err := r.do("OPTIONS", baseURL, nil, nil)
	if err != nil {
		return issues
	}
	allow := strings.ToUpper(strings.Join(resp.Header.Values("Allow"), ","))
	if strings.Contains(allow, "TRACE") {
		issues = append(issues, models.Issue{
			Code:           "ACTIVE_TRACE_ALLOWED",
			Title:          "Включён HTTP TRACE",
			Severity:       models.SeverityMedium,
			Phase:          "active",
			Description:    "Сервер допускает метод TRACE, что может использоваться в атаках типа Cross-Site Tracing.",
			Recommendation: "Отключите TRACE на уровне веб-сервера.",
			Evidence:       map[string]any{"allow": allow},
		})
	}

	riskyMethods := []string{}
	for _, method := range []string{"PUT", "DELETE", "CONNECT", "PROPFIND"} {
		if strings.Contains(allow, method) {
			riskyMethods = append(riskyMethods, method)
		}
	}
	if len(riskyMethods) > 0 {
		issues = append(issues, models.Issue{
			Code:           "ACTIVE_RISKY_METHODS",
			Title:          "Сервер сообщает о поддержке рискованных HTTP-методов",
			Severity:       models.SeverityLow,
			Phase:          "active",
			Description:    "Сервер разрешает методы, которые часто требуют отдельной проверки и ограничения доступа.",
			Recommendation: "Проверьте необходимость методов PUT/DELETE/CONNECT/PROPFIND и ограничьте их там, где они не нужны.",
			Evidence:       map[string]any{"allow": allow, "methods": riskyMethods},
		})
	}
	return issues
}

func (r *Runner) checkPaths(baseURL string, paths []string) []models.Issue {
	issues := []models.Issue{}
	seen := map[string]struct{}{}
	for _, candidate := range paths {
		if !r.allowRequest() {
			break
		}
		target, label, err := resolvePathCandidate(baseURL, candidate)
		if err != nil {
			continue
		}
		if _, ok := seen[target]; ok {
			continue
		}
		seen[target] = struct{}{}

		finalURL, status, _, err := r.client.HeadWithContext(r.ctx, target)
		r.afterRequest()
		if err == nil && status == http.StatusMethodNotAllowed {
			resp, getErr := r.get(target)
			if getErr == nil {
				finalURL = resp.URL
				status = resp.StatusCode
			} else {
				err = getErr
			}
		}
		if err != nil {
			continue
		}

		switch status {
		case http.StatusOK:
			issues = append(issues, models.Issue{
				Code:           "ACTIVE_EXPOSED_PATH",
				Title:          "Обнаружен доступный путь: " + label,
				Severity:       models.SeverityMedium,
				Phase:          "active",
				Description:    "Обнаружен доступный путь, который может быть служебным, административным или диагностическим.",
				Recommendation: "Ограничьте доступ и проверьте, должен ли путь быть публичным.",
				Evidence:       map[string]any{"url": finalURL, "status": status},
			})
		case http.StatusUnauthorized, http.StatusForbidden:
			issues = append(issues, models.Issue{
				Code:           "ACTIVE_PROTECTED_PATH",
				Title:          "Обнаружен защищённый служебный путь: " + label,
				Severity:       models.SeverityInfo,
				Phase:          "active",
				Description:    "Путь существует и защищён, что полезно знать при инвентаризации поверхности атаки.",
				Recommendation: "Проверьте, что этот путь действительно должен существовать и защищён ожидаемым образом.",
				Evidence:       map[string]any{"url": finalURL, "status": status},
			})
		}
	}
	return issues
}

func (r *Runner) checkXSS(targets []target) []models.Issue {
	issues := []models.Issue{}
	payload := "lenswebaudit_xss_test"
	for _, t := range targets {
		if !r.allowRequest() {
			break
		}
		resp, requestURL, err := r.submitTarget(t, payload)
		if err != nil {
			continue
		}
		if bytes.Contains(bytes.ToLower(resp.Content), []byte(strings.ToLower(payload))) {
			issues = append(issues, models.Issue{
				Code:           "ACTIVE_REFLECTED_INPUT",
				Title:          "Возможное отражение ввода (XSS риск)",
				Severity:       models.SeverityMedium,
				Phase:          "active",
				Description:    "Ответ сервера содержит введённое значение. При отсутствии экранирования это может привести к XSS.",
				Recommendation: "Проверьте экранирование/фильтрацию пользовательского ввода и используйте CSP.",
				Evidence:       targetEvidence(t, requestURL, nil),
			})
		}
	}
	return issues
}

func (r *Runner) checkSQLi(targets []target) []models.Issue {
	issues := []models.Issue{}
	errors := []string{
		"syntax error", "sql syntax", "sqlite error", "mysql", "psql", "postgres", "odbc", "database error",
		"sqlstate", "ora-", "mariadb", "unterminated quoted string",
	}
	payloads := r.configuredErrorSQLPayloads()
	for _, t := range targets {
		if !r.allowRequest() {
			break
		}
		if !looksLikeInjectionCandidate(t.Param) {
			continue
		}
		for _, payload := range payloads {
			resp, requestURL, err := r.submitTarget(t, payload)
			if err != nil {
				continue
			}
			body := strings.ToLower(string(resp.Content))
			found := false
			for _, e := range errors {
				if strings.Contains(body, e) {
					issues = append(issues, models.Issue{
						Code:           "ACTIVE_SQL_ERROR",
						Title:          "Возможная SQL-инъекция (по ошибке БД)",
						Severity:       models.SeverityHigh,
						Phase:          "active",
						Description:    "В ответе обнаружены признаки SQL-ошибки после подачи тестового ввода.",
						Recommendation: "Используйте параметризованные запросы и фильтрацию ввода. Проверьте обработку ошибок.",
						Evidence: targetEvidence(t, requestURL, map[string]any{
							"payload": payload,
						}),
					})
					found = true
					break
				}
			}
			if found {
				break
			}
		}
	}
	return issues
}

func (r *Runner) checkTimeBasedSQLi(targets []target) []models.Issue {
	issues := []models.Issue{}
	delaySeconds := clampInt(minInt(3, maxInt(2, r.clientTimeoutSeconds()-2)), 2, 3)
	threshold := time.Duration(delaySeconds-1) * time.Second
	payloads := r.configuredTimeSQLPayloads(delaySeconds)
	tested := 0
	for _, t := range targets {
		if !r.allowRequest() {
			break
		}
		if !looksLikeInjectionCandidate(t.Param) {
			continue
		}
		if tested >= 8 {
			break
		}
		tested++

		_, _, baseline, err := r.measureTarget(t, "1")
		if err != nil {
			continue
		}
		for _, payload := range payloads {
			resp, requestURL, duration, err := r.measureTarget(t, payload)
			if err != nil {
				continue
			}
			if duration >= baseline+threshold && duration >= time.Duration(delaySeconds)*time.Second {
				issues = append(issues, models.Issue{
					Code:           "ACTIVE_TIME_SQLI",
					Title:          "Возможна blind/time-based SQL-инъекция",
					Severity:       models.SeverityHigh,
					Phase:          "active",
					Description:    "После подачи SQL-подобного payload ответ сервера стал заметно медленнее, что похоже на time-based SQLi.",
					Recommendation: "Проверьте параметризованные запросы, обработку ошибок и фильтрацию пользовательского ввода.",
					Evidence: targetEvidence(t, requestURL, map[string]any{
						"baseline_ms": baseline.Milliseconds(),
						"delayed_ms":  duration.Milliseconds(),
						"status":      resp.StatusCode,
						"payload":     payload,
					}),
				})
				break
			}
		}
	}
	return issues
}

func (r *Runner) configuredErrorSQLPayloads() []string {
	custom := normalizeSQLPayloads(r.cfg.SQLPayloads)
	if len(custom) == 0 {
		return []string{"'"}
	}
	out := []string{}
	for _, payload := range custom {
		if looksLikeTimeSQLPayload(payload) {
			continue
		}
		out = append(out, payload)
	}
	if len(out) == 0 {
		return []string{"'"}
	}
	return out
}

func (r *Runner) configuredTimeSQLPayloads(delaySeconds int) []string {
	custom := normalizeSQLPayloads(r.cfg.SQLPayloads)
	out := []string{}
	for _, payload := range custom {
		if !looksLikeTimeSQLPayload(payload) {
			continue
		}
		out = append(
			out,
			strings.ReplaceAll(payload, "{{delay}}", strconv.Itoa(delaySeconds)),
		)
	}
	if len(out) > 0 {
		return out
	}
	return []string{
		fmt.Sprintf("1' OR SLEEP(%d)-- ", delaySeconds),
		fmt.Sprintf("1';SELECT pg_sleep(%d)--", delaySeconds),
		fmt.Sprintf("1';WAITFOR DELAY '0:0:%d'--", delaySeconds),
	}
}

func normalizeSQLPayloads(values []string) []string {
	seen := map[string]struct{}{}
	out := []string{}
	for _, raw := range values {
		trimmed := strings.TrimSpace(strings.ReplaceAll(raw, "\uFEFF", ""))
		if trimmed == "" {
			continue
		}
		if _, ok := seen[trimmed]; ok {
			continue
		}
		seen[trimmed] = struct{}{}
		out = append(out, trimmed)
	}
	return out
}

func looksLikeTimeSQLPayload(payload string) bool {
	lower := strings.ToLower(payload)
	return strings.Contains(payload, "{{delay}}") ||
		strings.Contains(lower, "sleep(") ||
		strings.Contains(lower, "pg_sleep(") ||
		strings.Contains(lower, "waitfor delay")
}

func (r *Runner) checkOpenRedirect(targets []target) []models.Issue {
	issues := []models.Issue{}
	payload := "https://example.org/lenswebaudit-open-redirect"
	for _, t := range targets {
		if !r.allowRequest() {
			break
		}
		if !looksLikeRedirectParam(t.Param) {
			continue
		}
		resp, requestURL, err := r.submitTarget(t, payload)
		if err != nil {
			continue
		}
		finalURL, err := url.Parse(resp.URL)
		if err == nil && strings.EqualFold(finalURL.Hostname(), "example.org") {
			issues = append(issues, models.Issue{
				Code:           "ACTIVE_OPEN_REDIRECT",
				Title:          "Возможен open redirect",
				Severity:       models.SeverityMedium,
				Phase:          "active",
				Description:    "После передачи внешнего URL приложение перенаправляет на сторонний домен.",
				Recommendation: "Ограничьте редиректы списком доверенных путей/доменов и валидируйте параметры next/redirect/url.",
				Evidence:       targetEvidence(t, requestURL, map[string]any{"final_url": resp.URL}),
			})
		}
	}
	return issues
}

func (r *Runner) checkTraversal(targets []target) []models.Issue {
	issues := []models.Issue{}
	payload := "../../../../../etc/passwd"
	indicators := []string{"root:x:0:0:", "/bin/bash", "/bin/sh"}
	for _, t := range targets {
		if !r.allowRequest() {
			break
		}
		if !looksLikeFileParam(t.Param) {
			continue
		}
		resp, requestURL, err := r.submitTarget(t, payload)
		if err != nil {
			continue
		}
		body := strings.ToLower(string(resp.Content))
		for _, indicator := range indicators {
			if strings.Contains(body, strings.ToLower(indicator)) {
				issues = append(issues, models.Issue{
					Code:           "ACTIVE_PATH_TRAVERSAL",
					Title:          "Возможна path traversal / LFI",
					Severity:       models.SeverityHigh,
					Phase:          "active",
					Description:    "Ответ содержит признаки чтения локального системного файла после передачи traversal-последовательности.",
					Recommendation: "Ограничьте доступ к файловой системе, валидируйте имена файлов и используйте allowlist для доступных ресурсов.",
					Evidence:       targetEvidence(t, requestURL, nil),
				})
				break
			}
		}
	}
	return issues
}

func (r *Runner) checkMultipartUploads(targets []target) []models.Issue {
	issues := []models.Issue{}
	tested := 0
	for _, t := range targets {
		if !r.allowRequest() {
			break
		}
		if !t.IsFile || t.Encoding != "multipart" {
			continue
		}
		if tested >= 4 {
			break
		}
		tested++

		for _, payload := range suspiciousUploadPayloads() {
			resp, requestURL, err := r.submitMultipartFileTarget(t, payload)
			if err != nil {
				continue
			}
			if uploadLooksAccepted(resp, payload) {
				issues = append(issues, models.Issue{
					Code:           "ACTIVE_SUSPICIOUS_FILE_UPLOAD",
					Title:          "Возможна загрузка потенциально опасного файла",
					Severity:       models.SeverityHigh,
					Phase:          "active",
					Description:    "Сервер принял multipart-upload с потенциально опасным расширением файла.",
					Recommendation: "Проверьте валидацию расширений, MIME type, хранение файлов вне web-root и принудительное безопасное переименование.",
					Evidence: targetEvidence(t, requestURL, map[string]any{
						"filename":  payload.Filename,
						"status":    resp.StatusCode,
						"final_url": resp.URL,
					}),
				})
				break
			}
		}
	}
	return issues
}

func collectTargets(
	pages []models.PageInfo,
	forms []models.FormInfo,
	apiOperations []models.APIOperation,
	maxParams int,
	maxForms int,
) []target {
	targets := []target{}
	seen := map[string]struct{}{}

	pageBudget := maxInt(maxParams, 8)
	for _, p := range pages {
		if len(targets) >= pageBudget && maxParams > 0 {
			break
		}
		pu, err := url.Parse(p.URL)
		if err != nil || pu.RawQuery == "" {
			continue
		}
		defaults := map[string]any{}
		for key, values := range pu.Query() {
			if len(values) > 0 {
				defaults[key] = values[0]
			}
		}
		for key := range pu.Query() {
			addTarget(&targets, seen, target{
				URL:           p.URL,
				Param:         key,
				Source:        "page",
				Method:        http.MethodGet,
				Encoding:      "query",
				DefaultValues: cloneValues(defaults),
			})
		}
	}

	formBudget := maxInt(maxForms, 6)
	formCount := 0
	for _, f := range forms {
		if formCount >= formBudget {
			break
		}
		method := strings.ToUpper(strings.TrimSpace(f.Method))
		if method == "" {
			method = http.MethodGet
		}
		targetURL := strings.TrimSpace(f.Action)
		if targetURL == "" {
			targetURL = f.PageURL
		}

		textDefaults := map[string]any{}
		fileFields := []string{}
		for _, input := range f.Inputs {
			name := strings.TrimSpace(input.Name)
			if name == "" {
				continue
			}
			if strings.EqualFold(input.Type, "file") {
				fileFields = append(fileFields, name)
				continue
			}
			textDefaults[name] = defaultValueForInput(name, input.Type)
		}

		encoding := "query"
		if method != http.MethodGet {
			if len(fileFields) > 0 {
				encoding = "multipart"
			} else {
				encoding = "form"
			}
		}

		for _, input := range f.Inputs {
			name := strings.TrimSpace(input.Name)
			if name == "" {
				continue
			}
			isFile := strings.EqualFold(input.Type, "file")
			addTarget(&targets, seen, target{
				URL:           targetURL,
				Param:         name,
				Source:        "form",
				Method:        method,
				Encoding:      encoding,
				IsFile:        isFile,
				DefaultValues: cloneValues(textDefaults),
				FileFields:    append([]string(nil), fileFields...),
			})
			formCount++
			if formCount >= formBudget {
				break
			}
		}
	}

	apiBudget := maxInt(maxParams*2, 24)
	apiCount := 0
	for _, op := range apiOperations {
		if apiCount >= apiBudget {
			break
		}
		safeURL := sanitizeOperationURL(op.URL)
		queryDefaults := map[string]any{}
		jsonDefaults := map[string]any{}
		formDefaults := map[string]any{}
		multipartDefaults := map[string]any{}
		fileFields := []string{}

		for _, param := range op.Params {
			switch strings.ToLower(param.In) {
			case "query":
				queryDefaults[param.Name] = defaultValueForParam(param)
			case "body":
				jsonDefaults[param.Name] = defaultValueForParam(param)
			case "form", "formdata":
				formDefaults[param.Name] = defaultValueForParam(param)
			case "multipart":
				if param.IsFile {
					fileFields = append(fileFields, param.Name)
				} else {
					multipartDefaults[param.Name] = defaultValueForParam(param)
				}
			}
		}

		for _, param := range op.Params {
			encoding := encodingForParam(op, param)
			addTarget(&targets, seen, target{
				URL:           safeURL,
				Param:         param.Name,
				Source:        "openapi",
				Method:        strings.ToUpper(strings.TrimSpace(op.Method)),
				Encoding:      encoding,
				IsFile:        param.IsFile,
				DefaultValues: defaultsForEncoding(encoding, queryDefaults, jsonDefaults, formDefaults, multipartDefaults),
				FileFields:    append([]string(nil), fileFields...),
			})
			apiCount++
			if apiCount >= apiBudget {
				break
			}
		}
	}

	return targets
}

func filterTargets(items []target, filesOnly bool) []target {
	out := []target{}
	for _, item := range items {
		if filesOnly && item.IsFile {
			out = append(out, item)
			continue
		}
		if !filesOnly && !item.IsFile {
			out = append(out, item)
		}
	}
	return out
}

func sanitizeOperationURL(rawURL string) string {
	return pathParamPattern.ReplaceAllString(rawURL, "1")
}

func encodingForParam(op models.APIOperation, param models.APIParameter) string {
	switch strings.ToLower(param.In) {
	case "query":
		return "query"
	case "body":
		return "json"
	case "form", "formdata":
		return "form"
	case "multipart":
		return "multipart"
	}
	for _, contentType := range op.ContentTypes {
		lower := strings.ToLower(contentType)
		switch {
		case strings.Contains(lower, "multipart/form-data"):
			return "multipart"
		case strings.Contains(lower, "application/x-www-form-urlencoded"):
			return "form"
		case strings.Contains(lower, "application/json"):
			return "json"
		}
	}
	if strings.EqualFold(op.Method, http.MethodGet) {
		return "query"
	}
	return "json"
}

func defaultsForEncoding(
	encoding string,
	query map[string]any,
	jsonBody map[string]any,
	form map[string]any,
	multipartValues map[string]any,
) map[string]any {
	switch encoding {
	case "query":
		return cloneValues(query)
	case "json":
		return cloneValues(jsonBody)
	case "form":
		return cloneValues(form)
	case "multipart":
		return cloneValues(multipartValues)
	default:
		return map[string]any{}
	}
}

func addTarget(out *[]target, seen map[string]struct{}, item target) {
	if strings.TrimSpace(item.URL) == "" || strings.TrimSpace(item.Param) == "" {
		return
	}
	if strings.TrimSpace(item.Method) == "" {
		item.Method = http.MethodGet
	}
	key := strings.Join([]string{
		item.URL,
		item.Param,
		item.Source,
		item.Method,
		item.Encoding,
		boolString(item.IsFile),
	}, "|")
	if _, ok := seen[key]; ok {
		return
	}
	seen[key] = struct{}{}
	*out = append(*out, item)
}

func defaultValueForInput(name string, inputType string) any {
	lowerType := strings.ToLower(strings.TrimSpace(inputType))
	switch lowerType {
	case "email":
		return "test@example.com"
	case "number", "range":
		return 1
	case "checkbox":
		return "on"
	default:
		return defaultValueByName(name)
	}
}

func defaultValueForParam(param models.APIParameter) any {
	switch strings.ToLower(strings.TrimSpace(param.Type)) {
	case "integer", "number":
		return 1
	case "boolean":
		return true
	default:
		return defaultValueByName(param.Name)
	}
}

func defaultValueByName(name string) any {
	lower := strings.ToLower(strings.TrimSpace(name))
	switch {
	case strings.Contains(lower, "email"):
		return "test@example.com"
	case strings.Contains(lower, "redirect"), strings.Contains(lower, "url"), strings.Contains(lower, "callback"):
		return "https://example.org/"
	case strings.Contains(lower, "id"), strings.Contains(lower, "count"), strings.Contains(lower, "page"), strings.Contains(lower, "limit"):
		return 1
	case strings.Contains(lower, "enabled"), strings.Contains(lower, "active"), strings.Contains(lower, "debug"):
		return true
	default:
		return "lenswebaudit"
	}
}

func cloneValues(input map[string]any) map[string]any {
	if len(input) == 0 {
		return map[string]any{}
	}
	out := make(map[string]any, len(input))
	for key, value := range input {
		out[key] = value
	}
	return out
}

func looksLikeRedirectParam(name string) bool {
	lower := strings.ToLower(strings.TrimSpace(name))
	for _, token := range []string{"next", "url", "redirect", "return", "target", "dest", "continue", "callback"} {
		if lower == token || strings.Contains(lower, token) {
			return true
		}
	}
	return false
}

func looksLikeFileParam(name string) bool {
	lower := strings.ToLower(strings.TrimSpace(name))
	for _, token := range []string{"file", "path", "page", "template", "download", "dir", "folder", "document", "include"} {
		if lower == token || strings.Contains(lower, token) {
			return true
		}
	}
	return false
}

func looksLikeInjectionCandidate(name string) bool {
	return strings.TrimSpace(name) != ""
}

func mergePathCandidates(configured []string, discovered []string) []string {
	seen := map[string]struct{}{}
	out := make([]string, 0, len(configured)+len(discovered))
	for _, item := range append(configured, discovered...) {
		item = strings.TrimSpace(item)
		if item == "" {
			continue
		}
		if _, ok := seen[item]; ok {
			continue
		}
		seen[item] = struct{}{}
		out = append(out, item)
	}
	return out
}

func resolvePathCandidate(baseURL string, candidate string) (string, string, error) {
	candidate = strings.TrimSpace(candidate)
	if candidate == "" {
		return "", "", io.EOF
	}
	if strings.Contains(candidate, "://") {
		u, err := url.Parse(candidate)
		if err != nil {
			return "", "", err
		}
		label := u.Path
		if label == "" {
			label = candidate
		}
		return candidate, label, nil
	}
	if !strings.HasPrefix(candidate, "/") {
		candidate = "/" + candidate
	}
	bu, err := url.Parse(baseURL)
	if err != nil {
		return "", "", err
	}
	target := bu.ResolveReference(&url.URL{Path: candidate}).String()
	return target, candidate, nil
}

func suspiciousUploadPayloads() []uploadPayload {
	return []uploadPayload{
		{
			Filename:    "lenswebaudit-test.php",
			ContentType: "application/octet-stream",
			Content:     []byte("<?php echo 'lenswebaudit'; ?>"),
		},
		{
			Filename:    "lenswebaudit-test.html",
			ContentType: "text/html",
			Content:     []byte("<html><body>lenswebaudit</body></html>"),
		},
		{
			Filename:    "lenswebaudit-test.svg",
			ContentType: "image/svg+xml",
			Content:     []byte(`<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>`),
		},
	}
}

func uploadLooksAccepted(resp *httpclient.ResponseLite, payload uploadPayload) bool {
	if resp == nil {
		return false
	}
	success := resp.StatusCode == http.StatusOK ||
		resp.StatusCode == http.StatusCreated ||
		resp.StatusCode == http.StatusAccepted ||
		resp.StatusCode == http.StatusNoContent ||
		resp.StatusCode == http.StatusMovedPermanently ||
		resp.StatusCode == http.StatusFound ||
		resp.StatusCode == http.StatusSeeOther
	if !success {
		return false
	}
	body := strings.ToLower(string(resp.Content))
	lowerFile := strings.ToLower(payload.Filename)
	location := strings.ToLower(resp.Header.Get("Location"))
	finalURL := strings.ToLower(resp.URL)
	return strings.Contains(body, lowerFile) ||
		strings.Contains(location, lowerFile) ||
		strings.Contains(finalURL, lowerFile) ||
		(resp.StatusCode == http.StatusCreated || resp.StatusCode == http.StatusAccepted)
}

func targetEvidence(t target, requestURL string, extra map[string]any) map[string]any {
	out := map[string]any{
		"url":      requestURL,
		"param":    t.Param,
		"source":   t.Source,
		"method":   t.Method,
		"encoding": t.Encoding,
	}
	if t.IsFile {
		out["is_file"] = true
	}
	for key, value := range extra {
		out[key] = value
	}
	return out
}

func (r *Runner) measureTarget(t target, payload string) (*httpclient.ResponseLite, string, time.Duration, error) {
	start := time.Now()
	resp, requestURL, err := r.submitTarget(t, payload)
	return resp, requestURL, time.Since(start), err
}

func (r *Runner) submitTarget(t target, payload string) (*httpclient.ResponseLite, string, error) {
	switch t.Encoding {
	case "form":
		values := url.Values{}
		for key, value := range t.DefaultValues {
			values.Set(key, stringifyValue(value))
		}
		values.Set(t.Param, payload)
		headers := http.Header{}
		headers.Set("Content-Type", "application/x-www-form-urlencoded")
		resp, err := r.do(t.Method, t.URL, strings.NewReader(values.Encode()), headers)
		return resp, t.URL, err
	case "json":
		body := cloneValues(t.DefaultValues)
		body[t.Param] = payload
		data, err := json.Marshal(body)
		if err != nil {
			return nil, t.URL, err
		}
		headers := http.Header{}
		headers.Set("Content-Type", "application/json")
		resp, err := r.do(t.Method, t.URL, bytes.NewReader(data), headers)
		return resp, t.URL, err
	case "multipart":
		return r.submitMultipartTextTarget(t, payload)
	default:
		requestURL := setQueryParam(t.URL, t.DefaultValues, t.Param, payload)
		resp, err := r.do(t.Method, requestURL, nil, nil)
		return resp, requestURL, err
	}
}

func (r *Runner) submitMultipartTextTarget(t target, payload string) (*httpclient.ResponseLite, string, error) {
	var body bytes.Buffer
	writer := multipart.NewWriter(&body)
	for key, value := range t.DefaultValues {
		if key == t.Param {
			continue
		}
		_ = writer.WriteField(key, stringifyValue(value))
	}
	_ = writer.WriteField(t.Param, payload)
	for _, fileField := range t.FileFields {
		if fileField == t.Param {
			continue
		}
		part, err := writer.CreateFormFile(fileField, "lenswebaudit-placeholder.txt")
		if err == nil {
			_, _ = part.Write([]byte("lenswebaudit"))
		}
	}
	_ = writer.Close()
	headers := http.Header{}
	headers.Set("Content-Type", writer.FormDataContentType())
	resp, err := r.do(t.Method, t.URL, &body, headers)
	return resp, t.URL, err
}

func (r *Runner) submitMultipartFileTarget(t target, payload uploadPayload) (*httpclient.ResponseLite, string, error) {
	var body bytes.Buffer
	writer := multipart.NewWriter(&body)
	for key, value := range t.DefaultValues {
		_ = writer.WriteField(key, stringifyValue(value))
	}
	for _, fileField := range t.FileFields {
		filename := "lenswebaudit-placeholder.txt"
		contentType := "text/plain"
		content := []byte("lenswebaudit")
		if fileField == t.Param {
			filename = payload.Filename
			contentType = payload.ContentType
			content = payload.Content
		}
		partHeaders := textprotoHeader(contentType, fileField, filename)
		part, err := writer.CreatePart(partHeaders)
		if err != nil {
			continue
		}
		_, _ = part.Write(content)
	}
	_ = writer.Close()
	headers := http.Header{}
	headers.Set("Content-Type", writer.FormDataContentType())
	resp, err := r.do(t.Method, t.URL, &body, headers)
	return resp, t.URL, err
}

func textprotoHeader(contentType string, fieldName string, filename string) textproto.MIMEHeader {
	header := make(textproto.MIMEHeader)
	header.Set("Content-Disposition", fmt.Sprintf(`form-data; name="%s"; filename="%s"`, escapeQuotes(fieldName), escapeQuotes(filename)))
	if strings.TrimSpace(contentType) == "" {
		contentType = "application/octet-stream"
	}
	header.Set("Content-Type", contentType)
	return header
}

func escapeQuotes(value string) string {
	return strings.ReplaceAll(value, `"`, `\"`)
}

func setQueryParam(rawURL string, defaults map[string]any, key string, val string) string {
	u, err := url.Parse(rawURL)
	if err != nil {
		return rawURL
	}
	q := u.Query()
	for name, value := range defaults {
		q.Set(name, stringifyValue(value))
	}
	q.Set(key, val)
	u.RawQuery = q.Encode()
	return u.String()
}

func stringifyValue(value any) string {
	switch typed := value.(type) {
	case string:
		return typed
	case int:
		return fmt.Sprintf("%d", typed)
	case int64:
		return fmt.Sprintf("%d", typed)
	case float64:
		return fmt.Sprintf("%v", typed)
	case bool:
		if typed {
			return "true"
		}
		return "false"
	default:
		return "lenswebaudit"
	}
}

func (r *Runner) clientTimeoutSeconds() int {
	return maxInt(4, r.timeoutSec)
}

func (r *Runner) allowRequest() bool {
	if r.ctx != nil && r.ctx.Err() != nil {
		return false
	}
	if r.cfg.MaxRequests <= 0 {
		return true
	}
	return r.requests < r.cfg.MaxRequests
}

func (r *Runner) afterRequest() {
	r.requests++
	if r.ctx != nil && r.ctx.Err() != nil {
		return
	}
	if r.cfg.RateLimitMs <= 0 {
		return
	}
	delay := time.Duration(r.cfg.RateLimitMs) * time.Millisecond
	now := time.Now()
	if !r.lastSleep.IsZero() {
		target := r.lastSleep.Add(delay)
		if now.Before(target) {
			time.Sleep(target.Sub(now))
			now = time.Now()
		}
	}
	r.lastSleep = now
}

func (r *Runner) get(url string) (*httpclient.ResponseLite, error) {
	resp, err := r.client.GetWithContext(r.ctx, url)
	r.afterRequest()
	return resp, err
}

func (r *Runner) do(
	method string,
	url string,
	body io.Reader,
	headers http.Header,
) (*httpclient.ResponseLite, error) {
	if strings.TrimSpace(method) == "" {
		method = http.MethodGet
	}
	resp, err := r.client.DoWithHeadersWithContext(r.ctx, method, url, body, headers)
	r.afterRequest()
	return resp, err
}

func boolString(value bool) string {
	if value {
		return "1"
	}
	return "0"
}

func minInt(a, b int) int {
	if a < b {
		return a
	}
	return b
}

func maxInt(a, b int) int {
	if a > b {
		return a
	}
	return b
}

func clampInt(value int, minValue int, maxValue int) int {
	if value < minValue {
		return minValue
	}
	if value > maxValue {
		return maxValue
	}
	return value
}
