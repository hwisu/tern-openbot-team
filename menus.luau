local store=require("./store")
local devices=require("./devices")
local route=require("./route")
local glyphs=require("./glyphs")
local M={}
local changed=function() end
function M.onChange(fn) changed=fn end
function M.run(cx,fn,...)
    local ok,err=pcall(fn,cx,...)
    if not ok then cx:toast("error","OpenBot",tostring(err)) end
end
local function ask(cx,options,fn)
    options.icon=options.icon or "sparkle"
    local future
    if options.items then
        if #options.items==0 then cx:toast("info","선택할 항목이 없습니다.") return end
        future=cx:pick(options)
    else future=cx:prompt(options) end
    future:next(function(value,err,fresh)
        if err then fresh:toast("error","OpenBot",err)
        elseif value then M.run(fresh,fn,value) end
    end)
end

local function save(cx,db,c)
    if route.busy(c.name) then error("진행 중인 요청이 끝난 뒤 채널을 변경하세요.",0) end
    store.save(db)
    changed(cx,c.name)
end

-- Selecting an existing Tern session never creates a second session or copies a chat.
function M.attach(cx,name)
    name=store.label(name)
    local db=store.get()
    if db.channels[name] then return db.channels[name] end
    local c=store.new(name)
    c.direct=false
    db.channels[name]=c
    save(cx,db,c)
    return c
end

function M.channels(cx,use)
    local db=store.get()
    local rows,known={},{}
    local current=cx.sessions:current()
    local hosts={}
    for _,h in ipairs(cx.hosts:list()) do hosts[h.id]=devices.hostKey(h) end
    local active=current and devices.channel(db,hosts[current.host],current.name)
    for _,session in ipairs(cx.sessions:list()) do
        local key=devices.channel(db,hosts[session.host],session.name)
        if not known[key] then
            local c=db.channels[key]
            table.insert(rows,{label=session.name,name=key,group="Tern 세션",
                detail=c and (c.lead or "조율자 미지정") or "채널 설정 시작",current=active==key})
            known[key]=true
        end
    end
    for _,name in ipairs(store.names(db.channels)) do
        if not known[name] then
            local c=db.channels[name]
            table.insert(rows,{label=name,name=name,detail=c.lead or "조율자 미지정",group=c.archived and "보관" or "닫힌 세션"})
        end
    end
    ask(cx,{items=rows,placeholder="기존 세션 선택"},function(fresh,v)
        M.attach(fresh,v.name)
        use(fresh,v.name)
    end)
end

function M.current(cx,fn)
    local session=cx.sessions:current()
    if not session then return M.channels(cx,fn) end
    local db=store.get()
    local selected=devices.channel(db,devices.hostKey(cx.hosts:current()),session.name)
    local pane=cx.session:focused()
    local scan=devices.scan(cx)
    local matches={}
    for _,name in ipairs(store.names(db.channels)) do
        local c=db.channels[name]
        if not c.archived then
            for _,m in pairs(c.members) do
                local row=devices.find(scan,m)
                if row and row.pane==pane then table.insert(matches,name) break end
            end
        end
    end
    if #matches>1 then M.channels(cx,fn) return end
    if #matches==1 then selected=matches[1] end
    M.attach(cx,selected)
    fn(cx,selected)
end

function M.team(cx,name,op)
    local db=store.get()
    local c=db.channels[name]
    local scan=devices.scan(cx)
    local rows={}
    for _,k in ipairs(store.names(c.members)) do
        local m=c.members[k]
        local r,state=devices.find(scan,m)
        table.insert(rows,{label=k,detail=(store.device(m.host,m.device)).." · "..state,
            current=r and r.pane==cx.session:focused(),group=k==c.lead and "오케스트레이터" or "팀원",name=k})
    end
    table.insert(rows,{label="다른 기기 또는 팀원 연결",icon="plus",group="관리"})
    ask(cx,{items=rows,placeholder=name.." · "..(op=="send" and "메시지 수신자" or "팀원 선택")},function(fresh,v)
        if not v.name then M.add(fresh,name)
        elseif op=="send" then M.message(fresh,name,v.name)
        elseif op=="open" then devices.open(fresh,c.members[v.name])
        else M.member(fresh,name,v.name) end
    end)
end

function M.messages(cx,name)
    local c=store.get().channels[name]
    local rows={}
    local feed=store.feed(c)
    for i=#feed,1,-1 do
        local msg=feed[i]
        table.insert(rows,{label=msg.who.." · "..msg.kind,detail=msg.time.." · "..msg.text:gsub("%s+"," "),index=i})
    end
    table.insert(rows,{label="팀원에게 메시지 보내기",icon="plus"})
    ask(cx,{items=rows,placeholder=name.." · 최근 메시지"},function(fresh,v)
        if not v.index then M.team(fresh,name,"send") return end
        local msg=feed[v.index]
        local actions={{label="메시지 복사",id="copy"}}
        if c.members[msg.who] then table.insert(actions,1,{label=msg.who.." 대화로 이동",id="open"}) end
        ask(fresh,{items=actions,placeholder=msg.text:gsub("%s+"," ")},function(nextCx,item)
            if item.id=="copy" then nextCx:copy(msg.text)
            else devices.open(nextCx,c.members[msg.who]) end
        end)
    end)
end

function M.symbol(cx,name)
    local db=store.get()
    local c=db.channels[name]
    local rows={}
    for _,s in ipairs(glyphs.symbols) do table.insert(rows,{label=s,current=s==glyphs.symbol(name,db)}) end
    ask(cx,{items=rows,placeholder=name.." · 채널과 팀원 공통 글리프"},function(fresh,v)
        c.symbol=v.label
        save(fresh,db,c)
    end)
end

local function addMember(cx,db,c,k,m)
    k=store.label(k)
    if c.members[k] then error("이름이 겹칩니다. 다른 별칭을 지정하세요.",0) end
    for _,a in pairs(c.members) do
        if devices.equal(a,m) then error("이미 등록된 탭입니다.",0) end
    end
    c.members[k]=m
    if not c.lead then c.lead=k end
    save(cx,db,c)
    cx:toast("success",k.." 추가",c.name..(c.lead==k and " · 오케스트레이터" or " · 팀원"))
end

function M.add(cx,name)
    local db=store.get()
    local c=db.channels[name]
    local options={}
    local function exists(m)
        for _,a in pairs(c.members) do if devices.equal(a,m) then return true end end
        return false
    end
    for _,p in ipairs(store.agents) do
        if not exists(store.localMember(p.name)) then
            table.insert(options,{label=p.name,detail=p.title,profile=p.name,group="로컬 역할"})
        end
    end
    local scan=devices.scan(cx)
    for _,h in ipairs(scan.hosts) do
        for _,r in ipairs(scan.rows) do
            if r.h.id==h.id and r.t.panes==1 and h.state=="connected" and r.a.cwd and r.a.cwd~="" then
                local m=devices.binding(r,r.label,r.label)
                local known=false
                for _,p in ipairs(store.agents) do
                    if devices.equal(m,store.localMember(p.name)) then known=true end
                end
                if not exists(m) and not known then
                    table.insert(options,{label=r.label,detail=r.s.name.." · "..r.state,
                        group=devices.device(h),r=r})
                end
            end
        end
    end
    table.insert(options,{label="다른 기기 연결",icon="plus",action="add_remote_host",group="Tern"})
    table.insert(options,{label="현재 기기에 새 에이전트 열기",action="new_agent_block",group="Tern"})
    ask(cx,{items=options,placeholder=name.." · 에이전트 추가",action="선택"},function(fresh,v)
        if v.action then fresh:action(v.action) return end
        if v.profile then addMember(fresh,db,c,v.profile,store.localMember(v.profile)) return end
        local r=v.r
        ask(fresh,{placeholder="채널에서 쓸 이름"..(r.t.name and "" or " · 이름 없는 탭에도 적용"),value=r.t.name or "",action="다음"},function(nextCx,text)
            local k=store.label(text)
            ask(nextCx,{placeholder="맡은 역할과 전문 분야",value=k,action=r.host=="local" and "채널에 추가" or "지침·메시지 공유 허용"},function(last,description)
                local found
                for _,now in ipairs(devices.scan(last).rows) do
                    if now.pane==r.pane and now.host==r.host and now.s.name==r.s.name and now.t.name==r.t.name and now.a.cwd==r.a.cwd then found=now end
                end
                if not found then error("연결할 탭이 바뀌었습니다. 다시 선택하세요.",0) end
                local m=devices.binding(found,k,description~="" and description or k)
                if c.members[k] or exists(m) then error("이미 사용 중인 이름 또는 탭입니다.",0) end
                if not found.t.name then last.layout:name_tab(found.t.id,k) end
                local match=devices.find(devices.scan(last),m)
                if not match or match.pane~=r.pane then error("탭 이름이 겹칩니다. 고유한 이름을 지정하세요.",0) end
                addMember(last,db,c,k,m)
            end)
        end)
    end)
end

function M.message(cx,name,who)
    local c=store.get().channels[name]
    if not store.active(c) then M.settings(cx,name) return end
    local target=who or c.lead
    local rev=store.get().revision
    local remote=false
    for _,m in pairs(c.members) do if m.host~="local" then remote=true end end
    ask(cx,{placeholder=name.." · "..target..(remote and " · 연결된 기기와 지침·배정 공유" or "에게 보낼 내용"),
        action=(target==c.lead and "요청 시작" or "메시지 전송")},function(fresh,text)
        if store.get().revision~=rev then error("설정이 변경되어 전송하지 않았습니다.",0) end
        if text:match("%S") then route.direct(fresh,c,target,text) changed(fresh,name,"feed") end
    end)
end

function M.member(cx,name,who)
    local db=store.get()
    local c=db.channels[name]
    local m=c.members[who]
    local rows={
        {label="대화 열기",id="open",detail=store.device(m.host,m.device)},
        {label="메시지 보내기",id="message",detail=who==c.lead and "요청" or "개별"},
        {label="글리프 색상",detail=glyphs.colors[m.color or 1][1],id="glyph"},
        {label="역할 설명 수정",detail=m.role,id="role"},
        {label="오케스트레이터로 지정",current=who==c.lead,id="lead"},
        {label="채널에서 제외",id="remove",detail="탭과 대화는 유지"}
    }
    ask(cx,{items=rows,placeholder=name.." · "..who},function(fresh,v)
        if v.id=="open" then devices.open(fresh,m)
        elseif v.id=="message" then M.message(fresh,name,who)
        elseif v.id=="glyph" then
            local colors={}
            for i,color in ipairs(glyphs.colors) do
                table.insert(colors,{label=color[1],index=i,current=m.color==i})
            end
            ask(fresh,{items=colors,placeholder=who.." · 색 선택 (사용 중인 색은 맞교환)"},function(nextCx,item)
                for _,other in pairs(c.members) do
                    if other.color==item.index then other.color=m.color break end
                end
                m.color=item.index
                save(nextCx,db,c)
            end)
        elseif v.id=="role" then
            ask(fresh,{placeholder="역할 설명",value=m.role},function(nextCx,s)
                if s:match("%S") and #s<=600 then m.role=s save(nextCx,db,c)
                else error("역할 설명은 1~600바이트로 작성하세요.",0) end
            end)
        elseif v.id=="lead" then c.lead=who save(fresh,db,c)
        elseif v.id=="remove" then
            if c.lead==who and #store.names(c.members)>1 then error("다른 오케스트레이터를 먼저 지정하세요.",0) end
            ask(fresh,{items={{label="취소"},{label=who.." 제외",yes=true}},placeholder="채널에서만 제외합니다"},function(nextCx,item)
                if item.yes then c.members[who]=nil if c.lead==who then c.lead=nil end save(nextCx,db,c) end
            end)
        end
    end)
end

function M.settings(cx,name)
    local db=store.get()
    local c=db.channels[name]
    local options={
        {label="오케스트레이터",id="lead",detail=c.lead or "미지정"},
        {label="팀원 추가",id="add",detail="내 기기 · 연결된 기기"},
        {label="팀원 관리",id="team",detail="대화 열기 · 역할 · 색상 · 제외"},
        {label="팀 편집 · 드래그로 이동",id="arrange",detail="⌥⌘U"},
        {label="채널 글리프",id="shape",detail=glyphs.symbol(name,db)},
        {label="채널 서버 전환 · 연결 링크",id="servers"},
        {label="최근 메시지",id="messages"},
        {label="채널 공통 지침 편집",id="rules",detail="저장 후 다음 요청부터"},
        {label="동시 작업 수",id="limit",detail=tostring(c.parallel).."명"},
        {label="리더 탭에서 직접 배정",id="direct",detail=c.direct and "켜짐" or "꺼짐"},
        {label=c.archived and "보관 해제" or "채널 보관",id="archive"},
        {label="메시지 기록 지우기",id="clear",detail="이 기기의 채널 기록만"}
    }
    ask(cx,{items=options,placeholder=name.." · 채널 설정"},function(fresh,v)
        if v.id=="lead" then
            local rows={}
            for _,key in ipairs(store.names(c.members)) do
                local m=c.members[key]
                table.insert(rows,{label=key,current=c.lead==key,detail=(store.device(m.host,m.device)).." · "..m.role})
            end
            if #rows==0 then M.add(fresh,name) return end
            ask(fresh,{items=rows,placeholder="오케스트레이터 선택"},function(nextCx,row)
                c.lead=row.label save(nextCx,db,c)
            end)
        elseif v.id=="add" then M.add(fresh,name)
        elseif v.id=="team" then M.team(fresh,name)
        elseif v.id=="arrange" then require("./teams").toggle(fresh)
        elseif v.id=="shape" then M.symbol(fresh,name)
        elseif v.id=="servers" then M.link(fresh,name)
        elseif v.id=="messages" then M.messages(fresh,name)
        elseif v.id=="rules" then devices.localHost(fresh) fresh:open(store.doc(c),"tab")
        elseif v.id=="limit" then
            ask(fresh,{placeholder="동시 작업 수 · 1~16",value=tostring(c.parallel)},function(nextCx,s)
                local n=tonumber(s)
                if not n or n%1~=0 or n<1 or n>16 then error("1~16 사이 정수를 입력하세요.",0) end
                c.parallel=n save(nextCx,db,c)
            end)
        elseif v.id=="direct" then c.direct=not c.direct save(fresh,db,c)
        elseif v.id=="archive" then c.archived=not c.archived save(fresh,db,c)
        elseif v.id=="clear" then
            ask(fresh,{items={{label="취소"},{label="기록 지우기",yes=true}},placeholder="되돌릴 수 없습니다. 원래 탭은 유지합니다."},function(nextCx,item)
                if item.yes then store.clear(c) changed(nextCx,name,"feed") end
            end)
        end
    end)
end

-- Tern still pairs and authenticates each device. A link holds a host address only.
function M.link(cx,name)
    local c=store.get().channels[name]
    local rows,seen={},{}
    for _,key in ipairs(store.names(c.members)) do
        local m=c.members[key]
        if m.host:sub(1,7)=="remote:" and not seen[m.host] then
            seen[m.host]=true
            table.insert(rows,{label=store.device(m.host,key),address=m.host:sub(8),detail=m.session})
        end
    end
    if #rows==0 then M.devices(cx) return end
    ask(cx,{items=rows,placeholder=name.." · 채널 서버"},function(fresh,v)
        ask(fresh,{items={{label="연결하거나 전환",id="connect"},{label="Tern 연결 링크 복사",detail="주소 포함 · 상대 기기 별도 인증",id="link"}},
            placeholder=v.label},function(nextCx,item)
            if item.id=="link" then
                local url=v.address:gsub("([^a-zA-Z0-9._~-])",function(x) return string.format("%%%02X",string.byte(x)) end)
                nextCx:copy("tern://attach?v=1&host="..url)
                nextCx:toast("success","Tern 연결 링크 복사됨","주소가 포함되므로 내 기기에서만 사용하세요.")
                return
            end
            for _,h in ipairs(nextCx.hosts:list()) do
                if h.address==v.address then
                    if h.state=="connected" then nextCx.hosts:switch(h.id) else nextCx:action("switch_host") end
                    return
                end
            end
            nextCx.hosts:add(v.address):next(function(h,err,live)
                if err or not h then live:toast("error","호스트 연결",err or "기기 확인 필요")
                else live.hosts:switch(h.id) end
            end)
        end)
    end)
end

function M.devices(cx)
    local scan=devices.scan(cx)
    local options={}
    for _,h in ipairs(scan.hosts) do
        table.insert(options,{label=devices.device(h),detail=devices.describe(h),host=h,group="기기",current=h.current})
    end
    for _,item in ipairs({{"다른 기기 연결","add_remote_host"},{"저장한 기기 연결 · 전환","switch_host"},
        {"기기 창 선택","switch_host_window"},{"연결 해제","disconnect_host"},{"현재 기기에서 새 에이전트 열기","new_agent_block"}}) do
        table.insert(options,{label=item[1],action=item[2],group="Tern"})
    end
    ask(cx,{items=options,placeholder="기기 관리"},function(fresh,v)
        if v.action then fresh:action(v.action)
        elseif v.host.state=="connected" then fresh.hosts:switch(v.host.id)
        else fresh:action("switch_host") end
    end)
end

function M.status(cx)
    local items={}
    for _,name in ipairs(store.names(route.live)) do
        local j=route.live[name]
        table.insert(items,{label=name,detail=j.phase,channel=name,group="진행 중"})
        for _,t in ipairs(j.tasks) do table.insert(items,{label=t.to,detail=t.state,who=t.to,channel=name}) end
        table.insert(items,{label=name.." · 취합 중단",detail="실행 중인 탭은 유지",stop=name,id=j.id})
    end
    for _,name in ipairs(store.names(route.singles)) do
        for _,to in ipairs(store.names(route.singles[name])) do
            local j=route.inbox(name,to)
            table.insert(items,{label=name.." → "..to,detail=j.phase,channel=name,group="개별 요청"})
            table.insert(items,{label=to.." · 답장 확인 중단",detail="실행 중인 탭은 유지",stop=name,to=to,id=j.id})
        end
    end
    for _,e in ipairs(tern.kv.get("history_v2") or {}) do
        table.insert(items,{label=e.channel.." · "..e.state,detail=e.time.." · "..(e.to or e.lead).." · "..e.count.."건",channel=e.channel,group="최근 요청"})
    end
    ask(cx,{items=items,placeholder="요청 현황"},function(fresh,v)
        if v.stop then route.cancel(fresh,v.stop,v.to,v.id)
        elseif v.who then M.member(fresh,v.channel,v.who)
        else M.messages(fresh,v.channel) end
    end)
end
return M
