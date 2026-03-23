package apidiscovery

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/url"
	"regexp"
	"sort"
	"strings"

	"lenswebaudit/internal/httpclient"
	"lenswebaudit/internal/models"
	"lenswebaudit/internal/utils"
)

type Discovery struct {
	SpecURLs   []string
	Paths      []string
	Operations []models.APIOperation
}

var knownSpecPaths = []string{
	"/swagger.json",
	"/openapi.json",
	"/api-docs",
	"/v3/api-docs",
	"/v2/api-docs",
	"/swagger/v1/swagger.json",
	"/swagger/v2/swagger.json",
	"/openapi/v1.json",
	"/openapi/v2.json",
	"/openapi.yaml",
	"/openapi.yml",
	"/swagger.yaml",
	"/swagger.yml",
}

var httpMethods = []string{
	"get", "post", "put", "patch", "delete", "options", "head",
}

var specPathParamPattern = regexp.MustCompile(`\{[^}/]+\}`)

func Discover(
	ctx context.Context,
	baseURL string,
	client *httpclient.Client,
	hints []string,
	limit int,
) Discovery {
	out := Discovery{
		SpecURLs:   []string{},
		Paths:      []string{},
		Operations: []models.APIOperation{},
	}
	if client == nil || limit == 0 {
		return out
	}

	candidates := candidateSpecURLs(baseURL, hints)
	if limit > 0 && limit < len(candidates) {
		candidates = candidates[:limit]
	}

	for _, candidate := range candidates {
		if ctx.Err() != nil {
			break
		}
		resp, err := client.GetWithContext(ctx, candidate)
		if err != nil || resp.StatusCode != 200 {
			continue
		}
		ops, paths, err := parseSpec(baseURL, candidate, resp.Content, resp.ContentType)
		if err != nil || len(ops) == 0 {
			continue
		}
		out.SpecURLs = append(out.SpecURLs, candidate)
		out.Paths = append(out.Paths, paths...)
		out.Operations = append(out.Operations, ops...)
	}

	out.SpecURLs = utils.UniqPreserveOrder(out.SpecURLs)
	out.Paths = utils.UniqPreserveOrder(out.Paths)
	out.Operations = uniqOperations(out.Operations)
	return out
}

func candidateSpecURLs(baseURL string, hints []string) []string {
	baseU, err := url.Parse(baseURL)
	if err != nil {
		return nil
	}
	seen := map[string]struct{}{}
	out := make([]string, 0, len(knownSpecPaths)+len(hints))
	add := func(raw string) {
		raw = strings.TrimSpace(raw)
		if raw == "" {
			return
		}
		var candidate string
		if strings.Contains(raw, "://") {
			candidate = raw
		} else {
			if !strings.HasPrefix(raw, "/") {
				raw = "/" + raw
			}
			candidate = baseU.ResolveReference(&url.URL{Path: raw}).String()
		}
		if _, ok := seen[candidate]; ok {
			return
		}
		seen[candidate] = struct{}{}
		out = append(out, candidate)
	}

	for _, path := range knownSpecPaths {
		add(path)
	}
	for _, hint := range hints {
		lower := strings.ToLower(strings.TrimSpace(hint))
		if lower == "" {
			continue
		}
		if strings.Contains(lower, "swagger") ||
			strings.Contains(lower, "openapi") ||
			strings.Contains(lower, "api-docs") {
			add(hint)
		}
	}
	return out
}

func parseSpec(baseURL string, specURL string, content []byte, contentType string) ([]models.APIOperation, []string, error) {
	trimmed := bytes.TrimSpace(content)
	if len(trimmed) == 0 {
		return nil, nil, errors.New("empty spec")
	}
	if trimmed[0] == '{' || strings.Contains(strings.ToLower(contentType), "json") {
		return parseJSONSpec(baseURL, specURL, trimmed)
	}
	return parseYAMLSpec(baseURL, specURL, trimmed)
}

func parseJSONSpec(baseURL string, specURL string, content []byte) ([]models.APIOperation, []string, error) {
	var doc map[string]any
	if err := json.Unmarshal(content, &doc); err != nil {
		return nil, nil, err
	}
	paths := toMap(doc["paths"])
	if len(paths) == 0 {
		return nil, nil, errors.New("paths missing")
	}

	rootConsumes := toStringSlice(doc["consumes"])
	operations := []models.APIOperation{}
	discoveredPaths := []string{}

	for rawPath, value := range paths {
		pathItem := toMap(value)
		if len(pathItem) == 0 {
			continue
		}
		resolvedURL := resolveOperationURL(baseURL, rawPath)
		if resolvedURL == "" {
			continue
		}
		discoveredPaths = append(discoveredPaths, resolvedURL)

		commonParams := extractParameters(pathItem["parameters"])
		for _, method := range httpMethods {
			opMap := toMap(pathItem[method])
			if len(opMap) == 0 {
				continue
			}
			operation := models.APIOperation{
				URL:    resolvedURL,
				Method: strings.ToUpper(method),
				Source: specURL,
			}
			operation.Params = mergeParams(commonParams, extractParameters(opMap["parameters"]))

			contentMap := toMap(opMap["requestBody"])
			if len(contentMap) > 0 {
				reqBody := toMap(contentMap["content"])
				for contentType, bodyValue := range reqBody {
					operation.ContentTypes = append(operation.ContentTypes, contentType)
					schema := toMap(toMap(bodyValue)["schema"])
					operation.Params = mergeParams(
						operation.Params,
						extractSchemaParams(schema, locationForContentType(contentType)),
					)
				}
			}

			consumes := rootConsumes
			if opConsumes := toStringSlice(opMap["consumes"]); len(opConsumes) > 0 {
				consumes = opConsumes
			}
			if len(consumes) > 0 {
				operation.ContentTypes = append(operation.ContentTypes, consumes...)
			}

			for _, param := range extractParameters(opMap["parameters"]) {
				if param.In == "body" {
					operation.ContentTypes = append(operation.ContentTypes, "application/json")
				}
				if param.In == "formData" {
					if param.IsFile {
						operation.ContentTypes = append(operation.ContentTypes, "multipart/form-data")
					} else {
						operation.ContentTypes = append(operation.ContentTypes, "application/x-www-form-urlencoded")
					}
				}
			}

			operation.ContentTypes = uniqStrings(operation.ContentTypes)
			operation.Params = uniqParams(operation.Params)
			operations = append(operations, operation)
		}
	}

	return operations, discoveredPaths, nil
}

func parseYAMLSpec(baseURL string, specURL string, content []byte) ([]models.APIOperation, []string, error) {
	lines := strings.Split(string(content), "\n")
	inPaths := false
	currentPath := ""
	currentPathIndent := 0
	operations := []models.APIOperation{}
	discoveredPaths := []string{}

	for _, rawLine := range lines {
		line := strings.TrimRight(rawLine, "\r")
		trimmed := strings.TrimSpace(line)
		if trimmed == "" || strings.HasPrefix(trimmed, "#") {
			continue
		}
		indent := len(line) - len(strings.TrimLeft(line, " "))
		if !inPaths {
			if trimmed == "paths:" {
				inPaths = true
			}
			continue
		}
		if indent == 0 && trimmed != "paths:" {
			break
		}
		if strings.HasPrefix(trimmed, "/") && strings.HasSuffix(trimmed, ":") {
			currentPath = strings.TrimSuffix(trimmed, ":")
			currentPathIndent = indent
			resolvedURL := resolveOperationURL(baseURL, currentPath)
			if resolvedURL != "" {
				discoveredPaths = append(discoveredPaths, resolvedURL)
			}
			continue
		}
		if currentPath == "" || indent <= currentPathIndent {
			continue
		}
		for _, method := range httpMethods {
			if trimmed == method+":" {
				resolvedURL := resolveOperationURL(baseURL, currentPath)
				if resolvedURL == "" {
					break
				}
				operations = append(operations, models.APIOperation{
					URL:    resolvedURL,
					Method: strings.ToUpper(method),
					Source: specURL,
				})
				break
			}
		}
	}

	if len(operations) == 0 {
		return nil, nil, errors.New("yaml paths missing")
	}
	return operations, discoveredPaths, nil
}

func resolveOperationURL(baseURL string, rawPath string) string {
	baseU, err := url.Parse(baseURL)
	if err != nil {
		return ""
	}
	rawPath = specPathParamPattern.ReplaceAllString(rawPath, "1")
	if !strings.HasPrefix(rawPath, "/") {
		rawPath = "/" + rawPath
	}
	return baseU.ResolveReference(&url.URL{Path: rawPath}).String()
}

func extractParameters(value any) []models.APIParameter {
	items := toSlice(value)
	out := make([]models.APIParameter, 0, len(items))
	for _, item := range items {
		paramMap := toMap(item)
		if len(paramMap) == 0 {
			continue
		}
		param := models.APIParameter{
			Name:     toString(paramMap["name"]),
			In:       toString(paramMap["in"]),
			Required: toBool(paramMap["required"]),
		}
		if schema := toMap(paramMap["schema"]); len(schema) > 0 {
			param.Type = toString(schema["type"])
			param.Format = toString(schema["format"])
		}
		if param.Type == "" {
			param.Type = toString(paramMap["type"])
		}
		if param.Format == "" {
			param.Format = toString(paramMap["format"])
		}
		if strings.EqualFold(param.Type, "file") || strings.EqualFold(param.Format, "binary") {
			param.IsFile = true
		}
		if strings.TrimSpace(param.Name) == "" {
			continue
		}
		out = append(out, param)
	}
	return out
}

func extractSchemaParams(schema map[string]any, location string) []models.APIParameter {
	if len(schema) == 0 {
		return nil
	}
	if ref := toString(schema["$ref"]); ref != "" {
		return nil
	}
	if schemaType := strings.ToLower(toString(schema["type"])); schemaType != "object" && schemaType != "" {
		return nil
	}

	requiredSet := map[string]struct{}{}
	for _, name := range toStringSlice(schema["required"]) {
		requiredSet[name] = struct{}{}
	}

	properties := toMap(schema["properties"])
	out := make([]models.APIParameter, 0, len(properties))
	for name, value := range properties {
		prop := toMap(value)
		param := models.APIParameter{
			Name:   name,
			In:     location,
			Type:   toString(prop["type"]),
			Format: toString(prop["format"]),
		}
		if _, ok := requiredSet[name]; ok {
			param.Required = true
		}
		if strings.EqualFold(param.Type, "string") && strings.EqualFold(param.Format, "binary") {
			param.IsFile = true
		}
		if strings.TrimSpace(param.Name) == "" {
			continue
		}
		out = append(out, param)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].Name < out[j].Name })
	return out
}

func locationForContentType(contentType string) string {
	lower := strings.ToLower(strings.TrimSpace(contentType))
	switch {
	case strings.Contains(lower, "multipart/form-data"):
		return "multipart"
	case strings.Contains(lower, "application/x-www-form-urlencoded"):
		return "form"
	default:
		return "body"
	}
}

func uniqOperations(items []models.APIOperation) []models.APIOperation {
	seen := map[string]struct{}{}
	out := make([]models.APIOperation, 0, len(items))
	for _, item := range items {
		item.ContentTypes = uniqStrings(item.ContentTypes)
		item.Params = uniqParams(item.Params)
		keyParts := []string{item.Method, item.URL, strings.Join(item.ContentTypes, ",")}
		for _, param := range item.Params {
			keyParts = append(keyParts, param.In+":"+param.Name+":"+param.Type+":"+param.Format)
		}
		key := strings.Join(keyParts, "|")
		if _, ok := seen[key]; ok {
			continue
		}
		seen[key] = struct{}{}
		out = append(out, item)
	}
	return out
}

func mergeParams(groups ...[]models.APIParameter) []models.APIParameter {
	merged := []models.APIParameter{}
	for _, group := range groups {
		merged = append(merged, group...)
	}
	return uniqParams(merged)
}

func uniqParams(params []models.APIParameter) []models.APIParameter {
	seen := map[string]struct{}{}
	out := make([]models.APIParameter, 0, len(params))
	for _, param := range params {
		key := strings.Join([]string{
			param.Name, param.In, param.Type, param.Format, boolString(param.IsFile), boolString(param.Required),
		}, "|")
		if _, ok := seen[key]; ok {
			continue
		}
		seen[key] = struct{}{}
		out = append(out, param)
	}
	return out
}

func uniqStrings(items []string) []string {
	if len(items) == 0 {
		return nil
	}
	seen := map[string]struct{}{}
	out := make([]string, 0, len(items))
	for _, item := range items {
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
	sort.Strings(out)
	return out
}

func toMap(value any) map[string]any {
	if value == nil {
		return nil
	}
	switch typed := value.(type) {
	case map[string]any:
		return typed
	default:
		return nil
	}
}

func toSlice(value any) []any {
	if value == nil {
		return nil
	}
	switch typed := value.(type) {
	case []any:
		return typed
	default:
		return nil
	}
}

func toString(value any) string {
	switch typed := value.(type) {
	case string:
		return strings.TrimSpace(typed)
	default:
		return ""
	}
}

func toStringSlice(value any) []string {
	items := toSlice(value)
	if len(items) == 0 {
		return nil
	}
	out := make([]string, 0, len(items))
	for _, item := range items {
		if str := toString(item); str != "" {
			out = append(out, str)
		}
	}
	return out
}

func toBool(value any) bool {
	typed, ok := value.(bool)
	return ok && typed
}

func boolString(value bool) string {
	if value {
		return "1"
	}
	return "0"
}
