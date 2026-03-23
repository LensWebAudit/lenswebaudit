package apidiscovery

import (
	"testing"

	"lenswebaudit/internal/models"
)

func TestParseJSONSpecExtractsOperationsAndParams(t *testing.T) {
	content := []byte(`{
	  "openapi": "3.0.0",
	  "paths": {
	    "/api/users/{id}": {
	      "get": {
	        "parameters": [
	          {"name":"id","in":"query","schema":{"type":"integer"}}
	        ]
	      },
	      "post": {
	        "requestBody": {
	          "content": {
	            "application/json": {
	              "schema": {
	                "type":"object",
	                "required":["name"],
	                "properties": {
	                  "name": {"type":"string"},
	                  "avatar": {"type":"string","format":"binary"}
	                }
	              }
	            },
	            "multipart/form-data": {
	              "schema": {
	                "type":"object",
	                "properties": {
	                  "avatar": {"type":"string","format":"binary"}
	                }
	              }
	            }
	          }
	        }
	      }
	    }
	  }
	}`)

	ops, paths, err := parseJSONSpec("https://example.com", "https://example.com/openapi.json", content)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if len(paths) != 1 || paths[0] != "https://example.com/api/users/1" {
		t.Fatalf("unexpected paths: %#v", paths)
	}
	if len(ops) != 2 {
		t.Fatalf("expected 2 operations, got %d", len(ops))
	}

	post := findOperation(ops, "POST")
	if post == nil {
		t.Fatal("expected POST operation")
	}
	if !containsContentType(post.ContentTypes, "application/json") || !containsContentType(post.ContentTypes, "multipart/form-data") {
		t.Fatalf("unexpected content types: %#v", post.ContentTypes)
	}
	if !hasParam(post, "name", "body", false) {
		t.Fatal("expected JSON body param name")
	}
	if !hasParam(post, "avatar", "multipart", true) {
		t.Fatal("expected multipart file param avatar")
	}
}

func findOperation(items []models.APIOperation, method string) *models.APIOperation {
	for i := range items {
		if items[i].Method == method {
			return &items[i]
		}
	}
	return nil
}

func containsContentType(items []string, expected string) bool {
	for _, item := range items {
		if item == expected {
			return true
		}
	}
	return false
}

func hasParam(op *models.APIOperation, name string, location string, isFile bool) bool {
	if op == nil {
		return false
	}
	for _, param := range op.Params {
		if param.Name == name && param.In == location && param.IsFile == isFile {
			return true
		}
	}
	return false
}
