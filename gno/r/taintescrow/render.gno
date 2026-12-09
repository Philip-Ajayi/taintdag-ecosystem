package taintescrow

import (
	"strconv"
	"strings"

	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintcodec/v0"
	"gno.land/p/nt/markdown/sanitize/v0"
	"gno.land/p/nt/mux/v0"
)

func jsonEscape(s string) string {
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		c := s[i]
		switch c {
		case '"':
			b.WriteString(`\"`)
		case '\\':
			b.WriteString(`\\`)
		case '\n':
			b.WriteString(`\n`)
		case '\r':
			b.WriteString(`\r`)
		case '\t':
			b.WriteString(`\t`)
		default:
			if c < 0x20 {
				b.WriteByte(' ')
			} else {
				b.WriteByte(c)
			}
		}
	}
	return b.String()
}

func Render(path string) string {
	router := mux.NewRouter()
	router.NotFoundHandler = func(res *mux.ResponseWriter, req *mux.Request) {
		res.Write("# TaintEscrow — Unknown Path\n\n`" + sanitize.InlineText(req.RawPath) + "`\n")
	}
	router.HandleFunc("", renderHome)
	router.HandleFunc("escrow/{id}", renderDetail)
	return router.Render(path)
}

func renderHome(res *mux.ResponseWriter, req *mux.Request) {
	page := 1
	if idx := strings.Index(req.RawPath, "page="); idx >= 0 {
		page = taintcodec.ParsePositiveInt(req.RawPath[idx+5:], 1)
	}
	win := taintcodec.BuildPageWindow(escrows.Size(), page, 20, 25)

	res.Write("# TaintEscrow Milestone Progress Draws\n\n")
	res.Write("- **Total Locked:** " + strconv.FormatInt(totalLocked, 10) + " ugnot\n")
	res.Write("- **Total Escrows:** " + strconv.Itoa(escrows.Size()) + "\n\n")
	res.Write("| ID | Node | Amount (ugnot) | Status | Deadline Height |\n")
	res.Write("| :--- | :--- | :--- | :--- | :--- |\n")

	escrows.IterateByOffset(win.Offset, win.Limit, func(_ string, val any) bool {
		e := val.(*DrawEscrow)
		res.Write("| [#" + strconv.FormatUint(e.EscrowID, 10) + "](escrow/" + strconv.FormatUint(e.EscrowID, 10) + ") | " +
			sanitize.InlineText(e.NodeID) + " | " +
			strconv.FormatInt(e.AmountUgnot, 10) + " | " +
			sanitize.InlineText(e.Status) + " | " +
			strconv.FormatInt(e.DeadlineH, 10) + " |\n")
		return false
	})
}

func renderDetail(res *mux.ResponseWriter, req *mux.Request) {
	rawID := req.GetVar("id")
	id, err := strconv.ParseUint(rawID, 10, 64)
	if err != nil {
		res.Write("# Invalid Escrow ID\n")
		return
	}
	raw := escrows.Get(taintcodec.PadUint64(id))
	if raw == nil {
		res.Write("# Escrow Not Found\n")
		return
	}
	e := raw.(*DrawEscrow)
	res.Write("# Escrow #" + strconv.FormatUint(e.EscrowID, 10) + "\n\n")
	res.Write("- **Bound Work Package:** `" + sanitize.InlineText(e.NodeID) + "`\n")
	res.Write("- **Amount:** " + strconv.FormatInt(e.AmountUgnot, 10) + " ugnot\n")
	res.Write("- **Status:** `" + sanitize.InlineText(e.Status) + "`\n")
	res.Write("- **Depositor:** `" + sanitize.InlineText(e.Depositor.String()) + "`\n")
	res.Write("- **Recipient:** `" + sanitize.InlineText(e.Recipient.String()) + "`\n")
	res.Write("- **Arbiter:** `" + sanitize.InlineText(e.Arbiter.String()) + "`\n")
	if e.DisputeNote != "" {
		res.Write("- **Dispute Note:** " + sanitize.InlineText(e.DisputeNote) + "\n")
	}
	if e.SettledReason != "" {
		res.Write("- **Settlement Reason:** " + sanitize.InlineText(e.SettledReason) + "\n")
	}
}

// GetEscrowsJSON returns bounded escrow list JSON for vm/qeval frontend queries.
func GetEscrowsJSON(page, limit int) string {
	win := taintcodec.BuildPageWindow(escrows.Size(), page, limit, 50)
	var b strings.Builder
	b.WriteString(`{"totalLockedUgnot":`)
	b.WriteString(strconv.FormatInt(totalLocked, 10))
	b.WriteString(`,"totalCount":`)
	b.WriteString(strconv.Itoa(escrows.Size()))
	b.WriteString(`,"escrows":[`)

	first := true
	escrows.IterateByOffset(win.Offset, win.Limit, func(_ string, val any) bool {
		e := val.(*DrawEscrow)
		if !first {
			b.WriteByte(',')
		}
		first = false
		b.WriteString(`{"escrowId":`)
		b.WriteString(strconv.FormatUint(e.EscrowID, 10))
		b.WriteString(`,"nodeId":"`)
		b.WriteString(jsonEscape(e.NodeID))
		b.WriteString(`","depositor":"`)
		b.WriteString(e.Depositor.String())
		b.WriteString(`","recipient":"`)
		b.WriteString(e.Recipient.String())
		b.WriteString(`","arbiter":"`)
		b.WriteString(e.Arbiter.String())
		b.WriteString(`","amountUgnot":`)
		b.WriteString(strconv.FormatInt(e.AmountUgnot, 10))
		b.WriteString(`,"deadlineH":`)
		b.WriteString(strconv.FormatInt(e.DeadlineH, 10))
		b.WriteString(`,"status":"`)
		b.WriteString(e.Status)
		b.WriteString(`","disputeNote":"`)
		b.WriteString(jsonEscape(e.DisputeNote))
		b.WriteString(`","settledReason":"`)
		b.WriteString(jsonEscape(e.SettledReason))
		b.WriteString(`"}`)
		return false
	})
	b.WriteString(`]}`)
	return b.String()
}
