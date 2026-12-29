-- A window mount. Its events stay inside the desktop process, including IME edits.
local function field(ui,m)
    ui.el("draft","dock","input")
    ui.classes("draft","local-draft")
    ui.attr("draft","placeholder","이 기기에서 작성 · Enter로 보내기")
    ui.attr("draft","aria-label",m.name.." 로컬 입력")
    ui.field("draft",m.text or "")
    ui.bind("draft","input")
    ui.bind("draft","submit")
    ui.layer("dock","sheet",{trap="none",focus="draft"})
end
return {
    mount=function(ui,m)
        ui.el("dock","","div")
        ui.classes("dock","local-dock")
        ui.el("origin","dock","span")
        ui.classes("origin","recipient")
        ui.text("origin",m.name)
        ui.el("original","dock","button")
        ui.classes("original","original")
        ui.text("original","기본 입력")
        ui.attr("original","title","첨부와 명령은 원래 입력창 이용 · ⌥⌘M")
        ui.bind("original","click")
        field(ui,m)
    end,
    update=function(ui,m)
        -- Replacing the accepted field also clears its undo history.
        ui.remove("draft")
        field(ui,m)
    end,
}
