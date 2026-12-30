package handlers

import (
	"net/http"

	"Matrix/backend-go/web"
)

func (h *Handler) Index(w http.ResponseWriter, r *http.Request) {
	html := web.IndexHTML()
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-cache")
	_, _ = w.Write(html)
}

func StaticHandler() http.Handler {
	fs := http.FileServer(http.FS(web.StaticFS()))
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "public, max-age=3600")
		fs.ServeHTTP(w, r)
	})
}

func (h *Handler) NotFound(w http.ResponseWriter, r *http.Request) {
	writeError(w, http.StatusNotFound, "Маршрут не найден: "+r.URL.Path, "NotFound")
}
