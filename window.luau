local store=require("./store")
local devices=require("./devices")
local route=require("./route")
local menus=require("./menus")
local glyphs=require("./glyphs")

local function command(id,title,fn,icon)
    tern.command({id=id,title="OpenBot · "..title,icon=icon or "sparkle",
        run=function(cx) menus.run(cx,fn) end})
end
local function current(fn)
    return function(cx) menus.current(cx,fn) end
end
local function refresh(cx)
    glyphs.refresh(cx,store.get())
end
local quiet=tern.kv.get("quiet")
if quiet==nil then quiet=store.root~=nil end
glyphs.quiet(quiet)
menus.onChange(refresh)
command("settings","현재 채널 설정",current(menus.settings),"gear")
command("channels","다른 세션 채널 설정",function(cx) menus.channels(cx,menus.settings) end)
command("view","호스트 통합 표시 전환",function(cx)
    local native=tern.kv.get("nativeHosts")~=true
    tern.kv.set("nativeHosts",native)
    refresh(cx)
    cx:toast("info",native and "기기별로 표시" or "채널별로 통합 표시")
end)
command("link","채널 서버 전환 · 연결 링크",current(menus.link))
command("devices","서버 연결 및 전환",menus.devices)
command("add","현재 채널에 팀원 연결",current(menus.add))
command("team","팀원 전환",current(function(cx,name) menus.team(cx,name,"open") end))
command("glyph","채널 글리프",current(menus.symbol))
command("ask","오케스트레이터에게 요청",current(menus.message))
command("send","팀원에게 메시지 보내기",current(function(cx,name) menus.team(cx,name,"send") end))
command("messages","최근 메시지",current(menus.messages))
command("status","작업 현황",menus.status)
command("details","실행 내역 접기 전환",function(cx)
    quiet=not quiet
    tern.kv.set("quiet",quiet)
    glyphs.quiet(quiet)
    cx:toast("info",quiet and "명령 미리보기 접힘" or "Tern 기본 실행 내역 표시","각 작업 제목을 눌러 상세 내용을 확인하세요.")
end)
tern.bind("cmd+alt+j","plugin.openbot-team.details")
tern.bind("cmd+alt+y","plugin.openbot-team.settings")
if store.root then
    local function file(id,title,path)
        command(id,title,function(cx) devices.localHost(cx) cx:open(path,"tab") end,"file")
    end
    file("intro","사용 안내",store.root.."/사용 안내.md")
    file("schedules","루틴과 예약 시간",store.root.."/루틴.md")
    for i,c in ipairs(store.workspace.channels) do
        file("channel"..i,c.name.." · 가져온 지침과 메모리",store.root.."/Channels/"..c.name.."/채널.md")
    end
    for i,p in ipairs(store.agents) do
        command("agent"..i,p.name,function(cx) devices.open(cx,store.localMember(p.name)) end)
    end
    local serial=0
    for _,channel in ipairs(store.names(store.links)) do
        for _,member in ipairs(store.links[channel].links or {}) do
            serial+=1
            command("remote"..serial,member.name.." · 원격 대화 열기",function(cx)
                local c=store.get().channels[channel]
                local m=c and c.members[member.name]
                if not m or c.archived or not devices.equal(m,member) then error("채널 연결을 다시 확인하세요.",0) end
                devices.open(cx,m)
            end)
        end
    end
    command("shared","공유 폴더",function(cx) devices.localHost(cx) cx:open(store.workspace.shared) end,"file")
end
tern.on("agent_finished",function(ev,cx)
    menus.run(cx,function(fresh) route.finished(ev,fresh) end)
end)
local function tick(cx)
    local ok,why=pcall(refresh,cx)
    if not ok then cx:toast("error","OpenBot",tostring(why)) return end
    tern.timer(2500,tick)
end
store.publish(store.get())
tern.timer(1,tick)
