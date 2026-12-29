-- One publisher, multiple display clients. Neither a badge nor a downloaded
-- row can authorize a prompt, change a role, grant host access or launch a tab.
local store=require("./store")
local glyphs=require("./glyphs")
local M={}
local devices=require("./devices")
local function snapshot(cx)
    local db=store.get()
    local teams={}
    for name,c in pairs(db.channels) do
        if c.archived then continue end
        local t={symbol=glyphs.symbol(name,db),lead=c.lead,parallel=c.parallel,members=tern.json.array()}
        teams[name]=t
        for _,who in ipairs(store.names(c.members)) do
            local m=c.members[who]
            table.insert(t.members,{name=who,tab=m.tab,session=m.session,device=store.device(m.host,m.device),color=m.color})
        end
    end
    local order,added=tern.json.array(),{}
    local function include(name)
        if teams[name] and not added[name] then table.insert(order,name) added[name]=true end
    end
    if cx then
        local hosts={}
        for _,h in ipairs(cx.hosts:list()) do hosts[h.id]=devices.hostKey(h) end
        for _,session in ipairs(cx.sessions:list()) do
            local host=hosts[session.host]
            if host then include(devices.channel(db,host,session.name)) end
        end
    end
    for _,name in ipairs(store.names(teams)) do
        include(name)
        table.sort(teams[name].members,function(a,b)
            if a.color==b.color then return a.name<b.name end
            return a.color<b.color
        end)
    end
    return {schema=1,revision=db.revision,order=order,peers=store.peers,source=store.device("local"),
        nativeHosts=tern.kv.get("nativeHosts")==true,teams=teams}
end

-- Phones display remote sessions only. They must not borrow a server's identity.
function M.view(data,me,address,viewer,sourceHost)
    assert(data.schema==1 and type(data.revision)=="number")
    assert(data.nativeHosts==nil or type(data.nativeHosts)=="boolean")
    local labels,seen={},{}
    for addr,label in pairs(data.peers) do
        assert(type(addr)=="string" and not addr:find("[%c%s/@]"))
        assert(not seen[label])
        seen[store.label(label)]=true
        labels["remote:"..addr]=label
    end
    store.label(data.source)
    if sourceHost then
        local key="remote:"..address
        assert(not labels[key] or labels[key]==data.source)
        labels[key]=data.source
    end
    if viewer then
        me=nil
    else
        assert(seen[me])
        labels["local"]=me
    end
    local order,added=tern.json.array(),{}
    for _,name in ipairs(data.order or {}) do
        assert(data.teams[name] and not added[name])
        table.insert(order,name)
        added[name]=true
    end
    for _,name in ipairs(store.names(data.teams)) do
        if not added[name] then table.insert(order,name) end
    end
    data.order=order
    for name,t in pairs(data.teams) do
        store.label(name)
        assert(utf8.len(t.symbol)==1 and not t.symbol:find("[%c]"))
        for _,m in ipairs(t.members) do
            store.label(m.name)
            store.label(m.tab)
            if m.session then store.label(m.session) end
            store.label(m.device)
            assert(type(m.color)=="number" and glyphs.colors[m.color])
        end
    end
    return {labels=labels,snapshot=data,address=address,me=me}
end

local function use(cx,data,me,address,sourceHost)
    local ok,nextView=pcall(M.view,data,me,address,tern.runtime.os=="ios",sourceHost)
    if not ok then cx:toast("error","기기 이름과 명단을 확인하세요.") return end
    tern.kv.set("teamView",nextView)
    if data.nativeHosts~=nil then tern.kv.set("nativeHosts",data.nativeHosts) end
    store.shared=nextView
    M.mountDirectory(cx)
    glyphs.refresh(cx,store.get())
    return true
end

local function request(cx,h,publish,manual,first)
    local message=publish and {op="roster.put",snapshot=snapshot(cx)} or {op="roster.get"}
    cx.hosts:send(h.id,message,{timeout_ms=12000}):next(function(result,err,fresh)
        if err or not result or result.error or (not publish and not result.snapshot) then
            if manual then fresh:toast("warning","팀 명단 동기화",err or result and result.error or "공유한 명단이 없습니다.") end
            return
        end
        if publish then
            tern.kv.set("lastShared",result.revision)
            if manual then fresh:toast("success","팀 명단 공유 완료",store.device("remote:"..h.address)) end
        elseif first then
            if tern.runtime.os=="ios" then
                if use(fresh,result.snapshot,nil,h.address,result.sourceHost) then
                    fresh:toast("success","팀 명단을 가져왔습니다.")
                end
                return
            end
            local items={}
            for _,label in pairs(result.snapshot.peers) do table.insert(items,{label=label}) end
            if #items==0 then return end
            fresh:pick({items=items,placeholder="현재 기기의 이름 선택 · 표시 정보만 가져옵니다"}):next(function(row,_,nextCx)
                if row then use(nextCx,result.snapshot,row.label,h.address,result.sourceHost) end
            end)
        elseif store.shared and store.shared.address==h.address then
            if result.snapshot.revision<store.shared.snapshot.revision then return end
            if manual or not store.shared.snapshot.order or result.snapshot.revision~=store.shared.snapshot.revision or
                result.snapshot.nativeHosts~=store.shared.snapshot.nativeHosts then
                if use(fresh,result.snapshot,store.shared.me,h.address,result.sourceHost) and manual then
                    fresh:toast("success","팀 명단을 갱신했습니다.")
                end
            end
        end
    end)
end

function M.sync(cx,manual)
    if store.registry and tern.fs.exists(store.data.."/publish-roster") then
        local encoded=tern.json.encode(snapshot(cx))
        if #encoded<=65536 then tern.fs.write(store.data.."/published.json",encoded) end
    end
    local address=store.registry or store.shared and store.shared.address
    if not address then return end
    for _,h in ipairs(cx.hosts:list()) do
        if h.address==address and h.kind=="remote" and h.state=="connected" then
            request(cx,h,store.registry~=nil,manual,false)
            return
        end
    end
    if manual then cx:toast("warning","먼저 명단 서버에 연결하세요.") end
end

function M.select(cx)
    if store.registry or store.shared then M.sync(cx,true) return end
    local items={}
    for _,h in ipairs(cx.hosts:list()) do
        if h.kind=="remote" and h.state=="connected" then table.insert(items,{label=h.name or h.address,detail=h.address,host=h}) end
    end
    if #items==0 then cx:toast("info","먼저 명단 서버에 연결하세요.") return end
    if #items==1 then request(cx,items[1].host,false,true,true) return end
    cx:pick({items=items,placeholder="팀 명단을 가져올 서버"}):next(function(row,_,fresh)
        if row then request(fresh,row.host,false,true,true) end
    end)
end

-- This is navigation only. Never launch an agent, send a prompt, or turn a
-- shared label into a binding. The native session must already be connected.
function M.locate(cx,m,name)
    local hosts,sessions={},{}
    for _,h in ipairs(cx.hosts:list()) do
        local key=devices.hostKey(h)
        if key and h.state=="connected" and store.device(key)==m.device then hosts[h.id]=true end
    end
    if not next(hosts) then return nil,m.device.."에 먼저 연결해 주세요." end
    for _,s in ipairs(cx.sessions:list()) do
        if hosts[s.host] and s.name==(m.session or name) then sessions[s.id]=true end
    end
    local pane
    for _,t in ipairs(cx.session:tabs()) do
        if sessions[t.session] and t.name==m.tab then
            if pane or t.panes~=1 then return nil,"같은 이름 또는 분할된 탭을 직접 선택하세요." end
            pane=t.pane
        end
    end
    return pane,m.device.."에서 열린 탭을 확인하세요."
end

function M.roster(cx)
    local s=store.shared and store.shared.snapshot or snapshot(cx)
    local items={}
    for _,name in ipairs(s.order or store.names(s.teams)) do
        local t=s.teams[name]
        for _,m in ipairs(t.members) do
            table.insert(items,{label=t.symbol.."  "..m.name,group=name,detail=m.device..(m.name==t.lead and " · 조율자" or ""),member=m,channel=name})
        end
    end
    if #items==0 then cx:toast("info","등록된 팀원이 없습니다.") return end
    cx:pick({items=items,placeholder="팀 명단 · "..s.source.." 기준"}):next(function(row,_,fresh)
        if not row or not row.member then return end
        local pane,why=M.locate(fresh,row.member,row.channel)
        if pane then fresh.layout:focus(pane) else fresh:toast("info",why) end
    end)
end

-- This secondary window follows the controller's order and keeps disconnected
-- rows visible. Local fold and focus changes never edit the published roster.
local mounted,active=false,false
local folded,actions={},{}
local lastFocus
local function render(cx)
    local data=store.shared and store.shared.snapshot
    local mode=data~=nil and tern.kv.get("viewerNative")~=true
    local model={ready=data~=nil,show=mode,teams=tern.json.array()}
    local nextActions={}
    lastFocus=cx.session:focused()
    if mode then
        for i,name in ipairs(data.order or store.names(data.teams)) do
            local t=data.teams[name]
            local title=t.members[1] and t.members[1].session or name
            for _,m in ipairs(t.members) do
                if m.session~=title then title=name break end
            end
            local group={key="g"..i,name=title,symbol=t.symbol,folded=folded[name]==true,
                count=#t.members,members=tern.json.array()}
            table.insert(model.teams,group)
            nextActions[group.key.."h"]={fold=name}
            if group.folded then continue end
            for j,m in ipairs(t.members) do
                local key=group.key.."m"..j
                local pane=M.locate(cx,m,name)
                table.insert(group.members,{key=key,name=m.name,device=m.device,color=m.color,
                    lead=m.name==t.lead,selected=pane~=nil and pane==lastFocus})
                nextActions[key]={member=m,channel=name}
            end
        end
    end
    tern.ui.update("mobile",model)
    actions=nextActions
    active=mode
    tern.css("teamviewer",mode and [[
        #tn-drawer #tn-dw-spaces, #sidebar nav.tn-vt { display:none !important; }
        #tn-dw-nav > #tn-dw-panels { order:-1; }
    ]] or "")
end
function M.mountDirectory(cx)
    if not mounted then
        tern.ui.mount("mobile",{slot="sidebar.panel",ui="mobile",model={teams=tern.json.array()},
            event=function(ev,fresh)
                if ev.ev~="click" then return end
                if ev.key=="sync" or not store.shared then M.select(fresh) return end
                local target=actions[ev.key]
                if ev.key=="view" then tern.kv.set("viewerNative",active)
                elseif target and target.fold then folded[target.fold]=not folded[target.fold]
                elseif target and target.member then
                    local pane,why=M.locate(fresh,target.member,target.channel)
                    if not pane then fresh:toast("info",why) return end
                    fresh.layout:focus(pane)
                else return end
                render(fresh)
            end,
            closed=function()
                active,mounted=false,false
                tern.css("teamviewer","")
            end})
        mounted=true
    end
    render(cx)
end
function M.focusChanged(cx)
    if active and cx.session:focused()~=lastFocus then render(cx) end
end

function M.start(cx)
    if tern.runtime.os=="ios" or store.shared then M.mountDirectory(cx) end
    M.sync(cx,false)
    local function poll(fresh)
        if store.shared or store.registry and tern.kv.get("lastShared")~=store.get().revision then M.sync(fresh,false) end
        tern.timer(60000,poll)
    end
    tern.timer(60000,poll)
end
return M
