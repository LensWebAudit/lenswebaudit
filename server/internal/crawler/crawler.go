package crawler

import (
	"context"
	"encoding/xml"
	"net/url"
	"path"
	"regexp"
	"strings"
	"time"

	"github.com/temoto/robotstxt"
	"golang.org/x/net/html"

	"lenswebaudit/internal/browser"
	"lenswebaudit/internal/httpclient"
	"lenswebaudit/internal/models"
	"lenswebaudit/internal/utils"
)

type CrawlOutput struct {
	Pages           []models.PageInfo
	Forms           []models.FormInfo
	DiscoveredDirs  []string
	DiscoveredPaths []string
}

type qItem struct {
	URL   string
	Depth int
}

type sitemapDocument struct {
	URLs     []sitemapLoc `xml:"url"`
	Sitemaps []sitemapLoc `xml:"sitemap"`
}

type sitemapLoc struct {
	Loc string `xml:"loc"`
}

var jsPathPattern = regexp.MustCompile(`["']((?:https?://|/)[^"'\\\s]{1,200})["']`)
var jsPathKeywords = []string{
	"/api", "/graphql", "/auth", "/oauth", "/rest", "/v1", "/v2",
	"/internal", "/admin", "/metrics", "/actuator", "/swagger", "/login",
}

func buildRobots(ctx context.Context, baseURL string, c *httpclient.Client) (*robotstxt.RobotsData, error) {
	u, err := url.Parse(baseURL)
	if err != nil {
		return nil, err
	}
	robotsURL := u.ResolveReference(&url.URL{Path: "/robots.txt"}).String()
	resp, err := c.GetRawWithContext(ctx, robotsURL)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return nil, nil
	}
	data, err := robotstxt.FromResponse(resp)
	if err != nil {
		return nil, err
	}
	return data, nil
}

func allowedByRobots(robots *robotstxt.RobotsData, userAgent string, target string) bool {
	if robots == nil {
		return true
	}
	tu, err := url.Parse(target)
	if err != nil {
		return true
	}
	// robotstxt обычно работает по пути
	p := tu.EscapedPath()
	if p == "" {
		p = "/"
	}
	// попробуем группу по нашему UA, а если нет — "*"
	g := robots.FindGroup(userAgent)
	if g == nil {
		g = robots.FindGroup("*")
	}
	if g == nil {
		return true
	}
	return g.Test(p)
}

func Crawl(ctx context.Context, baseURL string, c *httpclient.Client, cfg models.ScanConfig) CrawlOutput {
	out := CrawlOutput{
		Pages:           make([]models.PageInfo, 0, cfg.MaxPages),
		Forms:           make([]models.FormInfo, 0, 8),
		DiscoveredDirs:  make([]string, 0, 32),
		DiscoveredPaths: make([]string, 0, 32),
	}
	if ctx.Err() != nil {
		return out
	}

	visited := make(map[string]bool, cfg.MaxPages*2)
	q := make([]qItem, 0, cfg.MaxPages)
	q = append(q, qItem{URL: baseURL, Depth: 0})
	for _, smURL := range discoverSitemapURLs(ctx, baseURL, c, minInt(cfg.MaxPages, 12)) {
		q = append(q, qItem{URL: smURL, Depth: 1})
	}
	fetchedScripts := map[string]struct{}{}
	renderer := browser.NewRenderer()
	renderBudget := minInt(cfg.MaxPages, 4)
	renderedCount := 0

	// robots.txt (опционально)
	var robots *robotstxt.RobotsData
	if cfg.RespectRobots {
		if r, err := buildRobots(ctx, baseURL, c); err == nil {
			robots = r
		}
	}

	// короткий UA для robots (часто принято)
	uaShort := cfg.UserAgent
	if i := strings.IndexByte(uaShort, '/'); i > 0 {
		uaShort = uaShort[:i]
	}
	if strings.TrimSpace(uaShort) == "" {
		uaShort = "*"
	}

	for len(q) > 0 && len(out.Pages) < cfg.MaxPages {
		if ctx.Err() != nil {
			break
		}
		it := q[0]
		q = q[1:]

		u := utils.StripFragment(it.URL)
		if visited[u] {
			continue
		}
		visited[u] = true

		if utils.MatchesExcludePrefixes(u, cfg.ExcludePrefixes) {
			continue
		}
		if utils.ShouldSkipByExtension(u) {
			continue
		}
		if cfg.RespectRobots && !allowedByRobots(robots, uaShort, u) {
			continue
		}

		resp, err := c.GetWithContext(ctx, u)
		if err != nil {
			continue
		}

		title := ""
		ctLower := strings.ToLower(resp.ContentType)
		if strings.Contains(ctLower, "text/html") || strings.Contains(ctLower, "application/xhtml+xml") || (ctLower == "" && bytesLooksLikeHTML(resp.Content)) {
			doc, err := html.Parse(strings.NewReader(string(resp.Content)))
			if err == nil {
				title = extractTitle(doc)
				// forms
				out.Forms = append(out.Forms, extractForms(resp.URL, doc)...)
				out.DiscoveredPaths = append(
					out.DiscoveredPaths,
					discoverPathsFromScripts(ctx, c, resp.URL, doc, fetchedScripts, 8)...,
				)

				// links (если глубина позволяет)
				if it.Depth < cfg.MaxDepth {
					links := extractLinks(resp.URL, doc)
					links = utils.UniqPreserveOrder(links)
					for _, nxt := range links {
						if utils.MatchesExcludePrefixes(nxt, cfg.ExcludePrefixes) {
							continue
						}
						if utils.ShouldSkipByExtension(nxt) {
							continue
						}
						if !visited[nxt] {
							q = append(q, qItem{URL: nxt, Depth: it.Depth + 1})
						}
					}
				}

				if renderer.Available() && renderedCount < renderBudget && shouldBrowserRender(resp.Content) {
					renderedCount++
					renderedTitle, renderedForms, renderedLinks, err := renderPage(ctx, renderer, resp.URL)
					if err == nil {
						if strings.TrimSpace(renderedTitle) != "" {
							title = renderedTitle
						}
						out.Forms = append(out.Forms, renderedForms...)
						if it.Depth < cfg.MaxDepth {
							for _, nxt := range renderedLinks {
								if utils.MatchesExcludePrefixes(nxt, cfg.ExcludePrefixes) {
									continue
								}
								if utils.ShouldSkipByExtension(nxt) {
									continue
								}
								if !visited[nxt] {
									q = append(q, qItem{URL: nxt, Depth: it.Depth + 1})
								}
							}
						}
					}
				}
			}
		}

		out.Pages = append(out.Pages, models.PageInfo{
			URL:         resp.URL,
			StatusCode:  resp.StatusCode,
			ContentType: resp.ContentType,
			Title:       title,
		})

		// discovered dirs (по реальному URL после редиректов)
		if du, err := url.Parse(resp.URL); err == nil {
			p := du.Path
			if p == "" {
				p = "/"
			}
			if strings.HasSuffix(p, "/") {
				out.DiscoveredDirs = append(out.DiscoveredDirs, du.ResolveReference(&url.URL{Path: p}).String())
			} else {
				parent := path.Dir(p)
				if !strings.HasSuffix(parent, "/") {
					parent += "/"
				}
				out.DiscoveredDirs = append(out.DiscoveredDirs, du.ResolveReference(&url.URL{Path: parent}).String())
			}
		}
	}

	out.DiscoveredDirs = utils.UniqPreserveOrder(out.DiscoveredDirs)
	out.DiscoveredPaths = utils.UniqPreserveOrder(out.DiscoveredPaths)
	out.Forms = uniqForms(out.Forms)
	return out
}

func bytesLooksLikeHTML(b []byte) bool {
	if len(b) < 20 {
		return false
	}
	s := strings.ToLower(string(b[:minInt(len(b), 200)]))
	return strings.Contains(s, "<!doctype") || strings.Contains(s, "<html") || strings.Contains(s, "<head")
}

func shouldBrowserRender(content []byte) bool {
	lower := strings.ToLower(string(content[:minInt(len(content), 6000)]))
	return strings.Contains(lower, "<script") ||
		strings.Contains(lower, "__next") ||
		strings.Contains(lower, "data-reactroot") ||
		strings.Contains(lower, "id=\"app\"") ||
		strings.Contains(lower, "id='app'")
}

func minInt(a, b int) int {
	if a < b {
		return a
	}
	return b
}

func discoverSitemapURLs(ctx context.Context, baseURL string, c *httpclient.Client, limit int) []string {
	if limit <= 0 {
		return nil
	}
	baseU, err := url.Parse(baseURL)
	if err != nil {
		return nil
	}
	queue := []string{baseU.ResolveReference(&url.URL{Path: "/sitemap.xml"}).String()}
	seen := map[string]struct{}{}
	out := make([]string, 0, minInt(limit, 16))

	for len(queue) > 0 && len(out) < limit {
		if ctx.Err() != nil {
			break
		}
		current := queue[0]
		queue = queue[1:]
		if _, ok := seen[current]; ok {
			continue
		}
		seen[current] = struct{}{}

		resp, err := c.GetWithContext(ctx, current)
		if err != nil || resp.StatusCode != 200 {
			continue
		}
		var doc sitemapDocument
		if err := xml.Unmarshal(resp.Content, &doc); err != nil {
			continue
		}
		for _, item := range doc.URLs {
			if normalized := normalizeInternalURL(baseURL, item.Loc); normalized != "" {
				out = append(out, normalized)
				if len(out) >= limit {
					break
				}
			}
		}
		if len(out) >= limit {
			break
		}
		for _, item := range doc.Sitemaps {
			if normalized := normalizeInternalURL(baseURL, item.Loc); normalized != "" {
				if _, ok := seen[normalized]; !ok {
					queue = append(queue, normalized)
				}
			}
		}
	}

	return utils.UniqPreserveOrder(out)
}

func normalizeInternalURL(baseURL string, candidate string) string {
	baseU, err := url.Parse(baseURL)
	if err != nil {
		return ""
	}
	abs, err := baseU.Parse(strings.TrimSpace(candidate))
	if err != nil || !utils.SameHost(baseU, abs) {
		return ""
	}
	abs.Fragment = ""
	return abs.String()
}

func discoverPathsFromScripts(
	ctx context.Context,
	c *httpclient.Client,
	pageURL string,
	doc *html.Node,
	fetched map[string]struct{},
	limit int,
) []string {
	if limit <= 0 {
		return nil
	}
	out := []string{}
	for _, scriptURL := range extractScriptSources(pageURL, doc) {
		if len(fetched) >= limit {
			break
		}
		if _, ok := fetched[scriptURL]; ok {
			continue
		}
		fetched[scriptURL] = struct{}{}
		resp, err := c.GetWithContext(ctx, scriptURL)
		if err != nil {
			continue
		}
		out = append(out, extractCandidatePathsFromJS(scriptURL, resp.Content)...)
	}
	return utils.UniqPreserveOrder(out)
}

func extractScriptSources(baseURL string, n *html.Node) []string {
	scripts := make([]string, 0, 8)
	baseU, err := url.Parse(baseURL)
	if err != nil {
		return scripts
	}

	var walk func(*html.Node)
	walk = func(cur *html.Node) {
		if cur.Type == html.ElementNode && strings.EqualFold(cur.Data, "script") {
			for _, a := range cur.Attr {
				if strings.EqualFold(a.Key, "src") && strings.TrimSpace(a.Val) != "" {
					abs, err := baseU.Parse(strings.TrimSpace(a.Val))
					if err == nil && utils.SameHost(baseU, abs) {
						abs.Fragment = ""
						scripts = append(scripts, abs.String())
					}
					break
				}
			}
		}
		for ch := cur.FirstChild; ch != nil; ch = ch.NextSibling {
			walk(ch)
		}
	}
	walk(n)
	return utils.UniqPreserveOrder(scripts)
}

func extractCandidatePathsFromJS(baseURL string, content []byte) []string {
	baseU, err := url.Parse(baseURL)
	if err != nil {
		return nil
	}
	matches := jsPathPattern.FindAllSubmatch(content, -1)
	out := make([]string, 0, len(matches))
	for _, match := range matches {
		if len(match) < 2 {
			continue
		}
		raw := string(match[1])
		abs, err := baseU.Parse(raw)
		if err != nil || !utils.SameHost(baseU, abs) {
			continue
		}
		if !looksLikeInterestingPath(abs.Path) {
			continue
		}
		abs.Fragment = ""
		out = append(out, abs.String())
	}
	return utils.UniqPreserveOrder(out)
}

func looksLikeInterestingPath(p string) bool {
	lower := strings.ToLower(strings.TrimSpace(p))
	if lower == "" || lower == "/" {
		return false
	}
	for _, keyword := range jsPathKeywords {
		if strings.Contains(lower, keyword) {
			return true
		}
	}
	return false
}

func renderPage(
	ctx context.Context,
	renderer *browser.Renderer,
	pageURL string,
) (string, []models.FormInfo, []string, error) {
	renderCtx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()

	dom, err := renderer.DumpDOM(renderCtx, pageURL)
	if err != nil {
		return "", nil, nil, err
	}
	doc, err := html.Parse(strings.NewReader(dom))
	if err != nil {
		return "", nil, nil, err
	}
	title := extractTitle(doc)
	forms := extractForms(pageURL, doc)
	links := extractLinks(pageURL, doc)
	return title, forms, utils.UniqPreserveOrder(links), nil
}

func uniqForms(items []models.FormInfo) []models.FormInfo {
	seen := map[string]struct{}{}
	out := make([]models.FormInfo, 0, len(items))
	for _, item := range items {
		parts := []string{item.PageURL, item.Action, item.Method}
		for _, input := range item.Inputs {
			parts = append(parts, input.Name+":"+input.Type)
		}
		key := strings.Join(parts, "|")
		if _, ok := seen[key]; ok {
			continue
		}
		seen[key] = struct{}{}
		out = append(out, item)
	}
	return out
}

func extractTitle(n *html.Node) string {
	var title string
	var walk func(*html.Node)
	walk = func(cur *html.Node) {
		if cur.Type == html.ElementNode && strings.EqualFold(cur.Data, "title") {
			title = strings.TrimSpace(nodeText(cur))
			if len(title) > 200 {
				title = title[:200]
			}
			return
		}
		for ch := cur.FirstChild; ch != nil && title == ""; ch = ch.NextSibling {
			walk(ch)
		}
	}
	walk(n)
	return title
}

func extractLinks(baseURL string, n *html.Node) []string {
	links := make([]string, 0, 32)
	baseU, err := url.Parse(baseURL)
	if err != nil {
		return links
	}

	var walk func(*html.Node)
	walk = func(cur *html.Node) {
		if cur.Type == html.ElementNode && strings.EqualFold(cur.Data, "a") {
			for _, a := range cur.Attr {
				if strings.EqualFold(a.Key, "href") && strings.TrimSpace(a.Val) != "" {
					href := strings.TrimSpace(a.Val)
					if !utils.IsInternalLink(baseURL, href) {
						break
					}
					abs, err := baseU.Parse(href)
					if err == nil {
						abs.Fragment = ""
						links = append(links, abs.String())
					}
					break
				}
			}
		}
		for ch := cur.FirstChild; ch != nil; ch = ch.NextSibling {
			walk(ch)
		}
	}
	walk(n)
	return links
}

func extractForms(pageURL string, n *html.Node) []models.FormInfo {
	forms := make([]models.FormInfo, 0, 4)
	baseU, err := url.Parse(pageURL)
	if err != nil {
		return forms
	}

	var walk func(*html.Node)
	walk = func(cur *html.Node) {
		if cur.Type == html.ElementNode && strings.EqualFold(cur.Data, "form") {
			action := ""
			method := "GET"
			for _, a := range cur.Attr {
				if strings.EqualFold(a.Key, "action") {
					action = strings.TrimSpace(a.Val)
				} else if strings.EqualFold(a.Key, "method") {
					m := strings.ToUpper(strings.TrimSpace(a.Val))
					if m != "" {
						method = m
					}
				}
			}
			actionAbs := pageURL
			if action != "" {
				if u2, err := baseU.Parse(action); err == nil {
					actionAbs = u2.String()
				}
			}
			inputs := make([]models.FormInput, 0, 8)
			collectInputs(cur, &inputs)

			forms = append(forms, models.FormInfo{
				PageURL: pageURL,
				Action:  actionAbs,
				Method:  method,
				Inputs:  inputs,
			})
		}
		for ch := cur.FirstChild; ch != nil; ch = ch.NextSibling {
			walk(ch)
		}
	}
	walk(n)
	return forms
}

func collectInputs(form *html.Node, inputs *[]models.FormInput) {
	var walk func(*html.Node)
	walk = func(cur *html.Node) {
		if cur.Type == html.ElementNode {
			tag := strings.ToLower(cur.Data)
			if tag == "input" || tag == "textarea" || tag == "select" {
				name := ""
				typ := tag
				for _, a := range cur.Attr {
					if strings.EqualFold(a.Key, "name") {
						name = strings.TrimSpace(a.Val)
					} else if strings.EqualFold(a.Key, "type") && tag == "input" {
						t := strings.TrimSpace(a.Val)
						if t != "" {
							typ = t
						}
					}
				}
				if name != "" || typ != "" {
					*inputs = append(*inputs, models.FormInput{Name: name, Type: typ})
				}
			}
		}
		for ch := cur.FirstChild; ch != nil; ch = ch.NextSibling {
			walk(ch)
		}
	}
	walk(form)
}

func nodeText(n *html.Node) string {
	var b strings.Builder
	var walk func(*html.Node)
	walk = func(cur *html.Node) {
		if cur.Type == html.TextNode {
			b.WriteString(cur.Data)
		}
		for ch := cur.FirstChild; ch != nil; ch = ch.NextSibling {
			walk(ch)
		}
	}
	walk(n)
	return b.String()
}
