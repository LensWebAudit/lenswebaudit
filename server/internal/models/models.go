package models

type Severity string

const (
	SeverityHigh   Severity = "high"
	SeverityMedium Severity = "medium"
	SeverityLow    Severity = "low"
	SeverityInfo   Severity = "info"
)

type Issue struct {
	Code           string         `json:"code"`
	Title          string         `json:"title"`
	Severity       Severity       `json:"severity"`
	Phase          string         `json:"phase,omitempty"`
	Description    string         `json:"description"`
	Recommendation string         `json:"recommendation"`
	Evidence       map[string]any `json:"evidence,omitempty"`
}

type ActiveConfig struct {
	Enabled           bool     `json:"enabled"`
	MaxRequests       int      `json:"max_requests"`
	RateLimitMs       int      `json:"rate_limit_ms"`
	MaxFormTests      int      `json:"max_form_tests"`
	MaxParamTests     int      `json:"max_param_tests"`
	EnableMethodTests bool     `json:"enable_method_tests"`
	EnableXSS         bool     `json:"enable_xss"`
	EnableSQLi        bool     `json:"enable_sqli"`
	Paths             []string `json:"paths,omitempty"`
	SQLPayloads       []string `json:"sql_payloads,omitempty"`
}

type ScanConfig struct {
	MaxDepth         int          `json:"max_depth"`
	MaxPages         int          `json:"max_pages"`
	TimeoutSec       int          `json:"timeout_sec"`
	MaxResponseBytes int64        `json:"max_response_bytes"`
	UserAgent        string       `json:"user_agent"`
	ExcludePrefixes  []string     `json:"exclude_prefixes"`
	RespectRobots    bool         `json:"respect_robots"`
	VerifyTLS        bool         `json:"verify_tls"`
	MaxDirsToCheck   int          `json:"max_dirs_to_check"`
	MaxFilesToCheck  int          `json:"max_files_to_check"`
	Active           ActiveConfig `json:"active"`
}

type FormInput struct {
	Name string `json:"name"`
	Type string `json:"type"`
}

type FormInfo struct {
	PageURL string      `json:"page_url"`
	Action  string      `json:"action"`
	Method  string      `json:"method"`
	Inputs  []FormInput `json:"inputs"`
}

type APIParameter struct {
	Name     string `json:"name"`
	In       string `json:"in,omitempty"`
	Type     string `json:"type,omitempty"`
	Format   string `json:"format,omitempty"`
	Required bool   `json:"required,omitempty"`
	IsFile   bool   `json:"is_file,omitempty"`
}

type APIOperation struct {
	URL          string         `json:"url"`
	Method       string         `json:"method"`
	Source       string         `json:"source,omitempty"`
	ContentTypes []string       `json:"content_types,omitempty"`
	Params       []APIParameter `json:"params,omitempty"`
}

type PageInfo struct {
	URL         string `json:"url"`
	StatusCode  int    `json:"status_code"`
	ContentType string `json:"content_type"`
	Title       string `json:"title,omitempty"`
}

type ScanResult struct {
	InputURL        string            `json:"input_url"`
	FinalURL        string            `json:"final_url"`
	StartUTC        string            `json:"start_utc"`
	EndUTC          string            `json:"end_utc"`
	Config          ScanConfig        `json:"config"`
	RootStatusCode  int               `json:"root_status_code,omitempty"`
	RootHeaders     map[string]string `json:"root_headers,omitempty"`
	ServerBanner    string            `json:"server_banner,omitempty"`
	TLS             map[string]any    `json:"tls,omitempty"`
	Pages           []PageInfo        `json:"pages,omitempty"`
	Forms           []FormInfo        `json:"forms,omitempty"`
	DiscoveredPaths []string          `json:"discovered_paths,omitempty"`
	APIOperations   []APIOperation    `json:"api_operations,omitempty"`
	Issues          []Issue           `json:"issues,omitempty"`
	AgentPlan       []AgentStep       `json:"agent_plan,omitempty"`
}

type AgentStep struct {
	Name       string `json:"name"`
	Status     string `json:"status"`
	Detail     string `json:"detail,omitempty"`
	StartedUTC string `json:"started_utc,omitempty"`
	EndedUTC   string `json:"ended_utc,omitempty"`
}
