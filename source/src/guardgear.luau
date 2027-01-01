-- Optional equipment for a named hire. Only fit that hire's paid-for muzzle
-- on the matching issued gun. No changes to loadout presets or player items.
-- IDs: ACDevkit/Kerosene 1.0.2.1. Thanks to iLogically and dalthran for the
-- passenger equipment proposal and the weapon-object component approach.
local parts={
    [0x2E40179C]={bit=1,silencer=0x153ADEB3}, -- Girardi AZ1200
    [0x9B877501]={bit=2,silencer=0xE08CC7D5}, -- Vom Feuer VF5
    [0x298D4E30]={bit=4,silencer=0xF70AEB6B,stock=0x9BA8A4F5}, -- Duke 556
}
local function mask(n)
    return if type(n)=="number" and n>=0 and n<=7 and n%1==0 then n else 0
end
local function has(p,part)
    return part and bit32.btest(mask(p.silencers),part.bit) or false
end
local function fitted(p,part)
    return has(p,part) and bit32.btest(mask(p.silenced),part.bit)
end
local function component(call,obj,id)
    -- Single-element component list. Count, capacity, element width and value.
    local b=buffer.create(44)
    for _,off in ipairs({8,12}) do buffer.writeu32(b,off,1) end
    buffer.writeu32(b,16,4)
    buffer.writeu32(b,40,id)
    call("WEAPON::_ADD_WEAPON_OBJECT_COMPONENTS","h,buf->b",obj,b)
end
local function fit(a,call,part,obj)
    local function present(id)
        return call("WEAPON::_IS_WEAPON_MOD_ON_WEAPON_OBJECT","h,u32->b",obj,id)
    end
    local function remove(id)
        call("WEAPON::_REMOVE_WEAPON_OBJECT_COMPONENT","h,u32->b",obj,id)
        return present(id)==false
    end
    local before=present(part.silencer)
    -- The weapon reports loud here. Never remove a pre-existing part.
    if before==true then return false end
    if before~=false then return false end
    local stock=part.stock and present(part.stock)
    if part.stock and type(stock)~="boolean" then return false end
    if stock and not remove(part.stock) then
        if present(part.stock)~=true then component(call,obj,part.stock) end
        return false
    end
    component(call,obj,part.silencer)
    if present(part.silencer)==true
        and call("WEAPON::_IS_PED_CURRENT_WEAPON_SILENCED","h->b",a.h)==true then return true end
    -- Never leave a half-fitted gun. Undo only the part we tried to add.
    if present(part.silencer)~=false then remove(part.silencer) end
    if stock and present(part.stock)~=true then
        component(call,obj,part.stock)
        if present(part.stock)~=true then return false,"Factory muzzle could not be confirmed." end
    end
    return false
end
return function(M,S,C)
    function M.suppressorQuote(w,p)
        local current,site=M.find(w,p.uid)
        local item=M.upgrades.issued(w,M,p)
        local part=parts[item.hash]
        local selected=fitted(p,part)
        local cost=if not part or has(p,part) then 0 else 250
        local balance=w.families[C.player].funds
        local why=if current~=p or site~=0 or p.fallen or (S.guard and S.guard.active(p.uid)==p.uid)
            or (S.runs and S.runs.busy(w,p.uid)) then "Choose an off-duty reserve."
            elseif not part then "Select an AZ1200, VF5 or Duke 556 first."
            elseif cost>balance then "Not enough crew reserves." else nil
        local label=if selected then "Remove suppressor" elseif cost>0 then "Buy suppressor" else "Fit suppressor"
        return {price=cost,label=label,selected=selected,weapon=item.label,why=why,
            key=table.concat({p.uid,item.hash or 0,mask(p.silencers),mask(p.silenced),balance},",")}
    end
    function M.suppressor(w,p,key,save)
        local q=M.suppressorQuote(w,p)
        if q.why then return false,q.why end
        if key~=q.key then return false,"Kit or reserves changed. Review the price." end
        local part=parts[M.upgrades.issued(w,M,p).hash]
        local owned,installed=p.silencers,p.silenced
        local function change()
            p.silencers=bit32.bor(mask(owned),part.bit)
            p.silenced=bit32.bxor(bit32.band(mask(installed),mask(owned)),part.bit)
        end
        local function undo() p.silencers,p.silenced=owned,installed end
        if q.price~=0 then
            local ok,msg=M.upgrades.spend(w,S,C,nil,q.price,"Suppressor",save,change,undo)
            if not ok then return false,msg end
        else
            change()
            local ok,saved=pcall(save,true)
            if not ok or not saved then undo() return false,"Could not save. No change made." end
        end
        return true,if q.selected then "Suppressor stored." else "Suppressor ready for the next call."
    end
    function M.muffle(w,a,call,exists,dead,notify)
        local p=a.identity
        if a.borrowed or a.playerHarm or not p or not p.silenced or p.silenced==0 or a.needsAid or a.prone or a.missing
            or a.aidCheck or a.supply or w.t<(a.fitAt or 0) then return end
        a.fitAt=w.t+1
        if S.hostile and S.hostile(p.uid) then return end
        local hash=M.upgrades.issued(w,M,p).hash
        local part=parts[hash]
        if not fitted(p,part) or not exists(a.h) or dead(a.h)~=false or not a.model
            or call("PED::IS_PED_A_PLAYER","h->b",a.h)~=false then return end
        local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",a.h)
        if type(model)~="string" or model:upper()~=a.model:upper() then return end
        local buf=a.weaponRead or buffer.create(4)
        a.weaponRead=buf
        buffer.writeu32(buf,0,0)
        if call("WEAPON::GET_CURRENT_PED_WEAPON","h,buf,i32,b->b",a.h,buf,0,false)~=true
            or buffer.readu32(buf,0)~=hash then return end
        if call("WEAPON::_IS_PED_CURRENT_WEAPON_SILENCED","h->b",a.h)~=false then return end
        local obj=call("WEAPON::GET_CURRENT_PED_WEAPON_ENTITY_INDEX","h,i32->h",a.h,0)
        if not exists(obj) or obj==a.h or a.failedObject==obj then return end
        local ok,why=fit(a,call,part,obj)
        if not ok then
            a.failedObject=obj
            if not a.fitWarn then
                a.fitWarn=true
                notify("Bodyguard",why or "Suppressor unavailable on this weapon. It stays in their kit.")
            end
        end
    end
end
