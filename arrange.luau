-- A temporary edit mode in the native sidebar. Tern owns drag capture and hit testing.
local count=0
local function add(ui,k,parent,tag,class,text)
    ui.el(k,parent,tag)
    ui.classes(k,class)
    if text then ui.text(k,text) end
end
local function draw(ui,m)
    for i=1,count do ui.remove("g"..i) end
    count=#m.teams
    for i,t in ipairs(m.teams) do
        local key="g"..i
        add(ui,key,"rows","div","team")
        ui.attr(key,"data-drop-accept","p")
        ui.bind(key,"drop")
        add(ui,key.."head",key,"div","team-title",t.shape.."   "..t.name)
        for _,r in ipairs(t.items) do
            local k=r.id
            add(ui,k,key,"div","person"..(r.locked and " locked" or ""))
            add(ui,k.."icon",k,"span","sign col"..r.color,t.shape)
            add(ui,k.."name",k,"span","person-name",(r.lead and "◆ " or "")..r.name)
            if r.lead then ui.attr(k,"title",r.locked and "조율자 · 다음 조율자를 먼저 지정하세요." or "조율자") end
            add(ui,k.."host",k,"span","origin",r.device)
            if not r.locked then add(ui,k.."grip",k,"span","handle","⠿") end
            if not r.locked then ui.drag(k,k,{threshold=4}) end
        end
        if #t.items==0 then add(ui,key.."empty",key,"div","empty","여기로 드래그") end
    end
end
return {
    mount=function(ui,m)
        add(ui,"root","","div","arrangement")
        add(ui,"bar","root","div","edit-bar")
        add(ui,"cap","bar","span","caption","팀 편집")
        add(ui,"done","bar","button","done","완료")
        ui.bind("done","click")
        add(ui,"helper","root","div","hintline","팀원 이름을 다른 팀으로 드래그하세요.")
        add(ui,"rows","root","div","team-scroll")
        draw(ui,m)
    end,
    update=draw,
}
