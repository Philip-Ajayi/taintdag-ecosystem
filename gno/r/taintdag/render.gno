package taintdag

import (
	"strconv"
	"strings"

	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintcodec/v0"
	"gno.land/p/nt/markdown/sanitize/v0"
	"gno.land/p/nt/mux/v0"
)

const defaultRenderPageSize = 15

// Render serves paginated gnoweb markdown views safely bounded well below the 1 MiB vm/qrender limit.
func Render(path string) string {
	router := mux.NewRouter()
	router.NotFoundHandler = func(res *mux.ResponseWriter, req *mux.Request) {
		res.Write("# TaintDAG — Route Not Found\n\n")
		res.Write("Requested path `" + sanitize.InlineText(req.RawPath) + "` does not exist.\n")
	}

	router.HandleFunc("", renderOverview)
	router.HandleFunc("nodes", renderNodesPage)
	router.HandleFunc("nodes/{id}", renderNodeDetail)
	router.HandleFunc("holds", renderHoldsPage)
	router.HandleFunc("history", renderHistoryPage)

	return router.Render(path)
}

func renderOverview(res *mux.ResponseWriter, _ *mux.Request) {
	approved, holds, drafts := 0, 0, 0
	nodes.Iterate("", "", func(_ string, val any) bool {
		n := val.(*WorkNode)
		switch n.Status {
		case StatusApproved:
			approved++
		case StatusChangeOrderHold:
			holds++
		default:
			drafts++
		}
		return false
	})

	res.Write("# TaintDAG Specification Dependency Engine\n\n")
	res.Write("- **Coordinator:** `" + sanitize.InlineText(coordinator.String()) + "`\n")
	res.Write("- **Total Work Packages:** " + strconv.Itoa(nodes.Size()) + "\n")
	res.Write("- **Approved:** " + strconv.Itoa(approved) + " | **Draft:** " + strconv.Itoa(drafts) + " | **Change Order Hold:** " + strconv.Itoa(holds) + "\n")
	res.Write("- **Open Dossiers:** " + strconv.Itoa(dossiers.Size()) + " | **History Entries:** " + strconv.Itoa(historyLog.Size()) + " (Scavenge Queue: " + strconv.Itoa(resolvedQueue.Size()) + ")\n\n")
	res.Write("### Views\n\n")
	res.Write("- [Work Packages (?page=1)](nodes?page=1)\n")
	res.Write("- [Change Order Holds (?page=1)](holds?page=1)\n")
	res.Write("- [Revision History (?page=1)](history?page=1)\n")
}

func renderNodesPage(res *mux.ResponseWriter, req *mux.Request) {
	page, limit := extractPageParams(req.RawPath)
	win := taintcodec.BuildPageWindow(nodes.Size(), page, limit, 25)

	res.Write("# Work Packages (Page " + strconv.Itoa(win.Page) + ")\n\n")
	res.Write("| Node ID | Discipline | Epoch | Status | Cumulative Used | Parents |\n")
	res.Write("| :--- | :--- | :--- | :--- | :--- | :--- |\n")

	nodes.IterateByOffset(win.Offset, win.Limit, func(_ string, val any) bool {
		n := val.(*WorkNode)
		res.Write("| [" + sanitize.InlineText(n.ID) + "](nodes/" + sanitize.InlineText(n.ID) + ") | " +
			sanitize.InlineText(n.Discipline) + " | " +
			strconv.FormatUint(n.SpecEpoch, 10) + " | " +
			sanitize.InlineText(n.Status) + " | " +
			strconv.FormatInt(n.CumulativePrimary, 10) + " | " +
			strconv.Itoa(len(n.Parents)) + " |\n")
		return false
	})

	writePagerFooter(res, "nodes", win)
}

func renderNodeDetail(res *mux.ResponseWriter, req *mux.Request) {
	id := req.GetVar("id")
	raw := nodes.Get(id)
	if raw == nil {
		res.Write("# Unknown Work Package\n\nNo node registered for `" + sanitize.InlineText(id) + "`.\n")
		return
	}
	n := raw.(*WorkNode)

	res.Write("# " + sanitize.InlineText(n.ID) + " — " + sanitize.InlineText(n.Title) + "\n\n")
	res.Write("- **Status:** `" + sanitize.InlineText(n.Status) + "` (`" + sanitize.InlineText(n.HoldReason) + "`)\n")
	res.Write("- **Discipline:** `" + sanitize.InlineText(n.Discipline) + "` | **SpecEpoch:** " + strconv.FormatUint(n.SpecEpoch, 10) + "\n")
	res.Write("- **IFC GUID:** `" + sanitize.InlineText(n.IfcGUID) + "`\n")
	res.Write("- **ParamDigest:** `" + sanitize.InlineText(n.ParamDigest) + "`\n")
	if n.SealedVaultURI != "" {
		res.Write("- **Sealed Vault URI:** `" + sanitize.InlineText(n.SealedVaultURI) + "`\n")
	}
	res.Write("- **Lead PE:** `" + sanitize.InlineText(n.LeadPE.String()) + "` | **Subcontractor:** `" + sanitize.InlineText(n.Subcontractor.String()) + "`\n")
	res.Write("- **Supply Vector:** `" + formatIntSlice(n.Params) + "`\n")
	res.Write("- **Cumulative Consumed:** Primary=`" + strconv.FormatInt(n.CumulativePrimary, 10) + "`, Secondary=`" + strconv.FormatInt(n.CumulativeSecondary, 10) + "`\n\n")

	if len(n.Parents) == 0 {
		res.Write("_Root node (0 upstream dependencies)._\n")
		return
	}
	res.Write("## Upstream Edges\n\n")
	res.Write("| Parent | Discipline | Pinned Epoch | Demand Vector | Accounted | Adapter |\n")
	res.Write("| :--- | :--- | :--- | :--- | :--- | :--- |\n")
	for i := 0; i < len(n.Parents); i++ {
		e := n.Parents[i]
		adapter := e.RequiredAdapter
		if adapter == "" {
			adapter = "direct"
		}
		res.Write("| [" + sanitize.InlineText(e.ParentID) + "](nodes/" + sanitize.InlineText(e.ParentID) + ") | " +
			sanitize.InlineText(e.EdgeDiscipline) + " | " +
			strconv.FormatUint(e.PinnedEpoch, 10) + " | `" +
			formatIntSlice(e.DemandParams) + "` | " +
			strconv.FormatInt(e.AccountedPrimary, 10) + " | `" +
			sanitize.InlineText(adapter) + "` |\n")
	}
}

func renderHoldsPage(res *mux.ResponseWriter, req *mux.Request) {
	page, limit := extractPageParams(req.RawPath)
	win := taintcodec.BuildPageWindow(dossiers.Size(), page, limit, 25)

	res.Write("# Change Order Dossiers (Page " + strconv.Itoa(win.Page) + ")\n\n")
	res.Write("| Dossier | Node | Blocker | Reason | Util (bps) | Margin | Resolved |\n")
	res.Write("| :--- | :--- | :--- | :--- | :--- | :--- | :--- |\n")

	dossiers.IterateByOffset(win.Offset, win.Limit, func(_ string, val any) bool {
		d := val.(*HoldDossier)
		res.Write("| #" + strconv.FormatUint(d.DossierID, 10) + " | " +
			sanitize.InlineText(d.NodeID) + " | " +
			sanitize.InlineText(d.BlockerParentID) + " | " +
			sanitize.InlineText(d.ReasonCode) + " | " +
			strconv.FormatInt(d.UtilBps, 10) + " | " +
			strconv.FormatInt(d.Margin, 10) + " | " +
			strconv.FormatBool(d.Resolved) + " |\n")
		return false
	})

	writePagerFooter(res, "holds", win)
}

func renderHistoryPage(res *mux.ResponseWriter, req *mux.Request) {
	page, limit := extractPageParams(req.RawPath)
	win := taintcodec.BuildPageWindow(historyLog.Size(), page, limit, 25)

	res.Write("# Spec & Verification History (Page " + strconv.Itoa(win.Page) + ")\n\n")
	res.Write("| Seq | Node | Epoch | Kind | Height | Resolved | Summary |\n")
	res.Write("| :--- | :--- | :--- | :--- | :--- | :--- | :--- |\n")

	historyLog.IterateByOffset(win.Offset, win.Limit, func(_ string, val any) bool {
		h := val.(*HistoryRecord)
		res.Write("| " + strconv.FormatUint(h.SeqID, 10) + " | " +
			sanitize.InlineText(h.NodeID) + " | " +
			strconv.FormatUint(h.Epoch, 10) + " | " +
			sanitize.InlineText(h.Kind) + " | " +
			strconv.FormatInt(h.Height, 10) + " | " +
			strconv.FormatBool(h.Resolved) + " | " +
			sanitize.InlineText(h.Summary) + " |\n")
		return false
	})

	writePagerFooter(res, "history", win)
}

// GetSnapshotJSON returns paginated structured project state for ABCI vm/qeval clients.
func GetSnapshotJSON(page, limit int) string {
	win := taintcodec.BuildPageWindow(nodes.Size(), page, limit, 50)
	var b strings.Builder
	b.WriteString(`{"coordinator":"`)
	b.WriteString(jsonEscape(coordinator.String()))
	b.WriteString(`","totalNodes":`)
	b.WriteString(strconv.Itoa(nodes.Size()))
	b.WriteString(`,"totalDossiers":`)
	b.WriteString(strconv.Itoa(dossiers.Size()))
	b.WriteString(`,"historySize":`)
	b.WriteString(strconv.Itoa(historyLog.Size()))
	b.WriteString(`,"scavengeQueue":`)
	b.WriteString(strconv.Itoa(resolvedQueue.Size()))
	b.WriteString(`,"nodes":[`)

	first := true
	nodes.IterateByOffset(win.Offset, win.Limit, func(_ string, val any) bool {
		n := val.(*WorkNode)
		if !first {
			b.WriteByte(',')
		}
		first = false
		writeNodeJSON(&b, n)
		return false
	})

	b.WriteString(`],"dossiers":[`)
	firstD := true
	dossiers.IterateByOffset(0, 50, func(_ string, val any) bool {
		d := val.(*HoldDossier)
		if !firstD {
			b.WriteByte(',')
		}
		firstD = false
		writeDossierJSON(&b, d)
		return false
	})

	b.WriteString(`],"history":[`)
	firstH := true
	historyLog.IterateByOffset(0, 50, func(_ string, val any) bool {
		h := val.(*HistoryRecord)
		if !firstH {
			b.WriteByte(',')
		}
		firstH = false
		writeHistoryJSON(&b, h)
		return false
	})
	b.WriteString(`]}`)
	return b.String()
}

func writeNodeJSON(b *strings.Builder, n *WorkNode) {
	b.WriteString(`{"id":"`)
	b.WriteString(jsonEscape(n.ID))
	b.WriteString(`","title":"`)
	b.WriteString(jsonEscape(n.Title))
	b.WriteString(`","discipline":"`)
	b.WriteString(jsonEscape(n.Discipline))
	b.WriteString(`","ifcGuid":"`)
	b.WriteString(jsonEscape(n.IfcGUID))
	b.WriteString(`","leadPE":"`)
	b.WriteString(jsonEscape(n.LeadPE.String()))
	b.WriteString(`","subcontractor":"`)
	b.WriteString(jsonEscape(n.Subcontractor.String()))
	b.WriteString(`","paramDigest":"`)
	b.WriteString(jsonEscape(n.ParamDigest))
	b.WriteString(`","sealedVaultUri":"`)
	b.WriteString(jsonEscape(n.SealedVaultURI))
	b.WriteString(`","specEpoch":`)
	b.WriteString(strconv.FormatUint(n.SpecEpoch, 10))
	b.WriteString(`,"lastHeight":`)
	b.WriteString(strconv.FormatInt(n.LastHeight, 10))
	b.WriteString(`,"status":"`)
	b.WriteString(jsonEscape(n.Status))
	b.WriteString(`","holdReason":"`)
	b.WriteString(jsonEscape(n.HoldReason))
	b.WriteString(`","activeDossierId":`)
	b.WriteString(strconv.FormatUint(n.ActiveDossierID, 10))
	b.WriteString(`,"cumulativePrimary":`)
	b.WriteString(strconv.FormatInt(n.CumulativePrimary, 10))
	b.WriteString(`,"cumulativeSecondary":`)
	b.WriteString(strconv.FormatInt(n.CumulativeSecondary, 10))
	b.WriteString(`,"params":[`)
	for i := 0; i < len(n.Params); i++ {
		if i > 0 {
			b.WriteByte(',')
		}
		b.WriteString(strconv.FormatInt(n.Params[i], 10))
	}
	b.WriteString(`],"parents":[`)
	for i := 0; i < len(n.Parents); i++ {
		e := n.Parents[i]
		if i > 0 {
			b.WriteByte(',')
		}
		b.WriteString(`{"parentId":"`)
		b.WriteString(jsonEscape(e.ParentID))
		b.WriteString(`","edgeDiscipline":"`)
		b.WriteString(jsonEscape(e.EdgeDiscipline))
		b.WriteString(`","pinnedEpoch":`)
		b.WriteString(strconv.FormatUint(e.PinnedEpoch, 10))
		b.WriteString(`,"requiredAdapter":"`)
		b.WriteString(jsonEscape(e.RequiredAdapter))
		b.WriteString(`","accountedPrimary":`)
		b.WriteString(strconv.FormatInt(e.AccountedPrimary, 10))
		b.WriteString(`,"accountedSecondary":`)
		b.WriteString(strconv.FormatInt(e.AccountedSecondary, 10))
		b.WriteString(`,"demandParams":[`)
		for j := 0; j < len(e.DemandParams); j++ {
			if j > 0 {
				b.WriteByte(',')
			}
			b.WriteString(strconv.FormatInt(e.DemandParams[j], 10))
		}
		b.WriteString(`]}`)
	}
	b.WriteString(`]}`)
}

func writeDossierJSON(b *strings.Builder, d *HoldDossier) {
	b.WriteString(`{"dossierId":`)
	b.WriteString(strconv.FormatUint(d.DossierID, 10))
	b.WriteString(`,"nodeId":"`)
	b.WriteString(jsonEscape(d.NodeID))
	b.WriteString(`","blockerParentId":"`)
	b.WriteString(jsonEscape(d.BlockerParentID))
	b.WriteString(`","reasonCode":"`)
	b.WriteString(jsonEscape(d.ReasonCode))
	b.WriteString(`","utilBps":`)
	b.WriteString(strconv.FormatInt(d.UtilBps, 10))
	b.WriteString(`,"margin":`)
	b.WriteString(strconv.FormatInt(d.Margin, 10))
	b.WriteString(`,"height":`)
	b.WriteString(strconv.FormatInt(d.Height, 10))
	b.WriteString(`,"resolved":`)
	b.WriteString(strconv.FormatBool(d.Resolved))
	b.WriteString(`,"resolutionNote":"`)
	b.WriteString(jsonEscape(d.ResolutionNote))
	b.WriteString(`"}`)
}

func writeHistoryJSON(b *strings.Builder, h *HistoryRecord) {
	b.WriteString(`{"seqId":`)
	b.WriteString(strconv.FormatUint(h.SeqID, 10))
	b.WriteString(`,"nodeId":"`)
	b.WriteString(jsonEscape(h.NodeID))
	b.WriteString(`","epoch":`)
	b.WriteString(strconv.FormatUint(h.Epoch, 10))
	b.WriteString(`,"kind":"`)
	b.WriteString(jsonEscape(h.Kind))
	b.WriteString(`","summary":"`)
	b.WriteString(jsonEscape(h.Summary))
	b.WriteString(`","height":`)
	b.WriteString(strconv.FormatInt(h.Height, 10))
	b.WriteString(`,"resolved":`)
	b.WriteString(strconv.FormatBool(h.Resolved))
	b.WriteString(`}`)
}

func writePagerFooter(res *mux.ResponseWriter, route string, win taintcodec.PageWindow) {
	res.Write("\n")
	if win.HasPrev {
		res.Write("[Prev](" + route + "?page=" + strconv.Itoa(win.Page-1) + "&limit=" + strconv.Itoa(win.Limit) + ") ")
	}
	if win.HasNext {
		res.Write("[Next](" + route + "?page=" + strconv.Itoa(win.Page+1) + "&limit=" + strconv.Itoa(win.Limit) + ")")
	}
	res.Write("\n")
}

func extractPageParams(rawPath string) (int, int) {
	page := 1
	limit := defaultRenderPageSize
	qIdx := strings.IndexByte(rawPath, '?')
	if qIdx < 0 || qIdx+1 >= len(rawPath) {
		return page, limit
	}
	parts := strings.Split(rawPath[qIdx+1:], "&")
	for i := 0; i < len(parts); i++ {
		kv := strings.SplitN(parts[i], "=", 2)
		if len(kv) != 2 {
			continue
		}
		if kv[0] == "page" {
			page = taintcodec.ParsePositiveInt(kv[1], 1)
		} else if kv[0] == "limit" {
			limit = taintcodec.ParsePositiveInt(kv[1], defaultRenderPageSize)
		}
	}
	return page, limit
}

func formatIntSlice(vals []int64) string {
	if len(vals) == 0 {
		return "[]"
	}
	var b strings.Builder
	b.WriteByte('[')
	for i := 0; i < len(vals); i++ {
		if i > 0 {
			b.WriteString(", ")		}
		b.WriteString(strconv.FormatInt(vals[i], 10))
	}
	b.WriteByte(']')
	return b.String()
}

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
