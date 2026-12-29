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
    local jobs={}
    for key,r in pairs(tern.kv.get("linkPending") or {}) do
        -- 2.2.3 indexed the one outstanding request by channel name.
        r.channel=r.channel or key
        jobs[r.key]=r
    end
    return jobs
end
local function remember(key,entry)
    local saved=pending()
    saved[key]=entry
    tern.kv.set("linkPending",saved)
end
local function waiting(channel,to)
    for _,r in pairs(pending()) do
        if r.channel==channel and r.to==to then return r end
    end
end
-- Parse only an explicit address submitted to MCP. Never scan transcripts.
-- The remote display directory cannot create a send target. Only local
-- bindings and device aliases configured by the controller count.
function M.resolve(c,sender,line,channels)
    if type(line)~="string" or #line>12000 then error("잘못된 팀 요청",0) end
    local raw=line:match("^%s*#(.*)$")
    if not raw or raw:match("^[%s#]") then error("#채널명 요청, #기기명 요청 또는 #팀원명 요청으로 입력하세요.",0) end
    local longest,targets,leaders,body=0,{},{},nil
    local function add(label,who,device,channel)
        if not label or label=="" or #label<longest then return end
        local prefix=raw:sub(1,#label)
        if prefix~=label and not ((device or channel) and prefix:lower()==label:lower()) then return end
        local tail=raw:sub(#label+1)
        if tail~="" and not tail:match("^[%s:]") then return end
        if #label>longest then longest=#label targets={} leaders={} end
        body=tail:gsub("^:?%s*","")
        if channel then leaders[channel.name]=channel
        elseif not device or who~=sender then targets[who]=true end
    end
    for who,m in pairs(c.members) do
        add(who,who,false)
        local key=m.host:gsub("^remote:[^@]+@","remote:")
        add(store.hostLabels[m.host] or store.hostLabels[key],who,true)
    end
    for name,channel in pairs(channels or {}) do
        if not store.active(channel) then continue end
        add(name,nil,false,channel)
        -- Include the native sidebar name even after an in-place rename.
        for _,m in pairs(channel.members) do add(m.session,nil,false,channel) end
    end
    if longest==0 then error("등록된 채널, 기기 또는 팀원 이름을 확인하세요.",0) end
    if not body or body=="" or body:match("^#") then
        error("한 명의 수신자와 요청 내용을 입력하세요.",0)
    end
    local names,teams=store.names(targets),store.names(leaders)
    if #teams>0 then
        local dest=leaders[teams[1]]
        if #teams>1 or #names>0 and not (#names==1 and dest.name==c.name and names[1]==dest.lead) then
            error("채널과 수신자 이름이 겹칩니다. 고유한 이름을 사용하세요.",0)
        end
        return dest.lead,body,dest
    end
    if #names==0 then error("이 기기에 보낼 다른 팀원이 없습니다.",0) end
    if #names>1 then error("한 명을 지정하세요. #"..table.concat(names,", #"),0) end
    if names[1]==sender then error("자기 자신에게 보낼 수 없습니다.",0) end
    return names[1],body,nil
end
local function deliver(cx,host,q,complete,restore,accepted)
    local scan=devices.scan(cx)
    local args=q.args
    if type(args)~="table" then error("잘못된 요청",0) end
    local teams=tern.json.array()
    local addressed=not restore and q.action=="send_message" and args.to=="#"
    local match,sender
    local channels=store.get().channels
    for name,c in pairs(channels) do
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
        elseif name==args.channel or (addressed and args.channel==".") then
            if match then error("현재 탭이 여러 팀에 연결되어 있습니다. 채널을 지정하세요.",0) end
            match,sender=c,caller
        end
    end
    if q.action=="team_members" and #teams>0 then complete(cx,{state="done",teams=teams}) return end
    if q.action~="send_message" or not match then error("현재 탭에 연결된 활성 팀만 사용할 수 있습니다.",0) end
    if addressed then
        local dest
        args.to,args.message,dest=M.resolve(match,sender,args.message,channels)
        if dest then
            local lead=dest.members[dest.lead]
            if devices.equal(lead,match.members[sender]) then
                complete(cx,{state="here",channel=dest.name,lead=dest.lead,request=args.message})
                return
            end
            local row,why=devices.find(scan,lead)
            if not row or row.a.state~="idle" or route.reserved(row.pane) or waiting(dest.name,dest.lead) then
                error(dest.lead.." · "..(not row and why or "조율자가 대기 중일 때만 요청할 수 있습니다."),0)
            end
            route.start(cx,dest,args.message,{sender=match.name.." / "..sender,complete=complete,
                accepted=function(fresh,status) accepted(fresh,status,dest.name,dest.lead) end})
            return
        end
    end
    local m=match.members[args.to]
    if not m or args.to==sender or devices.equal(m,match.members[sender]) then error("같은 팀의 다른 구성원을 지정하세요.",0) end
    local receiver,why=devices.find(scan,m)
    if not receiver or (not restore and receiver.a.state~="idle") then error(why or "상대가 대기 중일 때만 보낼 수 있습니다.",0) end
    local previous=waiting(match.name,args.to)
    if not restore and (previous or route.reserved(receiver.pane) or pending()[q.id]) then
        error(args.to.."에게 보낸 요청이 진행 중입니다. 다른 팀원에게는 보낼 수 있습니다.",0)
    end
    if restore and (not previous or previous.key~=q.id or previous.host~=host or previous.pane~=q.pane
        or previous.sender~=sender or previous.target~=native(receiver.pane)
        or previous.config~=tern.sha256(tern.json.encode(match))) then error("팀 또는 대상이 변경되었습니다.",0) end
    route.direct(cx,match,args.to,args.message,{sender=sender,
        restore=restore and receiver,id=previous and previous.id,
        record=function(id)
            remember(q.id,{id=id,key=q.id,channel=match.name,pane=q.pane,host=host,sender=sender,to=args.to,
                target=native(receiver.pane),config=tern.sha256(tern.json.encode(match)),started=os.time()})
        end,
        accepted=function(fresh,status) accepted(fresh,status,match.name,args.to) end,
        complete=function(fresh,result)
            remember(q.id,nil)
            complete(fresh,result)
        end})
end
local function handle(cx,h,q,restore)
    local host=devices.hostKey(h)
    local function reply(fresh,answer,op)
        if not allowed(host) then return end
        local d={op=op or "link.answer",id=q.id,pane=q.pane,answer=answer}
        if host=="local" then mailbox.handle(d) return end
        for _,peer in ipairs(fresh.hosts:list()) do
            if devices.hostKey(peer)==host and peer.id==h.id and peer.state=="connected" then
                fresh.hosts:send(peer.id,d):next(function() end)
                return
            end
        end
    end
    local function accepted(fresh,status,channel,to)
        reply(fresh,{state="pending",accepted=true,delivery=status,channel=channel,to=to},"link.accepted")
    end
    local ok,reason=pcall(deliver,cx,host,q,reply,restore,accepted)
    if not ok and not restore then reply(cx,{state="error",error=tostring(reason)}) end
end
local busy={}
local function listen(cx,h,budget)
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
                -- Drain a burst without charging the 4 s idle poll interval
                -- against every remote request's 20 s dispatch deadline.
                if budget>1 then listen(fresh,peer,budget-1) end
                return
            end
        end
    end)
end
-- Reattach only to a recorded sender and recipient after reload. No
-- message body is persisted here and no new prompt is ever submitted.
local function recover(cx,hosts)
    for key,r in pairs(pending()) do
        if route.inbox(r.channel,r.to) then continue end
        if os.time()-r.started>3600 then remember(key,nil) continue end
        if not allowed(r.host) then continue end
        for _,h in ipairs(hosts) do
            if h.state=="connected" and devices.hostKey(h)==r.host then
                handle(cx,h,{id=r.key,pane=r.pane,action="send_message",args={channel=r.channel,to=r.to}},true)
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
        if h.kind=="local" or step==1 then listen(cx,h,8) end
    end
end
return M
