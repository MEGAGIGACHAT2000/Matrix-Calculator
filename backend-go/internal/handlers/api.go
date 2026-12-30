package handlers

import (
	"net/http"

	"Matrix/backend-go/web"
)

func (h *Handler) Version(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{
		"name":    "matrix-calculator",
		"version": "1.0.0",
		"go":      true,
		"julia":   true,
	})
}

func (h *Handler) Capabilities(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{
		"functions": []string{
			"det", "inv", "rank", "solve", "trace", "transpose",
		},
		"attributes": []string{
			"T", "cols", "det", "inv", "is_square", "rank", "rows", "shape", "trace",
		},
		"operators": []string{"+", "-", "*", "/", "@", "**"},
		"examples": []string{
			"[[1,2],[3,4]] + [[5,6],[7,8]]",
			"A = [[1,2],[3,4]]; B = [[5,6],[7,8]]; A @ B",
			"det([[4,7],[2,6]])",
			"inv([[4,7],[2,6]])",
			"solve([[2,1],[-1,3]], [5, 10])",
			"[[1,2,3],[4,5,6]].T",
		},
	})
}

func (h *Handler) Reference(w http.ResponseWriter, r *http.Request) {
	data := web.ReferenceJSON()
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "public, max-age=3600")
	_, _ = w.Write(data)
}
