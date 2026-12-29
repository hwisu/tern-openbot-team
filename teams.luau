local devices=require("./devices")
local store=require("./store")
local route=require("./route")
local glyphs=require("./glyphs")
local M={}
local editing

-- Sessions are native to each host. Create only the missing half on that
-- same host, so neither a process nor its chat history changes machines.
local function relocate(cx,r,name,scan)
    if r.s.name==name then return end
    if r.s.locked then error("잠긴 세션입니다.",0) end
    local dst
    for _,s in ipairs(cx.sessions:list()) do
        if s.name==name and s.host==r.s.host then
            if dst or s.locked then error("대상 세션이 중복되거나 잠겨 있습니다.",0) end
            dst=s
        end
    end
    if not dst and r.s.tabs==1 then
        local ok,why=cx.layout:rename_session(r.s.id,name)
        if not ok then error(why or "세션 이름 변경 실패",0) end
        return
    end
    local old=cx.session:focused()
    local blank
    if not dst then
        if cx.hosts:current().id~=r.s.host then cx.hosts:switch(r.s.host) end
        if cx.hosts:current().id~=r.s.host then error("기기 전환 실패",0) end
        dst=cx.sessions:create({name=name,cwd=r.a.cwd})
        if dst.host~=r.s.host or dst.name~=name then error("새 세션을 확인하세요.",0) end
        for _,t in ipairs(cx.session:tabs()) do
            if dst.id==t.session and t.panes==1 and not t.name and dst.tabs==1 then blank=t.pane end
        end
    else
        for _,t in ipairs(scan.tabs) do
            if t.session==dst.id and t.name==r.t.name then error("대상에 같은 이름의 탭이 있습니다.",0) end
        end
    end
    local tab,err=cx.layout:move_to_new_tab(r.pane,dst.id,{focus=false})
    if tab then
        cx.layout:name_tab(tab,r.t.name)
        if blank and blank~=r.pane then cx.layout:close(blank) end
    end
    if old and cx.session:focused()~=old then cx.layout:focus(old) end
    if not tab then error(err or "탭 이동 거절",0) end
end

local function move(cx,person,to,revision)
    local db=store.get()
    if db.revision~=revision then error("명단이 바뀌었습니다. 다시 시도하세요.",0) end
    local src,dst,who=db.channels[person.from],db.channels[to],person.who
    if src==dst then return end
    if not src or not dst or src.archived or dst.archived or not src.members[who] then error("채널을 확인하세요.",0) end
    if route.busy(src.name) or route.busy(to) then error("진행 중인 배정이 있습니다.",0) end
    if src.lead==who and #store.names(src.members)>1 then error("다음 조율자를 먼저 지정하세요.",0) end
    if dst.members[who] then error("대상 팀에 같은 이름이 있습니다.",0) end
    local m=src.members[who]
    for _,channel in pairs(db.channels) do
        for _,other in pairs(channel.members) do
            if other~=m and devices.equal(m,other) then error("여러 채널에서 사용 중인 탭입니다.",0) end
        end
    end
    local scan=devices.scan(cx)
    local r,why=devices.find(scan,m)
    if not r then error(why,0) end
    if r.a.state~="idle" then error("이 탭의 작업이 끝나면 옮겨 주세요.",0) end
    local sessionName=to
    for _,other in pairs(dst.members) do
        if other.host==m.host and devices.channel(db,m.host,other.session)==to then
            sessionName=other.session
            break
        end
    end
    relocate(cx,r,sessionName,scan)
    m.session=sessionName
    m.color=nil
    src.members[who]=nil
    if src.lead==who then src.lead=nil end
    dst.members[who]=m
    if not dst.lead then dst.lead=who end
    store.save(db)
    cx:toast("success",who.." → "..to,store.device(m.host,m.device))
end
local function model()
    local db=store.get()
    local data={teams=tern.json.array()}
    editing={rows={},keys={},revision=db.revision}
    for _,name in ipairs(store.names(db.channels)) do
        local c=db.channels[name]
        if c.archived then continue end
        local team={name=name,shape=glyphs.symbol(name,db),items=tern.json.array()}
        table.insert(data.teams,team)
        editing.keys["g"..#data.teams]=name
        local names=store.names(c.members)
        for _,who in ipairs(names) do
            local m=c.members[who]
            local id="p"..(#editing.rows+1)
            table.insert(editing.rows,{from=name,who=who})
            table.insert(team.items,{name=who,id=id,device=store.device(m.host,m.device),
                lead=c.lead==who,locked=c.lead==who and #names>1,color=m.color or 1})
        end
    end
    return data
end
local function restore()
    editing=nil
    tern.css("editing","")
end
function M.toggle(cx)
    if editing then tern.ui.unmount("edit") restore() return end
    local data=model()
    if #data.teams<2 then restore() error("먼저 두 개 이상의 채널을 설정하세요.",0) end
    tern.ui.mount("edit",{slot="sidebar.panel",ui="arrange",model=data,closed=restore,
        event=function(ev,fresh)
            if not editing then return end
            if ev.key=="done" and ev.ev=="click" then M.toggle(fresh) return end
            if ev.ev~="drop" then return end
            local index=tonumber(ev.value:match("^p(%d+)\t%d+\t") or "")
            local person=index and editing.rows[index]
            local to=editing.keys[ev.key]
            if person and to then
                local ok,why=pcall(move,fresh,person,to,editing.revision)
                if not ok then fresh:toast("warning","팀 이동",tostring(why)) end
                tern.ui.update("edit",model())
                if M.changed then M.changed(fresh,to) end
            end
        end})
    tern.css("editing","#sidebar nav.tn-vt {display:none !important;}")
end
return M
