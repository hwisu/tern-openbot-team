-- One publisher, multiple display clients. Neither a badge nor a downloaded
-- row can authorize a prompt, change a role, grant host access or launch a tab.
local store=require("./store")
local glyphs=require("./glyphs")
local M={}
local function snapshot()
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
    return {schema=1,revision=db.revision,peers=store.peers,source=store.device("local"),
        nativeHosts=tern.kv.get("nativeHosts")==true,teams=teams}
end

local function view(data,me,address)
    assert(data.schema==1 and type(data.revision)=="number")
    assert(data.nativeHosts==nil or type(data.nativeHosts)=="boolean")
    local labels,seen={},{}
    for addr,label in pairs(data.peers) do
        assert(type(addr)=="string" and not addr:find("[%c%s/@]"))
        assert(not seen[label])
        seen[store.label(label)]=true
        labels["remote:"..addr]=label
    end
    assert(seen[me])
    labels["local"]=me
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

local function use(cx,data,me,address)
    local ok,nextView=pcall(view,data,me,address)
    if not ok then cx:toast("error","기기 이름과 명단을 확인하세요.") return end
    tern.kv.set("teamView",nextView)
    if data.nativeHosts~=nil then tern.kv.set("nativeHosts",data.nativeHosts) end
    store.shared=nextView
    glyphs.refresh(cx,store.get())
end

local function request(cx,h,publish,manual,first)
    local message=publish and {op="roster.put",snapshot=snapshot()} or {op="roster.get"}
    cx.hosts:send(h.id,message,{timeout_ms=12000}):next(function(result,err,fresh)
        if err or not result or result.error or (not publish and not result.snapshot) then
            if manual then fresh:toast("warning","팀 명단 동기화",err or result and result.error or "공유한 명단이 없습니다.") end
            return
        end
        if publish then
            tern.kv.set("lastShared",result.revision)
            if manual then fresh:toast("success","팀 명단 공유 완료",store.device("remote:"..h.address)) end
        elseif first then
            local items={}
            for _,label in pairs(result.snapshot.peers) do table.insert(items,{label=label}) end
            if #items==0 then return end
            fresh:pick({items=items,placeholder="현재 기기의 이름 선택 · 표시 정보만 가져옵니다"}):next(function(row,_,nextCx)
                if row then use(nextCx,result.snapshot,row.label,h.address) end
            end)
        elseif store.shared and store.shared.address==h.address then
            if result.snapshot.revision<store.shared.snapshot.revision then return end
            if manual or result.snapshot.revision~=store.shared.snapshot.revision or
                result.snapshot.nativeHosts~=store.shared.snapshot.nativeHosts then
                use(fresh,result.snapshot,store.shared.me,h.address)
                if manual then fresh:toast("success","팀 명단을 갱신했습니다.") end
            end
        end
    end)
end

function M.sync(cx,manual)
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
        if h.kind=="remote" and h.state=="connected" then table.insert(items,{label=h.address,host=h}) end
    end
    if #items==0 then cx:toast("info","먼저 명단 서버에 연결하세요.") return end
    cx:pick({items=items,placeholder="팀 명단을 가져올 서버"}):next(function(row,_,fresh)
        if row then request(fresh,row.host,false,true,true) end
    end)
end

function M.roster(cx)
    local s=store.shared and store.shared.snapshot or snapshot()
    local items={}
    for _,name in ipairs(store.names(s.teams)) do
        local t=s.teams[name]
        for _,m in ipairs(t.members) do
            table.insert(items,{label=t.symbol.."  "..m.name,group=name,detail=m.device..(m.name==t.lead and " · 조율자" or "")})
        end
    end
    if #items==0 then cx:toast("info","등록된 팀원이 없습니다.") return end
    cx:pick({items=items,placeholder="팀 명단 · "..s.source.." 기준"})
end

function M.start(cx)
    M.sync(cx,false)
    local function poll(fresh)
        if store.shared or store.registry and tern.kv.get("lastShared")~=store.get().revision then M.sync(fresh,false) end
        tern.timer(60000,poll)
    end
    tern.timer(60000,poll)
end
return M
