-- The same team tree fits a desktop sidebar or the phone drawer.
local count=0
local function add(ui,key,parent,tag,class,text)
    ui.el(key,parent,tag)
    ui.classes(key,class)
    if text then ui.text(key,text) end
    if tag=="button" then ui.bind(key,"click") end
end
local function draw(ui,m)
    for i=1,count do ui.remove("g"..i) end
    count=#m.teams
    ui.text("view",m.show and "기본 목록" or (m.ready and "팀으로 보기" or "팀 명단 연결"))
    for _,t in ipairs(m.teams) do
        local g=t.key
        add(ui,g,"rows","div","ob-group")
        add(ui,g.."h",g,"button","ob-head")
        ui.attr(g.."h","aria-label",t.name)
        ui.attr(g.."h","aria-expanded",t.folded and "false" or "true")
        add(ui,g.."i",g.."h","span","ob-mark",t.symbol)
        add(ui,g.."n",g.."h","span","ob-title",t.name)
        add(ui,g.."c",g.."h","span","ob-count",(t.folded and "›  " or "⌄  ")..t.count)
        for _,r in ipairs(t.members) do
            local k=r.key
            add(ui,k,g,"button","ob-person"..(r.selected and " ob-current" or ""))
            ui.attr(k,"aria-label",r.name.." · "..r.device..(r.lead and " · 조율자" or ""))
            add(ui,k.."i",k,"span","ob-mark col"..r.color,t.symbol)
            if r.lead then add(ui,k.."l",k,"span","ob-lead","◆") end
            add(ui,k.."n",k,"span","ob-name",r.name)
            add(ui,k.."d",k,"span","ob-device",r.device)
        end
    end
end
return {
    mount=function(ui,m)
        add(ui,"root","","div","ob-directory")
        add(ui,"bar","root","div","ob-tools")
        add(ui,"view","bar","button","ob-view")
        add(ui,"sync","bar","button","ob-sync","동기화")
        add(ui,"rows","root","div","ob-rows")
        draw(ui,m)
    end,
    update=draw,
}
