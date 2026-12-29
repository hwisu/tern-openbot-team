-- No provider: a real Tern chat block with deterministic replies.
tern.fs.write(tern.plugin.data.."/share-roster","fixture")
local ui=tern.ui
tern.block.define("echo",{
    mode="inline",chat=true,features={"edit","undo","send"},
    init=function(cx,args) return {turns={},seq=0,busy=false} end,
    title=function() return "Mock" end,
    view=function(s)
        local main={}
        for _,t in ipairs(s.turns) do
            table.insert(main,ui.node("col",{key="p"..t.id,chatPart="prompt"},{ui.text({ui.span(t.q)})}))
            if t.a then table.insert(main,ui.node("col",{key="a"..t.id,chatPart="reply"},{ui.md(t.a)})) end
        end
        local dock=ui.node("col",{key="composer",composerPart="composer"},{
            ui.node("editor",{key="draft",text="",sendable=not s.busy}),
            ui.node("row",{composerPart="bar"},{ui.node("text",{composerPart="model",text="Mock"})}),
        })
        return {main=ui.col(main),dock=ui.col({dock})}
    end,
    event=function(s,ev,cx)
        if ev.ev~="send" then return end
        -- Keep a bounded mock surface and a fresh node id for every reply.
        s.seq+=1
        local t={q=ev.text,id=s.seq}
        if #s.turns>=3 then table.remove(s.turns,1) end
        table.insert(s.turns,t)
        s.busy=true
        cx:status("working",{msg="Fixture"})
        local function respond()
            local id=t.q:match(" · (%x+)%]")
            local marker=t.q:match("OB_RESULT_%x+_%d+") or t.q:match("OB_REPLY_%x+")
            local report=t.q:match("OB_REPORT_%x+")
            if marker then t.a=(t.q:match("WAIT_FOR_(%w+)") or "Verified").."\n"..marker
            elseif report and t.q:find("channel check",1,true) then
                t.a="Lead received\n"..report
            elseif t.q:find("팀 결과",1,true) then
                t.a=t.q:find("Verified",1,true) and "Merged report" or "No evidence"
                if report then t.a..="\n"..report end
            elseif t.q:find("Delegate to Cloud",1,true) then
                t.a="OPENBOT_TEAM "..tern.json.encode({channel="Studio",id=id,tasks={{to="Cloud",task="Remote review"}}})
            elseif t.q=="direct test" then
                t.a='OPENBOT_TEAM {"channel":"Studio","tasks":[{"to":"Lime","task":"check copy"}]}'
            else
                t.a="OPENBOT_TEAM "..tern.json.encode({channel="Studio",id=id,tasks={{to="Lime",task="Review copy"},{to="Sky",task="Check layout"}}})
            end
            t.a..="\n·\n2.6s · 15K tok this turn · 60.2 tok/s · 07:29 PM"
            s.busy=false
            cx:status("done",{msg="Fixture finished"})
            cx:render()
        end
        -- The headless host clock can leave a hidden peer's timer asleep.
        -- Keep the mock deterministic. The receipt test covers delayed collection.
        respond()
    end
})
