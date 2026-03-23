package aiagent

import (
	"bytes"
	"encoding/json"
	"fmt"
	"html"
	"strings"
)

func RenderText(r AIReport) string {
	var b strings.Builder
	b.WriteString("=== LensAI Summary ===\n")
	b.WriteString(fmt.Sprintf("Сгенерировано (UTC): %s\n", r.GeneratedUTC))
	b.WriteString(fmt.Sprintf("Режим: %s\n", r.Mode))
	if strings.TrimSpace(r.Context) != "" {
		b.WriteString("Контекст: " + r.Context + "\n")
	}
	b.WriteString(fmt.Sprintf("Оценка: %d/100 (уровень защищённости: %s)\n", r.Score, r.ProtectionLevel))
	b.WriteString("Severity: " + severityBreakdown(r.SeverityCount) + "\n")
	b.WriteString("Итог: " + r.Summary + "\n\n")

	b.WriteString("Топ-приоритеты LensAI:\n")
	if len(r.TopPriorities) == 0 {
		b.WriteString("  Нет данных\n")
	} else {
		for i, p := range r.TopPriorities {
			b.WriteString(fmt.Sprintf("  %d) %s (risk=%d)\n", i+1, p.Category, p.RiskScore))
		}
	}
	b.WriteString("\n")

	if len(r.Roadmap) > 0 {
		b.WriteString("План действий:\n")
		for _, item := range r.Roadmap {
			b.WriteString(fmt.Sprintf("  [%s] %s\n", item.Priority, item.Title))
			for _, act := range item.Actions {
				b.WriteString("    - " + act + "\n")
			}
		}
		b.WriteString("\n")
	}

	if len(r.Clusters) > 0 {
		b.WriteString("Кластеры проблем:\n")
		for _, c := range r.Clusters {
			b.WriteString(fmt.Sprintf("- %s (risk=%d)\n", c.Category, c.RiskScore))
			if len(c.TTPs) > 0 {
				b.WriteString("  TTP: " + strings.Join(c.TTPs, ", ") + "\n")
			}
			if len(c.Actions) > 0 {
				b.WriteString("  Рекомендации:\n")
				for _, act := range c.Actions {
					b.WriteString("    - " + act + "\n")
				}
			}
		}
		b.WriteString("\n")
	}

	if len(r.Notes) > 0 {
		b.WriteString("Примечания:\n")
		for _, n := range r.Notes {
			b.WriteString("  - " + n + "\n")
		}
	}
	return b.String()
}

func RenderMarkdown(r AIReport) string {
	var b strings.Builder
	b.WriteString("# LensAI Summary\n\n")
	b.WriteString("- Сгенерировано (UTC): " + r.GeneratedUTC + "\n")
	b.WriteString("- Режим: " + r.Mode + "\n")
	if strings.TrimSpace(r.Context) != "" {
		b.WriteString("- Контекст: " + r.Context + "\n")
	}
	b.WriteString(fmt.Sprintf("- Оценка: %d/100 (уровень защищённости: %s)\n", r.Score, r.ProtectionLevel))
	b.WriteString("- Severity: " + severityBreakdown(r.SeverityCount) + "\n")
	b.WriteString("- Итог: " + r.Summary + "\n\n")

	b.WriteString("## Топ-приоритеты LensAI\n")
	if len(r.TopPriorities) == 0 {
		b.WriteString("Нет данных.\n\n")
	} else {
		for _, p := range r.TopPriorities {
			b.WriteString(fmt.Sprintf("- %s (risk=%d)\n", p.Category, p.RiskScore))
		}
		b.WriteString("\n")
	}

	if len(r.Roadmap) > 0 {
		b.WriteString("## План действий\n")
		for _, item := range r.Roadmap {
			b.WriteString(fmt.Sprintf("### %s - %s\n", item.Priority, item.Title))
			for _, act := range item.Actions {
				b.WriteString("- " + act + "\n")
			}
			b.WriteString("\n")
		}
	}

	if len(r.Clusters) > 0 {
		b.WriteString("## Кластеры проблем\n")
		for _, c := range r.Clusters {
			b.WriteString(fmt.Sprintf("### %s (risk=%d)\n", c.Category, c.RiskScore))
			if len(c.TTPs) > 0 {
				b.WriteString("TTP: " + strings.Join(c.TTPs, ", ") + "\n\n")
			}
			if len(c.Actions) > 0 {
				b.WriteString("Рекомендации:\n")
				for _, act := range c.Actions {
					b.WriteString("- " + act + "\n")
				}
				b.WriteString("\n")
			}
		}
	}

	if len(r.Notes) > 0 {
		b.WriteString("## Примечания\n")
		for _, n := range r.Notes {
			b.WriteString("- " + n + "\n")
		}
	}
	return b.String()
}

func RenderJSON(r AIReport) string {
	data, _ := json.MarshalIndent(r, "", "  ")
	return string(data)
}

func RenderHTML(r AIReport) string {
	content := RenderText(r)
	var b bytes.Buffer
	b.WriteString("<!doctype html>\n<html lang='ru'><head>\n")
	b.WriteString("<meta charset='utf-8'/>\n<meta name='viewport' content='width=device-width, initial-scale=1'/>\n")
	b.WriteString("<title>LensAI Summary</title>\n")
	b.WriteString("<style>body{font-family:system-ui,-apple-system,Segoe UI,Roboto,Arial,sans-serif;margin:24px;line-height:1.35;}pre{background:#f7f7f7;padding:16px;border-radius:10px;white-space:pre-wrap;}</style>\n")
	b.WriteString("</head><body>\n")
	b.WriteString("<h1>LensAI Summary</h1>\n")
	b.WriteString("<pre>" + html.EscapeString(content) + "</pre>\n")
	b.WriteString("</body></html>\n")
	return b.String()
}

func severityBreakdown(severityCount map[string]int) string {
	return fmt.Sprintf(
		"high=%d, medium=%d, low=%d, info=%d",
		severityCount["high"],
		severityCount["medium"],
		severityCount["low"],
		severityCount["info"],
	)
}
