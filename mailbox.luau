-- Each host reads only its own private stdio mailbox. Only complete requests
-- appear here. Composer changes never enter the queue.
local M={}
local root=tern.plugin.data.."/link/"
local fs=tern.fs
local function valid(id)
    return type(id)=="string" and #id==32 and id:match("^%x+$")
end
local function owner(id,pane)
    if not valid(id) or type(pane)~="string" or not pane:match("^%d+$") then return false end
    local ok,s=pcall(fs.read,root..id..".owner",32)
    return ok and s==pane
end
local function take()
    for _,f in ipairs(fs.list(root)) do
        local id=f:match("^(%x+)%.req$")
        if not valid(id) then continue end
        local ok,q=pcall(function() return tern.json.decode(fs.read(root..f,65536)) end)
        -- Remove before replying. An interrupted hand-off is never retried.
        if not pcall(fs.remove,root..f) then continue end
        if ok and type(q)=="table" and owner(id,q.pane) and type(q.created)=="number"
            and math.abs(os.time()-q.created)<=20 then
            return {id=id,pane=q.pane,action=q.action,args=q.args}
        end
    end
end
function M.handle(d)
    if not fs.exists(root.."enabled") then return {disabled=true} end
    if d.op=="link.answer" or d.op=="link.accepted" then
        if not owner(d.id,d.pane) or type(d.answer)~="table" then return {error="expired"} end
        local body=tern.json.encode(d.answer)
        if #body>65536 then return {error="size"} end
        -- Keep receipts separate. A late remote acknowledgement cannot
        -- replace the actual reply, even when the two cross on the wire.
        fs.write(root..d.id..(d.op=="link.accepted" and ".ack" or ".done"),body)
        return {ok=true}
    end
    return {request=take()}
end
return M
