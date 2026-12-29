local store = require("./store")
local reach = require("./vendor/hosts")
local M = {}
local states = {idle="대기", working="작업 중", waiting_input="입력 필요", exited="종료"}
function M.hostKey(h)
    if h.kind == "local" then return "local" end
    if type(h.address) == "string" and h.address ~= "" then return "remote:" .. h.address end
    return nil
end

function M.device(h)
    return store.device(M.hostKey(h) or "unknown",h.name) .. (h.kind=="local" and "" or " · "..(h.address or "주소 없음"))
end

function M.describe(h)
    local label = ({ok="연결됨",wait="연결 대기",verify="기기 키 확인 필요",down="연결 끊김"})[reach.reach(h)]
    local ping = reach.rtt(h)
    return label .. (ping and " · " .. ping or "")
end

-- Match only agent blocks. A hostname, tab title or pane number alone is never a routing key.
function M.scan(cx)
    local hosts, sessions, tabs, rows = {}, {}, {}, {}
    local hostList = cx.hosts:list()
    for _, h in ipairs(hostList) do hosts[h.id] = h end
    for _, s in ipairs(cx.sessions:list()) do sessions[s.id] = s end
    local tabList=cx.session:tabs()
    for _, t in ipairs(tabList) do tabs[t.pane] = t end
    for _, a in ipairs(cx.agents:list()) do
        local t = tabs[a.pane]
        local s = t and sessions[t.session]
        local h = s and hosts[s.host]
        if h and M.hostKey(h) and a.state ~= "exited" then
            table.insert(rows,{a=a, t=t, s=s, h=h, host=M.hostKey(h), pane=a.pane,
                label=t.name or a.title or a.model or "에이전트", state=states[a.state] or "준비 중"})
        end
    end
    return {hosts=hostList, rows=rows, tabs=tabList}
end

function M.find(scan,m)
    local count = 0
    for _,h in ipairs(scan.hosts) do
        if M.hostKey(h) == m.host then
            if not reach.reachable(h) then return nil, M.describe(h) end
            count += 1
        end
    end
    if count ~= 1 then return nil, count == 0 and "기기 연결 필요" or "같은 주소의 기기가 여러 대입니다" end
    local chosen, occupied
    for _,r in ipairs(scan.rows) do
        if r.host == m.host and r.s.name == m.session and r.t.name == m.tab then
            occupied = true
            if r.a.cwd == m.cwd then
                if r.t.panes ~= 1 then return nil, "분할 탭은 단독 탭으로 옮겨 주세요" end
                if chosen then return nil, "같은 조건의 탭이 여러 개입니다" end
                chosen = r
            end
        end
    end
    if chosen then return chosen, chosen.state end
    if occupied then return nil, "작업 폴더 불일치" end
    return nil, "탭 닫힘"
end

function M.binding(r, name, role)
    if r.t.panes ~= 1 or not r.a.cwd or r.a.cwd == "" or not reach.reachable(r.h) then
        error("연결된 기기에서 작업 폴더가 있는 단독 에이전트 탭을 선택하세요.",0)
    end
    return {host=r.host, device=store.device(r.host,r.h.name), session=r.s.name, tab=r.t.name or name, cwd=r.a.cwd, role=role}
end

function M.equal(a,b)
    return a.host==b.host and a.session==b.session and a.tab==b.tab and a.cwd==b.cwd
end

-- Keep the logical team when a native session is renamed in place.
-- Evidence expires with this window. Matching names or a reused folder
-- alone never let a different session inherit a binding.
local observed={}
function M.followRenames(cx,db,busy)
    local hosts,sessions,previous,counts={},{},{},{}
    for _,h in ipairs(cx.hosts:list()) do
        if h.state=="connected" then hosts[h.id]=M.hostKey(h) end
    end
    for _,s in ipairs(cx.sessions:list()) do
        local host=hosts[s.host]
        if not host then continue end
        sessions[s.id]=s
        counts[host]=counts[host] or {}
        counts[host][s.name]=(counts[host][s.name] or 0)+1
    end
    local dirty=false
    for _,t in ipairs(cx.session:tabs()) do
        local s=sessions[t.session]
        if not s or not t.name or t.panes~=1 then continue end
        local host=hosts[s.host]
        local r={host=host,session=s.name,tab=t.name,cwd=t.cwd,tabId=t.id,sid=s.id}
        local last=observed[t.pane]
        previous[t.pane]=r
        if not last or last.host~=host or last.sid~=s.id or last.tabId~=t.id or last.cwd~=t.cwd
            or last.tab~=t.name or last.session==s.name or counts[host][last.session] or counts[host][s.name]~=1 then continue end
        for _,c in pairs(db.channels) do
            if c.archived or (db.channels[s.name] and s.name~=c.name) then continue end
            for _,m in pairs(c.members) do
                if M.equal(m,last) then
                    if busy(c.name) then previous[t.pane]=last
                    else m.session=s.name dirty=true end
                end
            end
        end
    end
    if dirty then store.save(db) end
    observed=previous
    return dirty
end

-- Resolve a renamed session for display and settings. Ambiguous links
-- keep the native session name and never merge two different teams.
function M.channel(db,host,session)
    if db.channels[session] then return session end
    local key
    for name,c in pairs(db.channels) do
        if c.archived then continue end
        for _,m in pairs(c.members) do
            if m.host==host and m.session==session then
                if key and key~=name then return session end
                key=name
            end
        end
    end
    if key or not store.shared then return key or session end
    -- Downloaded session aliases affect the sidebar only. Never create a binding.
    local device=store.device(host)
    for name,c in pairs(store.shared.snapshot.teams) do
        for _,m in ipairs(c.members) do
            if m.device==device and (m.session or name)==session then
                if key and key~=name then return session end
                key=name
            end
        end
    end
    return key or session
end

function M.localHost(cx)
    if cx.hosts:current().kind ~= "local" then cx.hosts:switch("local") end
end

-- Automatically launch only known local profiles. Remote bindings refer to a named running chat.
local function launch(cx,m)
    local p = m.profile and store.localRoles[m.profile]
    if not p or not M.equal(store.localMember(m.profile),m) then error("해당 기기에서 기존 역할 탭을 열어 주세요.",0) end
    if not tern.fs.exists(p.workspace) or not tern.fs.exists(store.root .. "/Agents/" .. p.name .. "/AGENTS.md") then
        error(p.name .. "의 역할 파일 또는 작업 폴더를 찾을 수 없습니다.",0)
    end
    M.localHost(cx)
    local host = cx.hosts:current().id
    local sid
    for _,s in ipairs(cx.sessions:list()) do
        if s.host == host and s.name == m.session then
            if sid then error("같은 이름의 세션이 여러 개입니다.",0) end
            sid = s.id
        end
    end
    if sid then
        local existing
        for _,t in ipairs(cx.session:tabs()) do
            if t.session~=sid or t.name~=p.name then continue end
            local info=cx.session:pane(t.pane)
            if existing or t.panes~=1 or not info or info.cwd~=m.cwd then
                error("기존 탭 이름과 작업 폴더를 확인하세요.",0)
            end
            existing=t.pane
        end
        if existing then
            -- Wake a known sleeping tab. Only a subsequent exact agent
            -- match can ever accept a message. No input goes to a shell.
            cx.layout:focus(existing)
            cx:action("wake_pane")
            return
        end
        cx.sessions:switch(sid)
    else sid=cx.sessions:create({name=m.session,cwd=p.workspace}).id end
    local tab,err = cx.layout:tab({name=p.name,cwd=p.workspace,launch={command=p.command}})
    if not tab or err then error(err or "새 탭을 열 수 없습니다.",0) end
end

function M.open(cx,m,reveal)
    local r,why = M.find(M.scan(cx),m)
    if r then cx.layout:focus(r.pane)
    elseif m.profile and why=="탭 닫힘" then launch(cx,m)
    elseif why=="탭 닫힘" and m.launcher=="codex" and m.host:sub(1,7)=="remote:" then
        -- Only an explicit Open action may start the preconfigured remote role.
        -- A closed remote agent is never started by a message or a model response.
        local sid
        for _,h in ipairs(cx.hosts:list()) do
            if M.hostKey(h)==m.host and reach.reachable(h) then
                for _,s in ipairs(cx.sessions:list()) do
                    if s.host==h.id and s.name==m.session then
                        if sid then error("같은 이름의 원격 세션이 여러 개입니다.",0) end
                        sid=s.id
                    end
                end
            end
        end
        if not sid then error("원격 세션을 먼저 열어 주세요.",0) end
        for _,t in ipairs(cx.session:tabs()) do
            if t.session==sid and t.name==m.tab then error("탭이 이미 있습니다. 로그인 상태를 확인하세요.",0) end
        end
        if cx.sessions:current().id~=sid then cx.sessions:switch(sid) end
        if cx.sessions:current().id~=sid or M.hostKey(cx.hosts:current())~=m.host then error("서버 전환을 확인하세요.",0) end
        local cmd=[=[env PATH="$HOME/.local/bin:$PATH" "$HOME/.local/bin/tern" acp codex]=]
        local tab,err=cx.layout:tab({name=m.tab,cwd=m.cwd,launch={command=cmd}},reveal)
        if not tab or err then error(err or "원격 채팅을 열 수 없습니다.",0) end
    else error(why .. " · " .. m.session .. " / " .. m.tab,0) end
end

-- Delivery is async after a cold start. Never fall back to keystrokes in a shell.
function M.ready(cx,m,callback)
    local r,why = M.find(M.scan(cx),m)
    if r then callback(cx,r) return end
    if not m.profile or why~="탭 닫힘" then callback(cx,nil,why) return end
    local focus = cx.session:focused()
    local ok,err = pcall(launch,cx,m)
    if focus then pcall(function() cx.layout:focus(focus) end) end
    if not ok then callback(cx,nil,tostring(err)) return end
    local tries = 0
    local function poll(fresh)
        tries += 1
        local row,reason = M.find(M.scan(fresh),m)
        if row or tries >= 60 then callback(fresh,row,reason) else tern.timer(500,poll) end
    end
    tern.timer(500,poll)
end
return M
