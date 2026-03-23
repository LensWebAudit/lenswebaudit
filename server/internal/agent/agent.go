package agent

import (
	"context"
	"strings"
	"time"

	"lenswebaudit/internal/active"
	"lenswebaudit/internal/models"
	"lenswebaudit/internal/scanner"
)

type ProgressEvent struct {
	Step   string `json:"step"`
	Status string `json:"status"`
	Detail string `json:"detail,omitempty"`
}

type ProgressFunc func(ProgressEvent)

func Run(ctx context.Context, inputURL string, cfg models.ScanConfig, progress ProgressFunc) models.ScanResult {
	steps := []models.AgentStep{
		{Name: "passive-scan", Status: "pending"},
		{Name: "active-scan", Status: "pending"},
	}
	emit(progress, "plan", "initialized", "Планирование скана")
	if ctx.Err() != nil {
		return canceledResult(inputURL, cfg, steps)
	}

	stepStart(&steps, "passive-scan")
	emit(progress, "passive-scan", "running", "Проверка TLS, headers, crawl, файлы")
	res := scanner.Scan(ctx, inputURL, cfg)
	tagIssues(res.Issues, "passive")
	stepEnd(&steps, "passive-scan", "completed")
	emit(progress, "passive-scan", "completed", "Пассивные проверки завершены")
	if ctx.Err() != nil {
		return canceledResult(inputURL, cfg, steps)
	}

	if cfg.Active.Enabled && canActive(res) {
		stepStart(&steps, "active-scan")
		emit(progress, "active-scan", "running", "Методы, пути, XSS/SQLi эвристики")
		activeIssues := active.Run(ctx, res.FinalURL, res.Pages, res.Forms, res.DiscoveredPaths, res.APIOperations, cfg)
		tagIssues(activeIssues, "active")
		res.Issues = append(res.Issues, activeIssues...)
		stepEnd(&steps, "active-scan", "completed")
		emit(progress, "active-scan", "completed", "Активные проверки завершены")
	} else {
		stepEnd(&steps, "active-scan", "skipped")
		emit(progress, "active-scan", "skipped", "disabled or unavailable")
	}

	res.AgentPlan = steps
	res.EndUTC = time.Now().UTC().Truncate(time.Second).Format(time.RFC3339)
	return res
}

func canceledResult(inputURL string, cfg models.ScanConfig, steps []models.AgentStep) models.ScanResult {
	now := time.Now().UTC().Truncate(time.Second).Format(time.RFC3339)
	return models.ScanResult{
		InputURL:      inputURL,
		FinalURL:      inputURL,
		StartUTC:      now,
		EndUTC:        now,
		Config:        cfg,
		RootHeaders:   map[string]string{},
		TLS:           map[string]any{},
		Pages:         []models.PageInfo{},
		Forms:         []models.FormInfo{},
		APIOperations: []models.APIOperation{},
		Issues:        []models.Issue{},
		AgentPlan:     steps,
	}
}

func canActive(res models.ScanResult) bool {
	for _, is := range res.Issues {
		if is.Code == "BAD_URL" || is.Code == "UNREACHABLE" {
			return false
		}
	}
	return strings.TrimSpace(res.FinalURL) != ""
}

func tagIssues(issues []models.Issue, phase string) {
	for i := range issues {
		if strings.TrimSpace(issues[i].Phase) == "" {
			issues[i].Phase = phase
		}
	}
}

func stepStart(steps *[]models.AgentStep, name string) {
	for i := range *steps {
		if (*steps)[i].Name == name {
			(*steps)[i].Status = "running"
			(*steps)[i].StartedUTC = time.Now().UTC().Truncate(time.Second).Format(time.RFC3339)
			return
		}
	}
}

func stepEnd(steps *[]models.AgentStep, name string, status string) {
	for i := range *steps {
		if (*steps)[i].Name == name {
			(*steps)[i].Status = status
			(*steps)[i].EndedUTC = time.Now().UTC().Truncate(time.Second).Format(time.RFC3339)
			return
		}
	}
}

func emit(cb ProgressFunc, step string, status string, detail string) {
	if cb == nil {
		return
	}
	cb(ProgressEvent{Step: step, Status: status, Detail: detail})
}
