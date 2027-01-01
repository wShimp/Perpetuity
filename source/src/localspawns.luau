local duty=(Extended and Extended.duty) or require("./duty")
-- Ownership outside a hideout follows authored placements. A model match
-- alone never identifies a site. Do no engine work in the spawn callback.
local relation={Kingfishers=0x0072A73D,S4S=0x35ABD691,Guardia=0x2B2C5C38,
    M7=0x618CAA60,Polilla=0x6548CAB1,PTT=0x701A77A4,FinalChapter=0x8C74960F,Kolt=0xCC7D7358}
local function locate(id,x,y,z)
    local list=Anchors[id]
    if not list then return end
    local best,score=nil,12.5^2
    x*=10 y*=10 z*=10
    for k=1,#list,4 do
        local dx,dy,dz=x-list[k+1],y-list[k+2],z-list[k+3]
        local d=dx*dx+dy*dy+dz*dz
        if d<score and math.abs(dz)<=9 then best,score=list[k],d end
    end
    return best
end
local function localSpawns(C,loaded,call,exists,dead,pos,closest,norm,log)
    local missionKey,modelKey="ENTITY::IS_ENTITY_A_MISSION_ENTITY","ENTITY::GET_ENTITY_MODEL"
    local L={locate=locate}
    local pending,assigned,reported={},{},{}
    local cleanup,n=0,0
    local exterior,shift,nextCheck={},0,0
    -- Unique script-owned hash JOAAT32("in_perpetuity_crew"). Only edit
    -- relationships with our own group, never the player's rival list.
    local crewId=0x4FC29B0A
    local active,tried=false,false
    local links={}
    local refresh,protagonist=0,nil
    local function valid(id)
        return type(id)=="number" and id~=0 and id~=0x252FF97D
    end
    local function between(value,id)
        call("PED::SET_RELATIONSHIP_BETWEEN_GROUPS","i32,u32,u32->",value,crewId,id)
        if id~=crewId then call("PED::SET_RELATIONSHIP_BETWEEN_GROUPS","i32,u32,u32->",value,id,crewId) end
    end
    -- The first resident can arrive before any rival groups have streamed in.
    -- Check periodically, publishing each relationship once per registration.
    -- Never change the relationship between two groups owned by GTA.
    local function sync(player)
        if links[player]~=1 then between(1,player) links[player]=1 end
        local rivals,added=0,0
        local function rival(id)
            if links[id]==1 then return end
            local ready=call("PED::_IS_REGISTERED_RELATIONSHIP_GROUP","u32->b",id)
            if ready==false then links[id]=nil
            elseif ready==true then
                rivals+=1
                if not links[id] then
                    between(5,id) links[id]=5 added+=1
                end
            end
        end
        for _,id in pairs(relation) do rival(id) end
        rival(0x471C5F65) rival(0x7BA5D029)
        return rivals,added
    end
    local function crew(me)
        if active then return crewId end
        local player=call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",me)
        if not valid(player) then return end
        if tried then return player end
        tried=true
        local out=buffer.create(4)
        if call("PED::_IS_REGISTERED_RELATIONSHIP_GROUP","u32->b",crewId)==true
            or call("PED::ADD_RELATIONSHIP_GROUP","u32,buf->b",crewId,out)~=true then
            log("Crew using player affinity. Separate group unavailable.")
            return player
        end
        active=true
        between(1,crewId)
        local rivals=sync(player)
        protagonist=me
        log("Crew affinity active / friendly to player / "..rivals.." rival groups")
        return crewId
    end
    -- Spawn-hook helpers use only the mod's cached streaming state. A missing
    -- guard model can use another member of the right family, never a second
    -- copy of the boss. Keep civilian returnees out of the replacement pool.
    -- Keep the selection stable on repeated streaming requests at one
    -- post. Roll each new post independently, then rotate the compatible
    -- outfits. A cold pool can still fall back to any loaded sentry.
    local wardrobe,turn={},0
    function L.appearance(owner,slot,x,y)
        local group=C.groups[owner]
        local models=group and group.models
        if not models then return end
        local selected=slot~=1 and C.pickWoman(owner,math.floor(x*10)*65537+math.floor(y*10))
        if owner==C.player and group.outfits then
            local match=group.outfits[if selected then 2 else 1]
            if loaded[match] then return match end
        end
        if owner==C.player and slot~=1 and #models>2 then
            local count=#models-1
            for _,p in ipairs(wardrobe) do
                if p.x==x and p.y==y and loaded[p.id] then return p.id end
            end
            local wantWoman=selected~=nil
            local choice,oldest,matched
            for k=0,count-1 do
                local id=models[2+(turn+k)%count]
                if not loaded[id] then continue end
                local matches=(C.womanModel(id)~=nil)==wantWoman
                if matched and not matches then continue end
                local last=0
                for j,p in ipairs(wardrobe) do if p.id==id then last=j end end
                if not choice or (matches and not matched) or last<oldest then
                    choice,oldest,matched=id,last,matches
                end
            end
            if choice then
                turn=(turn+1)%count
                if #wardrobe>=48 then table.remove(wardrobe,1) end
                table.insert(wardrobe,{x=x,y=y,id=choice})
                return choice
            end
            return nil
        end
        if selected and loaded[selected] then return selected end
        if loaded[models[slot]] then return models[slot] end
        local count=#models-1
        if count<1 then return end
        local first=math.floor(math.abs(x*7+y*11))%count
        for k=0,count-1 do
            local id=models[2+(first+k)%count]
            if loaded[id] then return id end
        end
    end
    local function authored(source,i,id,x,y,z,radius,floor)
        local layout,p=source[i],C.sites[i]
        local v=layout and layout[id]
        if not v or not p or p.retired or not z then return false end
        local nearest
        for k=1,#v,3 do
            local dx,dy,dz=x-p.x-v[k]/10,y-p.y-v[k+1]/10,z-p.z-v[k+2]/10
            local d=dx*dx+dy*dy+dz*dz
            if math.abs(dz)<=floor and d<=radius*radius and (not nearest or d<nearest) then nearest=d end
        end
        return nearest~=nil,nearest
    end
    function L.authored(i,id,x,y,z)
        return authored(Residents,i,id,x,y,z,4,1.25)
    end
    function L.swap(w,q,site,spec)
        local b=w.bases[site]
        if not b or C.sites[site].owner~=spec.owner or b.owner==spec.owner then return end
        if b.vacantUntil then return "block" end
        if w.war and w.war.site==site and w.war.attacker==spec.owner then return end
        if L.independent and b.owner==C.player then return "block" end
        local id=L.appearance(b.owner,spec.slot,q.x,q.y)
        -- The freeroam hideout script can retain its original actor even
        -- after the population hook asked to block or replace a model.
        local original=q.original_model or q.model
        local source=if original then norm(original) else nil
        if #pending<32 and (id or (b.owner==C.player and source)) then
            table.insert(pending,{x=q.x,y=q.y,z=q.z,model=if id then norm(id) else source,original=source,
                site=site,owner=b.owner,untilTime=w.t+(if b.owner==C.player then 3.5 else 1.5)})
        end
        return id or "block"
    end
    local function same(h,row)
        return exists(h) and norm(call(modelKey,"h->u64",h))==row.model
    end
    -- REL_GUARD and CRIMINAL are shared. Match only individual Independent
    -- residents. Neither belongs in crew()'s global rivalry table.
    local function postGroup(owner)
        return if owner=="Independent" then 0xB85C6736 else relation[owner]
    end
    local function belongs(id,owner)
        return valid(id) and (id==postGroup(owner) or (owner=="Independent" and id==0xB94FC338)
            or (owner=="PTT" and (id==0x471C5F65 or id==0x7BA5D029)))
    end
    local current="PED::GET_PED_RELATIONSHIP_GROUP_HASH"
    local setGroup="PED::SET_PED_RELATIONSHIP_GROUP_HASH"
    local default="PED::GET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH"
    local setDefault="PED::SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH"
    -- Authored guards can already exist before a spawn hook sees the site.
    -- Preserve their handles, task scripts and weapons. Borrow the clothes
    -- of a real current-owner guard, keeping a loaded copy of the original
    -- for immediate restoration on unload, transfer or mission start.
    local wear,nextDress={},0
    local fitting
    local function release(copy)
        if copy then call("MISC::_RELEASE_OUTFIT_COLLECTION","i32->",copy.id) end
    end
    local function copyLook(h)
        local id=call("MISC::_REQUEST_OUTFIT_COLLECTION","->i32")
        if type(id)~="number" or id<=0 then return end
        local copy={id=id}
        if call("MISC::_COPY_PED_OUTFIT_TO_COLLECTION","h,i32->b",h,id)==true and
            call("VISE::_LOAD_OUTFIT_COLLECTION","i32->b",id)==true then return copy end
        release(copy)
    end
    local function ready(copy)
        local req=copy.req or call("MISC::_GET_APPEARANCE_OF_OUTFIT_COLLECTION","i32->h",copy.id)
        if type(req)~="string" or #req~=16 or req==string.rep("\0",16) then return false end
        copy.req=req
        return call("MISC::_HAS_OUTFIT_REQUEST_LOADED","h->b",req)==true
    end
    local function apply(h,copy)
        return call("INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED","h,h,b->b",h,copy.req,false)==true
    end
    local function undo(row)
        local copy=row.uniform
        if not copy then return end
        if same(row.h,row) and dead(row.h)==false and ready(copy) then apply(row.h,copy) end
        release(copy)
        row.uniform=nil
    end
    local function cancelFit()
        if not fitting then return end
        release(fitting.original) release(fitting.new)
        fitting=nil
    end
    function L.endDress()
        cancelFit()
        for _,row in ipairs(wear) do undo(row) end
        table.clear(wear) nextDress=0
    end
    local function eligible(a,s,rt)
        local h=a.h
        return a.transferred and a.oldPost and a.staff and a.owner==s.owner and a.group
            and not (a.identity and (a.identity.recruited or a.identity.tier))
            and not a.down and not a.prone and not a.uniform and h~=rt.me and h~=rt.focus
            and not duty.byHandle(rt,h) and s.roster[h]==a and same(h,a) and dead(h)==false
            and call(current,"h->u32",h)==a.group and call("PED::IS_PED_HUMAN","h->b",h)==true
            and call("PED::IS_PED_A_PLAYER","h->b",h)==false and call("PED::_IS_PED_A_COP","h->b",h)==false
            and (not s.named or not s.named(h))
    end
    local function dress(w,rt)
        if w.t<nextDress then return end
        local s=rt.scene
        nextDress=w.t+.5
        if not s or not s.oldPosts or s.handoff or s.alert or s.battle or w.claim
            or w.bases[s.i].owner~=s.owner or (rt.x-s.center.x)^2+(rt.y-s.center.y)^2>170^2 then
            cancelFit() return
        end
        if fitting then
            local a=fitting.row
            if fitting.scene~=s or fitting.expires<w.t then cancelFit() return end
            if not ready(fitting.original) or not ready(fitting.new) then nextDress=w.t+.1 return end
            if eligible(a,s,rt) and apply(a.h,fitting.new) then
                a.uniform=fitting.original fitting.original=nil
                a.dressedAs=fitting.model
                table.insert(wear,a)
                if #wear==1 then log("Owner outfit applied / "..s.center.label.." / "..s.owner) end
            end
            cancelFit()
            return
        end
        -- The number of outstanding collections is bounded even in a crowd.
        if #wear>=12 then return end
        local waiting=false
        for _,a in ipairs(s.oldPosts) do
            if not a.uniform and not a.down and (a.fitAttempts or 0)<2 then waiting=true break end
        end
        if not waiting then return end
        local donor,gender,donorModel
        local models=C.groups[s.owner].outfits or C.groups[s.owner].models
        local borrowed={}
        if s.owner==C.player and not C.groups[s.owner].outfits then
            for _,a in ipairs(wear) do
                if a.dressedAs then borrowed[a.dressedAs]=true end
            end
        end
        local function consider(h)
            if h==rt.me or not exists(h) then return end
            local id=norm(call(modelKey,"h->u64",h))
            if borrowed[id] then return end
            for _,m in ipairs(models) do
                if id==norm(m) and dead(h)==false and call("PED::IS_PED_HUMAN","h->b",h)==true then
                    donor=h donorModel=id gender=call("PED::IS_PED_MALE","h->b",donor)
                    break
                end
            end
        end
        for _,a in ipairs(rt.actors) do
            if a.owner~=s.owner or a.down or a.oldPost or a.role=="raider" then continue end
            consider(a.h)
            if donor then break end
        end
        -- A newly captured rival site may lack a boss for several days.
        -- Its verified exterior sentry is another owner-specific reference.
        if not donor then
            for h,a in pairs(assigned) do
                if a.site==s.i and a.owner==s.owner and a.group and same(h,a)
                    and call(missionKey,"h->b",h)==false then
                    consider(h)
                    if donor then break end
                end
            end
        end
        if not donor or type(gender)~="boolean" then nextDress=w.t+1 return end
        for _,a in ipairs(s.oldPosts) do
            if (a.fitAttempts or 0)>=2 or not eligible(a,s,rt)
                or call("PED::IS_PED_MALE","h->b",a.h)~=gender then continue end
            a.fitAttempts=(a.fitAttempts or 0)+1
            local original=copyLook(a.h)
            if not original then return end
            local new=copyLook(donor)
            if not new then release(original) return end
            fitting={original=original,new=new,row=a,scene=s,expires=w.t+5,model=donorModel}
            nextDress=w.t+.1
            return
        end
        nextDress=w.t+2
    end
    -- Inherited posts can restart their trespass reaction even with no
    -- combat target. During an owned-site raid keep ambient reactions out
    -- of the way of explicit combat orders, including between waves.
    local eventBlock="PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS"
    local function atRest(a)
        if call("PED::_GET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h->b",a.h)==false then
            call(eventBlock,"h,b->",a.h,true)
            a.postBlock=true
        end
    end
    local function unblock(a)
        if a.postBlock then
            call(eventBlock,"h,b->",a.h,false)
            a.postBlock=nil
        end
    end
    function L.ready(a)
        if (not a.station or a.dog) and not a.raidOrders and a.postBlock and same(a.h,a) then unblock(a) end
    end
    -- PCF_CanAttackFriendly is independent of the relationship group.
    local function protectFriends(a)
        if not a.homePost and not a.station then return end
        local enabled=call("PED::GET_PED_CONFIG_FLAG","h,i32->b",a.h,33)
        if a.attackFriends==nil then a.attackFriends=enabled end
        if enabled==true then call("PED::SET_PED_CONFIG_FLAG","h,i32,b->",a.h,33,false) end
    end
    local function restore(h,row)
        undo(row)
        if not same(h,row) then return end
        unblock(row)
        row.raidOrders=nil
        if row.attackFriends==true then call("PED::SET_PED_CONFIG_FLAG","h,i32,b->",h,33,true) end
        row.attackFriends=nil
        if not (row.prior or row.baseGroup) then return end
        local own=call(current,"h->u32",h)==row.group
        if row.baseGroup and call(default,"h->u32",h)==row.group then
            call(setDefault,"h,u32->",h,row.baseGroup)
        end
        if own and row.prior then
            call(setGroup,"h,u32->",h,row.prior)
        end
    end
    L.restore=restore
    -- Separate from roaming crew. This group has no faction-wide enemies.
    -- Only its outgoing relationship changes. Don't edit PLAYER or other factions.
    local postId=0x7E003FD0 -- joaat("in_perpetuity_station")
    local started,owned,linked,checkAt=false,false,nil,0
    function L.prepare(rt,t)
        if not rt.asyncCandidates or not rt.me or (rt.me==linked and t<checkAt) then return end
        checkAt=t+5
        local player=call(current,"h->u32",rt.me)
        if not valid(player) or player==postId then return end
        if not started then
            started=true
            local out=buffer.create(8)
            local registered="PED::_IS_REGISTERED_RELATIONSHIP_GROUP"
            if call(registered,"u32->b",postId)==false
                and call("PED::ADD_RELATIONSHIP_GROUP","u32,buf->b",postId,out)==true then
                owned=buffer.readu32(out,0)==postId or call(registered,"u32->b",postId)==true
                if owned then call("PED::SET_RELATIONSHIP_BETWEEN_GROUPS","i32,u32,u32->",1,postId,postId) end
            end
            log(if owned then "Private site group ready" else "Private group unavailable / independent staff only")
        end
        if owned and (linked~=rt.me or L.playerGroup~=player) then
            call("PED::SET_RELATIONSHIP_BETWEEN_GROUPS","i32,u32,u32->",1,postId,player)
        end
        linked=rt.me L.playerGroup=player
        if rt.staffCandidates then return end
        L.independent=true rt.independent=true
        -- A director asks once before queueing, then again at each poll.
        -- Refuse ambiguous matches, stale actors and a missing initial census.
        rt.staffCandidates=function(model,animal)
            local before,invalid,new=nil,false,nil
            return function(x,y,z,r)
                if invalid then return {} end
                local rows=rt.candidates(x,y,z,r+1)
                -- An invisible queued ped may enter the nearest-ped search
                -- one tick before joining the population index. Sample both
                -- before as well as after, never adopt an existing pedestrian.
                if rows then
                    local nearest=closest(x,y,z,r,true)
                    if nearest and not table.find(rows,nearest) then table.insert(rows,nearest) end
                end
                if not before then
                    if not rows then invalid=true return {} end
                    before={}
                    for _,h in ipairs(rows) do before[h]=true end
                    return rows
                end
                local found
                for _,h in ipairs(rows or {}) do
                    if before[h] or h==rt.me or duty.byHandle(rt,h)
                        or (rt.scene and (rt.scene.roster[h] or (rt.scene.hold and rt.scene.hold[h]))) or (rt.outside and rt.outside[h])
                        or not exists(h) or dead(h)~=false
                        or norm(call(modelKey,"h->u64",h))~=norm(model) then continue end
                    local u,v,k=pos(h)
                    if not k or (x-u)^2+(y-v)^2+(z-k)^2>r*r then continue end
                    if new and new~=h then invalid=true return {} end
                    new=h
                    local mission=call(missionKey,"h->b",h)
                    local player=call("PED::IS_PED_A_PLAYER","h->b",h)
                    local cop=if animal then false else call("PED::_IS_PED_A_COP","h->b",h)
                    if mission==true or player==true or cop==true or (rt.namedResident and rt.namedResident(h,if animal then norm(model) else nil))
                        or (animal and rt.scene and rt.scene.dogs and rt.scene.dogs[h]) then
                        invalid=true return {}
                    end
                    -- Unavailable reads during streaming are neither proof of
                    -- eligibility nor a permanent veto on the same handle.
                    if mission~=false or player~=false or cop~=false or call("PED::IS_PED_HUMAN","h->b",h)~=(not animal) then continue end
                    found=h
                end
                return if found then {found} else {}
            end
        end
    end
    function L.post(q,i,original)
        return authored(Residents,i,original,q.x,q.y,q.z,.75,.75)
    end
    local function isolate(a,me,verified)
        local h=a.h
        if h==me or (not verified and (not same(h,a) or dead(h)~=false)) then return false end
        local id=if owned then postId else L.playerGroup
        if not valid(id) or id==0 then return false end
        local previous=call(current,"h->u32",h)
        if not valid(previous) then return false end
        if not a.prior and previous~=id then a.prior=previous end
        local base=call(default,"h->u32",h)
        if valid(base) and base~=id then
            a.baseGroup=a.baseGroup or base
            call(setDefault,"h,u32->",h,id)
        end
        if previous~=id then call(setGroup,"h,u32->",h,id) end
        a.group=id
        protectFriends(a)
        if call("PED::_GET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h->b",h)~=true then
            call(eventBlock,"h,b->",h,true) a.postBlock=true
        end
        return id
    end
    -- Authored staff are members for this visit, separate from hires and
    -- the director's combat roster. Leave their tasks and outfits alone.
    function L.standby(s,h,me)
        if not s.hold then s.hold={} end
        if s.hold[h] or (s.heldCount or 0)>=32 then return end
        local row={h=h,model=norm(call(modelKey,"h->u64",h)),homePost=true,
            owner=C.player,site=s.i,staff=true,resident=true,station=true,role="guard"}
        if row.model=="" then return end
        s.hold[h]=row
        s.heldCount=(s.heldCount or 0)+1
        isolate(row,me)
        return row
    end
    -- A compound can override affinity with a scripted order against a
    -- traveling companion. Verify that the party still owns the handle.
    local function friendlyAim(h,me,body,peer)
        local key="PED::_IS_PED_TARGETTING_ENTITY"
        if call(key,"h,h,b->b",h,me,false)==true then return me end
        for i=1,2 do
            local ally=if i==1 then body else peer
            if ally and ally.owner==C.player and ally.identity and ally.h~=h and not ally.down and not ally.killed
                and ally.model and ally.model~="" and exists(ally.h) and call(key,"h,h,b->b",h,ally.h,false)==true
                and same(ally.h,ally) and dead(ally.h)==false then return ally.h end
        end
    end
    function L.guardCount(w,rt)
        local s=rt.scene
        if not s or not rt.deployment then return 0,0,0 end
        local normal,target=rt.deployment.staffing(s,w)
        local active=0
        for _,a in ipairs(rt.actors) do
            if a.owner==C.player and a.role=="guard" and s.roster[a.h]==a and not a.resident
                and not (a.down or a.prone or a.killed or a.unknown) then active+=1 end
        end
        return normal,active,target
    end
    function L.checkPost(s,a,me,t,body,peer)
        local h=a.h
        if t<(a.checkAt or 0) then return end
        a.checkAt=t+.4
        local match=same(h,a)
        local killed=match and dead(h)
        if not match or killed or s.roster[h] or s.owner~=C.player or s.handoff then
            if match then restore(h,a) end
            s.hold[h]=nil s.heldCount-=1
            return
        end
        if killed~=false then return end
        -- A compound script can reset affinity while its cast stays loaded.
        -- Remove only an explicit friendly target, never clear tasks.
        isolate(a,me,true)
        local target=friendlyAim(h,me,body,peer)
        if target then call("PED::_REMOVE_TARGET","h,h->",h,target) end
        return true
    end
    function L.allow(a,me,scene,target)
        if not a.station then return true end
        if not scene or scene.i~=a.site or a.dog or a.resident or a.down or a.prone or a.killed
            or scene.roster[a.h]~=a or (scene.hold and scene.hold[target]) then return false end
        if not exists(target) or dead(target)~=false or call("PED::IS_PED_A_PLAYER","h->b",target)~=false then return false end
        local enemy=scene.roster[target]
        if a.role=="raider" then
            if scene.battle~=C.player or scene.owner==C.player or not enemy or enemy.owner~=scene.owner
                or enemy.role=="raider" then return false end
        elseif scene.owner~=C.player or (enemy and (enemy.owner~=scene.battle or enemy.role~="raider")) then return false end
        if enemy and (enemy.down or enemy.prone or enemy.killed
            or (enemy.raidModel and norm(call(modelKey,"h->u64",target))~=norm(enemy.raidModel))) then return false end
        -- Only a decision to fire needs a second readback after repair.
        local id=isolate(a,me)
        local ok=id and call(current,"h->u32",a.h)==id and (not owned
            or call("PED::GET_RELATIONSHIP_BETWEEN_PEDS","h,h->i32",a.h,me)==1)
        if not ok and not a.reportedHold then
            a.reportedHold=true
            log("Station holding fire / "..scene.center.label.." / relationship not confirmed")
        end
        return ok
    end
    -- Use the bodyguard's relationship pair without joining the traveling party.
    -- Save the actual site defaults even if one already matches the player.
    local function recognizePlayer(a,me)
        if not a.homePost or a.station then return end
        local id=call(current,"h->u32",me)
        if valid(id) and id~=crewId then
            a.group=id
        end
    end
    function L.affinity(a,h,me,site,managed,recruit)
        a.site=site
        if L.independent and (a.homePost or (managed and a.owner==C.player and a.role=="raider")) then
            a.station=true
            if a.dog then a.origin=C.sites[site].owner end
            a.model=norm(call(modelKey,"h->u64",h))
            isolate(a,me)
            return
        end
        local prior=call(current,"h->u32",h)
        if not managed and call(missionKey,"h->b",h)~=false then return end
        -- A confirmed post can stream in a frame before its group is set.
        -- Keep the model as a guard against handle reuse during that window.
        if managed and (a.transferred or a.owner==C.player) and not a.model then
            a.model=norm(call(modelKey,"h->u64",h))
        end
        if not valid(prior) then return end
        local group
        if a.owner==C.player then
            group=crew(me)
        elseif recruit or belongs(prior,C.sites[site].owner) then
            group=postGroup(a.owner)
        end
        if not valid(group) or (group==prior and a.owner~=C.player and not a.transferred) then return end
        local model=norm(a.model or call(modelKey,"h->u64",h))
        if model=="" then return end
        a.model=model a.prior=if prior~=group or a.homePost then prior else nil a.group=group
        recognizePlayer(a,me)
        protectFriends(a)
        if a.transferred or a.owner==C.player then
            a.origin=C.sites[site].owner
            local old=call(default,"h->u32",h)
            if valid(old) then
                if old~=a.group or a.homePost then a.baseGroup=old end
                if old~=a.group then call(setDefault,"h,u32->",h,a.group) end
            end
        end
        call(setGroup,"h,u32->",h,a.group)
    end
    -- A hideout can run its warning reaction (and the dog's bark task)
    -- before assigning a combat target. Clear only this actor's reaction,
    -- not their hearing, combat ability or perception of other factions.
    local emptyTarget=string.rep("\0",16)
    -- VISE 1.0.2.1, PLAY_PED_AMBIENT_SPEECH_NATIVE. Use the script's
    -- 0x48-byte request with no forced priority, speaker or line number.
    -- The game supplies a variation in this ped's own voice and may decline.
    local function greeting(h,me,friendly)
        local req=buffer.create(0x48)
        buffer.writeu32(req,0x10,if friendly then 0x9123729A else 0x9C023ECA)
        buffer.writei32(req,0x18,-1)
        buffer.writeu32(req,0x1C,0xA7D938A5)
        buffer.writeu32(req,0x24,4)
        buffer.writeu32(req,0x28,2)
        buffer.writestring(req,0x2C,me,16)
        buffer.writeu32(req,0x40,2)
        buffer.writeu32(req,0x44,0x00010101)
        return call("AUDIO::PLAY_PED_AMBIENT_SPEECH_NATIVE","h,buf->b",h,req)
    end
    local function atEase(h)
        return call("PED::IS_PED_IN_COMBAT","h,h->b",h,emptyTarget)==false
            and call("PED::IS_PED_SHOOTING","h->b",h)==false
            and call("PED::IS_PED_IN_MELEE_COMBAT","h->b",h)==false
            and call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",h,true,false,false)==false
            and call("PED::IS_PED_INCAPACITATED","h->b",h)==false
            and call("PED::IS_PED_RAGDOLL","h->b",h)==false
            and call("AUDIO::IS_ANY_SPEECH_PLAYING","h->b",h)==false
    end
    -- One nearby speaker per arrival. Throttle the whole party together,
    -- including failed requests, without advancing the campaign's RNG.
    local welcomeAt,turn,visits=0,0,{}
    function L.welcome(w,rt)
        local t,s,me=w.t,rt.scene,rt.me
        if t<welcomeAt or not rt.ready or rt.blocked or rt.stopped or not me or not rt.z or rt.car or rt.visit
            or w.claim or t<(rt.calmAt or 0) or not (s or rt.guard) then return end
        local place=if s then s.i else 0
        if t<(visits[place] or 0) or (s or rt.guard).welcomed then return end
        welcomeAt=t+.6
        if s then
            local b=w.bases[place]
            if s.owner~=C.player or s.handoff or s.alert or s.battle or not s.guest or not s.guest.peds
                or (w.war and w.war.site==place) or t<(s.combatUntil or 0)
                or not b or b.owner~=C.player or b.vacantUntil or b.head.due or b.head.uid~=s.uid then return end
        end
        local chosen,range=nil,6^2
        local function consider(a)
            if a.owner~=C.player or not a.identity or not a.identity.uid or a.identity.fallen or a.dog or a.resident
                or a.prone or a.down or a.unknown or a.killed or a.needsAid or a.ride or a.moving or a.guardFight
                or a.against or a.intruder or a.calm or t<(a.defenseUntil or 0) or a.h==me then return end
            if s then
                if not a.onDuty or not a.homePost or not a.group or a.site~=place or s.roster[a.h]~=a
                    or (a.role~="guard" and not (a.role=="head" and a.h==rt.focus and a.identity.uid==s.uid)) then return end
            elseif a.post~="Bodyguard" or a.crewSite~=0 then return end
            if not exists(a.h) then return end
            local x,y,z=pos(a.h)
            if not z or math.abs(rt.z-z)>2 then return end
            local d=(x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2
            if d<range then chosen=a range=d end
        end
        if s then for _,a in ipairs(rt.actors) do consider(a) end else
            consider(rt.guard)
            local second=duty.at(rt,2)
            if second then consider(second) end
        end
        if not chosen then return end
        -- The director marks its own creations as mission entities. Verify
        -- the actual guest list or active bodyguard, never arbitrary posts.
        local h=chosen.h
        if not chosen.model or chosen.model=="" or not same(h,chosen) or dead(h)~=false or dead(me)~=false
            or (s and (not table.find(s.guest:peds(),h) or call(current,"h->u32",h)~=chosen.group))
            or (rt.namedResident and rt.namedResident(h)) or call("PED::IS_PED_HUMAN","h->b",h)~=true
            or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::_IS_PED_A_COP","h->b",h)~=false
            or call("PED::IS_PED_READY_TO_RENDER","h->b",h)~=true
            or call("CAMERA::IS_GAMEPLAY_CAM_RENDERING","->b")~=true
            or call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",me)~=0
            or call("AUDIO::_IS_ANY_SCRIPTED_CONVERSATION_ONGOING","b->b",false)~=false
            or call("AUDIO::_IS_ANY_SPEECH_OR_CONVERSATION_PLAYING","b->b",false)~=false
            or call("AUDIO::IS_AMBIENT_SPEECH_DISABLED","h->b",h)~=false
            or not atEase(me) or not atEase(h)
            or call("PED::IS_PED_FLEEING","h->b",h)~=false
            or call("PED::IS_PED_RESPONDING_TO_THREAT","h->b",h)~=false
            or call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",h,me,true,false)~=true then return end
        local host=s or rt.guard
        host.welcomed=true
        visits[place]=t+150
        welcomeAt=t+45
        turn+=1
        greeting(h,me,turn%2==1)
    end
    local function settle(a,me,t,NPC,hostile)
        local h=a.h
        local warning,suspicion=false,nil
        if not hostile then
            suspicion=call("PLAYER::_GET_SUSPICION_LEVEL_OF_PED","h->f32",h)
            warning=(type(suspicion)=="number" and suspicion>0)
                or call("PED::IS_PED_RESPONDING_TO_THREAT","h->b",h)==true
                or (call("PED::_HAS_PED_BEEN_ALERTED","h->b",h)==true
                    and call("PED::_ARE_PED_AWARE_OF_ENTITY","h,h->b",h,me)==true)
            if not warning and a.alertAt then
                if a.warnedAt and t-a.warnedAt>2 then a.warnedAt=nil end
                return
            end
            if warning and a.warnedAt and t-a.warnedAt<.8 then return end
            if call("PED::IS_PED_INCAPACITATED","h->b",h)==true or (warning and call("PED::IS_PED_RAGDOLL","h->b",h)==true) then return end
        end
        if hostile or warning then
            local first=warning and not a.warnedAt
            if warning then
                if a.warnedAt and t-a.warnedAt<=2 then
                    if not a.repeatAlert then
                        local who=a.identity and a.identity.name or (if a.dog then "dog" else "guard")
                        log("Warning returned / "..C.sites[a.site].label.." / "..who.." / "..tostring(a.model)
                            .." / group "..tostring(call(current,"h->u32",h)).." / suspicion "..tostring(suspicion))
                        a.repeatAlert=true
                    end
                end
                a.warnedAt=t
                if a.homePost and not first then return end
                call("PED::_REMOVE_TARGET","h,h->",h,me)
            end
            if not a.dog or first or (hostile and not a.interruptedAt) then
                call("PED::_STOP_PED_SCRIPTED_REACTION","h->",h)
                call("TASK::_CLEAR_PED_REACTION_TASK","h->",h)
            end
            -- Let an existing bark blend out once. Repeated warnings must
            -- never keep restarting an animal's full-body animation.
            if first and a.dog and not a.interruptedAt then NPC.clear_tasks(h,false) end
        end
        call("PED::_SET_GUARD_ALERTNESS","h,i32->",h,0)
        call("PED::SET_PED_ALERTNESS","h,i32->",h,0)
        a.alertAt=t
    end
    function L.duty(a,me,t,NPC,roster,dogs,rt)
        local h=a.h
        local crewPost=a.owner==C.player
        if not h or h==me or duty.byHandle(rt,h) then return end
        if a.station and a.dog then
            -- The private group silences ambient hostility, not an explicit
            -- bite order. Keep the kennel's reaction and stand-down logic.
            if not dogs or dogs[h]~=a or t<(a.watchAt or 0) then return end
            a.watchAt=t+.125
            local scripted=call(missionKey,"h->b",h)
            if a.purchased then
                if scripted~=a.scripted or not rt.scene.kennel or rt.scene.kennel.pet~=a then return end
            elseif scripted~=true then return end
        elseif a.station then
            local verified
            if t>=(a.stationCheck or 0) then
                a.stationCheck=t+.75
                verified=isolate(a,me)
            end
            -- A scripted order can bypass group affinity. Only our own
            -- active sentries can be interrupted, and only on confirmed
            -- aim at the party. Don't query volatile target handles.
            if crewPost and (a.homePost or a.role=="raider") and not a.resident and not a.dog and not a.prone and not a.down
                and roster[h]==a and t>=(a.aimCheck or 0) then
                a.aimCheck=t+.25
                local target=(verified or same(h,a)) and friendlyAim(h,me,rt and rt.guard,rt and duty.at(rt,2))
                if target and call("PED::IS_PED_INCAPACITATED","h->b",h)==false then
                    local interrupt=not a.against or call("PED::IS_PED_IN_COMBAT","h,h->b",h,target)==true
                    call("PED::_REMOVE_TARGET","h,h->",h,target)
                    isolate(a,me)
                    if interrupt and t>=(a.calmUntil or 0) then
                        NPC.clear_tasks(h,true)
                        a.against=nil a.nextTask=nil a.calmUntil=t+1.5
                    end
                end
            end
            return
        end
        if not a.group and a.site and a.model and a.model~="" and t>=(a.checkAt or 0) then
            a.checkAt=t+(if a.homePost then .1 else .5)
            if same(h,a) then L.affinity(a,h,me,a.site,true,true,rt and rt.scene and rt.scene.battle) end
        end
        -- A crew tag alone does not stop a compound script issuing an attack.
        -- Intercept a confirmed order even before the relationship group streams.
        if not a.group and not (crewPost and a.model and a.site) then return end
        -- Visiting actors can be checked at a lower rate. An owned post
        -- must be ready for an incoming defense order on this tick.
        if not a.transferred and not a.calm and not a.homePost then
            if t<(a.watchAt or 0) then return end
            a.watchAt=t+.25
        end
        if not same(h,a) then return end
        local target=call("PED::GET_CURRENT_TARGET_FOR_PED","h->h",h)
        if target==emptyTarget then target=nil end
        local car=rt and rt.car
        local staff=a.dog and rt and rt.scene and rt.scene.hold
        if a.dog or (crewPost and target~=me and not a.against) then
            local melee=call("PED::GET_MELEE_TARGET_FOR_PED","h->h",h)
            if melee and melee~=emptyTarget and (not target or melee==me or duty.byHandle(rt,melee) or roster[melee] or (staff and staff[melee])) then target=melee end
        end
        local ally=roster[target] or (dogs and dogs[target]) or (rt and rt.outside and rt.outside[target])
        local worker=staff and staff[target]
        if worker and worker.staff and worker.site==a.site and worker.group==a.group and same(target,worker) then ally=worker end
        -- A stale raid order must never exempt an explicit player target.
        -- A real raider is excluded even if a general combat flag is still set.
        local direct=crewPost and target~=nil and (target==me or target==car or duty.byHandle(rt,target)~=nil)
        local own=crewPost and not direct and not ally and (not a.against or target~=a.against)
        -- A non-roster intruder can still be the real combat target.
        -- A target can fall out of the engine's attention slot between
        -- drawing and firing. Don't confuse an order retry with a stand-down.
        local holding=crewPost and a.against and t<(a.defenseUntil or 0)
            and exists(a.against) and dead(a.against)==false
        local defending=own and (target or a.intruder or holding or (a.against and t<(a.nextTask or 0)))
        local busy=crewPost and (a.intruder or holding or (a.dog and t<(a.defenseUntil or 0)) or (a.against and t<(a.nextTask or 0))
            or (rt and rt.scene and rt.scene.i==a.site and rt.scene.battle) or (target and not direct and (not ally or ally.owner~=a.owner)))
        local scene=rt and rt.scene
        local raid=crewPost and a.homePost and not a.dog and scene and scene.i==a.site
            and scene.owner==C.player and scene.battle and (roster[h]==a or assigned[h]==a)
        local changed=(raid==true)~=(a.raidOrders==true)
        a.raidOrders=raid
        if busy and a.postBlock and not raid then L.ready(a) end
        local post=crewPost and a.group and (a.homePost or a.transferred or assigned[h]==a) and not busy
        local quiet=post and not target
        -- While covering an enemy, a glance back at the player isn't
        -- enough to cancel the order. Still block explicit friendly fire.
        if direct and busy and not a.dog and call("PED::IS_PED_SHOOTING","h->b",h)~=true
            and call("PED::GET_MELEE_TARGET_FOR_PED","h->h",h)~=target
            and call("PED::IS_PED_IN_COMBAT","h,h->b",h,target)~=true
            and call("PED::_IS_PED_TARGETTING_ENTITY","h,h,b->b",h,target,false)~=true then
            direct=false
        end
        if own then target=me end
        local hostile=direct or (own or (ally and not ally.down and ally.owner==a.owner and exists(target)))
            and (not defending and call("PED::IS_PED_IN_COMBAT","h,h->b",h,target)==true
            or call("PED::_IS_PED_TARGETTING_ENTITY","h,h,b->b",h,target,false)==true)
        if not changed and not hostile and not a.calm and not (a.homePost and not busy and a.wasBusy) and (not a.group or t<(a.groupAt or 0)) then return end
        local id=call(current,"h->u32",h)
        local original=id==a.group or id==a.prior or id==a.baseGroup or belongs(id,a.origin) or (crewPost and id==crewId)
        -- The compound can put a confirmed sentry back in a shared guard
        -- group while the player is walking through its patrol area.
        if not original and a.homePost and (id==0xB85C6736 or id==0xB94FC338) then
            local base=call(default,"h->u32",h)
            original=valid(base) and (base==a.group or base==a.baseGroup or belongs(base,a.origin))
        end
        if not original and not raid and not (crewPost and hostile) then
            L.ready(a)
            return
        end
        if raid or (post and (a.transferred or assigned[h]==a)) then atRest(a) end
        if a.interruptedAt and not hostile and t-a.interruptedAt>2 then a.interruptedAt=nil end
        if not hostile and a.calm then
            if not a.confirmed then
                log("Friendly targeting stopped / "..C.sites[a.site].label.." / "..(if a.dog then "dog" else "guard"))
                a.confirmed=true
            end
            a.calm=nil a.reissued=nil
        end
        a.wasBusy=busy
        a.groupAt=t+(if a.homePost then .2 elseif crewPost then .5 else 1)
        if busy then a.warnedAt=nil end
        if a.group then
            local previous=a.group
            recognizePlayer(a,me)
            protectFriends(a)
            local base=call(default,"h->u32",h)
            if valid(base) and base~=a.group and (base==previous or base==a.baseGroup or belongs(base,a.origin) or
                (crewPost and (base==crewId or base==a.prior or hostile or raid or (a.homePost and (base==0xB85C6736 or base==0xB94FC338))))) then
                a.baseGroup=a.baseGroup or base
                call(setDefault,"h,u32->",h,a.group)
            end
            if id~=a.group and valid(id) then
                a.prior=a.prior or id
                call(setGroup,"h,u32->",h,a.group)
            end
        end
        if quiet and not hostile and t>=(a.reactionAt or 0) then
            a.reactionAt=t+.5
            settle(a,me,t,NPC,false)
        end
        -- Verify the next tick. Replace only a persistent order. The short
        -- task expires on its own and a raid can override it immediately.
        if hostile and not a.prone and call("PED::IS_PED_INCAPACITATED","h->b",h)~=true
            and call("PED::IS_PED_RAGDOLL","h->b",h)~=true then
            local continuous=a.calm==target and a.observedAt and t-a.observedAt<.65
            a.observedAt=t
            if continuous and a.reissued and t<(a.retryRemove or 0) then return end
            call("PED::_REMOVE_TARGET","h,h->",h,target)
            a.retryRemove=t+.3
            -- A compound can reissue its order between samples. Do not
            -- restart the guard's draw or cancel a defense on every retry.
            local recent=continuous or (a.lastFriendly==target and a.interruptedAt and t-a.interruptedAt<.45)
            if recent and raid and t-a.interruptedAt>=1 and call("PED::IS_PED_SHOOTING","h->b",h)==true then recent=false end
            if not recent then
                if t>=(a.reportAt or 0) then
                    log("Interrupting friendly target / "..C.sites[a.site].label.." / "..a.owner.." / "..(if target==me then "player" elseif duty.byHandle(rt,target) then "bodyguard" elseif target==car then "vehicle" else "ally"))
                    a.reportAt=t+10
                end
                if crewPost then settle(a,me,t,NPC,true) end
                NPC.clear_tasks(h,true)
                a.against=nil a.nextTask=nil
                a.interruptedAt=t a.lastFriendly=target a.reissued=nil
                -- Redirect to the verified, still-live wave member in the
                -- same tick. Never trust a stale objective or a recycled ped.
                local foe=raid and roster[a.objective]
                if foe and foe.role=="raider" and foe.owner==scene.battle and foe.owner~=a.owner
                    and foe.h==a.objective and foe.h~=me and not duty.byHandle(rt,foe.h) and foe.h~=car
                    and not (foe.down or foe.prone or foe.killed) and exists(foe.h) and dead(foe.h)==false
                    and foe.raidModel and norm(call(modelKey,"h->u64",foe.h))==norm(foe.raidModel)
                    and call("PED::IS_PED_INCAPACITATED","h->b",foe.h)==false and NPC.set_combat_target(h,foe.h) then
                    a.against=foe.h a.nextTask=t+2.75 a.defenseUntil=t+5
                end
            elseif a.calm==target and not a.reissued then
                a.reissued=true
                if not a.persisted then
                    log("Friendly target persisted / "..C.sites[a.site].label.." / "..(if a.dog then "dog" else "guard"))
                    a.persisted=true
                end
                if not a.dog and not busy then
                    call("TASK::TASK_STAND_STILL","h,i32->",h,600)
                end
            end
            a.calm=target
        end
    end
    -- VISE cannot intercept every population request. At captured compounds
    -- reconcile the game's original staff only at known, model-specific posts.
    -- Never delete the scripted ped. Restore clothing and affinity on exit.
    -- Count only canine roles listed in gta6_script_names/names-text.tsv
    -- for mapped compounds. Exclude the caged exhibit at Exotic Animals.
    -- A purchased watch dog is a director-owned arrival. Borrowed kennel
    -- animals remain on their original mission scripts and never use this slot.
    local breeds={
        ["0X3CD15BC7AE86F886"]=true, -- Rottweiler, vise-validate: model-hash
        ["0X93E7B25792C942F7"]=true, -- American pit bull terrier, vise-validate: model-hash
        ["0X72FA12A8666EFEF6"]=true, -- Doberman pinscher, vise-validate: model-hash
        ["0X1CFE14F55D98CE23"]=true, -- German shepherd, vise-validate: model-hash
        ["0X757D29DD008C9A10"]=true, -- Catahoula cur, vise-validate: model-hash
    }
    local function ours(s,rt,k,a)
        local h=a.h
        return h~=rt.me and not duty.byHandle(rt,h) and not s.roster[h]
            and table.find(k.dir:peds(),h) and same(h,a)
            and call("PED::IS_PED_HUMAN","h->b",h)==false
            and call(missionKey,"h->b",h)==a.scripted
            and not (rt.namedResident and rt.namedResident(h,a.model))
    end
    function L.endKennel(s,rt)
        local k=s.kennel
        if not k then return end
        s.kennel=nil
        local a=k.pet
        for _,h in ipairs(k.dir:peds()) do
            if not a or a.h~=h or not ours(s,rt,k,a)
                or (a.group and dead(h)==false and call(current,"h->u32",h)~=a.group) then k.dir:untrack(h) end
        end
        if a and s.dogs and s.dogs[a.h]==a then s.dogs[a.h]=nil end
        rt.cleanupCast(k.dir)
    end
    local function patrol(a,NPC)
        NPC.set_ambient_wander(a.h,{x=a.postX,y=a.postY,z=a.postZ,radius=5,keep_blocking=true})
        a.patrolled=a.interruptedAt or a.warnedAt
    end
    -- Register one visible hostile from the current wave. The animal chooses
    -- its own response. Never give it firearms, human orders or blanket hate.
    local function watchGate(w,rt,s,a,NPC)
        local threat,range=nil,24^2
        if s.battle and w.war and w.war.site==s.i and w.war.attacker==s.battle and s.wave then
            local x,y,z=pos(a.h)
            if not z then return end
            local wave=s.wave:peds()
            for _,r in ipairs(rt.actors) do
                local h=r.h
                if r.role~="raider" or r.owner~=s.battle or r.owner==C.player or r.resident or r.down or r.prone
                    or r.unknown or r.killed or h==rt.me or duty.byHandle(rt,h)
                    or s.roster[h]~=r or not table.find(wave,h) or not r.postModel or r.postModel==""
                    or not exists(h) or dead(h)~=false or norm(call(modelKey,"h->u64",h))~=r.postModel then continue end
                local u,v,q=pos(h)
                if not q or math.abs(q-z)>4 or (u-s.center.x)^2+(v-s.center.y)^2>60^2 then continue end
                local d=(u-x)^2+(v-y)^2+(q-z)^2
                if d<range and call("PED::IS_PED_HUMAN","h->b",h)==true
                    and call("PED::IS_PED_INCAPACITATED","h->b",h)==false and call("PED::_IS_PED_A_COP","h->b",h)==false
                    and call("PED::IS_PED_A_PLAYER","h->b",h)==false and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",a.h,h,true,false)==true then
                    threat=r range=d
                    if r==a.threat then break end
                end
            end
        end
        if threat then a.defenseUntil=w.t+1 end
        if threat==a.threat then
            local settled=a.interruptedAt or a.warnedAt
            if not threat and not a.calm and settled and settled~=a.patrolled and w.t-settled>=1
                and call("PED::IS_PED_IN_COMBAT","h,h->b",a.h,emptyTarget)==false then patrol(a,NPC) end
            return
        end
        local old=a.threat
        if old and exists(old.h) and norm(call(modelKey,"h->u64",old.h))==old.postModel then
            call("PED::_REMOVE_TARGET","h,h->",a.h,old.h)
        end
        a.threat=threat
        if threat then
            L.ready(a)
            call("PED::REGISTER_TARGET","h,h,b->",a.h,threat.h,true)
        else
            patrol(a,NPC)
        end
    end
    function L.kennel(w,rt,NPC,dt)
        local s=rt.scene
        if not s then return end
        local b=w.bases[s.i]
        local k=s.kennel
        local model=b and b.watchDog and norm(b.watchDog)
        if k and (not b or k.model~=model or s.uid~=k.uid or s.owner~=C.player or b.owner~=C.player
            or b.head.uid~=s.uid or b.vacantUntil or s.handoff) then L.endKennel(s,rt) return end
        if not model or not breeds[model] or not L.independent or not rt.staffCandidates or not rt.ready
            or not b or b.owner~=C.player or s.owner~=C.player or b.head.uid~=s.uid or b.vacantUntil or s.handoff
            or not b.watchName or b.watchName=="" then return end
        if not k then
            k={model=model,uid=s.uid,dir=NPC.Director.new({auto_cleanup_on_unload=false})}
            s.kennel=k
        end
        if k.pet then
            local a=k.pet
            a.identity.name=b.watchName
            if w.t<(k.checkAt or 0) then return end
            k.checkAt=w.t+.5
            if not ours(s,rt,k,a) then
                k.dir:untrack(a.h)
                s.dogs[a.h]=nil k.pet=nil k.done=true
                return
            end
            local gone=dead(a.h)
            if gone then a.down=true end
            if gone==false and not a.down and call("PED::IS_PED_INCAPACITATED","h->b",a.h)==false then watchGate(w,rt,s,a,NPC) end
            return
        end
        if k.dir:pending_count()>0 then k.dir:tick(dt) return end
        if k.done or w.t<(k.retryAt or s.since+5) or s.pendingPost or s.leadLoading
            or (s.wave and s.wave:pending_count()>0) or (s.guest and s.guest:pending_count()>0) then return end
        local p,searching=rt.deployment.pick(s,true,"kennel",nil,w.t)
        if searching then return end
        k.retryAt=w.t+2
        if not p or not rt.candidates(p.x,p.y,p.z,4) then return end
        k.done=true
        k.dir:spawn_async({model=b.watchDog,x=p.x,y=p.y,z=p.z,snap_ground=false,behavior="none",
            timeout_ms=5000,search_radius=1.5,async_candidates=rt.staffCandidates(model,true)},function(h,err)
            if not h then
                -- Only retry if the game never accepted a creation request.
                if err=="model streaming timed out" then k.done=nil k.retryAt=w.t+12 end
                log("Guard dog deferred / "..s.center.label.." / "..tostring(err))
                return
            end
            local scripted=call(missionKey,"h->b",h)
            local a={h=h,model=model,site=s.i,owner=C.player,dog=true,purchased=true,scripted=scripted,
                homePost=true,transferred=true,postX=p.x,postY=p.y,postZ=p.z,
                identity={uid=-90000-s.i,name=b.watchName}}
            if rt.scene~=s or s.kennel~=k or w.bases[s.i]~=b or b.owner~=C.player or b.head.uid~=k.uid
                or norm(b.watchDog)~=model or type(scripted)~="boolean" or not ours(s,rt,k,a)
                or dead(h)~=false or (s.dogs and s.dogs[h]) then k.dir:untrack(h) return end
            k.pet=a
            s.dogs=s.dogs or {}
            s.dogs[h]=a
            L.affinity(a,h,rt.me,s.i,true)
            rt.deployment.accept(s,p,h)
            patrol(a,NPC)
        end)
        k.dir:tick(dt)
    end

    local kennels={[4]=1,[6]=2,[11]=1,[12]=1,[16]=1,[19]=1,[21]=1,[23]=2,[29]=1,[33]=2}
    function L.posts(s,rt,roles,register,named)
        local layout=Residents[s.i]
        local center=s.center
        if not layout then return end
        local original=s.owner==center.owner
        local points={}
        local workers=Workers[s.i] or {}
        local function appendPoints(list,guards)
            for id,offsets in pairs(list or {}) do
                if guards and (not roles[id] or roles[id].owner~=center.owner) then continue end
                for k=1,#offsets,3 do
                    table.insert(points,{x=center.x+offsets[k]/10,y=center.y+offsets[k+1]/10,z=center.z+offsets[k+2]/10})
                end
            end
        end
        local uniforms={}
        if s.owner==C.player then
            for _,model in ipairs(C.groups[C.player].outfits or {}) do uniforms[norm(model)]=true end
            for _,model in ipairs(C.groups[C.player].models) do uniforms[norm(model)]=true end
            for _,model in ipairs(C.groups[C.player].legacy or {}) do uniforms[norm(model)]=true end
        end
        -- At the original faction, bind only accepts scripted workers on
        -- their own posts. A sentry search there cannot register a guard.
        if not original then appendPoints(layout,true) end
        -- Site scripts may post cooks, clubhouse members, shop workers
        -- and dogs separately from the gangs' uniformed sentries.
        appendPoints(workers)
        local kennelStart=#points
        if not original then appendPoints(Kennels[s.i]) end
        local kennelCount=#points-kennelStart
        local kennelTurn=0
        if #points==0 and not original then return end
        s.named=named
        local cursor,reportedPost=0,false
        local nextSweep,offset,cluster=0,0,0
        local dogs=not original and kennels[s.i]
        local unmatchedDog=false
        local function nearPost(x,y,z,range,floor)
            for _,p in ipairs(points) do
                if math.abs(z-p.z)<=floor and (x-p.x)^2+(y-p.y)^2+(z-p.z)^2<=range^2 then return true end
            end
            return false
        end
        -- A compound script can temporarily replace its gang with the
        -- game's generic guard/criminal group. Never treat a different
        -- active gang (or an arbitrary default) as a former employee.
        local function previous(h,uniform)
            local id=call(current,"h->u32",h)
            if belongs(id,center.owner) then
                if not uniform then
                    local base=call(default,"h->u32",h)
                    for owner,group in pairs(relation) do
                        if base==group and owner~=center.owner then return false end
                    end
                end
                return true
            end
            if s.battle==center.owner or (id~=0xB85C6736 and id~=0xB94FC338) then return false end
            local base=call(default,"h->u32",h)
            return belongs(base,center.owner) or (uniform and (base==id or not valid(base)))
        end
        -- During an unrelated raid a uniformed guard or worker may stream
        -- in before the foreman. Require the exact scripted post and team.
        local function pendingWave()
            return s.battle==center.owner and (not s.wave or s.wave:pending_count()>0)
        end
        local function staffDuringRaid(h)
            return s.battle~=center.owner and s.battle~=C.player
                and call(missionKey,"h->b",h)==true and previous(h,true)
        end
        -- Record just one sample per unresolved guard model and site. No
        -- identity, nameplate or journal entry is created by the audit.
        local function missed(h,id,x,y,z)
            if not named or original or (not layout[id] and not workers[id] and not roles[id])
                or (roles[id] and roles[id].owner~=center.owner and roles[id].owner~="Independent")
                or (x-center.x)^2+(y-center.y)^2>85^2 or math.abs(z-center.z)>15 then return end
            local key=s.i..id
            if reported[key] or named(h) or dead(h)~=false then return end
            reported[key]=true
            log(string.format("Unassigned post / %s / %s / %.1f, %.1f, %.1f / group %s / scripted %s / raid %s",
                center.label,id,x-center.x,y-center.y,z-center.z,tostring(call(current,"h->u32",h)),
                tostring(call(missionKey,"h->b",h)),tostring(s.battle)))
        end
        local function room()
            if #rt.actors<32 then return true end
            if #rt.actors>=64 then return false end
            local live=0
            for _,a in ipairs(rt.actors) do
                if not a.down and a.role~="raider" then live+=1 end
            end
            return live<32
        end
        function s.bind(h,model,x,y,z)
            if not z or model=="" or h==rt.me or (s.hold and s.hold[h]) or s.roster[h] or duty.byHandle(rt,h) or assigned[h] then return end
            if rt.enc and (rt.enc.h==h or rt.enc.peer==h) then return end
            if rt.visit then for _,a in ipairs(rt.visit.actors or {}) do if a.h==h then return end end end
            if rt.scouts and ((rt.scouts.boss and rt.scouts.boss.h==h) or (rt.scouts.reserved and rt.scouts.reserved.h==h)) then return end
            if dogs and Species[model]=="Dog" then
                -- A guard roams. Require a scripted dog of the original faction
                -- at a same-floor staff post before following it for this visit.
                if dogs==0 or (s.dogs and s.dogs[h]) or s.battle==center.owner or not named
                    or not nearPost(x,y,z,if s.owner==C.player then 10 else 5,1.25)
                    or dead(h)~=false or call("PED::IS_PED_HUMAN","h->b",h)~=false
                    or call(missionKey,"h->b",h)~=true
                    or named(h,model) then return end
                local exact=authored(Kennels,s.i,model,x,y,z,5,1.25)
                local function scriptedDog()
                    if not exact or s.owner~=C.player or s.battle then return false end
                    local id=call(current,"h->u32",h)
                    if not valid(id) or id==call(current,"h->u32",rt.me) then return false end
                    for faction,g in pairs(relation) do
                        if id==g and faction~=center.owner then return false end
                    end
                    return true
                end
                if not previous(h,nearPost(x,y,z,5,1.25)) and not scriptedDog() then
                    if not unmatchedDog and s.owner==C.player then
                        unmatchedDog=true
                        log("Unmatched scripted dog / "..center.label.." / "..model.." / group "
                            ..tostring(call(current,"h->u32",h)).." / default "..tostring(call(default,"h->u32",h)))
                    end
                    return
                end
                local row={h=h,owner=s.owner,transferred=true,dog=true,homePost=s.owner==C.player}
                L.affinity(row,h,rt.me,s.i,true,true,s.battle)
                if row.group then
                    s.dogs=s.dogs or {}
                    s.dogs[h]=row
                    dogs-=1
                    log("Guard dog / "..center.label.." / "..s.owner)
                end
                return
            end
            if Species[model] or not room() then return end
            if L.independent and s.owner==C.player and s.battle==center.owner then
                -- A returning player may find the property's original scripted
                -- sentry standing at the gate during a raid by that same gang.
                -- Never borrow a wave member or a passerby matching its uniform.
                if s.handoff or not center.compound or not named or (s.wave and s.wave:pending_count()>0)
                    or not (authored(Residents,s.i,model,x,y,z,2.5,1) or authored(Workers,s.i,model,x,y,z,2,1))
                    or not previous(h,false) or dead(h)~=false or call("PED::IS_PED_HUMAN","h->b",h)~=true
                    or call(missionKey,"h->b",h)~=true
                    or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::_IS_PED_A_COP","h->b",h)~=false
                    or named(h) then return end
                register(s,h,s.owner,"guard",true,true)
                return s.hold and s.hold[h]
            end
            if original and not workers[model] then return end
            -- A guard swapped on the last visit may still be running the
            -- original compound script after the observation token expires.
            -- Match an actual original post, its floor, uniform AND old team.
            local spec=roles[model]
            if uniforms[model] and center.compound and (not s.battle or staffDuringRaid(h)) then
                if not nearPost(x,y,z,1.5,1) or dead(h)~=false or call("PED::IS_PED_HUMAN","h->b",h)~=true
                    or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::_IS_PED_A_COP","h->b",h)~=false
                    or not previous(h,false)
                    or (named and named(h)) then return end
                register(s,h,s.owner,"guard",true,true)
                return s.roster[h] or (s.hold and s.hold[h])
            end
            -- Some generic guards have a native faction label instead of
            -- a uniform in the placement catalog. Only a scripted former
            -- guard at a real post can stand in for a missing model.
            if not original and not layout[model] and not workers[model] and named and center.compound
                and (not spec or spec.owner==center.owner or spec.owner=="Independent")
                and not pendingWave() and nearPost(x,y,z,2,1)
                and call(missionKey,"h->b",h)==true
                and call("PED::IS_PED_HUMAN","h->b",h)==true and dead(h)==false
                and call("PED::IS_PED_A_PLAYER","h->b",h)==false and call("PED::_IS_PED_A_COP","h->b",h)==false then
                local personal,label=named(h)
                local id=call(current,"h->u32",h)
                if personal then return end
                if (label==center.owner or label=="Independent")
                    and (belongs(id,center.owner) or id==0xB85C6736 or id==0xB94FC338) then
                    local prior=call(default,"h->u32",h)
                    for team,g in pairs(relation) do if team~=center.owner and prior==g then return end end
                    register(s,h,s.owner,"guard",true,true)
                    return s.roster[h] or (s.hold and s.hold[h])
                end
            end
            if spec and spec.owner~=center.owner then return end
            if workers[model] and center.compound then
                -- This is a site-specific model AND a matching 3D placement.
                -- Ordinary customers, a different gang and story actors stay independent.
                if dead(h)~=false or not named or named(h) or call("PED::IS_PED_HUMAN","h->b",h)~=true
                    or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::_IS_PED_A_COP","h->b",h)~=false then return end
                local scripted=call(missionKey,"h->b",h)
                local near=authored(Workers,s.i,model,x,y,z,if scripted then 7 else 2.5,1.45)
                if original and (not scripted or not authored(Workers,s.i,model,x,y,z,2,1)) then return end
                if s.battle and (pendingWave() or not scripted or not near) then return end
                local affiliated=previous(h,true)
                if not near and not (scripted and affiliated and nearPost(x,y,z,6,1.25)) then
                    missed(h,model,x,y,z)
                    return
                end
                if not affiliated then
                    if not scripted or not near or Ambient[model] then return end
                    local group=call(current,"h->u32",h)
                    if not valid(group) or group==call(current,"h->u32",rt.me) then return end
                    for faction,id in pairs(relation) do
                        if group==id and faction~=center.owner then return end
                    end
                elseif not scripted and (scripted~=false or Ambient[model]) then return end
                register(s,h,s.owner,"guard",true,true)
                local worker=s.roster[h] or (s.hold and s.hold[h])
                if worker then worker.staff=true end
                if worker and not s.workerSeen then
                    log("Site worker / "..center.label.." / "..model)
                    s.workerSeen=true
                end
                return worker
            end
            local near,dist=L.authored(s.i,model,x,y,z)
            -- A scripted worker may have no gang model, or patrol the
            -- next guard's station. Require a faction-specific team for
            -- unknown faces. A uniform alone never claims a passerby.
            if not near then
                local uniform=layout[model]~=nil
                if not center.compound or not named or pendingWave()
                    or (not uniform and (s.battle or not relation[center.owner]))
                    or not nearPost(x,y,z,if uniform then 12 elseif spec then 5 else 2.5,1)
                    or call(missionKey,"h->b",h)~=true
                    or not previous(h,spec~=nil) or call("PED::IS_PED_HUMAN","h->b",h)~=true
                    or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::_IS_PED_A_COP","h->b",h)~=false then
                    missed(h,model,x,y,z)
                    return
                end
            end
            if dead(h)~=false or call("PED::IS_PED_A_PLAYER","h->b",h)==true or call("PED::_IS_PED_A_COP","h->b",h)==true then return end
            local scripted=call(missionKey,"h->b",h)
            -- GTA also marks its freeroam compound guards as scripted.
            -- Require the matching post, original uniform AND actual group.
            if scripted==false then
                if not dist or pendingWave() or (dist>2.5^2 and not previous(h,true)) then return end
                if L.independent and s.owner==C.player and not previous(h,true) then return end
            end
            if scripted~=false then
                -- A returning attack by the original owner may use the
                -- same models. Never claim a pending director arrival.
                if not scripted or not center.compound or not postGroup(center.owner)
                    or (s.battle==center.owner and s.wave and s.wave:pending_count()>0)
                    or not previous(h,spec~=nil) then return end
            end
            if named and named(h) then return end
            register(s,h,s.owner,if s.owner~=C.player and not scripted and spec.slot==1 then "officer" else "guard",true,true)
            local row=s.roster[h]
            if row and row.staff and row.transferred and row.model==model then
                row.oldPost=true
                s.oldPosts=s.oldPosts or {}
                table.insert(s.oldPosts,row)
            end
            local bound=row or (s.hold and s.hold[h])
            if bound and not reportedPost then
                reportedPost=true
                log("Resident confirmed / "..center.label.." / "..s.owner.." / authored post")
            end
            return bound
        end
        local observed={}
        local function check(h)
            if h and not observed[h] and not s.roster[h] and not (s.hold and s.hold[h]) and not (s.dogs and s.dogs[h]) and exists(h) then
                observed[h]=true
                s.bind(h,norm(call(modelKey,"h->u64",h)),pos(h))
            end
        end
        function s.probePosts()
            if #points==0 then return end
            table.clear(observed)
            -- A scripted animal can stream out and return on another handle.
            -- Keep the limit tied to occupied posts, not the visit's total.
            if s.dogs then
                for h,row in pairs(s.dogs) do
                    if row.purchased then continue end
                    if not same(h,row) then s.dogs[h]=nil dogs+=1
                    elseif dead(h)==true then
                        restore(h,row)
                        s.dogs[h]=nil dogs+=1
                    end
                end
            end
            -- Cover an immediate arrival on foot without delaying the post sweep.
            -- Prioritize newly streamed staff on an occupied property. Keep
            -- the same post, floor and faction checks even at a large site.
            local home=L.independent and s.owner==C.player and not s.handoff
            check(closest(rt.x,rt.y,rt.z,if home then 45 else 28,true))
            local occluded
            for _=1,math.min(#points,if home then 8 elseif reportedPost then 3 else 5) do
                cursor=cursor%#points+1
                local p=points[cursor]
                -- A neighboring guard can mask the second resident of a
                -- crowded post. Search a little wider, then apply bind's
                -- original floor, model and post limits to each result.
                local h=closest(p.x,p.y,p.z,5,true)
                check(h)
                if h and not occluded then occluded=p end
            end
            -- Some nearest-ped results omit animals, even in an empty yard.
            -- Alternate the approach and a rotating cluster of posts until
            -- all canine roles are located. Share the one bounded itemset
            -- query with the regular search for obscured human workers.
            local now=s.postAt or 0
            local looking=dogs and dogs>0
            if rt.candidates and now>=nextSweep and (looking or (not original and room()) or (occluded and room())) then
                nextSweep=now+(if looking then .5 else .75)
                local p=occluded
                if looking or not p or (not original and cluster%3==2) then
                    cluster+=1
                    if looking and kennelCount>0 and cluster%3==1 then
                        kennelTurn=kennelTurn%kennelCount+1
                        p=points[kennelStart+kennelTurn]
                    else
                        p=if cluster%2==1 and (rt.x-center.x)^2+(rt.y-center.y)^2<50^2 then rt
                            else points[1+math.floor(cluster/2)%#points]
                    end
                end
                if not looking then cluster+=1 end
                local batch=rt.candidates(p.x,p.y,p.z,if looking or not original then 16 else 8)
                if not batch or #batch==0 then return end
                local budget=math.min(6,#batch)
                for k=1,budget do
                    local h=batch[(offset+k-1)%#batch+1]
                    if h==rt.me or observed[h] or s.roster[h] or (s.hold and s.hold[h]) or (s.dogs and s.dogs[h]) or
                        duty.byHandle(rt,h) or not exists(h) then continue end
                    local id=norm(call(modelKey,"h->u64",h))
                    if layout[id] or uniforms[id] or (dogs and Species[id]=="Dog")
                        or workers[id] or (not original and center.compound and not s.battle) then
                        s.bind(h,id,pos(h))
                    end
                end
                offset=(offset+budget)%#batch
            end
        end
    end
    -- Exterior reinforcement points are disjoint from the compound roster.
    -- Retain the expected *original* model alongside each authored position.
    local streets={}
    for model,v in pairs(Anchors or {}) do
        for k=1,#v,4 do
            local i=v[k]
            streets[i]=streets[i] or {}
            table.insert(streets[i],{site=i,original=model,model=model,owner=C.player,
                x=v[k+1]/10,y=v[k+2]/10,z=v[k+3]/10})
        end
    end
    function L.update(w,rt,NPC,named)
        dress(w,rt)
        if active and (w.t>=refresh or protagonist~=rt.me) then
            local player=call(current,"h->u32",rt.me)
            if valid(player) then
                refresh=w.t+8 protagonist=rt.me
                local rivals,added=sync(player)
                if added>0 then log("Crew affinity refreshed / "..rivals.." rival groups") end
            else refresh=w.t+1 protagonist=rt.me end
        end
        local s=rt.scene
        named=named or rt.namedResident or (s and s.named)
        local sweep=named and (not rt.streetCheck or w.t>=rt.streetCheck or rt.streetCheck-w.t>=.2)
        if n==0 and #pending==0 and not sweep then return end
        local function reserved(h)
            if h==rt.me or duty.byHandle(rt,h) or (s and ((s.roster and s.roster[h]) or (s.hold and s.hold[h]))) then return true end
            for _,a in ipairs(rt.actors or {}) do if a.h==h then return true end end
            return false
        end
        local function nearby(h,a)
            local p=C.sites[a.site]
            if (rt.x-p.x)^2+(rt.y-p.y)^2<=240^2 then return true end
            local x,y,z=pos(h)
            return z and (rt.x-x)^2+(rt.y-y)^2<=210^2
        end
        if n>0 and w.t>=cleanup then
            cleanup=w.t+1
            table.clear(exterior)
            for h,a in pairs(assigned) do
                if not same(h,a) then assigned[h]=nil n-=1 continue end
                local b=w.bases[a.site]
                local owner=if b.vacantUntil then C.player else b.owner
                local scripted=call(missionKey,"h->b",h)
                if scripted~=a.scripted or (scripted and owner~=a.owner) or reserved(h)
                    or (named and named(h)) or not nearby(h,a) or dead(h)~=false then
                    restore(h,a)
                    assigned[h]=nil n-=1
                    continue
                end
                if owner~=a.owner then
                    restore(h,a)
                    if owner==C.sites[a.site].owner then assigned[h]=nil n-=1 continue end
                    local row={h=h,site=a.site,model=a.model,owner=owner,scripted=false,transferred=true,homePost=owner==C.player}
                    L.affinity(row,h,rt.me,a.site,false,true,w.war and w.war.site==a.site)
                    assigned[h]=row
                end
                table.insert(exterior,h)
            end
        end
        local function protect(row)
            if NPC and (row.owner==C.player or row.transferred) then
                L.duty(row,rt.me,w.t,NPC,(s and s.roster) or assigned,s and s.dogs,rt)
            end
        end
        -- Follow a confirmed handle while it approaches the player. The
        -- initial post can be nearly 300m from the operation's front door.
        if NPC and #exterior>0 and w.t>=nextCheck then
            nextCheck=w.t+.04
            for _=1,math.min(4,#exterior) do
                shift=shift%#exterior+1
                local h=exterior[shift]
                local row=assigned[h]
                if row and row.owner==C.player and (w.bases[row.site].owner==row.owner or w.bases[row.site].vacantUntil)
                    and same(h,row) and call(missionKey,"h->b",h)==row.scripted and dead(h)==false then
                    protect(row)
                end
            end
        end
        if #pending==0 and (not sweep or n>=48) then return end
        -- The global story gate still clears this module on mission entry.
        -- Only claim a freeroam script's guard after a 3D model-specific
        -- match, the former site's gang affiliation and a named-ped veto.
        local function contested(i)
            local attacker=(w.war and w.war.site==i and w.war.attacker) or (s and s.i==i and s.battle)
            return attacker and (attacker==C.sites[i].owner or attacker==w.bases[i].owner)
        end
        local function accept(h,a)
            if not h or assigned[h] or reserved(h) or not exists(h) or dead(h)~=false then return end
            local id=norm(call(modelKey,"h->u64",h))
            local owned=a.owner==C.player
            if id~=a.model and id~=a.original then return end
            local x,y,z=pos(h)
            if not z or (x-a.x)^2+(y-a.y)^2+(z-a.z)^2>1.5^2 or math.abs(z-a.z)>1 then return end
            local scripted=call(missionKey,"h->b",h)
            if type(scripted)~="boolean" or (scripted and not owned and id~=a.original) then return end
            local person=call("PED::IS_PED_A_PLAYER","h->b",h)
            local cop=call("PED::_IS_PED_A_COP","h->b",h)
            if person or cop or (named and named(h)) then return end
            if scripted or not a.untilTime or id~=a.model then
                if not named or person~=false or cop~=false
                    or call("PED::IS_PED_HUMAN","h->b",h)~=true
                    or not a.original or locate(a.original,x,y,z)~=a.site then return end
            end
            if owned or scripted or not a.untilTime or id~=a.model then
                local old=C.sites[a.site].owner
                local currentId=call(current,"h->u32",h)
                if not belongs(currentId,old) and not ((currentId==0xB85C6736 or currentId==0xB94FC338)
                    and belongs(call(default,"h->u32",h),old)) then return end
            end
            local row={h=h,owner=a.owner,model=id,site=a.site,scripted=scripted,transferred=true,homePost=owned}
            L.affinity(row,h,rt.me,a.site,scripted,true,w.war and w.war.site==a.site)
            assigned[h]=row n+=1 rt.outside=assigned
            table.insert(exterior,h)
            protect(row)
            if reported[a.site]~=a.owner then
                reported[a.site]=a.owner
                log("Outside placement confirmed / "..C.sites[a.site].label.." / "..a.owner)
            end
            return true
        end
        local scanned=false
        local function probe(a)
            if n>=48 or contested(a.site) then return end
            local h=closest(a.x,a.y,a.z,1.5,true)
            if accept(h,a) then return true end
            if not scanned and rt.candidates and (a.untilTime or not rt.streetBatch
                or w.t>=rt.streetBatch or rt.streetBatch-w.t>.4) then
                scanned=true
                rt.streetBatch=w.t+.35
                -- GET_CLOSEST_PED can omit a whole scripted wave. Query a
                -- small cluster and revalidate each actor at its *own* post.
                local batch=rt.candidates(a.x,a.y,a.z,if a.untilTime then 1.5 else 7) or {}
                for k=1,math.min(8,#batch) do
                    local other=batch[k]
                    if other==h or assigned[other] or not exists(other) then continue end
                    if a.untilTime then
                        if accept(other,a) then return true end
                    elseif n<48 then
                        local model=norm(call(modelKey,"h->u64",other))
                        local x,y,z=pos(other)
                        if z and locate(model,x,y,z)==a.site then
                            accept(other,{x=x,y=y,z=z,model=model,original=model,site=a.site,owner=a.owner})
                        end
                    end
                end
            end
        end
        -- Rotate unresolved observations so an occluded guard cannot hold
        -- up the rest of an arriving wave.
        -- Move the expensive index lookup to the back of the group. With
        -- 2 or 4 hidden placements, rotating the full batch otherwise gives
        -- the same first post every lookup until its timeout.
        local retry
        for _=1,math.min(4,#pending) do
            local a=table.remove(pending,1)
            if w.t>a.untilTime or w.bases[a.site].owner~=a.owner then continue end
            if a.retry and w.t<a.retry then table.insert(pending,a) continue end
            local used=scanned
            if probe(a) then continue end
            if not used and scanned then
                a.retry=w.t+.08
                retry=a
            else
                a.retry=w.t+.03
                table.insert(pending,a)
            end
        end
        if retry then table.insert(pending,retry) end
        if not sweep or n>=48 then return end
        rt.streetCheck=w.t+.08
        local list,best=nil,250^2
        for i,points in pairs(streets) do
            if w.bases[i] and not w.bases[i].vacantUntil and w.bases[i].owner~=C.sites[i].owner and not C.sites[i].retired and not contested(i) then
                local p=C.sites[i]
                local d=(rt.x-p.x)^2+(rt.y-p.y)^2
                if d<best then list,best=points,d end
            end
        end
        if not list then return end
        for _=1,math.min(3,#list) do
            rt.streetCursor=(rt.streetCursor or 0)%#list+1
            local point=list[rt.streetCursor]
            point.owner=w.bases[point.site].owner
            probe(point)
        end
    end
    -- A streamed-out site can report 0/0. Unknown is not evidence that
    -- previously observed work is finished. No native objectives are written.
    function L.progress(i)
        local id=C.sites[i].compound
        if not id then return end
        local n=call("MISC::_GET_CURRENT_NUMBER_OF_TASKS_IN_COMPOUND","u32->i32",id)
        if n==0 then return nil,"0/0" end
        if type(n)~="number" or n<0 then return end
        local k=call("MISC::_GET_COMPOUND_NUM_COMPLETED_TASKS","u32->i32",id)
        if type(k)=="number" and k>=0 and k<=n then
            return if k<n then k.."/"..n else false,k.."/"..n
        end
    end
    function L.inspect(w,rt,map,clocks)
        local s=rt.scene
        if w.t<(s.infoAt or 0) then return end
        s.infoAt=w.t+.75
        local i,p=s.i,s.center
        local b=w.bases[i]
        local _,count=L.progress(i)
        local regroup=call("MISC::_IS_STATE_FLAG_OF_COMPOUND_SET","u32,i32->b",p.compound,10)
        local guards,raiders,posts=0,0,0
        for _,a in ipairs(rt.actors) do
            if a.down or a.prone then continue end
            if a.owner==s.owner then
                guards+=1
                if a.transferred then posts+=1 end
            elseif a.role=="raider" then raiders+=1 end
        end
        local state=if b.vacantUntil then "Handoff "..map.timing(w,i,"Takeover")
            elseif b.tasks then "Claim pending"
            elseif w.claim and w.claim.site==i then "Claim on exit"
            elseif s.battle then "Turf war" else "Owner"
        s.info={p.label,state.."   /   "..C.groups[s.owner].label,
            "GTA tasks "..(count or "?").."   /   Regroup "..(if regroup==nil then "?" elseif regroup then "yes" else "no"),
            clocks(p.compound),
            "Defenders "..guards.."   /   Reassigned "..posts.."   /   Raiders "..raiders}
    end
    -- Only a vacant -> crew transfer authorizes a one-time change. Read the
    -- site history so managers assigned after moving in do not hide the transfer.
    -- GTA maintains a regroup state independently of the paired dates.
    -- Its own handler schedules the refresh. Never clear tasks, loot or doors.
    local function quiet(rt,p)
        local me=rt.me
        local nearby="PED::COUNT_PEDS_IN_COMBAT_WITH_TARGET_WITHIN_RADIUS"
        return me and rt.z and call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",me)==0
            and call(nearby,"h,v3,f32,i32->i32",me,rt.x,rt.y,rt.z,300,0)==0
            and call(nearby,"h,v3,f32,i32->i32",me,p.x,p.y,p.z,215,0)==0
            and call("PED::IS_PED_IN_MELEE_COMBAT","h->b",me)==false
            and call("PED::IS_PED_SHOOTING","h->b",me)==false
    end
    function L.reopen(w,S,rt,t,range)
        if type(t)~="number" or t<=1 or t>2147483647 or t%1~=0 or rt.noSave or w.takes==0 then return end
        if rt.takes~=w.takes then
            rt.takes=w.takes rt.arrivals=rt.arrivals or {}
            for i,b in ipairs(w.bases) do
                if b.owner~=C.player or C.sites[i].retired or not C.sites[i].compound or (rt.arrivals[i] and rt.arrivals[i].b==b) then continue end
                local at
                for _,r in ipairs(S.city.timeline(w,i)) do
                    if r.owner==C.player then at=r.at continue end
                    if at and r.owner=="Vacant" and at-r.at>=86400 and at<=w.world then
                        rt.arrivals[i]={b=b,at=at}
                    end
                    break
                end
            end
        end
        for i,q in pairs(rt.arrivals or {}) do
            local b,p=q.b,C.sites[i]
            if w.bases[i]~=b or b.owner~=C.player then rt.arrivals[i]=nil continue end
            local d=(rt.x-p.x)^2+(rt.y-p.y)^2
            -- A completed save marker isn't evidence the building is open.
            -- Check once per load and again only after an actual visit.
            if rt.scene and rt.scene.i==i then
                q.checked=nil q.nextTry=nil q.failed=nil q.confirm=nil
                continue
            end
            if q.checked or d<=math.max(215,range)^2 or (q.nextTry and w.t<q.nextTry)
                or (w.war and w.war.site==i) or (w.claim and w.claim.site==i) or (w.plan and w.plan.site==i)
                or (w.job and w.job.site==i) or b.vacantUntil or b.tasks or w.world<q.at then continue end
            local function flag(n)
                return call("MISC::_IS_STATE_FLAG_OF_COMPOUND_SET","u32,i32->b",p.compound,n)
            end
            local function clocks()
                return call("MISC::_GET_RECOVERY_TIME_OF_COMPOUND","u32->i32",p.compound),
                    call("MISC::_GET_RESET_TIME_OF_COMPOUND","u32->i32",p.compound)
            end
            local function set(a)
                call("MISC::_SET_RECOVERY_TIME_OF_COMPOUND","u32,i32->",p.compound,a)
                call("MISC::_SET_SCHEDULED_RESET_TIME_OF_COMPOUND","u32,i32->",p.compound,a)
                local x,y=clocks()
                return x==a and y==a
            end
            q.checked=true
            local function retry()
                -- GTA can leave only one date populated for several minutes
                -- after streaming out. Back off to one probe every two minutes,
                -- retaining the request without polling on every frame.
                q.failed=math.min(5,(q.failed or 0)+1)
                q.checked=nil
                q.nextTry=w.t+math.min(120,10*2^(q.failed-1))
            end
            local x,y=clocks()
            if type(x)~="number" or x~=y or x<=0 or x>2147483647 or x%1~=0 then
                if not q.failed then log("Crew clocks missing or unmatched / "..p.label) end
                q.unstable=true q.confirm=nil
                retry()
                return
            end
            -- A previous build could already have expired these dates. Only
            -- finish that same handoff, never a fresh cooldown or an old save.
            if (b.reopened or b.regroupDone) and (x>=t or x<t-(w.world-q.at)-2
                or (b.reopenClock and b.reopenClock~=0 and x~=b.reopenClock)) then continue end
            local regroup=flag(10)
            local unfinished,count=L.progress(i)
            -- A missing objective counter is ambiguous. A real 0/0 reading
            -- needs the game's positive completion flag before any change.
            if unfinished or (unfinished==nil and count~="0/0") or type(regroup)~="boolean"
                or ((regroup or unfinished==nil) and flag(11)~=true) then retry() return end
            if (regroup or x>t) and ((d<=1000^2 and call("CLOCK::_IS_NIGHT_TIME","->b")~=false)
                or flag(6)~=false or not quiet(rt,p)) then
                q.nextTry=w.t+2 q.checked=nil
                return
            end
            -- A transient match after disagreement must persist for a second
            -- quiet sample. Do not derive either timestamp from its sibling.
            if q.unstable and (regroup or x>t) and q.confirm~=x then
                q.confirm=x q.nextTry=w.t+2 q.checked=nil
                return
            end
            if x>t then
                if not set(t-1) then
                    log("Crew clocks failed / "..p.label.." / restored "..tostring(set(x)))
                    return
                end
                x=t-1
                log("Crew clocks expired / "..p.label)
            end
            if not b.reopened then b.reopened=true rt.dirtyAt=w.t end
            b.reopenClock=x
            if regroup then
                if flag(10)~=true then retry() return end
                call("MISC::_SET_STATE_FLAG_OF_COMPOUND","u32,i32,b,i32->",p.compound,10,false,0)
                if flag(10)~=false then
                    if not q.releaseChecks then log("Regroup still active / "..p.label) end
                    q.releaseChecks=(q.releaseChecks or 0)+1
                    if q.releaseChecks<3 then retry() end
                    return
                end
                log((if b.regroupDone then "Regroup corrected / " else "Regroup ended / ")..p.label)
            end
            b.regroupDone=true rt.dirtyAt=w.t
            return
        end
    end
    function L.clear()
        welcomeAt=0 turn=0 table.clear(visits)
        L.endDress()
        for h,row in pairs(assigned) do restore(h,row) end
        if owned then call("PED::REMOVE_RELATIONSHIP_GROUP","u32->",postId) end
        owned=false started=false linked=nil checkAt=0 L.independent=nil L.playerGroup=nil
        if active then call("PED::REMOVE_RELATIONSHIP_GROUP","u32->",crewId) end
        active=false tried=false protagonist=nil refresh=0
        table.clear(links)
        table.clear(exterior) shift=0 nextCheck=0
        table.clear(assigned) table.clear(pending) table.clear(reported)
        n=0 cleanup=0
    end
    return L
end
return localSpawns
