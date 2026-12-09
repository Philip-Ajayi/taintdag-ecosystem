package taintcodec

import "strconv"

// PageWindow bounds AVL offset queries so vm/qrender stays safely under Gno's 1 MiB response ceiling.
type PageWindow struct {
	Page    int
	Limit   int
	Offset  int
	Total   int
	HasPrev bool
	HasNext bool
}

func BuildPageWindow(total, page, limit, maxLimit int) PageWindow {
	if maxLimit <= 0 {
		maxLimit = 25
	}
	if limit <= 0 {
		limit = maxLimit
	}
	if limit > maxLimit {
		limit = maxLimit
	}
	if page < 1 {
		page = 1
	}

	offset := (page - 1) * limit
	if total < 0 {
		total = 0
	}
	if offset > total {
		offset = total
	}

	return PageWindow{
		Page:    page,
		Limit:   limit,
		Offset:  offset,
		Total:   total,
		HasPrev: page > 1,
		HasNext: offset+limit < total,
	}
}

// ParsePositiveInt parses a query parameter string with a safe fallback when missing or invalid.
func ParsePositiveInt(raw string, fallback int) int {
	if raw == "" {
		return fallback
	}
	v, err := strconv.Atoi(raw)
	if err != nil || v <= 0 {
		return fallback
	}
	return v
}
