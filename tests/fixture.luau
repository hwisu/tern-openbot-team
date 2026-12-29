-- Appended only to a throwaway local copy by run.py.
local function verify(cx)
    local out={rows={},channels=store.get(),messages={},jobs={},hosts={}}
    for _,row in ipairs(devices.scan(cx).rows) do
        table.insert(out.rows,{label=row.label,cwd=row.a.cwd,tab=row.t.name,state=row.state,pane=row.pane})
    end
    for k,j in pairs(route.live) do out.jobs[k]={phase=j.phase,pending=j.pending,round=j.round} end
    for k,group in pairs(route.singles) do
        for name,j in pairs(group) do out.jobs[k.."/"..name]={phase=j.phase,id=j.id} end
    end
    out.pending=tern.kv.get("linkPending") or {}
    for _,c in pairs(out.channels.channels) do out.messages[c.name]=store.feed(c) end
    for _,h in ipairs(cx.hosts:list()) do table.insert(out.hosts,h.kind) end
    tern.fs.write(tern.plugin.dir.."/report.json",tern.json.encode(out,true))
end
command("fixture","Demo",function(cx)
    cx.sessions:rename(cx.sessions:current().id,"Studio")
    for _,name in ipairs({"Fern","Lime","Sky"}) do
        local pane=cx:new_block("openbot-team.echo",{},"tab")
        cx.layout:name_tab(cx.session:tab_of(pane),name)
    end
    tern.timer(400,function(fresh)
        local db=store.get()
        local c=store.new("Studio","Keep a record of the checks.")
        c.lead="Fern"
        c.parallel=2
        for _,r in ipairs(devices.scan(fresh).rows) do
            c.members[r.label]=devices.binding(r,r.label,"Studio agent")
        end
        db.channels[c.name]=c
        db.channels.Library=store.new("Library","Library only.")
        store.save(db)
        refresh(fresh)
        verify(fresh)
    end)
end)
command("testmission","Test",function(cx) route.start(cx,store.get().channels.Studio,"Review") end)
command("testdirect","Test direct",function(cx)
    local r=devices.find(devices.scan(cx),store.get().channels.Studio.members.Fern)
    cx.agents:ask(r.pane,"direct test")
    -- The mock can finish in the same frame. Supply the completion event
    -- for runtimes that coalesce those two status updates.
    cx.agents:wait(r.pane,{timeout=5000}):next(function(answer,err,fresh)
        if not err and answer then route.finished({pane=r.pane,result="done"},fresh) end
    end)
end)
command("testdm","Test DM",function(cx) route.direct(cx,store.get().channels.Studio,"Lime","Hello") end)
command("report","Inspect",verify)
command("linktest","Start isolated router",function(cx)
    local path=store.data.."/link/"
    tern.fs.mkdir(path)
    tern.fs.write(path.."enabled","1")
    tern.fs.write(path.."router.json","[]")
    local data={box=path}
    for _,r in ipairs(devices.scan(cx).rows) do data[r.t.name]=bridge.native(r.pane) end
    tern.fs.write(tern.plugin.dir.."/link-test.json",tern.json.encode(data))
    bridge.start(cx)
end)
command("viewtest","Check subscriber mapping",function(cx)
    local before=store.shared
    store.shared={labels={["local"]="Desk",["remote:lab"]="Bench"},snapshot={teams={
        Studio={members={{device="Desk",session="My Studio"},{device="Bench",session="Lab"}}}
    }}}
    local db={channels={}}
    assert(devices.channel(db,"remote:user@lab","Lab")=="Studio")
    assert(devices.channel(db,"local","My Studio")=="Studio")
    assert(devices.channel(db,"local","Lab")=="Lab")
    assert(not next(db.channels))
    store.shared=before
    tern.fs.write(tern.plugin.dir.."/view.txt","ok")
end)
command("mobileview","Check phone display without a local role",function(cx)
    local data=tern.json.decode(tern.fs.read(tern.plugin.dir.."/shared.json")).snapshot
    assert(not pcall(directory.view,data,"Unlisted","lab",false))
    local view=directory.view(data,nil,"lab",true)
    assert(not view.me and not view.labels["local"])
    assert(view.labels["remote:lab"]=="Bench" and view.snapshot.teams.Studio.lead=="Fern")
    assert(directory.view(data,nil,"endpoint",true,true).labels["remote:endpoint"]=="Desk")
    assert(not pcall(directory.view,data,nil,"lab",true,true))
    store.shared=view
    directory.mountDirectory(cx)
    glyphs.refresh(cx,store.get())
end)
command("recoverreceipt","Reattach after losing the pending wait",function(cx)
    local c=store.get().channels.Studio
    local scan=devices.scan(cx)
    local sender=assert(devices.find(scan,c.members.Lime))
    local receiver=assert(devices.find(scan,c.members.Cloud))
    local feed=store.feed(c)
    local last=feed[#feed]
    assert(last.kind=="답변" and last.who=="Cloud" and feed[#feed-1].who=="Lime")
    -- Keep the real receiver's last message. Simulate losing the in-memory
    -- job between its remote completion and collection by the controller.
    table.remove(feed)
    tern.kv.set("messages_"..tern.sha256(c.name),feed)
    local key=string.rep("c",32)
    local pane=bridge.native(sender.pane)
    tern.fs.write(store.data.."/link/"..key..".owner",pane)
    tern.kv.set("linkPending",{Studio={id=last.id,key=key,pane=pane,host=sender.host,sender="Lime",to="Cloud",
        target=bridge.native(receiver.pane),config=tern.sha256(tern.json.encode(c)),started=os.time()-15}})
end)
command("paralleltest","Set channel concurrency",function()
    local db=store.get()
    db.channels.Studio.parallel=3
    store.save(db)
end)
command("remoteagent","Remote fixture",function(cx)
    cx.sessions:rename(cx.sessions:current().id,"Studio")
    local pane=cx:new_block("openbot-team.echo",{},"tab")
    cx.layout:name_tab(cx.session:tab_of(pane),"Cloud")
end)
command("bindremote","Bind fixture",function(cx)
    local db=store.get()
    local c=db.channels.Studio
    for _,r in ipairs(devices.scan(cx).rows) do
        if r.label=="Cloud" and r.h.kind=="remote" then
            c.members.Cloud=devices.binding(r,r.label,"Reviewer")
            store.save(db)
            refresh(cx)
            return
        end
    end
    error("no Cloud")
end)
command("cross","Cross",function(cx) route.direct(cx,store.get().channels.Studio,"Cloud","Hello from desktop") end)
command("home","Local",function(cx) devices.localHost(cx) end)
command("delegate","Cross-host plan",function(cx)
    route.start(cx,store.get().channels.Studio,"Delegate to Cloud")
end)
command("guards","Check identity",function(cx)
    local scan=devices.scan(cx)
    local m=store.get().channels.Studio.members.Cloud
    local remote=devices.find(scan,m)
    assert(remote and remote.host=="remote:lab")
    local wrong=table.clone(m)
    wrong.cwd=wrong.cwd.."/other"
    assert(not devices.find(scan,wrong))
    wrong=table.clone(m)
    wrong.host="local"
    assert(not devices.find(scan,wrong))
    table.insert(scan.rows,remote)
    assert(not devices.find(scan,m))
    tern.fs.write(tern.plugin.dir.."/guards.txt","ok")
end)
command("syncdemo","Share",function(cx)
    store.hostLabels["local"]="Desk"
    store.peers={lab="Bench",desk="Desk",other="Laptop"}
    store.hostLabels["remote:lab"]="Bench"
    assert(store.device("remote:someone@lab")=="Bench")
    assert(store.device("remote:someone@unknown")~="Laptop")
    store.registry="lab"
    tern.fs.write(store.data.."/publish-roster","1")
    directory.sync(cx,true)
end)
command("obguards","Hash address parsing",function(cx)
    local c={members={Writer={host="local"},["빌더"]={host="remote:user@lab"},["빌더 1"]={host="remote:user@lab"}}}
    local to,body=bridge.resolve(c,"Writer","#빌더 1: 첫 번째\n두 번째")
    assert(to=="빌더 1" and body=="첫 번째\n두 번째")
    assert(not pcall(bridge.resolve,c,"Writer","#Bench select one"))
    assert(not pcall(bridge.resolve,c,"Writer","#빌더 1"))
    assert(not pcall(bridge.resolve,c,"Writer","#Writer self"))
    assert(not pcall(bridge.resolve,c,"Writer","text #빌더 요청"))
    assert(not pcall(bridge.resolve,c,"Writer","#빌더2 요청"))
    assert(not pcall(bridge.resolve,c,"Writer","#빌더 #Writer 요청"))
    c.members["빌더"]=nil
    assert(bridge.resolve(c,"Writer","#bench 요청")=="빌더 1")
    c.members["Bench"]={host="local"}
    assert(not pcall(bridge.resolve,c,"Writer","#Bench ambiguous"))
    local t={name="Library",lead="Editor",members={Editor={session="Reading Room"}}}
    local target,_,channel=bridge.resolve(c,"Writer","#Reading Room check",{Library=t})
    assert(target=="Editor" and channel==t)
    t.archived=true
    assert(not pcall(bridge.resolve,c,"Writer","#Library test",{Library=t}))
    tern.fs.write(tern.plugin.dir.."/ob.txt","ok")
end)
command("obchannel","Configure a second coordinator",function(cx)
    local db=store.get()
    local home,other=db.channels.Studio,db.channels.Library
    if not other.lead then
        other.members.Cloud=home.members.Cloud
        home.members.Cloud=nil
        other.lead="Cloud"
    else
        home.members.Cloud=other.members.Cloud
        other.members.Cloud=nil
        other.lead=nil
    end
    store.save(db)
end)
command("readback","Read",function(cx)
    for _,h in ipairs(cx.hosts:list()) do
        if h.address~="lab" then continue end
        cx.hosts:send(h.id,{op="roster.get"}):next(function(res,err)
            tern.fs.write(tern.plugin.dir.."/shared.json",tern.json.encode(err or res,true))
        end)
    end
end)
command("rotate","Switch lead",function(cx)
    local db=store.get()
    local c=db.channels.Studio
    c.lead=c.lead=="Fern" and "Cloud" or "Fern"
    store.save(db)
    refresh(cx)
end)
command("splittest","Split test",function(cx)
    local lead=store.get().channels.Studio.members.Fern
    local row=assert(devices.find(devices.scan(cx),lead))
    local side=assert(cx.layout:split(row.pane,"right",nil,{focus=true}))
    assert(not devices.find(devices.scan(cx),lead))
    assert(cx.session:tab_of(side)==row.t.id)
    refresh(cx)
    tern.fs.write(tern.plugin.dir.."/split.txt","ok")
end)
command("rename","Rename a native session",function(cx)
    local m=store.get().channels.Studio.members.Fern
    local r=assert(devices.find(devices.scan(cx),m))
    local name=r.s.name=="Studio" and "New Studio" or "Studio"
    cx.sessions:rename(r.s.id,name)
    refresh(cx)
end)
