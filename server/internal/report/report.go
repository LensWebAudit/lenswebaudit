package report

import (
	"bytes"
	"encoding/json"
	"fmt"
	"html"
	"sort"
	"strings"

	"lenswebaudit/internal/models"
)

func severityRank(s models.Severity) int {
	switch s {
	case models.SeverityHigh:
		return 0
	case models.SeverityMedium:
		return 1
	case models.SeverityLow:
		return 2
	default:
		return 3
	}
}

func sortIssues(issues []models.Issue) []models.Issue {
	out := make([]models.Issue, len(issues))
	copy(out, issues)
	sort.Slice(out, func(i, j int) bool {
		ri := severityRank(out[i].Severity)
		rj := severityRank(out[j].Severity)
		if ri != rj {
			return ri < rj
		}
		return out[i].Title < out[j].Title
	})
	return out
}

func Score(issues []models.Issue) (int, string) {
	s := 100
	for _, i := range issues {
		switch i.Severity {
		case models.SeverityHigh:
			s -= 20
		case models.SeverityMedium:
			s -= 10
		case models.SeverityLow:
			s -= 5
		default:
			s -= 1
		}
	}
	if s < 0 {
		s = 0
	}
	if s > 100 {
		s = 100
	}
	lvl := "низкий"
	if s >= 85 {
		lvl = "высокий"
	} else if s >= 60 {
		lvl = "средний"
	}
	return s, lvl
}

func RenderText(r models.ScanResult) string {
	passive, activeIssues, other := splitIssues(r.Issues)
	issues := sortIssues(r.Issues)
	s, lvl := Score(issues)

	var b strings.Builder
	b.WriteString("=== LensWebAudit (Go, прототип) ===\n")
	b.WriteString(fmt.Sprintf("URL (ввод):        %s\n", r.InputURL))
	b.WriteString(fmt.Sprintf("URL (итог):        %s\n", r.FinalURL))
	b.WriteString(fmt.Sprintf("Дата/время (UTC):  %s -> %s\n", r.StartUTC, r.EndUTC))
	if r.RootStatusCode > 0 {
		b.WriteString(fmt.Sprintf("Корневой ответ:    HTTP %d\n", r.RootStatusCode))
	}
	if strings.TrimSpace(r.ServerBanner) != "" {
		b.WriteString(fmt.Sprintf("Server:            %s\n", r.ServerBanner))
	}
	b.WriteString(fmt.Sprintf("Оценка:            %d/100 (уровень защищённости: %s)\n\n", s, lvl))

	if len(r.RootHeaders) > 0 {
		headersJSON, _ := json.Marshal(r.RootHeaders)
		b.WriteString("Корневые заголовки:\n")
		b.WriteString("  " + string(headersJSON) + "\n\n")
	}

	if len(r.TLS) > 0 {
		b.WriteString("TLS/сертификат:\n")
		if na, ok := r.TLS["notAfter"]; ok {
			b.WriteString(fmt.Sprintf("  notAfter: %v\n", na))
		}
		b.WriteString("\n")
	}

	b.WriteString(fmt.Sprintf("Страниц обработано: %d\n", len(r.Pages)))
	b.WriteString(fmt.Sprintf("Форм найдено:       %d\n", len(r.Forms)))
	b.WriteString(fmt.Sprintf("Путей найдено:      %d\n", len(r.DiscoveredPaths)))
	b.WriteString(fmt.Sprintf("API-операций:       %d\n\n", len(r.APIOperations)))

	if len(issues) == 0 {
		b.WriteString("Проблем не обнаружено (в рамках базовых проверок).\n")
	} else {
		renderSection := func(title string, items []models.Issue) {
			if len(items) == 0 {
				return
			}
			b.WriteString(title + ":\n\n")
			for i, is := range items {
				b.WriteString(fmt.Sprintf("%d. [%s] %s\n", i+1, is.Severity, is.Title))
				b.WriteString("   Описание: " + is.Description + "\n")
				b.WriteString("   Рекомендации: " + is.Recommendation + "\n")
				if is.Evidence != nil && len(is.Evidence) > 0 {
					ev, _ := json.Marshal(is.Evidence)
					b.WriteString("   Доказательство: " + string(ev) + "\n")
				}
				b.WriteString("\n")
			}
		}

		renderSection("Пассивные проверки", sortIssues(passive))
		renderSection("Активные проверки", sortIssues(activeIssues))
		renderSection("Прочие находки", sortIssues(other))
	}

	if len(r.DiscoveredPaths) > 0 {
		b.WriteString("Найденные пути (до 50):\n")
		for i, path := range r.DiscoveredPaths {
			if i >= 50 {
				break
			}
			b.WriteString(fmt.Sprintf("  - %s\n", path))
		}
		b.WriteString("\n")
	}

	if len(r.APIOperations) > 0 {
		b.WriteString("API-операции (до 50):\n")
		for i, op := range r.APIOperations {
			if i >= 50 {
				break
			}
			line := fmt.Sprintf("  - %s %s", op.Method, op.URL)
			if strings.TrimSpace(op.Source) != "" {
				line += fmt.Sprintf(" [source=%s]", op.Source)
			}
			if len(op.Params) > 0 {
				params := make([]string, 0, len(op.Params))
				for _, param := range op.Params {
					name := strings.TrimSpace(param.Name)
					if name == "" {
						name = "param"
					}
					if strings.TrimSpace(param.In) != "" {
						name = fmt.Sprintf("%s:%s", param.In, name)
					}
					params = append(params, name)
				}
				line += " params=" + strings.Join(params, ", ")
			}
			b.WriteString(line + "\n")
		}
	}

	return b.String()
}

func RenderJSON(r models.ScanResult) string {
	data, _ := json.MarshalIndent(r, "", "  ")
	return string(data)
}

func RenderHTML(r models.ScanResult) string {
	passive, activeIssues, other := splitIssues(r.Issues)
	issues := sortIssues(r.Issues)
	s, lvl := Score(issues)

	esc := func(x string) string { return html.EscapeString(x) }

	var b bytes.Buffer
	b.WriteString("<!doctype html>\n<html lang='ru'><head>\n")
	b.WriteString("<meta charset='utf-8'/>\n<meta name='viewport' content='width=device-width, initial-scale=1'/>\n")
	b.WriteString("<title>Отчёт LensWebAudit — " + esc(r.FinalURL) + "</title>\n")
	b.WriteString("<style>\n")
	b.WriteString("body{font-family:system-ui,-apple-system,Segoe UI,Roboto,Arial,sans-serif;margin:24px;line-height:1.35;}\n")
	b.WriteString(".muted{opacity:.75;}\n")
	b.WriteString(".card{border:1px solid #ddd;border-radius:10px;padding:16px;margin:16px 0;}\n")
	b.WriteString(".badge{display:inline-block;padding:2px 8px;border-radius:999px;border:1px solid #bbb;font-size:12px;}\n")
	b.WriteString(".issue{border:1px solid #e0e0e0;border-radius:10px;padding:12px;margin:10px 0;}\n")
	b.WriteString(".issue-title{font-weight:700;margin-bottom:6px;}\n")
	b.WriteString("pre{background:#f7f7f7;padding:12px;border-radius:10px;overflow:auto;}\n")
	b.WriteString("code{background:#f3f3f3;padding:1px 4px;border-radius:6px;}\n")
	b.WriteString("a{color:inherit;}\n")
	b.WriteString("</style></head><body>\n")

	b.WriteString("<h1>Отчёт LensWebAudit (Go, прототип)</h1>\n")
	b.WriteString("<div class='card'>\n")
	b.WriteString("<div><b>URL (ввод):</b> " + esc(r.InputURL) + "</div>\n")
	b.WriteString("<div><b>URL (итог):</b> " + esc(r.FinalURL) + "</div>\n")
	b.WriteString("<div><b>Дата/время (UTC):</b> " + esc(r.StartUTC) + " → " + esc(r.EndUTC) + "</div>\n")
	if r.RootStatusCode > 0 {
		b.WriteString(fmt.Sprintf("<div><b>Корневой ответ:</b> HTTP %d</div>\n", r.RootStatusCode))
	}
	if strings.TrimSpace(r.ServerBanner) != "" {
		b.WriteString("<div><b>Server:</b> " + esc(r.ServerBanner) + "</div>\n")
	}
	b.WriteString(fmt.Sprintf("<div><b>Оценка:</b> %d/100 (уровень защищённости: %s)</div>\n", s, esc(lvl)))
	b.WriteString(fmt.Sprintf("<div class='muted'>Страниц: %d · Форм: %d · Путей: %d · API: %d · Проблем: %d</div>\n", len(r.Pages), len(r.Forms), len(r.DiscoveredPaths), len(r.APIOperations), len(issues)))
	b.WriteString("</div>\n")

	// issues
	renderIssues := func(title string, items []models.Issue) {
		if len(items) == 0 {
			return
		}
		b.WriteString("<section><h2>" + esc(title) + "</h2>\n")
		for _, is := range items {
			b.WriteString("<div class='issue'>\n")
			b.WriteString("<div class='issue-title'><span class='badge'>" + esc(string(is.Severity)) + "</span> " + esc(is.Title) + "</div>\n")
			b.WriteString("<div><b>Описание:</b> " + esc(is.Description) + "</div>\n")
			b.WriteString("<div><b>Рекомендации:</b> " + esc(is.Recommendation) + "</div>\n")
			if is.Evidence != nil && len(is.Evidence) > 0 {
				ev, _ := json.MarshalIndent(is.Evidence, "", "  ")
				b.WriteString("<details><summary>Доказательства</summary><pre>" + esc(string(ev)) + "</pre></details>\n")
			}
			b.WriteString("</div>\n")
		}
		b.WriteString("</section>\n")
	}

	if len(issues) == 0 {
		b.WriteString("<section><h2>Проблемы</h2><div class='muted'>Проблем не обнаружено (в рамках базовых проверок).</div></section>\n")
	} else {
		renderIssues("Пассивные проверки", sortIssues(passive))
		renderIssues("Активные проверки", sortIssues(activeIssues))
		renderIssues("Прочие находки", sortIssues(other))
	}

	// root headers
	if len(r.RootHeaders) > 0 {
		headersJSON, _ := json.MarshalIndent(r.RootHeaders, "", "  ")
		b.WriteString("<section><h2>Корневые заголовки</h2><pre>" + esc(string(headersJSON)) + "</pre></section>\n")
	}

	// TLS block
	if len(r.TLS) > 0 {
		tlsJSON, _ := json.MarshalIndent(r.TLS, "", "  ")
		b.WriteString("<section><h2>TLS/сертификат</h2><pre>" + esc(string(tlsJSON)) + "</pre></section>\n")
	}

	// pages (limit 200)
	b.WriteString("<section><h2>Посещённые страницы (до 200)</h2><ul>\n")
	for i, p := range r.Pages {
		if i >= 200 {
			break
		}
		t := ""
		if strings.TrimSpace(p.Title) != "" {
			t = " — " + esc(p.Title)
		}
		b.WriteString(fmt.Sprintf("<li><code>%d</code> <a href='%s'>%s</a>%s</li>\n", p.StatusCode, esc(p.URL), esc(p.URL), t))
	}
	if len(r.Pages) == 0 {
		b.WriteString("<li class='muted'>Нет данных</li>\n")
	}
	b.WriteString("</ul></section>\n")

	// forms (limit 200)
	b.WriteString("<section><h2>Найденные формы (до 200)</h2><ul>\n")
	for i, f := range r.Forms {
		if i >= 200 {
			break
		}
		inputs := make([]string, 0, len(f.Inputs))
		for _, in := range f.Inputs {
			if strings.TrimSpace(in.Name) != "" {
				inputs = append(inputs, in.Name)
			} else if strings.TrimSpace(in.Type) != "" {
				inputs = append(inputs, in.Type)
			}
		}
		b.WriteString("<li><a href='" + esc(f.PageURL) + "'>" + esc(f.PageURL) + "</a> — <code>" + esc(f.Method) + "</code> action=<code>" + esc(f.Action) + "</code>")
		if len(inputs) > 0 {
			b.WriteString("<div class='muted'>Поля: " + esc(strings.Join(inputs, ", ")) + "</div>")
		}
		b.WriteString("</li>\n")
	}
	if len(r.Forms) == 0 {
		b.WriteString("<li class='muted'>Формы не обнаружены</li>\n")
	}
	b.WriteString("</ul></section>\n")

	// discovered paths (limit 100)
	b.WriteString("<section><h2>Найденные пути (до 100)</h2><ul>\n")
	for i, path := range r.DiscoveredPaths {
		if i >= 100 {
			break
		}
		b.WriteString("<li><code>" + esc(path) + "</code></li>\n")
	}
	if len(r.DiscoveredPaths) == 0 {
		b.WriteString("<li class='muted'>Пути не обнаружены</li>\n")
	}
	b.WriteString("</ul></section>\n")

	// API operations (limit 100)
	b.WriteString("<section><h2>API-операции (до 100)</h2><ul>\n")
	for i, op := range r.APIOperations {
		if i >= 100 {
			break
		}
		b.WriteString("<li><code>" + esc(op.Method) + "</code> <a href='" + esc(op.URL) + "'>" + esc(op.URL) + "</a>")
		if strings.TrimSpace(op.Source) != "" {
			b.WriteString("<div class='muted'>Источник: " + esc(op.Source) + "</div>")
		}
		if len(op.Params) > 0 {
			params := make([]string, 0, len(op.Params))
			for _, param := range op.Params {
				name := strings.TrimSpace(param.Name)
				if name == "" {
					name = "param"
				}
				if strings.TrimSpace(param.In) != "" {
					name = param.In + ":" + name
				}
				params = append(params, name)
			}
			b.WriteString("<div class='muted'>Параметры: " + esc(strings.Join(params, ", ")) + "</div>")
		}
		b.WriteString("</li>\n")
	}
	if len(r.APIOperations) == 0 {
		b.WriteString("<li class='muted'>API-операции не обнаружены</li>\n")
	}
	b.WriteString("</ul></section>\n")

	b.WriteString("<div class='card muted'>Этот отчёт — результат автоматизированных базовых проверок. Он не является полноценным профессиональным аудитом.</div>\n")
	b.WriteString("</body></html>\n")
	return b.String()
}

func splitIssues(issues []models.Issue) ([]models.Issue, []models.Issue, []models.Issue) {
	passive := []models.Issue{}
	active := []models.Issue{}
	other := []models.Issue{}
	for _, is := range issues {
		switch strings.ToLower(strings.TrimSpace(is.Phase)) {
		case "active":
			active = append(active, is)
		case "passive", "":
			passive = append(passive, is)
		default:
			other = append(other, is)
		}
	}
	return passive, active, other
}
