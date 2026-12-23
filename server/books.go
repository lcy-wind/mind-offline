package main

import (
	_ "embed"
	"net/http"
	"os"
	"strings"
)

func (a *app) canVisitStage(r *http.Request) bool {
	id, _ := r.Context().Value(guestKey).(string)
	if id == "" {
		return false
	}
	if id == a.adminAccountID {
		return true
	}
	for _, allowed := range strings.Split(os.Getenv("BOOK_STAGE_ACCOUNT_IDS"), ",") {
		if id == strings.TrimSpace(allowed) {
			return true
		}
	}
	return false
}

//go:embed book_sample.txt
var sampleText string

const stageName = "男神表演区"

func (a *app) bookCatalog(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "private, no-store")
	sections := []string{}
	if a.canVisitStage(r) {
		sections = append(sections, stageName)
	}
	jsonOut(w, 200, map[string]any{"sections": sections})
}

func (a *app) bookStage(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "private, no-store")
	if !a.canVisitStage(r) {
		fail(w, 403, "这个分区暂未对你开放")
		return
	}
	jsonOut(w, 200, map[string]string{"title": stageName, "book": "末班车开往昨天", "body": sampleText})
}
