local directory=require("./directory")
local teams=require("./teams")
local compose=require("./compose")
local store=require("./store")
local devices=require("./devices")
local route=require("./route")
local bridge=require("./bridge")
local menus=require("./menus")
local glyphs=require("./glyphs")

local function command(id,title,fn,icon)
    tern.command({id=id,title="OpenBot · "..title,icon=icon or "sparkle",
        run=function(cx) menus.run(cx,fn) end})
end
local function current(fn)
    return function(cx) menus.current(cx,fn) end
end
local function refresh(cx,change)
    glyphs.syncDetails(cx)
    local db=store.get()
    local renamed=devices.followRenames(cx,db,route.live)
    glyphs.refresh(cx,db)
    compose.sync(cx)
    directory.focusChanged(cx)
    if change or renamed then directory.sync(cx,false) end
end
menus.onChange(refresh)
teams.changed=refresh
command("arrange","팀 편집 · 드래그로 이동",teams.toggle)
tern.bind("cmd+alt+u","plugin.openbot-team.arrange")
command("settings","현재 채널 설정",current(menus.settings),"gear")
command("channels","다른 세션 채널 설정",function(cx) menus.channels(cx,menus.settings) end)
command("view","호스트 통합 표시 전환",function(cx)
    local native=tern.kv.get("nativeHosts")~=true
    tern.kv.set("nativeHosts",native)
    if store.registry then store.save(store.get()) end
    refresh(cx,true)
    cx:toast("info",native and "기기별로 표시" or "채널별로 통합 표시")
end)
command("link","채널 서버 전환 · 연결 링크",current(menus.link))
command("directory","팀 명단 동기화",directory.select)
command("roster","기기별 팀 명단",directory.roster)
command("devices","서버 연결 및 전환",menus.devices)
command("add","현재 채널에 팀원 연결",current(menus.add))
command("team","팀원 전환",current(function(cx,name) menus.team(cx,name,"open") end))
command("glyph","채널 글리프",current(menus.symbol))
command("ask","오케스트레이터에게 요청",current(menus.message))
command("send","팀원에게 메시지 보내기",current(function(cx,name) menus.team(cx,name,"send") end))
command("messages","최근 메시지",current(menus.messages))
command("status","작업 현황",menus.status)
command("details","실행 내역 접기 전환",glyphs.toggleDetails)
command("compose","원격 채팅 로컬 입력 전환",compose.toggle)
tern.bind("cmd+alt+m","plugin.openbot-team.compose")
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
                local match
                for _,c in pairs(store.get().channels) do
                    local m=c.members[member.name]
                    if m and not c.archived and m.host==member.host and m.tab==member.tab and m.cwd==member.cwd then
                        if match then error("같은 역할이 중복됩니다.",0) end
                        match=m
                    end
                end
                if not match then error("채널 연결을 다시 확인하세요.",0) end
                devices.open(cx,match)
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
tern.timer(600,directory.start)
tern.timer(350,bridge.start)
