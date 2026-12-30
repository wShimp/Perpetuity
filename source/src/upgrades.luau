-- Manual crew development. These three optional, bounded integers live in
-- the campaign, never on an actor, site, or Story slot's BuckMe ledger.
local U={}
local tracks={
    {key="crewGear",label="Equipment",base="Street",
        {name="Security",price=10000,arm=2,protection=8},
        {name="FIB",price=45000,arm=3,protection=16},
        {name="SWAT",price=145000,arm=4,protection=24},
        {name="Military",price=500000,arm=4,protection=32}},
    {key="crewAim",label="Training",base="Untrained",
        {name="Range drills",price=5000,accuracy=60},
        {name="Marksmen",price=25000,accuracy=75},
        {name="Sharpshooters",price=100000,accuracy=90}},
    {key="crewSlots",label="Recruiting",base="12 hires",
        {name="20 hires",price=15000,slots=20},
        {name="30 hires",price=60000,slots=30},
        {name="40 hires",price=200000,slots=40}},
}
function U.valid(w)
    for _,t in ipairs(tracks) do
        local i=w[t.key]
        if i~=nil and (type(i)~="number" or i%1~=0 or i<0 or i>#t) then return false end
    end
    return true
end
function U.capacity(w)
    local tier=tracks[3][w and w.crewSlots]
    return if tier then tier.slots else 12
end
function U.aim(w,prior)
    local tier=tracks[2][w and w.crewAim]
    return if tier then math.max(prior,tier.accuracy) else prior
end
function U.damage(w)
    local tier=tracks[1][w and w.crewGear]
    return if tier then (100-tier.protection)/100 else 1
end
function U.power(w)
    -- One point per combat upgrade, only in an unresolved remote raid.
    return (w.crewGear or 0)+(w.crewAim or 0)
end
function U.issued(w,M,p)
    -- Personal weapons remain owned and take precedence over the common issue.
    local arm=p and p.arm
    if arm and M.arms[arm] and M.arms[arm].hash and M.cost(p,arm)==0 then return M.arms[arm] end
    local tier=tracks[1][w and w.crewGear]
    return M.arms[if tier then tier.arm else 1]
end
function U.included(w,index)
    local tier=tracks[1][w and w.crewGear]
    return tier and tier.arm==index
end
function U.lock(w,rt)
    if rt and (rt.noSave or rt.blocked) then return "Wait until the campaign can save." end
    if w.transfer or rt and rt.awaiting then return "Wait for the current BuckMe payment to clear." end
end
function U.spend(w,S,C,rt,price,reason,save,apply,undo)
    local why=U.lock(w,rt)
    if why then return false,why end
    local f=w.families[C.player]
    if type(price)~="number" or price%1~=0 or price<=0 then return false,"Check the price again." end
    if f.funds<price then return false,"Add to reserves in Funds first." end
    local balance,change,last=f.funds,f.change,f.reason
    S.bank.post(f,-price,reason)
    local function commit()
        if balance-f.funds~=price then return false end
        apply()
        return save(true)
    end
    local ok,saved=pcall(commit)
    if ok and saved then return true,"Purchased." end
    f.funds,f.change,f.reason=balance,change,last
    undo()
    return false,"Could not save. Nothing spent."
end
function U.quote(w,C,n)
    local track=tracks[n]
    if not track then return end
    local level=w[track.key] or 0
    local now,nextTier=track[level],track[level+1]
    return {n=n,level=level,balance=w.families[C.player].funds,track=track,
        current=if now then now.name else track.base,item=nextTier}
end
function U.purchase(w,S,C,rt,q,save)
    local fresh=q and U.quote(w,C,q.n)
    if not fresh or not fresh.item or q.level~=fresh.level or q.balance~=fresh.balance or q.item~=fresh.item then
        return false,"Level or reserves changed. Review it again."
    end
    local k=fresh.track.key
    local old=w[k]
    local ok,msg=U.spend(w,S,C,rt,fresh.item.price,fresh.track.label,save,
        function() w[k]=fresh.level+1 end,function() w[k]=old end)
    if not ok then return false,msg end
    return true,if q.n==3 then "Crew capacity increased to "..fresh.item.name.."." else fresh.item.name.." ready for the next deployment."
end

-- Only the director's own combat-ready humans. Local residents, story actors,
-- idle posts, dogs and recycled handles keep their native gear and behavior.
-- The standard loadout already exists. Leave it intact on any grant failure.
function U.field(w,C,M,s,a,me,call)
    if not (w.crewGear or w.crewAim) or a.issued or not a.equipped or a.owner~=C.player
        or a.resident or a.dog or a.down or a.unknown or a.h==me or a.prone or a.lastState=="Wounded"
        or s.roster[a.h]~=a or not a.postModel or a.postModel==""
        or not (a.role=="head" or a.role=="officer" or a.role=="guard" or a.role=="raider") then return end
    local b=w.bases[s.i]
    if not b or s.uid~=b.head.uid or (if a.role=="raider" then s.battle~=C.player else b.owner~=C.player) then return end
    local h=a.h
    local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    if type(model)~="string" or model:upper()~=a.postModel then
        a.issued=true a.issue=nil a.issueUntil=nil
        return
    end
    if not a.issue then
        a.issued=true
        if call("PED::IS_PED_A_PLAYER","h->b",h)~=false
            or call("PED::IS_PED_HUMAN","h->b",h)~=true
            or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false then return end
        if w.crewAim then
            local old=call("PED::GET_PED_ACCURACY","h->i32",h)
            if type(old)=="number" and U.aim(w,old)>old then call("PED::SET_PED_ACCURACY","h,i32->",h,U.aim(w,old)) end
        end
        if not w.crewGear then return end
        call("PED::_SET_TOTAL_PED_DAMAGE_MODIFIER","h,f32->",h,U.damage(w))
        local item=U.issued(w,M,a.identity)
        if not item.hash then return end
        local accepted=call("VISE::_GIVE_ITEM_TO_PED","h,u32,i32,i32->i32",h,item.hash,1,2)
        if accepted~=1 and accepted~=true then return end
        a.issue=item a.issueUntil=w.t+4 a.issued=nil
    end
    local item=a.issue
    if call("WEAPON::HAS_PED_GOT_WEAPON","h,u32,i32,b->b",h,item.hash,0,false)==true then
        call("WEAPON::SET_CURRENT_PED_WEAPON","h,u32,b,i32,b,b,i32->",h,item.hash,true,0,false,false,0)
        local ammo=call("WEAPON::GET_PED_AMMO_TYPE_FROM_WEAPON","h,u32->u32",h,item.hash)
        if not ammo or ammo==0 then ammo=call("WEAPON::_GET_DEFAULT_AMMO_TYPE_FOR_WEAPON","u32->u32",item.hash) end
        if type(ammo)=="number" and ammo>0 then
            call("WEAPON::SET_PED_AMMO_BY_TYPE","h,u32,i32,u32->",h,ammo,item.rounds,0xE5191663)
        end
    elseif w.t<a.issueUntil then return end
    a.issued=true a.issue=nil a.issueUntil=nil
end
return U
