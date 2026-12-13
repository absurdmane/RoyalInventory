-- Public UE4SS protocol v1. A consumer ships this file in its own Scripts folder.
local M={}
local source=debug.getinfo(1,"S").source:gsub("\\","/")
local function channel(name) return "VanillaModMenu/1/"..name:lower().."/" end
local function revision(prefix) return ModRef:GetSharedVariable(prefix.."revision") or 0 end

-- Called on the game thread after one verified config transaction.
function M.publish(name,changes)
    if not next(changes) or not ModRef then return end
    local prefix=channel(name)
    local rev=revision(prefix)+1
    for id,entry in pairs(changes) do
        local v=entry.value
        local payload
        if type(v)=="number" then payload="n"..string.format("%.17g",v)
        elseif type(v)=="boolean" then payload=v and "b1" or "b0"
        else payload="s"..v end
        ModRef:SetSharedVariable(prefix.."option/"..id,rev..":"..(entry.requiresRestart and "1" or "0")..payload)
    end
    ModRef:SetSharedVariable(prefix.."revision",rev)
end

-- An empty ID list subscribes to config invalidation for the entire mod.
function M.subscribe(ids,callback)
    local name=assert(source:match("([^/]+)/Scripts/[^/]+$"),"Install mod_changes.lua in the mod's Scripts folder")
    local prefix=channel(name)
    local seen=revision(prefix)
    local timer=LoopInGameThreadWithDelay(200,function()
        local current=revision(prefix)
        if current==seen then return end
        local previous=seen
        seen=current
        local changes={}
        for _,id in ipairs(ids) do
            local packet=ModRef:GetSharedVariable(prefix.."option/"..id)
            if packet then
                local seq,restart,kind,data=packet:match("^(%d+):([01])([nbs])(.*)$")
                if seq and tonumber(seq)>previous then
                    local v=data
                    if kind=="n" then v=tonumber(data) elseif kind=="b" then v=data=="1" end
                    changes[id]={value=v,requiresRestart=restart=="1"}
                end
            end
        end
        if #ids==0 or next(changes) then
            local ok,err=pcall(callback,changes)
            if not ok then print("["..name.."] settings callback: "..tostring(err).."\n") end
        end
    end)
    return function() if timer then CancelDelayedAction(timer);timer=nil end end
end
return M
