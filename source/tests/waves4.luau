-- Offline raid planner. Compare the shipped quotas to the authored resident
-- footprint, including the deliberate Nova override. No game or save access.
local C=require("../src/catalog")
local R=require("../src/residents")
local S=require("../src/sim")(C,require("../src/config"))
local Raid=require("../src/raid")

-- Convex hull in the horizontal plane. Coordinates are in decimeters.
local function footprint(i)
    local points={}
    local low,high,span=math.huge,-math.huge,0
    for _,xyz in pairs(R[i]) do
        for n=1,#xyz,3 do
            local x,y,z=xyz[n],xyz[n+1],xyz[n+2]
            for _,q in ipairs(points) do span=math.max(span,(x-q[1])^2+(y-q[2])^2) end
            low,high=math.min(low,z),math.max(high,z)
            table.insert(points,{x,y})
        end
    end
    table.sort(points,function(a,b) return a[1]<b[1] or a[1]==b[1] and a[2]<b[2] end)
    local function cross(a,b,c)
        return (b[1]-a[1])*(c[2]-a[2])-(b[2]-a[2])*(c[1]-a[1])
    end
    local hull={}
    local function half(start,finish,step)
        local before=#hull
        for n=start,finish,step do
            local p=points[n]
            while #hull>=before+2 and cross(hull[#hull-1],hull[#hull],p)<=0 do table.remove(hull) end
            table.insert(hull,p)
        end
        table.remove(hull)
    end
    half(1,#points,1) half(#points,1,-1)
    local total=0
    for n=3,#hull do total+=cross(hull[1],hull[n-1],hull[n]) end
    return total/200,math.sqrt(span)/10,(high-low)/10,#points
end
local function expected(i)
    local area,span,height,positions=footprint(i)
    if C.sites[i].label=="Nova Auto Junkyard" or area>=4100 or positions>=65 or (span>=100 and positions>=45) then return 12,6 end
    if area>=2300 or span>=80 or positions>=40 or (positions>=30 and height>=8) then return 10,6 end
    if area>=900 or span>=55 or positions>=25 or (positions>=12 and height>=6) then return 8,5 end
    return 6,3
end

local probes,arrivals,peak=0,0,0
local function visit(i,residents,crew,saved,now,attacker,posts,independent)
    local w=S.new(164)
    w.t=now or 0
    local site,base=C.sites[i],w.bases[i]
    if crew then base.owner=C.player end
    local owner=base.owner
    local war=saved or {site=i,uid=base.head.uid,attacker=attacker or (if owner=="Kolt" then "M7" else "Kolt"),
        lost=0,defeated=0,ends=180}
    w.war=war
    local scene={i=i,center=site,owner=owner,since=w.t,raiders=0,roster={}}
    local rt={actors={},x=site.x,y=site.y-45,scene=scene,dirtyAt=math.huge}
    rt.asyncCandidates=function() return "generic" end
    if independent then
        rt.independent=true
        rt.staffCandidates=function(model)
            return function() return model end
        end
    end
    local issued,positions=0,{}
    local function register(s,h,team,role)
        local row={h=h,owner=team,role=role}
        row.resident=h<0
        if not row.resident then
            local p=positions[h]
            assert(p.block_non_temp_events==(team==C.player),"wrong ambient reactions for "..team)
            local selection=if independent and team==C.player then p.model else "generic"
            assert(p.async_candidates()==selection,"wrong candidate lookup for "..team)
        end
        assert(not s.roster[h])
        s.roster[h]=row
        table.insert(rt.actors,row)
        if role=="raider" then s.raiders+=1
        elseif role=="officer" then assert(not rt.focus) rt.focus=h end
    end
    for k=1,residents do
        register(scene,-k,owner,"guard")
        scene.roster[-k].staff=crew
    end
    local function director()
        local pending
        return {
            pending_count=function() return if pending then 1 else 0 end,
            untrack=function(_,h) assert(positions[h]) end,
            track=function(_,h) assert(positions[h]) end,
            spawn_async=function(_,p,arrive)
                assert(not pending and p.search_radius==2.8)
                assert(not positions[issued] or w.t-positions[issued].t>=.15,"unstaggered arrival")
                for _,q in ipairs(positions) do
                    assert((q.x-p.x)^2+(q.y-p.y)^2>p.search_radius^2,"overlapping arrival points")
                end
                issued+=1 arrivals+=1
                p.t=w.t positions[issued]=p
                pending=arrive
            end,
            tick=function()
                if pending and w.t>positions[issued].t then
                    local done=pending pending=nil
                    done(issued)
                end
            end,
        }
    end
    local function ground(x,y,z)
        probes+=1
        if posts then
            -- The real walkable() rejects occupied points, including a
            -- flank chosen earlier by somebody facing a different post.
            for _,p in ipairs(positions) do
                if (x-p.x)^2+(y-p.y)^2<3^2 then return end
            end
        end
        if posts and posts.ground then return posts.ground(site,x,y,z) end
        return {x=x,y=y,z=z}
    end
    local equipped,ready={},{}
    local function give(h,preset)
        equipped[h]=if equipped[h] or preset~=1234 then "invalid" else true
    end
    local function native(name,sig,h,k,value)
        if name=="PED::GET_PED_CONFIG_FLAG" or name=="PED::SET_PED_CONFIG_FLAG" then
            local a=scene.roster[h]
            assert(h>0 and k==33 and a.owner==C.player and a.role=="raider")
            if name=="PED::GET_PED_CONFIG_FLAG" then return true end
            assert(value==false)
            positions[h].protected=true
        end
        if name=="ENTITY::GET_ENTITY_COORDS" and posts then
            local p=positions[h] or posts
            return p.x,p.y,p.z
        end
        if name=="PED::SET_PED_COMBAT_ABILITY" then
            assert(sig=="h,i32->" and k==2 and not ready[h] and h>0)
            ready[h]=true
        end
        return false
    end
    local npc={Director={new=director},LOADOUTS={POLICE_OFFICER=1234},give_loadout=give}
    local raid,_,standDown=Raid(C,npc,rt,ground,register,
        function() return true end,function() return false end,function() end,native)
    local function advance(ticks)
        for _=1,ticks do
            w.t+=.125
            local before=probes
            raid(w,scene,war,.125,#rt.actors-scene.raiders-war.lost)
            peak=math.max(peak,probes-before)
        end
        for _,p in ipairs(rt.actors) do
            if p.resident then assert(not equipped[p.h] and not ready[p.h],"modified a real resident")
            else
                assert(equipped[p.h]==true,"new fighter missing equipment or prepared twice")
                assert((ready[p.h]==true)==(p.owner==C.player),"Only player crew receive training on wave arrival")
            end
            if p.role=="raider" and p.owner==C.player then
                assert(positions[p.h].protected and not p.station and not p.homePost)
            end
        end
    end
    advance(15)
    assert(issued==0 and not scene.wave,"missing initial streaming grace")
    advance(41)
    assert(S.valid(w),site.label.." produced an invalid save")
    assert(issued==#rt.actors-residents and (saved or rt.dirtyAt<w.t))
    return w,scene,rt,advance,function() register(scene,-99,owner,"guard") end,standDown
end

-- The independent director installs a per-model candidate factory. Exercise
-- both friendly sides and verify attackers become sentries only after victory.
do
    local _,s,rt,advance,_,standDown=visit(18,0,false,nil,0,C.player,nil,true)
    advance(480)
    assert(s.raiders==12 and s.owner~=C.player)
    local occupy=standDown(s,C.player)
    rt.actors={}
    local nextScene={roster={},owner=C.player}
    occupy(nextScene)
    assert(#rt.actors==12)
    for _,a in ipairs(rt.actors) do
        assert(a.homePost and a.station and a.role=="guard" and nextScene.roster[a.h]==a)
    end
    local _,defense,_,advanceDefense=visit(18,0,true,nil,0,"Kolt",nil,true)
    advanceDefense(480)
    assert(defense.raiders==12 and defense.owner==C.player)
end

-- At La Cascara the director finished its opening pair just before the
-- old timer removed them. Give a first visit one actual fight, even if
-- fewer than two seconds remain, then keep its deadline on re-entry.
do
    local w,s,rt,advance=visit(18,0,false,nil,179,"Independent",{})
    local war=w.war
    assert(s.center.label=="La Cascara Motel" and war.extended and war.ends==269.125)
    assert(s.raiders==4 and #rt.actors==10 and war.nextPush<war.ends)
    local ends=war.ends
    advance(240)
    assert(s.raiders==8 and war.ends==ends and S.valid(w))
    advance(240)
    assert(s.raiders==12 and war.ends==ends and w.t<ends and S.valid(w))
    local copy=table.clone(war)
    visit(18,0,false,copy,w.t)
    assert(copy.ends==ends)
end

-- A narrow strip of solid ground by a live post is enough. Discard the
-- first snapped result several floors below the intended approach.
do
    local site=C.sites[38]
    local post={x=site.x+10,y=site.y+20,z=site.z-2}
    local attempts=0
    function post.ground(_,x,y,z)
        attempts+=1
        if attempts==1 then return {x=x,y=y,z=z-8} end
        if z==post.z and (x-post.x)^2+(y-post.y)^2<=19^2 then return {x=x,y=y,z=z} end
    end
    local w,s,rt,advance=visit(38,3,false,nil,0,"Kolt",post)
    -- Three fixed approaches per arrival precede the live dock probes.
    assert(s.center.label=="Carter Mining Boathouse" and attempts==12 and s.raiders==3)
    advance(240)
    assert(s.raiders==6 and w.war.ends==180 and not w.war.extended)
end

probes,arrivals,peak=0,0,0
local tested=0
local first={[3]=2,[4]=2,[5]=3,[6]=3,[7]=4,[8]=4,[10]=4,[12]=4}
for i,site in ipairs(C.sites) do
    if site.retired then continue end
    local attackers,posts=expected(i)
    local w,s,rt,advance=visit(i,0,false)
    assert(w.war.posts==posts and w.war.wave==attackers,site.label.." size mismatch")
    assert(w.war.released==first[attackers] and s.raiders==first[attackers],site.label.." sent the wrong opening group")
    assert(w.war.nextPush and #rt.actors==posts+s.raiders)
    advance(480)
    assert(w.war.released==attackers and not w.war.nextPush and S.valid(w))
    assert(s.raiders==attackers and #rt.actors==attackers+posts and rt.focus,site.label.." incomplete wave")
    tested+=1
end
assert(tested==C.siteCount)
assert(peak<=4 and probes<2*arrivals,"unbounded wave arrival search")
print("PASS 38 raids / accepted, ground probes, peak in one tick",arrivals,probes,peak)
-- Three losses add three ordinary guards to the player's ordered raid.
-- Stream out after one confirmed loss. The return restores only survivors.
do
    local war={site=18,uid=S.new(164).bases[18].head.uid,attacker=C.player,lost=0,defeated=0,ends=360,extra=3}
    local w,s,rt,advance=visit(18,0,false,war)
    advance(480)
    assert(w.war.posts==9 and s.raiders==12 and #rt.actors==21 and S.valid(w))
    war.lost=1
    local _,again,live,resume=visit(18,0,false,table.clone(war),w.t)
    resume(480)
    assert(again.raiders==12 and #live.actors==20)
end
-- Vary the actual faction models and the defending side.
local teams=table.clone(C.rivals)
table.insert(teams,C.player)
for _,owner in ipairs(teams) do
    for _,attacker in ipairs(teams) do
        if owner==attacker then continue end
        local i=1
        if owner~=C.player then
            for k,site in ipairs(C.sites) do
                if not site.retired and site.owner==owner then i=k break end
            end
            assert(C.sites[i].owner==owner)
        end
        local state,scene,cast,progress=visit(i,4,owner==C.player,nil,nil,attacker)
        assert(scene.raiders==first[state.war.wave])
        progress(480)
        assert(scene.raiders==state.war.wave and state.war.released==state.war.wave)
        for _,row in ipairs(cast.actors) do
            assert(row.owner==(if row.role=="raider" then attacker else owner))
        end
    end
end
local w,s,rt,advance=visit(33,4,false)
assert(w.war.wave==12 and s.raiders==4 and #rt.actors==10)
local deadline=w.war.nextPush
for _,n in ipairs({6,7,8}) do
    local a=rt.actors[n]
    a.killed=true a.down=true
    if a.role=="raider" then w.war.defeated+=1 else w.war.lost+=1 end
end
assert(w.war.defeated==2 and w.war.lost==1)
advance((deadline-17-w.t)*8-1)
assert(w.war.released==4 and #rt.actors==10,"reinforcements skipped the eight-second minimum")
advance(10)
assert(w.war.released==8 and s.raiders==8,"losses did not call the next four")
local nextPush=w.war.nextPush
advance((nextPush-w.t)*8-1)
assert(w.war.released==8 and s.raiders==8,"old casualties repeatedly called reserves")
advance(10)
assert(w.war.released==12 and s.raiders==12,"no timed push after 25 seconds")
advance(80)
assert(#rt.actors==18,"casualty replaced during the fight")
local _,again,live=visit(33,2,false,table.clone(w.war),w.t)
assert(again.raiders==10 and #live.actors==15,"return restored casualties")
local early=visit(33,0,false)
local cleared=table.clone(early.war)
cleared.defeated=cleared.released
local _,pause,defenders,continueRaid=visit(33,0,false,cleared,cleared.nextPush-25)
assert(pause.raiders==0 and #defenders.actors==6,"return during a lull lost the defenders or revived attackers")
continueRaid(16)
assert(pause.raiders==4 and cleared.released==8,"reserve group failed after a complete opening loss")
local resumed,fight,_,step,reinforce=visit(33,0,false,table.clone(early.war),early.t)
assert(resumed.war.nextPush==early.war.nextPush and fight.raiders==4,"streaming reset the timer or released reserves")
reinforce()
step(10)
assert(resumed.war.released==8 and fight.raiders==8,"fresh defenders did not call reinforcements")
resumed.war=nil
step(240)
assert(fight.raiders==8,"reinforcements arrived after resolution")
local legacy={site=33,uid=w.war.uid,attacker="Kolt",wave=3,lost=1,defeated=2,ends=180}
local _,old,prior=visit(33,0,false,legacy)
assert(old.raiders==1 and #prior.actors==3 and not legacy.posts,"upgraded a wave already underway")
local _,staff,crew,send=visit(33,6,true)
send(480)
assert(staff.raiders==12 and crew.focus and #crew.actors==19,"staff displaced the foreman")
local _,small,guards,wait=visit(30,8,false)
assert(small.raiders==4)
wait(240)
assert(small.raiders==8 and #guards.actors==16,"middle tier did not deliver two waves")
local _,busy,extras,reinforceBusy=visit(3,15,false)
reinforceBusy(480)
assert(busy.raiders==12 and #extras.actors==27,"busy site ignored actual defenders or exceeded the cap")
local _,crowded,locals,finish=visit(33,10,false)
finish(480)
assert(crowded.raiders==12 and #locals.actors==22,"existing defenders were replaced or duplicated")
print("PASS 38 footprints and heights, all faction pairings, La Cascara and Nova 4+4+4, 8-25 s timing, fresh posts, losses, re-entry and old saves")
