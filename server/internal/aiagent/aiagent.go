package aiagent

import (
	"sort"
	"strings"
	"time"

	"lenswebaudit/internal/models"
)

type Config struct {
	Context     string `json:"context"`
	MaxTopItems int    `json:"max_top_items"`
}

type PriorityItem struct {
	Category      string         `json:"category"`
	RiskScore     int            `json:"risk_score"`
	SeverityCount map[string]int `json:"severity_count"`
}

type Cluster struct {
	Category      string         `json:"category"`
	IssueCodes    []string       `json:"issue_codes"`
	SeverityCount map[string]int `json:"severity_count"`
	TTPs          []string       `json:"ttps,omitempty"`
	Actions       []string       `json:"actions,omitempty"`
	RiskScore     int            `json:"risk_score"`
}

type RoadmapItem struct {
	Priority       string   `json:"priority"`
	Title          string   `json:"title"`
	Actions        []string `json:"actions"`
	RelatedCodes   []string `json:"related_codes,omitempty"`
	RelatedBuckets []string `json:"related_categories,omitempty"`
}

type AIReport struct {
	GeneratedUTC    string         `json:"generated_utc"`
	Mode            string         `json:"mode"`
	Context         string         `json:"context,omitempty"`
	Summary         string         `json:"summary"`
	Score           int            `json:"score"`
	ProtectionLevel string         `json:"protection_level"`
	SeverityCount   map[string]int `json:"severity_count"`
	TopPriorities   []PriorityItem `json:"top_priorities,omitempty"`
	Clusters        []Cluster      `json:"clusters,omitempty"`
	Roadmap         []RoadmapItem  `json:"roadmap,omitempty"`
	Notes           []string       `json:"notes,omitempty"`
}

type issueRule struct {
	Category string
	TTPs     []string
	Priority string
	Actions  []string
}

var issueRules = map[string]issueRule{
	"NO_HTTPS": {
		Category: "Транспорт и TLS",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P0",
		Actions:  []string{"Включить HTTPS и настроить редирект 301/308 на https://"},
	},
	"TLS_CERT_EXPIRED": {
		Category: "Транспорт и TLS",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P0",
		Actions:  []string{"Перевыпустить TLS-сертификат и проверить цепочку доверия"},
	},
	"TLS_CERT_SOON_EXPIRE": {
		Category: "Транспорт и TLS",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P1",
		Actions:  []string{"Запланировать продление TLS-сертификата"},
	},
	"TLS_NOT_VERIFIED": {
		Category: "Транспорт и TLS",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P1",
		Actions:  []string{"Проверить валидность сертификата и цепочку доверия"},
	},
	"TLS_INFO_FAILED": {
		Category: "Транспорт и TLS",
		Priority: "P3",
		Actions:  []string{"Проверить доступность 443 порта и настройки TLS"},
	},
	"TLS_WEAK_SIGNATURE": {
		Category: "Транспорт и TLS",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P1",
		Actions:  []string{"Перевыпустить сертификат с современной подписью"},
	},
	"TLS_WEAK_KEY": {
		Category: "Транспорт и TLS",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P1",
		Actions:  []string{"Использовать сертификат с ключом RSA 2048+ или современной ECDSA-конфигурацией"},
	},
	"TLS_LEGACY_TLS10": {
		Category: "Транспорт и TLS",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P0",
		Actions:  []string{"Отключить TLS 1.0 и оставить только TLS 1.2+"},
	},
	"TLS_LEGACY_TLS11": {
		Category: "Транспорт и TLS",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P1",
		Actions:  []string{"Отключить TLS 1.1 и оставить только TLS 1.2+"},
	},
	"TLS_MODERN_UNAVAILABLE": {
		Category: "Транспорт и TLS",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P0",
		Actions:  []string{"Настроить поддержку TLS 1.2/1.3"},
	},
	"MISSING_HSTS": {
		Category: "HTTP Security Headers",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P1",
		Actions:  []string{"Добавить Strict-Transport-Security с достаточным max-age"},
	},
	"WEAK_HSTS": {
		Category: "HTTP Security Headers",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P2",
		Actions:  []string{"Увеличить max-age для HSTS после тестирования"},
	},
	"HSTS_NO_INCLUDE_SUBDOMAINS": {
		Category: "HTTP Security Headers",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P2",
		Actions:  []string{"Добавить includeSubDomains в HSTS, если это допустимо для инфраструктуры"},
	},
	"MISSING_CONTENT_SECURITY_POLICY": {
		Category: "HTTP Security Headers",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P1",
		Actions:  []string{"Настроить Content-Security-Policy под фронтенд"},
	},
	"WEAK_CSP": {
		Category: "HTTP Security Headers",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P1",
		Actions:  []string{"Убрать unsafe-inline/unsafe-eval и wildcard-источники из CSP"},
	},
	"MISSING_X_FRAME_OPTIONS": {
		Category: "HTTP Security Headers",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P2",
		Actions:  []string{"Добавить X-Frame-Options или frame-ancestors в CSP"},
	},
	"WEAK_X_FRAME_OPTIONS": {
		Category: "HTTP Security Headers",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P2",
		Actions:  []string{"Использовать корректное значение X-Frame-Options: DENY или SAMEORIGIN"},
	},
	"MISSING_X_CONTENT_TYPE_OPTIONS": {
		Category: "HTTP Security Headers",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P2",
		Actions:  []string{"Добавить X-Content-Type-Options: nosniff"},
	},
	"MISSING_REFERRER_POLICY": {
		Category: "HTTP Security Headers",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P3",
		Actions:  []string{"Добавить Referrer-Policy с подходящим режимом"},
	},
	"WEAK_REFERRER_POLICY": {
		Category: "HTTP Security Headers",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P2",
		Actions:  []string{"Использовать strict-origin-when-cross-origin или более строгий режим Referrer-Policy"},
	},
	"MISSING_PERMISSIONS_POLICY": {
		Category: "HTTP Security Headers",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P3",
		Actions:  []string{"Добавить Permissions-Policy для неиспользуемых возможностей"},
	},
	"COOKIE_NO_SECURE": {
		Category: "Cookie безопасность",
		TTPs:     []string{"TA0006 Credential Access", "T1557 Adversary-in-the-Middle"},
		Priority: "P1",
		Actions:  []string{"Установить Secure для cookie, передаваемых по HTTPS"},
	},
	"COOKIE_NO_HTTPONLY": {
		Category: "Cookie безопасность",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P2",
		Actions:  []string{"Установить HttpOnly для cookie сессии"},
	},
	"COOKIE_NO_SAMESITE": {
		Category: "Cookie безопасность",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P3",
		Actions:  []string{"Рассмотреть SameSite=Lax/Strict при необходимости"},
	},
	"COOKIE_PREFIX_MISUSE": {
		Category: "Cookie безопасность",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P1",
		Actions:  []string{"Исправить атрибуты cookie с префиксами __Secure- и __Host-"},
	},
	"SENSITIVE_FILE": {
		Category: "Чувствительные файлы",
		TTPs:     []string{"TA0043 Reconnaissance", "T1592 Gather Victim Host Information"},
		Priority: "P0",
		Actions:  []string{"Удалить чувствительные файлы из web-root и ограничить доступ"},
	},
	"DIR_LISTING": {
		Category: "Экспозиция директорий",
		TTPs:     []string{"TA0043 Reconnaissance", "T1592 Gather Victim Host Information"},
		Priority: "P1",
		Actions:  []string{"Отключить directory listing и ограничить доступ"},
	},
	"SERVER_BANNER": {
		Category: "Раскрытие информации",
		TTPs:     []string{"TA0043 Reconnaissance", "T1592 Gather Victim Host Information"},
		Priority: "P3",
		Actions:  []string{"Минимизировать или скрыть заголовок Server"},
	},
	"ACTIVE_TRACE_ALLOWED": {
		Category: "Активные HTTP проверки",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P1",
		Actions:  []string{"Отключить HTTP TRACE"},
	},
	"ACTIVE_RISKY_METHODS": {
		Category: "Активные HTTP проверки",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P2",
		Actions:  []string{"Проверить необходимость PUT/DELETE/CONNECT/PROPFIND и ограничить их"},
	},
	"ACTIVE_EXPOSED_PATH": {
		Category: "Активные HTTP проверки",
		TTPs:     []string{"TA0043 Reconnaissance", "T1592 Gather Victim Host Information"},
		Priority: "P1",
		Actions:  []string{"Ограничить доступ к служебным и административным путям"},
	},
	"ACTIVE_PROTECTED_PATH": {
		Category: "Активные HTTP проверки",
		TTPs:     []string{"TA0043 Reconnaissance", "T1592 Gather Victim Host Information"},
		Priority: "P3",
		Actions:  []string{"Проверить инвентаризацию и защиту служебных путей"},
	},
	"ACTIVE_REFLECTED_INPUT": {
		Category: "Инъекции и ввод",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P1",
		Actions:  []string{"Проверить экранирование пользовательского ввода и CSP"},
	},
	"ACTIVE_SQL_ERROR": {
		Category: "Инъекции и ввод",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P0",
		Actions:  []string{"Убрать SQL-ошибки наружу и перейти на параметризованные запросы"},
	},
	"ACTIVE_TIME_SQLI": {
		Category: "Инъекции и ввод",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P0",
		Actions:  []string{"Проверить time-based SQLi и перейти на параметризованные запросы"},
	},
	"ACTIVE_OPEN_REDIRECT": {
		Category: "Инъекции и ввод",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P1",
		Actions:  []string{"Валидировать параметры redirect/next/url и разрешать только доверенные пути"},
	},
	"ACTIVE_PATH_TRAVERSAL": {
		Category: "Инъекции и ввод",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P0",
		Actions:  []string{"Использовать allowlist для файлов и исключить traversal/LFI"},
	},
	"ACTIVE_SUSPICIOUS_FILE_UPLOAD": {
		Category: "Загрузка файлов",
		TTPs:     []string{"TA0001 Initial Access", "T1190 Exploit Public-Facing Application"},
		Priority: "P0",
		Actions:  []string{"Ограничить upload опасных расширений и хранить файлы вне web-root"},
	},
	"UNREACHABLE": {
		Category: "Доступность и ввод",
		Priority: "P0",
		Actions:  []string{"Проверить URL, доступность ресурса и сетевое соединение"},
	},
	"BAD_URL": {
		Category: "Доступность и ввод",
		Priority: "P0",
		Actions:  []string{"Проверить формат URL"},
	},
}

func Generate(res models.ScanResult, cfg Config) AIReport {
	notes := []string{"LensAI локально агрегирует findings и evidence, помогает с приоритизацией и не заменяет полноценный ручной аудит."}
	if cfg.MaxTopItems <= 0 {
		cfg.MaxTopItems = 3
	}

	sevCount := countSeverity(res.Issues)
	score, level := scoreFromIssues(res.Issues)
	clusters := buildClusters(res.Issues)
	top := topPriorities(clusters, cfg.MaxTopItems)
	roadmap := buildRoadmap(res.Issues)
	summary := buildSummary(res.Issues, sevCount)

	return AIReport{
		GeneratedUTC:    time.Now().UTC().Truncate(time.Second).Format(time.RFC3339),
		Mode:            "local",
		Context:         strings.TrimSpace(cfg.Context),
		Summary:         summary,
		Score:           score,
		ProtectionLevel: level,
		SeverityCount:   sevCount,
		TopPriorities:   top,
		Clusters:        clusters,
		Roadmap:         roadmap,
		Notes:           notes,
	}
}

func countSeverity(issues []models.Issue) map[string]int {
	out := map[string]int{
		string(models.SeverityHigh):   0,
		string(models.SeverityMedium): 0,
		string(models.SeverityLow):    0,
		string(models.SeverityInfo):   0,
	}
	for _, is := range issues {
		out[string(is.Severity)]++
	}
	return out
}

func scoreFromIssues(issues []models.Issue) (int, string) {
	score := 100
	for _, i := range issues {
		switch i.Severity {
		case models.SeverityHigh:
			score -= 20
		case models.SeverityMedium:
			score -= 10
		case models.SeverityLow:
			score -= 5
		default:
			score -= 1
		}
	}
	if score < 0 {
		score = 0
	}
	if score > 100 {
		score = 100
	}
	level := "низкий"
	if score >= 85 {
		level = "высокий"
	} else if score >= 60 {
		level = "средний"
	}
	return score, level
}

type clusterBuilder struct {
	category      string
	issueCodes    map[string]struct{}
	severityCount map[string]int
	ttps          map[string]struct{}
	actions       map[string]struct{}
	riskScore     int
}

func buildClusters(issues []models.Issue) []Cluster {
	byCategory := map[string]*clusterBuilder{}
	for _, is := range issues {
		rule := ruleFor(is.Code)
		category := rule.Category
		if category == "" {
			category = "Общее"
		}
		cb := byCategory[category]
		if cb == nil {
			cb = &clusterBuilder{
				category:      category,
				issueCodes:    map[string]struct{}{},
				severityCount: map[string]int{},
				ttps:          map[string]struct{}{},
				actions:       map[string]struct{}{},
			}
			byCategory[category] = cb
		}
		cb.issueCodes[is.Code] = struct{}{}
		cb.severityCount[string(is.Severity)]++
		cb.riskScore += severityWeight(is.Severity)
		for _, ttp := range rule.TTPs {
			cb.ttps[ttp] = struct{}{}
		}
		if strings.TrimSpace(is.Recommendation) != "" {
			cb.actions[is.Recommendation] = struct{}{}
		}
		for _, act := range rule.Actions {
			if strings.TrimSpace(act) != "" {
				cb.actions[act] = struct{}{}
			}
		}
	}

	clusters := make([]Cluster, 0, len(byCategory))
	for _, cb := range byCategory {
		clusters = append(clusters, Cluster{
			Category:      cb.category,
			IssueCodes:    mapKeys(cb.issueCodes),
			SeverityCount: cb.severityCount,
			TTPs:          mapKeys(cb.ttps),
			Actions:       mapKeys(cb.actions),
			RiskScore:     cb.riskScore,
		})
	}

	sort.Slice(clusters, func(i, j int) bool {
		if clusters[i].RiskScore != clusters[j].RiskScore {
			return clusters[i].RiskScore > clusters[j].RiskScore
		}
		return clusters[i].Category < clusters[j].Category
	})
	return clusters
}

func topPriorities(clusters []Cluster, limit int) []PriorityItem {
	if len(clusters) == 0 || limit <= 0 {
		return nil
	}
	if limit > len(clusters) {
		limit = len(clusters)
	}
	out := make([]PriorityItem, 0, limit)
	for i := 0; i < limit; i++ {
		c := clusters[i]
		out = append(out, PriorityItem{
			Category:      c.Category,
			RiskScore:     c.RiskScore,
			SeverityCount: c.SeverityCount,
		})
	}
	return out
}

func buildRoadmap(issues []models.Issue) []RoadmapItem {
	buckets := map[string]*roadmapBucket{}
	for _, is := range issues {
		rule := ruleFor(is.Code)
		priority := rule.Priority
		if strings.TrimSpace(priority) == "" {
			priority = priorityFromSeverity(is.Severity)
		}
		b := buckets[priority]
		if b == nil {
			b = &roadmapBucket{
				priority:   priority,
				actions:    map[string]struct{}{},
				codes:      map[string]struct{}{},
				categories: map[string]struct{}{},
			}
			buckets[priority] = b
		}
		b.codes[is.Code] = struct{}{}
		if strings.TrimSpace(rule.Category) != "" {
			b.categories[rule.Category] = struct{}{}
		}
		if strings.TrimSpace(is.Recommendation) != "" {
			b.actions[is.Recommendation] = struct{}{}
		}
		for _, act := range rule.Actions {
			if strings.TrimSpace(act) != "" {
				b.actions[act] = struct{}{}
			}
		}
	}

	ordered := []string{"P0", "P1", "P2", "P3"}
	items := []RoadmapItem{}
	for _, p := range ordered {
		b := buckets[p]
		if b == nil {
			continue
		}
		title := roadmapTitle(p)
		items = append(items, RoadmapItem{
			Priority:       p,
			Title:          title,
			Actions:        mapKeys(b.actions),
			RelatedCodes:   mapKeys(b.codes),
			RelatedBuckets: mapKeys(b.categories),
		})
	}
	return items
}

type roadmapBucket struct {
	priority   string
	actions    map[string]struct{}
	codes      map[string]struct{}
	categories map[string]struct{}
}

func roadmapTitle(priority string) string {
	switch priority {
	case "P0":
		return "Срочно (0–3 дня)"
	case "P1":
		return "Короткий срок (1–2 недели)"
	case "P2":
		return "Средний срок (1–2 месяца)"
	default:
		return "Фоновое улучшение"
	}
}

func priorityFromSeverity(s models.Severity) string {
	switch s {
	case models.SeverityHigh:
		return "P0"
	case models.SeverityMedium:
		return "P1"
	case models.SeverityLow:
		return "P2"
	default:
		return "P3"
	}
}

func severityWeight(s models.Severity) int {
	switch s {
	case models.SeverityHigh:
		return 4
	case models.SeverityMedium:
		return 2
	case models.SeverityLow:
		return 1
	default:
		return 0
	}
}

func buildSummary(issues []models.Issue, sevCount map[string]int) string {
	total := len(issues)
	if total == 0 {
		return "Проблем не обнаружено в рамках автоматизированных проверок."
	}
	return strings.TrimSpace(
		"Найдено проблем: " + itoa(total) +
			" (high=" + itoa(sevCount[string(models.SeverityHigh)]) +
			", medium=" + itoa(sevCount[string(models.SeverityMedium)]) +
			", low=" + itoa(sevCount[string(models.SeverityLow)]) +
			", info=" + itoa(sevCount[string(models.SeverityInfo)]) + ").")
}

func ruleFor(code string) issueRule {
	if rule, ok := issueRules[code]; ok {
		return rule
	}
	return issueRule{}
}

func mapKeys(m map[string]struct{}) []string {
	out := make([]string, 0, len(m))
	for k := range m {
		out = append(out, k)
	}
	sort.Strings(out)
	return out
}

func itoa(v int) string {
	if v == 0 {
		return "0"
	}
	neg := false
	if v < 0 {
		neg = true
		v = -v
	}
	var buf [20]byte
	i := len(buf)
	for v > 0 {
		i--
		buf[i] = byte('0' + v%10)
		v /= 10
	}
	if neg {
		i--
		buf[i] = '-'
	}
	return string(buf[i:])
}
