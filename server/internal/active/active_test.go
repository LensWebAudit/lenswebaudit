package active

import (
	"net/http"
	"testing"

	"lenswebaudit/internal/models"
)

func TestCollectTargetsIncludesFormsAndOpenAPIOperations(t *testing.T) {
	pages := []models.PageInfo{
		{URL: "https://example.com/search?q=test"},
	}
	forms := []models.FormInfo{
		{
			PageURL: "https://example.com/page",
			Action:  "https://example.com/upload",
			Method:  http.MethodPost,
			Inputs: []models.FormInput{
				{Name: "title", Type: "text"},
				{Name: "file", Type: "file"},
			},
		},
		{
			PageURL: "https://example.com/page",
			Action:  "https://example.com/filter",
			Method:  http.MethodGet,
			Inputs: []models.FormInput{
				{Name: "query", Type: "text"},
			},
		},
	}
	apiOps := []models.APIOperation{
		{
			URL:    "https://example.com/api/users/{id}",
			Method: http.MethodPost,
			ContentTypes: []string{
				"application/json",
				"multipart/form-data",
			},
			Params: []models.APIParameter{
				{Name: "id", In: "query", Type: "integer"},
				{Name: "name", In: "body", Type: "string"},
				{Name: "avatar", In: "multipart", Type: "string", Format: "binary", IsFile: true},
			},
		},
	}

	targets := collectTargets(pages, forms, apiOps, 10, 10)

	assertHasTarget(t, targets, "https://example.com/search?q=test", "q", "page", http.MethodGet, "query", false)
	assertHasTarget(t, targets, "https://example.com/upload", "title", "form", http.MethodPost, "multipart", false)
	assertHasTarget(t, targets, "https://example.com/upload", "file", "form", http.MethodPost, "multipart", true)
	assertHasTarget(t, targets, "https://example.com/filter", "query", "form", http.MethodGet, "query", false)
	assertHasTarget(t, targets, "https://example.com/api/users/1", "id", "openapi", http.MethodPost, "query", false)
	assertHasTarget(t, targets, "https://example.com/api/users/1", "name", "openapi", http.MethodPost, "json", false)
	assertHasTarget(t, targets, "https://example.com/api/users/1", "avatar", "openapi", http.MethodPost, "multipart", true)
}

func assertHasTarget(
	t *testing.T,
	targets []target,
	url string,
	param string,
	source string,
	method string,
	encoding string,
	isFile bool,
) {
	t.Helper()
	for _, item := range targets {
		if item.URL == url &&
			item.Param == param &&
			item.Source == source &&
			item.Method == method &&
			item.Encoding == encoding &&
			item.IsFile == isFile {
			return
		}
	}
	t.Fatalf("expected target %s %s %s %s %v", url, param, source, encoding, isFile)
}
