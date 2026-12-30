package handlers

import "net/http"

func (h *Handler) Reset(w http.ResponseWriter, r *http.Request) {
	sid := h.Sess.GetID(r)
	if sid != "" {
		if err := h.Julia.Reset(r.Context(), sid); err != nil {
			h.Logger.Warn("julia reset failed", "error", err, "sid", sid)
			writeError(w, http.StatusInternalServerError, "Не удалось сбросить состояние", "ServerError")
			return
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":      true,
		"message": "Состояние сброшено",
	})
}
