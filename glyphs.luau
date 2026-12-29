-- Native Tern tab rows keep their titles, click targets and working/waiting indicators.
-- CSS is just decoration. No name, color or selector is used for dispatch.
local store=require("./store")
local devices=require("./devices")
local M={}
M.symbols={"✳","◈","✦","⬡","✧","◉","✺","✣","◒","⌂","◇","❖","△","◎","⟡","∿"}
M.colors={
    {"파랑","#377dd5","#72aaff"},{"민트","#008976","#48d4b1"},
    {"주황","#ba640d","#ffac62"},{"보라","#8c59cd","#bb96ff"},
    {"분홍","#c04279","#ff81b2"},{"하늘","#007fa8","#59c6ed"},
    {"연두","#5e8b19","#a9d56b"},{"산호","#c54d47","#ff8279"},
    {"청보라","#6266ce","#939aff"},{"금색","#a57c0a","#ebca55"},
    {"청록","#258689","#72dedc"},{"자주","#ac4ab0","#e48fea"},
}
function M.symbol(name,db)
    local c=db.channels[name]
    local shared=store.shared and store.shared.snapshot.teams[name]
    return c and c.symbol or shared and shared.symbol or store.defaults[name] or M.symbols[tonumber(tern.sha256(name):sub(1,5),16)%#M.symbols+1]
end

-- A named row's title is exactly the display name, optionally followed by a newline and details.
-- Quote every unsafe character including line breaks. No selector is derived from unquoted input.
local function quote(name)
    return (name:gsub('[%c"\\]',function(s) return string.format("\\%x ",string.byte(s)) end))
end
local function selector(name)
    local value=quote(name)
    return '.nav-row:is([aria-label="'..value..'"],[aria-label^="'..value..' · "],[title^="'..value..'  "],[title="'..value..'"],[title^="'..value..'\\a "])'
end
local function member(db,r)
    local c=db.channels[r.s.name]
    local function find(channel)
        if not channel or channel.archived then return end
        for _,m in pairs(channel.members) do
            if devices.equal(m,{host=r.host,session=r.s.name,tab=r.t.name,cwd=r.a.cwd}) then return channel,m end
        end
    end
    local home,m=find(c)
    if home then return home,m end
    for _,name in ipairs(store.names(db.channels)) do
        home,m=find(db.channels[name])
        if home then return home,m end
    end
    return nil,nil
end
-- Style the existing rows only. Tern continues to own focus, shortcuts, menus and host routing.
local function integrate(cx,scan,groups,names,css,db)
    if tern.kv.get("nativeHosts")==true or (#scan.hosts<2 and not store.shared and not store.hostLabels["local"]) then return end
    local hosts,byName,ordered,position={},{},{},0
    for _,h in ipairs(scan.hosts) do hosts[h.id]=h end
    local function rule(sel,style)
        table.insert(css,sel.." {"..style.."}")
    end
    local nav="#sidebar nav.tn-vt > "
    for _,s in ipairs(cx.sessions:list()) do
        local h=hosts[s.host]
        if not h then continue end
        local rows={}
        local count=0
        for _,t in ipairs(scan.tabs) do
            if t.session==s.id then
                count+=1
                if t.name and t.name~="" and names[t.name]==1 then table.insert(rows,selector(t.name)) end
            end
        end
        if count==0 then continue end
        position+=1
        if #rows==0 and groups[s.id] then rows=groups[s.id].sel end
        local sel=".nav-group:nth-child("..position.." of .nav-group)"
        if #rows>0 then sel=".nav-group:has("..table.concat(rows,",")..")" end
        local key=devices.channel(db,devices.hostKey(h),s.name)
        local channel=byName[key]
        if not channel then
            channel={total=0,parts={},first=sel,order=#ordered+1,host=s.host}
            byName[key]=channel
            table.insert(ordered,channel)
        end
        channel.total+=count
        table.insert(channel.parts,{sel=sel,host=s.host})
        local label=store.device(devices.hostKey(h) or "unknown",h.name)
        local status=({verify="키 확인",connecting="연결 중",reconnecting="재연결 중",stalled="응답 없음",failed="끊김"})[h.state]
        if h.state~="connected" then label..=" · "..(status or "오프라인") end
        local ink=h.state=="connected" and "var(--t3)" or "light-dark(#9b5318,#eaa367)"
        rule(nav..sel,"order:"..channel.order..";")
        rule(nav..sel.." .nav-row > .vtx > .lbl::after",
            'content:"'..quote(label)..'"; margin-left:7px; font-size:10.5px; font-weight:400; color:'..ink..'; -stencil-vibrancy:none;')
    end
    if #ordered==0 then return end
    rule(nav..".tn-vt-host:has(+ .nav-group)","display:none !important;")
    for _,c in ipairs(ordered) do
        if #c.parts<2 then continue end
        local root=nav..c.first
        local merged=false
        for i=2,#c.parts do
            local part=c.parts[i]
            if part.host==c.host then continue end
            local joined=root.." ~ "..part.sel
            rule(joined,"margin-top:-5px;")
            rule(joined.." > .nav-head","display:none !important;")
            rule(joined.." > .nav-items","grid-template-rows:1fr !important;")
            rule(root..".collapsed ~ "..part.sel,"display:none !important;")
            merged=true
        end
        if merged then
            rule(root.." > .nav-head > .n","font-size:0;")
            rule(root.." > .nav-head > .n::after",'content:"'..c.total..'"; font-size:var(--fs-meta);')
        end
    end
end

local previous
function M.refresh(cx,db)
    local scan=devices.scan(cx)
    local names,used,items,groups={},{},{},{}
    for _,t in ipairs(scan.tabs) do if t.name then names[t.name]=(names[t.name] or 0)+1 end end
    -- Keep explicit tab names unambiguous even if an unnamed chat uses
    -- the same working directory. Never guess a recipient from its title.
    local rows,known,hosts={},{},{}
    for _,h in ipairs(scan.hosts) do hosts[h.id]=devices.hostKey(h) end
    for _,r in ipairs(scan.rows) do
        table.insert(rows,r)
        known[r.pane]=true
        if not r.t.name and r.t.panes==1 then
            local title=r.a.title
            if title and title~="" and #title<=150 and not names[title] then
                r.display=title
                names[title]=1
            end
        end
    end
    -- Exact visual matches for a sleeping agent or a split with an editor
    -- in focus. This never adds a pane to the eligible delivery targets.
    local splits={}
    for _,t in ipairs(scan.tabs) do
        if t.panes>1 and t.name then splits[t.id]={} end
    end
    if next(splits) then
        for _,p in ipairs(cx.session:panes()) do
            if splits[p.tab] then table.insert(splits[p.tab],p) end
        end
    end
    for _,s in ipairs(cx.sessions:list()) do
        local key=devices.channel(db,hosts[s.host],s.name)
        local c=db.channels[key]
        local shared=store.shared and store.shared.snapshot.teams[key]
        if (not c or c.archived) and not shared then continue end
        for _,t in ipairs(scan.tabs) do
            if t.session~=s.id or not t.name or (t.panes==1 and known[t.pane]) then continue end
            local candidates=splits[t.id] or {cx.session:pane(t.pane)}
            for _,h in ipairs(scan.hosts) do
                if h.id~=s.host then continue end
                for _,p in ipairs(candidates) do
                    local r={host=devices.hostKey(h),s=s,t=t,a=p,pane=p.pane,visual=true}
                    if member(db,r) or (shared and not c) then
                        table.insert(rows,r)
                        break
                    end
                end
                break
            end
        end
    end
    for _,r in ipairs(rows) do
        local label=r.t.name or r.display
        if label and label~="" and (r.t.panes==1 or r.visual) and names[label]==1 then
            local c,m=member(db,r)
            local channel=c and c.name or devices.channel(db,r.host,r.s.name)
            local sel=selector(label)
            local colors=used[channel] or {}
            used[channel]=colors
            local n=m and m.color
            local lead=c and c.lead and c.members[c.lead]==m
            local shared=store.shared and store.shared.snapshot.teams[channel]
            if shared and not m and r.t.name then
                for _,entry in ipairs(shared.members) do
                    if entry.tab==label and (entry.session or channel)==r.s.name and entry.device==store.device(r.host) then
                        n=entry.color
                        lead=entry.name==shared.lead
                        break
                    end
                end
            end
            if n then colors[n]=true end
            table.insert(items,{name=channel,sel=sel,n=n,shape=M.symbol(channel,db),lead=lead,
                title=label,device=n and store.device(r.host)})
            local group=groups[r.s.id] or {sel={},shape=M.symbol(devices.channel(db,r.host,r.s.name),db)}
            groups[r.s.id]=group
            table.insert(group.sel,sel)
        end
    end
    -- Keep a linked session recognizable even when only its terminal is open.
    for _,s in ipairs(cx.sessions:list()) do
        local channel=devices.channel(db,hosts[s.host],s.name)
        local c=db.channels[channel]
        if (c and not c.archived or store.shared and store.shared.snapshot.teams[channel]) and not groups[s.id] then
            for _,t in ipairs(scan.tabs) do
                if t.session==s.id and t.name and names[t.name]==1 then
                    groups[s.id]={sel={selector(t.name)},shape=M.symbol(channel,db)}
                    break
                end
            end
        end
    end
    local css={}
    for _,v in ipairs(items) do
        local n=v.n or 1
        if not v.n then
            while used[v.name][n] and n<#M.colors do n+=1 end
            used[v.name][n]=true
        end
        local color=M.colors[n] or M.colors[1]
        -- The phone drawer uses its own rows. Leave the original icon,
        -- status, gestures and click target intact. Only style known tabs.
        if v.device and not v.title:find(",",1,true) and not v.title:find("、",1,true) then
            local title=quote(v.title)
            local row='#tn-drawer .dw-tab:is([aria-label="'..title..'"],[aria-label^="'..title..', "],[aria-label^="'..title..'、"]) .dw-tt'
            table.insert(css,row..'::before { content:"'..quote(v.shape)..(v.lead and ' ◆' or '')..'"; color:light-dark('..color[2]..','..color[3]..'); margin-right:6px; }')
            table.insert(css,row..'::after { content:"'..quote(v.device)..'"; color:var(--t3); font-size:11px; margin-left:6px; }')
        end
        if v.lead then
            local title='.tn-vt '..v.sel..' > .vtx > .lbl'
            table.insert(css,title..' { font-weight:600; }')
            table.insert(css,title..'::before { content:"◆"; color:light-dark(#926211,#f0c16c); font-size:10px; margin-right:5px; -stencil-vibrancy:none; }')
        end
        table.insert(css,'.tn-vt '..v.sel..' > .tn-dk.n1 { --ob-icon:"'..quote(v.shape)..'"; --ob-color:light-dark('..color[2]..','..color[3]..'); }')
        table.insert(css,'.tn-vt '..v.sel..' > .tn-dk.n1 > .tn-dk-c { box-shadow:none; }')
        table.insert(css,'.tn-vt '..v.sel..' > .tn-dk.n1 > .tn-dk-c > :is(.ico,.tn-dk-g) { visibility:hidden; }')
    end
    for _,group in pairs(groups) do
        table.insert(css,'.tn-vt .nav-group:has('..table.concat(group.sel,",")..') > .nav-head::before { content:"'..quote(group.shape)..'"; flex:none; width:18px; text-align:center; font-size:16px; line-height:18px; font-weight:500; color:var(--t2); }')
    end
    integrate(cx,scan,groups,names,css,db)
    table.sort(css)
    table.insert(css,[[
#sidebar nav.tn-vt .nav-group .nav-row > .tn-dk { margin-left:1em; }
.tn-vt .nav-row > .tn-dk.n1::before {
    content:var(--ob-icon,none);
    position:absolute; inset:0; display:grid; place-items:center;
    color:var(--ob-color); font-size:17px; font-weight:500; line-height:18px;
    pointer-events:none;
}
]])
    local result=table.concat(css,"\n")
    if result~=previous then tern.css("channelglyphs",result) previous=result end
end

-- Let Tern fold completed runs, including long and virtualized transcripts.
-- Only the active run still previews recent commands. Keep interactive
-- cards and errors available, and respect a manually expanded header.
local quiet
function M.syncDetails(cx)
    local enabled=cx.settings:get("surface_fold_work") and cx.settings:get("surface_fold_finished")
    if quiet==enabled then return enabled end
    tern.css("closedwork",enabled and [[
.sf-main .sf-work-more,
.sf-main:not(:has(> .sf-work-head.open)) > .sf-work-line:not(.open):not([data-kind]):not([data-state=error]),
.sf-main .sf-work-head.working:not(.open) ~ .sf-work-line:not(.open):not([data-kind]):not([data-state=error]),
.sf-main .sf-work-head.working:not(.open) ~ .sf-tool.sf-work-now:is(.st-done,.st-running):not(:has(input,textarea,.sf-action,.sf-confirm)) {
    display:none !important;
}
]] or "")
    quiet=enabled
    return enabled
end
function M.toggleDetails(cx)
    local fold=not M.syncDetails(cx)
    cx.settings:set_many({surface_fold_work=fold,surface_fold_finished=fold})
    M.syncDetails(cx)
    cx:toast("info",fold and "실행 내역 접힘" or "실행 내역 표시",fold and "작업 제목을 눌러 단계별로 확인하세요." or "⌥⌘J로 다시 접을 수 있습니다.")
end
return M
