-- Only chat agents on remote hosts use this window-local composer.
-- Never forward edits to a PTY, persist drafts, or retry a submission.
local devices=require("./devices")
local store=require("./store")
local M={}
local drafts,active,enabled={},nil,{}
local function hide()
    if not active then return end
    active=nil
    tern.ui.unmount("writing")
    tern.css("draftspace","")
end
local function target(cx)
    if cx.hosts:current().kind=="local" then return end
    local pane=cx.session:focused()
    for _,r in ipairs(devices.scan(cx).rows) do
        if r.pane==pane and r.h.kind~="local" and r.a.model and r.t.panes==1 then return r end
    end
end
local function deliver(cx,r,s)
    local live=target(cx)
    if not live or active~=r or r.pane~=live.pane or r.host~=live.host or r.a.cwd~=live.a.cwd
        or r.t.id~=live.t.id or r.t.name~=live.t.name or r.s.id~=live.s.id then
        error("대상이 바뀌었습니다. 원래 탭에서 다시 확인하세요.",0)
    end
    if live.h.state~="connected" then error("연결을 확인한 다음 다시 보내세요.",0) end
    if live.a.state=="waiting_input" then error("기본 입력에서 승인 요청을 먼저 확인하세요.",0) end
    local answer=cx.agents:try_ask(live.pane,s)
    if answer.status~="accepted" and answer.status~="queued" then
        error("다른 요청이 대기 중이거나 대화가 종료되었습니다.",0)
    end
    drafts[r.pane]=nil
    tern.ui.update("writing",{name=r.label})
    if answer.status=="queued" then cx:toast("info","Tern 전송 대기 중",r.label) end
end
local function show(cx,r)
    if active and r.pane==active.pane and r.host==active.host and r.t.id==active.t.id and r.s.id==active.s.id and r.t.name==active.t.name then return end
    hide()
    active=r
    local last=drafts[r.pane]
    local text=last and last.host==r.host and last.cwd==r.a.cwd and last.tab==r.t.id and last.text or ""
    tern.ui.mount("writing",{ui="draft",slot="overlay.panel",
        model={name=store.device(r.host,r.h.name).." · "..r.label,text=text},
        event=function(ev,fresh)
            if active~=r then return end
            if ev.key=="original" and ev.ev=="click" then
                enabled[r.pane]=nil
                hide()
                fresh.layout:focus(r.pane)
            elseif ev.key=="draft" then
                if ev.ev=="input" then
                    drafts[r.pane]={host=r.host,cwd=r.a.cwd,tab=r.t.id,text=ev.value}
                elseif ev.ev=="submit" and ev.value:find("%S") then
                    local ok,err=pcall(deliver,fresh,r,ev.value)
                    if not ok then fresh:toast("warning","원문을 입력칸에 유지했습니다",tostring(err)) end
                end
            end
        end,
        closed=function(reason,err,fresh)
            active=nil
            tern.css("draftspace","")
            if err then fresh:toast("error","로컬 입력",err) end
        end})
    tern.css("draftspace",".tn-pane.on.agent:not(.off) .tv-dock { margin-bottom:58px; } .tn-pane.on.agent:not(.off) .sf-dock .sf-editor.empty { visibility:hidden; }")
end
function M.sync(cx)
    local pane=cx.session:focused()
    if not pane or not enabled[pane] then hide() return end
    local r=target(cx)
    if r then show(cx,r) else hide() end
end
function M.toggle(cx)
    if active then
        local pane=active.pane
        enabled[pane]=nil
        hide()
        cx.layout:focus(pane)
    else
        local r=target(cx)
        if not r then cx:toast("info","단독 원격 채팅 탭에서 사용하세요.") return end
        enabled[r.pane]=true
        show(cx,r)
    end
end
tern.on("focus",function(_,cx) M.sync(cx) end)
tern.on("pane_closed",function(ev)
    enabled[ev.pane]=nil
    drafts[ev.pane]=nil
    if active and active.pane==ev.pane then hide() end
end)
return M
