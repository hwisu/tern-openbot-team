-- Disabled by default. Only enable in a private Tern account whose clients
-- are trusted to read and update this shared *display* directory.
local enabled=tern.plugin.data.."/share-roster"
local mailbox=require("./mailbox")
tern.on("message",function(ev)
    if type(ev.data)=="table" and (ev.data.op=="link.poll" or ev.data.op=="link.answer" or ev.data.op=="link.accepted") then
        return mailbox.handle(ev.data)
    end
    local d=ev.data
    if type(d)~="table" then return {error="잘못된 요청"} end
    -- An attached client may read the controller's display roster without
    -- acquiring write access or joining the controller's delegation loop.
    if tern.fs.exists(tern.plugin.data.."/publish-roster") then
        if d.op~="roster.get" then return {error="읽기 전용 명단입니다."} end
        local path=tern.plugin.data.."/published.json"
        if not tern.fs.exists(path) then return {error="관리 기기에서 명단을 준비 중입니다."} end
        return {snapshot=tern.json.decode(tern.fs.read(path,65536)),sourceHost=true}
    end
    if not tern.fs.exists(enabled) then return {error="서버에 팀 명단 공유가 설정되지 않았습니다."} end
    local old=tern.kv.get("directory_v1")
    if d.op=="roster.get" then return {snapshot=old} end
    if d.op~="roster.put" then return {error="지원하지 않는 요청"} end
    local v=d.snapshot
    if type(v)~="table" or v.schema~=1 or type(v.teams)~="table" or type(v.peers)~="table"
        or type(v.revision)~="number" or #tern.json.encode(v)>65536 then return {error="명단 형식 오류"} end
    if old and (old.source~=v.source or old.revision>v.revision) then return {error="기준 기기 또는 최신 명단을 확인하세요."} end
    tern.kv.set("directory_v1",v)
    return {revision=v.revision}
end)
