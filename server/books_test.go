package main

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestBookStageAccess(t *testing.T) {
	a := &app{adminAccountID: token()}
	first, second := token(), token()
	t.Setenv("BOOK_STAGE_ACCOUNT_IDS", first+","+second)
	for _, id := range []string{first, second, a.adminAccountID, first[:8], token(), ""} {
		allowed := id == first || id == second || id == a.adminAccountID
		req := httptest.NewRequest("GET", "/api/books/stage?account_id="+first, nil)
		req = req.WithContext(context.WithValue(req.Context(), guestKey, id))
		if !allowed {
			for _, handler := range []func(http.ResponseWriter, *http.Request){a.importBook, a.deleteBook} {
				rec := httptest.NewRecorder()
				handler(rec, req)
				if rec.Code != 403 {
					t.Fatal("unauthorized stage write")
				}
			}
		}
		catalog := httptest.NewRecorder()
		a.bookCatalog(catalog, req)
		if catalog.Code != 200 || strings.Contains(catalog.Body.String(), stageName) != allowed {
			t.Fatal("catalog visibility mismatch")
		}
		stage := httptest.NewRecorder()
		req.SetPathValue("id", "last-bus")
		req.URL.RawQuery += "&page=1"
		a.bookPage(stage, req)
		if (allowed && stage.Code != 200) || (!allowed && stage.Code != 403) {
			t.Fatal("incorrect access decision")
		}
	}
}
