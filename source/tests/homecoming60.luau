-- Bound party and owned-station behavior on the packed controller.
-- The entities below exist only in this fixture.
local create=require("../release/Perpetuity/scripts/lib/inperpetuity_people").localSpawns
local C=require("../src/catalog")
local me,body,staff,sentry,foe=string.rep("m",16),string.rep("b",16),string.rep("s",16),string.rep("d",16),string.rep("x",16)
local group=0x7E003FD0
local rows={
    [me]={model="P",g=777},[foe]={model="R",g=122},
    [staff]={model="S",g=111},[body]={model="B",g=777},
    [sentry]={model="D",g=111},
}
local clears,interrupts=0,0
local function exists(h) return rows[h]~=nil end
local function dead(h) return rows[h].dead==true end
local function pos(h) return rows[h].x or 4,0,rows[h].z or 0 end
local hook
local function api(k,sig,h,b,c)
    if hook then
        local covered,value=hook(k,sig,h,b,c)
        if covered then return value end
    end
    local r=rows[h]
    if k=="ENTITY::GET_ENTITY_MODEL" then return r.model end
    if k=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return r.g end
    if k=="PED::GET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH" then return r.base or r.g end
    if k=="PED::SET_PED_RELATIONSHIP_GROUP_HASH" then r.g=b return end
    if k=="PED::SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH" then r.base=b return end
    if k=="PED::ADD_RELATIONSHIP_GROUP" then buffer.writeu32(b,0,h) return true end
    if k=="PED::_IS_REGISTERED_RELATIONSHIP_GROUP" then return false end
    if k=="PED::SET_RELATIONSHIP_BETWEEN_GROUPS" then assert(b==group and (c==777 or c==group)) return end
    if k=="PED::GET_RELATIONSHIP_BETWEEN_PEDS" then return 1 end
    if k=="PED::_GET_BLOCKING_OF_NON_TEMPORARY_EVENTS" then return r.blocked==true end
    if k=="PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS" then r.blocked=b return end
    if k=="PED::GET_CURRENT_TARGET_FOR_PED" or k=="PED::GET_MELEE_TARGET_FOR_PED" then error("unsafe poll") end
    if k=="PED::_IS_PED_TARGETTING_ENTITY" then return r.target==b end
    if k=="PED::IS_PED_IN_COMBAT" then return r.fighting==b end
    if k=="PED::_REMOVE_TARGET" then
        assert((b==body or b==me) and (h==sentry or h==staff))
        interrupts+=1 r.target=nil return
    end
    if k=="PED::IS_PED_INCAPACITATED" then return r.down==true end
    if k=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return h==staff or r.mission==true end
    if k=="PED::IS_PED_A_PLAYER" then return h==me end
    if k=="PED::IS_PED_HUMAN" then return true end
    if k=="PED::_IS_PED_A_COP" then return r.cop==true end
    if k:sub(1,6)=="TASK::" then error("unexpected task") end
    return false
end
local L=create(C,{},api,exists,dead,pos,nil,string.upper,function() end)
local s={i=11,center=C.sites[11],owner=C.player,roster={},uid=126}
local rt={me=me,scene=s,asyncCandidates=true,actors={},ready=true,x=0,y=0,z=0}
rt.guard={h=body,model="B",identity={uid=471},owner=C.player,post="Bodyguard",crewSite=0}
L.prepare(rt,0)
local d={h=sentry,role="head",model="D",homePost=true,owner=C.player,onDuty=true,identity={uid=s.uid}}
rt.actors={d} rt.focus=sentry s.roster[sentry]=d
L.affinity(d,sentry,me,11,true)
local a=assert(L.standby(s,staff,me))
assert(a.station and d.station and rows[staff].g==group and rows[sentry].g==group)
local npc={clear_tasks=function(h,hard) assert(h==sentry and hard) clears+=1 end}
local function visit(t)
    L.duty(d,me,t,npc,s.roster,nil,rt)
    assert(L.checkPost(s,a,me,t,rt.guard))
end
-- A scripted combat override can bypass a friendly group. Only remove
-- verified targets, and never assign or interrupt a borrowed worker.
rows[sentry].target=body rows[sentry].fighting=body rows[staff].target=body
visit(1)
assert(interrupts==2 and clears==1,"scripted attack on the active bodyguard was allowed")
visit(2)
assert(interrupts==2 and clears==1)
s.battle="S4S" d.against=foe
rows[sentry].target=body rows[sentry].fighting=foe
visit(3)
assert(interrupts==3 and d.against==foe and clears==1,"broke a real defense order")
rows[sentry].target=foe rows[staff].target=foe
visit(4)
assert(interrupts==3 and clears==1)
rows[sentry].target=body rows[sentry].fighting=body rows[staff].target=body
rows[body].model="CHANGED"
visit(5)
rows[body].model="B" rows[body].dead=true
visit(6)
rows[body].dead=nil rt.guard.owner="S4S"
visit(7)
assert(interrupts==3 and clears==1,"stale or hostile party member received friendly protection")
rt.guard.owner=C.player rows[sentry].target=me rows[sentry].fighting=me rows[staff].target=me
visit(8)
assert(interrupts==5 and clears==2,"lost the original player override")
s.battle=nil rows[sentry].fighting=nil
print("PASS bodyguard and player, live raid, borrowed worker, stale and hostile exclusions")

-- A real director owns the speaker. Its mission flag is expected. Never
-- borrow a background worker, alter the voice or interrupt other speech.
local w={t=10,bases={[11]={owner=C.player,head=d.identity}}}
local guests={sentry}
s.guest={peds=function() return guests end}
local requests={}
local busy={}
local counted=0
hook=function(k,sig,h,b,c)
    counted+=1
    if k=="AUDIO::PLAY_PED_AMBIENT_SPEECH_NATIVE" then
        assert(sig=="h,buf->b" and (h==sentry or h==body))
        assert(buffer.len(b)==0x48)
        assert(buffer.readu32(b,0x14)==0 and buffer.readi32(b,0x18)==-1)
        assert(buffer.readu32(b,0x1C)==0xA7D938A5 and buffer.readu32(b,0x24)==4)
        assert(buffer.readu32(b,0x28)==2 and buffer.readstring(b,0x2C,16)==me)
        assert(buffer.readu32(b,0x40)==2 and buffer.readu32(b,0x44)==0x10101)
        table.insert(requests,{h,buffer.readu32(b,0x10)})
        return true,not busy.refused
    end
    if k=="CAMERA::IS_GAMEPLAY_CAM_RENDERING" then return true,not busy.camera end
    if k=="PED::IS_PED_READY_TO_RENDER" then return true,true end
    if k=="PLAYER::GET_PLAYER_WANTED_LEVEL" then return true,busy.wanted or 0 end
    if k=="AUDIO::_IS_ANY_SCRIPTED_CONVERSATION_ONGOING" then
        assert(sig=="b->b" and h==false)
        return true,busy.script==true
    end
    if k=="AUDIO::_IS_ANY_SPEECH_OR_CONVERSATION_PLAYING" then return true,busy.talking==true end
    if k=="AUDIO::IS_ANY_SPEECH_PLAYING" then return true,h==busy.speech end
    if k=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return true,not busy.wall end
    if k=="AUDIO::IS_AMBIENT_SPEECH_DISABLED" and busy.unknown then return true,nil end
end
local function step()
    w.t+=1 L.welcome(w,rt)
end
local function veto(r,key,v)
    local old=r[key]
    r[key]=v step() r[key]=old
    assert(#requests==0,"unexpected voice for "..key)
end
rows[sentry].mission=true
d.calmUntil=nil
veto(s,"owner","S4S") veto(s,"battle","S4S") veto(s,"handoff",15)
veto(w.bases[11],"owner","S4S") veto(w.bases[11],"vacantUntil",17)
veto(d,"owner","S4S") veto(d,"onDuty",false) veto(d,"resident",true) veto(d,"identity",nil)
veto(d,"against",foe) veto(d,"intruder",foe) veto(d,"prone",true) veto(d,"role","raider")
veto(rt,"ready",false) veto(rt,"visit",{}) veto(rt,"car","car")
veto(rt,"namedResident",function() return true end)
veto(rows[sentry],"model","CHANGED") veto(rows[sentry],"g",99)
veto(rows[sentry],"z",3) veto(rows[sentry],"x",9) veto(rows[sentry],"cop",true)
veto(rows[sentry],"dead",true) veto(rows[sentry],"fighting",string.rep("\0",16))
veto(rows[me],"fighting",string.rep("\0",16))
veto(busy,"wanted",1) veto(busy,"camera",true) veto(busy,"wall",true) veto(busy,"unknown",true)
veto(busy,"script",true) veto(busy,"talking",true) veto(busy,"speech",sentry) veto(busy,"speech",me)
guests[1]=staff step() guests[1]=sentry
assert(#requests==0,"spoke through an untracked actor")
step()
assert(#requests==1 and requests[1][1]==sentry and requests[1][2]==0x9123729A,"friendly arrival cue")
local before=counted
for _=1,50 do step() end
assert(counted==before and #requests==1,"rechecked a completed visit")
s.welcomed=nil step()
assert(#requests==1,"reopening the site bypassed the return cooldown")
rt.scene=nil
rt.guard.needsAid=true step()
rt.guard.needsAid=nil rt.guard.guardFight=foe step()
rt.guard.guardFight=nil rows[body].x=40 step()
assert(#requests==1,"bodyguard spoke when busy or across the street")
rows[body].x=3 busy.refused=true step()
assert(#requests==2 and requests[2][1]==body and requests[2][2]==0x9C023ECA)
for _=1,200 do step() end
assert(#requests==2,"unavailable voice retried repeatedly")
rt.scene=s busy.refused=false step()
assert(#requests==3 and requests[3][1]==sentry and requests[3][2]==0x9123729A)
assert(clears==2 and interrupts==5,"speech interrupted an AI task")
print("PASS native greeting request, own voice, return cooldown, companion, no repeats or interference")

