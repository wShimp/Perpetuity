-- Perpetuity Extended RC20 by Bessv2: steps, compat and everyday help.
-- This never authors correspondence or advances the simulation.
local G={}
local losses={quiet="seen by the target or guards",clean="someone else was hurt",cold="wanted level gained",
    fast="over 90 seconds after contact",solo="bodyguard present",study="unseen observation incomplete",identify="target was not identified first"}
function G.summary(j,fee,wait)
    local note={}
    for _,key in ipairs(j.bonuses) do
        if not j.flags[key] or key=="study" and not j.scouted then
            table.insert(note,losses[key] or key)
        end
    end
    local reason=if #note>0 then "Lost bonus: "..table.concat(note," / ") else ""
    if wait then reason..=(if reason=="" then "" else ". ").."Clean exit pending." end
    return "$"..fee.." earned",if reason=="" then "Both bonuses earned." else reason
end
function G.open(vise,version)
    local events=vise.events
    local reset,isOpen=false,false
    local line,key,pending,expires,untilTime,job,inside,away
    local g={}
    if events and events.on then pcall(events.on,"vise.mods.restore_all",function() reset=true end) end
    if vise.exports and vise.exports.provide then
        pcall(vise.exports.provide,"perpetuity.status",function()return {version=version,menu_open=isOpen} end)
    end
    function g.restore()
        local value=reset reset=false return value
    end
    function g.menu(open)
        open=not not open
        if isOpen==open then return end
        isOpen=open
        if events and events.emit then pcall(events.emit,"perpetuity:menu",{open=open}) end
    end
    function g.clear()
        if line then pcall(vise.native.call,"VISE::_CLEAR_OBJECTIVE","u32->b",line) end
        line,key,pending,expires,untilTime=nil,nil,nil,nil,nil
    end
    function g.step(w,rt)
        local j=w.job
        if job~=j then job,inside,away=j,false,false end
        local h=j and j.hunt
        if not h or not rt.x or not rt.y then return end
        if not j.active then return "Read the waiting offer in Contracts." end
        local r=h.radius or 200
        if not h.found then
            inside=(rt.x-h.x)^2+(rt.y-h.y)^2<=(r+(if inside then 60 else 0))^2
            if not inside then return "Search the area near "..h.label.."." end
            return "Identify "..j.name..". Use optics or get a clear look up close."
        end
        away=(rt.x-(h.lastX or h.x))^2+(rt.y-(h.lastY or h.y))^2>(r+(if away then 60 else 135))^2
        if away then return "Return to "..j.name.."'s last known location." end
        if j.flags.study and not j.scouted and table.find(j.bonuses,"study") then
            return "Optional: watch "..j.name.." unseen for five seconds from 18 to 85 m."
        end
        local extra={}
        for _,k in ipairs(j.bonuses) do
            local name=({quiet="stay unseen",fast="finish within 90 seconds",clean="avoid other casualties",cold="avoid wanted stars",solo="go alone"})[k]
            if name and j.flags[k] then table.insert(extra,name) end
        end
        return "Target: "..j.name..(if #extra>0 then ". Bonus: "..table.concat(extra,", ") else ".")
    end
    function g.tick(w,rt,ui)
        if not w.options.guidance or ui.open or ui.talk or not w.job then g.clear() return end
        local nextLine=g.step(w,rt)
        if not nextLine then g.clear() return end
        if key~=nextLine or job~=g.previous then
            g.clear()
            key,pending,untilTime,g.previous=nextLine,w.t,w.t+30,job
        end
        if line and w.t>=expires then
            pcall(vise.native.call,"VISE::_CLEAR_OBJECTIVE","u32->b",line)
            line=nil
        end
        if not pending or w.t<pending or w.t>=untilTime then return end
        local data=buffer.create(#key+1)
        buffer.writestring(data,0,key)
        local ok,id=pcall(vise.native.call,"VISE::_SHOW_OBJECTIVE","buf,i32->u32",data,10000)
        if ok and type(id)=="number" and id>0 then line,expires,pending=id,w.t+10,nil
        else pending=w.t+2 end
    end
    function g.check(rt,storage,slot,gen)
        local rows={}
        local failures=0
        local function check(title,ok,why)
            if not ok then failures+=1 end
            table.insert(rows,title..": "..(if ok then "OK" else why))
        end
        local api=vise.gameui
        local ok,n=pcall(api and api.save_get,"InPerpetuitySlot")
        check("Story "..tostring(slot),ok and n==gen and gen>0,"reload save")
        check("Storage",storage and not storage.deferred and not storage.failure and not rt.noSave,"check disk and vise.log")
        if storage and storage.budget then
            local b=storage.budget
            table.insert(rows,b.summary())
            if b.rolling or b.used>=983040 then
                table.insert(rows,"Check vise.ini [luau] max_storage_bytes = 1048576")
            end
        end
        check("Controller",vise.input and vise.input.pad_axis,"keyboard only")
        local bank=true
        for _,k in ipairs({"_BANK_ROOM","_GET_BANK_BALANCE","_BANK_CREDIT"}) do
            local found,id=pcall(vise.native.resolve,"VISE::"..k)
            if not found or not id or id=="" then bank=false end
        end
        check("BuckMe",bank or rt.bankReady,"credits will queue")
        check("Menu",not rt.drawFault,"reopen after reset")
        table.insert(rows,string.format("Longest update %.1f ms",rt.worstTick or 0))
        return if failures==0 then "Ready" else failures.." to check",table.concat(rows,"   /   ")
    end
    return g
end
return G
