package main

import (
	_ "embed"
	"errors"
	"github.com/jackc/pgx/v5"
	"io"
	"net/http"
	"os"
	"strconv"
	"strings"
	"unicode/utf8"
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
	rows, err := a.db.Query(r.Context(), "SELECT id,title,cardinality(pages) FROM stage_books ORDER BY created_at DESC,id")
	if err != nil {
		a.internal(w, err)
		return
	}
	defer rows.Close()
	books := []bookInfo{}
	for rows.Next() {
		var b bookInfo
		if err = rows.Scan(&b.ID, &b.Title, &b.Pages); err != nil {
			a.internal(w, err)
			return
		}
		books = append(books, b)
	}
	if err = rows.Err(); err != nil {
		a.internal(w, err)
		return
	}
	books = append(books, bookInfo{"last-bus", "末班车开往昨天", 1})
	jsonOut(w, 200, map[string]any{"title": stageName, "books": books, "can_import": true})
}

type bookInfo struct {
	ID    string `json:"id"`
	Title string `json:"title"`
	Pages int    `json:"pages"`
}

func splitBook(s string) []string {
	var pages []string
	var page strings.Builder
	flush := func() {
		if page.Len() > 0 {
			pages = append(pages, strings.TrimSpace(page.String()))
			page.Reset()
		}
	}
	for _, line := range strings.Split(strings.ReplaceAll(s, "\r", "\n"), "\n") {
		line = strings.TrimSpace(line)
		if line == "" {
			continue
		}
		for len(line) > 16000 {
			flush()
			i := 16000
			for !utf8.RuneStart(line[i]) {
				i--
			}
			pages = append(pages, line[:i])
			line = line[i:]
		}
		if page.Len()+len(line) > 16000 {
			flush()
		}
		page.WriteString(line)
		page.WriteByte('\n')
	}
	flush()
	return pages
}
func (a *app) importBook(w http.ResponseWriter, r *http.Request) {
	if !a.canVisitStage(r) {
		fail(w, 403, "没有该分区的书籍管理权限")
		return
	}
	raw, err := io.ReadAll(http.MaxBytesReader(w, r.Body, 16<<20))
	if err != nil {
		fail(w, 413, "文件读取失败，单本最多 16 MiB")
		return
	}
	title := strings.TrimSpace(r.URL.Query().Get("title"))
	if title == "" {
		title = "未命名读物"
	}
	pages := splitBook(strings.TrimPrefix(strings.ToValidUTF8(strings.ReplaceAll(string(raw), "\x00", ""), ""), "\uFEFF"))
	if len(pages) == 0 {
		fail(w, 400, "没有读到正文")
		return
	}
	id := hash(title + "\x00" + string(raw))
	_, err = a.db.Exec(r.Context(), "INSERT INTO stage_books(id,title,pages) VALUES($1,$2,$3) ON CONFLICT DO NOTHING", id, title, pages)
	if err != nil {
		a.internal(w, err)
		return
	}
	jsonOut(w, 200, bookInfo{id, title, len(pages)})
}
func (a *app) bookPage(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "private, no-store")
	if !a.canVisitStage(r) {
		fail(w, 403, "这个分区暂未对你开放")
		return
	}
	n, err := strconv.Atoi(r.URL.Query().Get("page"))
	if err != nil || n < 1 || n > 100000 {
		fail(w, 400, "页码不正确")
		return
	}
	id := r.PathValue("id")
	body := sampleText
	if id != "last-bus" || n != 1 {
		err = a.db.QueryRow(r.Context(), "SELECT pages[$2] FROM stage_books WHERE id=$1 AND cardinality(pages)>=$2", id, n).Scan(&body)
		if errors.Is(err, pgx.ErrNoRows) {
			fail(w, 404, "找不到这一页")
			return
		}
		if err != nil {
			a.internal(w, err)
			return
		}
	}
	jsonOut(w, 200, map[string]string{"body": body})
}

func (a *app) deleteBook(w http.ResponseWriter, r *http.Request) {
	if !a.canVisitStage(r) {
		fail(w, 403, "没有该分区的书籍管理权限")
		return
	}
	result, err := a.db.Exec(r.Context(), "DELETE FROM stage_books WHERE id=$1", r.PathValue("id"))
	if err != nil {
		a.internal(w, err)
		return
	}
	if result.RowsAffected() == 0 {
		fail(w, 404, "书籍不存在或已删除")
		return
	}
	jsonOut(w, 200, map[string]bool{"ok": true})
}
