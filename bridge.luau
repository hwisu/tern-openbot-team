-- A single opted-in controlling window resolves senders from the Tern host
-- and daemon pane. Neither a shared directory nor tool arguments grant a link.
local devices=require("./devices")
local store=require("./store")
local route=require("./route")
local mailbox=require("./mailbox")
local M={}
local path=store.data.."/link/"
local function allowed(host)
    if not tern.fs.exists(path.."enabled") or not tern.fs.exists(path.."router.json") then return false end
    local ok,peers=pcall(function() return tern.json.decode(tern.fs.read(path.."router.json",8192)) end)
    return ok and type(peers)=="table" and (host=="local" or table.find(peers,host)~=nil)
end
-- Tern 1.0.7 plugins/ops/mod.rs lua_id packs remote daemon ids. Restrict
-- the reconstructed id to Lua's exact integer range.
local function native(pane)
    if pane<2^52 then return string.format("%.0f",pane) end
    local block=math.floor(pane/2^20)%2^26
    if block<2^21 then return string.format("%.0f",block*2^32+pane%2^20) end
    return nil
end
M.native=native
local function pending()
    return tern.kv.get("linkPending") or {}
end
local function remember(name,entry)
    local saved=pending()
    saved[name]=entry
    tern.kv.set("linkPending",saved)
end
local function deliver(cx,host,q,complete,restore)
    local scan=devices.scan(cx)
    local args=q.args
    if type(args)~="table" then error("잘못된 요청",0) end
    local teams=tern.json.array()
    local match,sender
    for name,c in pairs(store.get().channels) do
        if not store.active(c) then continue end
        local caller
        for who,m in pairs(c.members) do
            if m.host~=host then continue end
            local r=devices.find(scan,m)
            if not r or native(r.pane)~=q.pane then continue end
            if caller or (q.action~="team_members" and route.reserved(r.pane)) then error("중복 배정 또는 재위임 불가",0) end
            caller=who
        end
        if not caller then continue end
        if q.action=="team_members" then
            local members=tern.json.array()
            for _,who in ipairs(store.names(c.members)) do
                local m=c.members[who]
                local r=devices.find(scan,m)
                table.insert(members,{name=who,device=store.device(m.host,m.device),state=r and r.a.state or "unavailable"})
            end
            table.insert(teams,{channel=name,lead=c.lead,me=caller,members=members})
        elseif name==args.channel then match,sender=c,caller end
    end
    if q.action=="team_members" and #teams>0 then complete(cx,{state="done",teams=teams}) return end
    if q.action~="send_message" or not match then error("현재 탭에 연결된 활성 팀만 사용할 수 있습니다.",0) end
    local m=match.members[args.to]
    if not m or args.to==sender or devices.equal(m,match.members[sender]) then error("같은 팀의 다른 구성원을 지정하세요.",0) end
    local receiver,why=devices.find(scan,m)
    if not receiver or (not restore and receiver.a.state~="idle") then error(why or "상대가 대기 중일 때만 보낼 수 있습니다.",0) end
    local previous=pending()[match.name]
    if previous and not restore then error("이전 답장 확인 중입니다.",0) end
    if restore and (not previous or previous.sender~=sender or previous.target~=native(receiver.pane)
        or previous.config~=tern.sha256(tern.json.encode(match))) then error("팀 또는 대상이 변경되었습니다.",0) end
    route.direct(cx,match,args.to,args.message,{sender=sender,
        restore=restore and receiver,id=previous and previous.id,
        record=function(id)
            remember(match.name,{id=id,key=q.id,pane=q.pane,host=host,sender=sender,to=args.to,
                target=native(receiver.pane),config=tern.sha256(tern.json.encode(match)),started=os.time()})
        end,
        complete=function(fresh,result)
            remember(match.name,nil)
            complete(fresh,result)
        end})
end
local function handle(cx,h,q,restore)
    local host=devices.hostKey(h)
    local function reply(fresh,answer)
        if not allowed(host) then return end
        local d={op="link.answer",id=q.id,pane=q.pane,answer=answer}
        if host=="local" then mailbox.handle(d) return end
        for _,peer in ipairs(fresh.hosts:list()) do
            if devices.hostKey(peer)==host and peer.id==h.id and peer.state=="connected" then
                fresh.hosts:send(peer.id,d):next(function() end)
                return
            end
        end
    end
    local ok,reason=pcall(deliver,cx,host,q,reply,restore)
    if not ok and not restore then reply(cx,{state="error",error=tostring(reason)}) end
end
local busy={}
local function listen(cx,h)
    local host=devices.hostKey(h)
    if not host or h.state~="connected" or busy[host] or not allowed(host) then return end
    if host=="local" then
        local res=mailbox.handle({op="link.poll"})
        if res.request then handle(cx,h,res.request) end
        return
    end
    busy[host]=true
    cx.hosts:send(h.id,{op="link.poll"},{timeout_ms=8000}):next(function(res,err,fresh)
        busy[host]=nil
        if err or not res or not res.request or not allowed(host) then return end
        for _,peer in ipairs(fresh.hosts:list()) do
            if peer.id==h.id and peer.state=="connected" and devices.hostKey(peer)==host then
                handle(fresh,peer,res.request)
                return
            end
        end
    end)
end
-- Reattach only to a recorded sender and recipient after reload. No
-- message body is persisted here and no new prompt is ever submitted.
local function recover(cx,hosts)
    for channel,r in pairs(pending()) do
        if route.live[channel] then continue end
        if os.time()-r.started>3600 then remember(channel,nil) continue end
        if not allowed(r.host) then continue end
        for _,h in ipairs(hosts) do
            if h.state=="connected" and devices.hostKey(h)==r.host then
                handle(cx,h,{id=r.key,pane=r.pane,action="send_message",args={channel=channel,to=r.to}},true)
                break
            end
        end
    end
end
local step=0
function M.start(cx)
    if not tern.fs.exists(path.."router.json") then
        tern.timer(5000,M.start)
        return
    end
    tern.timer(500,M.start)
    -- Only explicitly linked hosts. No per-keystroke traffic and no
    -- overlapping network requests if a peer is slow.
    step=(step+1)%8
    local hosts=cx.hosts:list()
    if step==1 then recover(cx,hosts) end
    for _,h in ipairs(hosts) do
        if h.kind=="local" or step==1 then listen(cx,h) end
    end
end
return M
