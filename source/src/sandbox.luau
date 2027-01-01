-- Saved with this campaign. Never write global settings or native handles here.
local B={}
local rows={
    {"sbGod","Invincible guards","Your two active bodyguards ignore new damage. This does not revive a fallen hire or protect guards posted at a site."},
    {"sbAmmo","Unlimited guard ammo","Active bodyguards have unlimited ammunition and never reload. Resourceful guards keep their usual perk when you switch this off."},
    {"sbAim","Maximum guard accuracy","Set both bodyguards to 100 accuracy. They still need a clear shot and respect Hold fire."},
    {"sbWin","Crew wins turf wars","Your crew wins attacks and defenses when a turf war resolves, even off screen. Raid costs and actual casualties still count. Other gangs fight normally."},
    {"sbEmpty","Empty gang sites","Skip regular garrisons on fresh visits. Leave and return to see the change. Battles, active claims, contract actors and GTA bystanders are left alone."},
    {"sbClaim","Guaranteed takeovers","Eligible takeovers succeed when you leave. You still need to defeat the leader or clear a vacant post and finish any site objectives."},
    {"sbIncome","Double site income","Owned sites earn twice their usual gross income on future cycles. Contracts and pending payments stay unchanged."},
    {"sbWages","Waive crew wages","Skip wages on new pay cycles. Signing fees and amounts already due still apply."},
    {"sbTrust","Fast manager Trust","Managers gain Trust four times as fast on paid cycles. Home bonuses still apply. Trust stops at five."},
    {"sbHome","Move home anytime","Skip the 24-hour wait between home moves. Sites in combat or changing hands stay locked."},
    {"sbOptics","Instant identification","With names enabled, center a visible person in binoculars, a DSLR or a rifle scope to identify them immediately."},
    {false,"Reset sandbox","Switch off all sandbox assists for this campaign. Earned money, Trust, territory and other progress stay saved."},
}
B.count=#rows
function B.load(out,old)
    for _,row in ipairs(rows) do
        local k=row[1]
        if k and old[k]==true then out[k]=true end
    end
end
function B.view(v,w,ui)
    v.title="Sandbox"
    v.selected=ui.sandbox or ui.option
    v.settings={}
    v.sandbox=true
    v.nav="Setting" v.tabs=false v.back="Options"
    v.primary=if v.selected==B.count then "Reset" else "Toggle"
    v.optionError=ui.optionError
    if ui.sandbox then v.featureGroups={[1]="Bodyguards",[4]="Gang sites",[7]="Crew",[11]="Free roam"} end
    v.featureNote="Saved for this campaign. Turning assists off keeps your progress."
    local o=w.options
    for i,r in ipairs(rows) do
        v.settings[i]={r[2],if not r[1] then "Reset" elseif o[r[1]] then "On" else "Off",r[3]}
    end
end
function B.apply(ui,w,save)
    local row=rows[ui.sandbox or ui.option]
    if not row then return end
    local old=w.options
    local o=table.clone(old)
    if row[1] then
        o[row[1]]=if old[row[1]] then nil else true
    else
        for _,entry in ipairs(rows) do if entry[1] then o[entry[1]]=nil end end
    end
    w.options=o
    if not save() then w.options=old ui.optionError=true return false end
    return o.sbGod~=old.sbGod or o.sbAmmo~=old.sbAmmo or o.sbAim~=old.sbAim
end

-- A regular site is quiet only on a new visit. Never cancel work in progress.
function B.empty(w,i,scene)
    return w.options and w.options.sbEmpty and i and w.bases[i]
        and (not scene or scene.quiet or scene.i~=i)
        and not (w.war and w.war.site==i)
        and not (w.claim and w.claim.site==i)
        and not (w.job and w.job.active and w.job.site==i)
        and not w.bases[i].tasks
end
-- Apply deltas only. The director owns identity checks before entry and cleanup.
-- Restore native defaults on a valid dismissal, including a borrowed reserve.
function B.guard(a,o,call,baseAim)
    local h=a.h
    if o and o.sbGod then
        if a.sbDamage==nil then
            local allowed=call("ENTITY::GET_ENTITY_CAN_BE_DAMAGED","h->b",h)
            a.sbDamage=allowed~=false
            if a.sbDamage then call("ENTITY::SET_ENTITY_CAN_BE_DAMAGED","h,b->",h,false) end
        end
    elseif a.sbDamage~=nil then
        if a.sbDamage then call("ENTITY::SET_ENTITY_CAN_BE_DAMAGED","h,b->",h,true) end
        a.sbDamage=nil
    end
    local infinite=if o and o.sbAmmo and not a.ammoPerk then true else nil
    if a.sbRounds~=infinite then
        call("WEAPON::_SET_PED_INFINITE_AMMO_ALL","h,b->",h,infinite==true)
        call("WEAPON::_SET_PED_INFINITE_AMMO_CLIP","h,b->",h,infinite==true)
        a.sbRounds=infinite
    end
    if o and o.sbAim then
        if not a.sbAccuracy then
            local prior=call("PED::GET_PED_ACCURACY","h->i32",h)
            a.sbAccuracy=if type(prior)=="number" and prior>=0 and prior<=100 then prior else baseAim()
            call("PED::SET_PED_ACCURACY","h,i32->",h,100)
        end
    elseif a.sbAccuracy then
        call("PED::SET_PED_ACCURACY","h,i32->",h,a.sbAccuracy)
        a.sbAccuracy=nil
    end
end
return B
