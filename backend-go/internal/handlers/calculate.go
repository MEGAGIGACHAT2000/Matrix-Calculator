package handlers

import (
	"net/http"
	"strings"
	"unicode/utf8"

	"Matrix/backend-go/internal/julia"
)

type calculateRequest struct {
	Expression string `json:"expression"`
	Stateful   *bool  `json:"stateful"`
}

type calculateResponse struct {
	OK        bool                `json:"ok"`
	Result    *julia.Result       `json:"result"`
	History   []julia.HistoryItem `json:"history"`
	Variables map[string]string   `json:"variables,omitempty"`
}

func (h *Handler) Calculate(w http.ResponseWriter, r *http.Request) {
	var req calculateRequest
	tooLarge, err := decodeJSON(r, &req)
	if tooLarge {
		writeError(w, http.StatusRequestEntityTooLarge,
			"Слишком большое тело запроса", "ParserError")
		return
	}
	if err != nil {
		writeError(w, http.StatusBadRequest,
			"Некорректный JSON", "ParserError")
		return
	}

	expr := strings.TrimSpace(req.Expression)
	if expr == "" {
		writeError(w, http.StatusBadRequest, "Пустое выражение", "ParserError")
		return
	}
	if utf8.RuneCountInString(expr) > h.Cfg.MaxExpressionLength {
		writeError(w, http.StatusBadRequest, "Выражение слишком длинное", "ParserError")
		return
	}

	stateful := true
	if req.Stateful != nil {
		stateful = *req.Stateful
	}

	sid := ""
	if stateful {
		sid = h.Sess.EnsureID(w, r)
	} else {
		sid = h.Sess.GetID(r)
	}

	resp, err := h.Julia.Compute(r.Context(), julia.ComputeRequest{
		SID:        sid,
		Expression: expr,
		Stateful:   stateful,
	})
	if err != nil {
		h.Logger.Error("julia compute failed",
			"error", err, "sid", sid, "expression", expr)
		writeError(w, http.StatusInternalServerError,
			"Внутренняя ошибка сервера", "ServerError")
		return
	}

	if !resp.OK {
		errType := resp.ErrorType
		if errType == "" {
			errType = "OperationError"
		}
		msg := resp.Error
		if msg == "" {
			msg = "Ошибка вычисления"
		}
		writeError(w, http.StatusBadRequest, msg, errType)
		return
	}

	history := resp.History
	if history == nil {
		history = []julia.HistoryItem{}
	}

	out := calculateResponse{
		OK:      true,
		Result:  resp.Result,
		History: history,
	}
	if stateful {
		out.Variables = resp.Variables
	}

	writeJSON(w, http.StatusOK, out)
}
