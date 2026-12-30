local V=require("../src/liveview")
local uid=4294967310
local id={uid=uid,name="A"}
local npc={h="npc",owner="Civilian",model="0xAB",identity=id,t=40}
local w={t=40,bases={}}
local rt={ready=true,actors={},me="me",x=0,y=0,z=1}
local state={}
local P={campaign=w,transient={npc=npc},identified={npc=uid},
    subject=function(h) return h=="npc" and not state.nonhuman end,
    sight=function() error("no sightings allowed") end}
local row={uid=uid,owner="Civilian",status="Met"}
local c={rt=rt,w=w,people=P,
    journal={index={[uid]=true},lookup=function(_,key) assert(key==uid) return row end},
    S={enabled=function(_,k) assert(k=="ambient") return not state.disable end,
        crew={find=function() return state.crew end},located=function() return state.known end},
    exists=function(h) return h=="npc" and not state.missing end,
    dead=function() return state.dead==true end,
    pos=function() return state.x or 6,8,1 end}
local queries=0
c.call=function(name,sig,h,k)
    queries+=1
    if name=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then
        assert(h=="me" and k=="npc") return not state.wall
    end
    assert(h=="npc")
    if name=="ENTITY::GET_ENTITY_MODEL" then return state.model or "0XAB" end
    if name=="ENTITY::IS_ENTITY_VISIBLE" then return not state.hidden end
    if name=="ENTITY::IS_ENTITY_ON_SCREEN" then return not state.offscreen end
    if name=="ENTITY::IS_ENTITY_OCCLUDED" then return state.occluded end
    if name=="PED::GET_PED_BONE_COORDS" then
        assert(sig=="h,i32,v3->v3")
        if state.badBone then return 0,0,0 end
        if k==0x34C53E77 then return 6,8,1.8 end
        assert(k==0x8133DE19)
        return 6,8,1
    end
    error("unexpected native "..name)
end
local game={world_to_screen=function(x,y,z)
    assert(x==6 and y==8)
    if state.invalid then return 0/0,0/0 end
    return state.u or .5,.7-(z-1)*.25
end}
local function find() return V.find(c,game,uid) end
local first=assert(find())
assert(first.distance==10 and first.x<.5 and first.x+first.w>.5 and first.y<.5 and first.y+first.h>.7)
state.u=.62
assert(find().x>first.x)
state.u=.99 assert(not find())
state.u=nil
for _,key in ipairs({"nonhuman","missing","dead","wall","offscreen","occluded","hidden","badBone","invalid","disable"}) do
    state[key]=true assert(not find(),key) state[key]=nil
end
state.x=100 assert(not find()) state.x=nil
state.model="0xBC" assert(not find()) state.model=nil
local before=queries
P.identified.npc=99 assert(not find()) P.identified.npc=uid
rt.scouts={actors={{h="npc"}}} assert(not find()) rt.scouts=nil
rt.enc={peer="npc"} assert(not find()) rt.enc=nil
rt.visit={actors={{h="npc",identity={uid=123}}}} assert(not find()) rt.visit=nil
c.w=table.clone(w) assert(not find()) c.w=w
rt.waiting=true assert(not find()) rt.waiting=nil
c.journal.index[uid]=nil assert(not find()) c.journal.index[uid]=true
row.status="Dead" assert(not find()) row.status="Met"
row.owner="Animal" assert(not find()) row.owner="Civilian"
w.t=999 assert(not find()) w.t=40
assert(queries==before and npc.t==40 and P.identified.npc==uid)
print("PASS live civilian projection, visibility, framing, stale handles, dead records, slot binding and no recognition writes")

P.transient={}
rt.guard=npc
assert(not find())
state.crew=id assert(find())
state.crew=table.clone(id) assert(not find())
rt.guard=nil
rt.scene={i=1,owner="M7",uid=uid,roster={npc=npc}}
rt.actors={npc}
w.bases[1]={head=id,owner="M7"}
npc.owner="M7" npc.role="head" npc.postModel=npc.model npc.model=nil
assert(not find())
state.known=true assert(find())
rt.scene.roster.npc=nil assert(not find()) rt.scene.roster.npc=npc
w.bases[1].owner="Other" assert(not find())
rt.scene=nil rt.actors={}
npc.role=nil
w.event={}
rt.visit={e=w.event,actors={npc}}
assert(find())
rt.visit.actors[2]={identity=id,h="another",model="0xAB"}
assert(not find()) rt.visit.actors[2]=nil
w.event={} assert(not find())
rt.visit={hunt=true,actors={npc}}
npc.huntLead=true w.job={active=true,hunt={}}
P.identified.npc=nil assert(not find())
P.identified.npc=uid assert(find())
print("PASS current bodyguard, site disclosure, changed ownership, visit lifetime, duplicate UID and hidden contract target")

-- Project the annotation in three viewports, including the two edges where it flips.
local yard=require("../src/yard")
for _,size in ipairs({{1280,720},{1024,768},{3440,1440}}) do
    local sw,sh=size[1],size[2]
    local k=math.min(sw*.90/1440,sh*.845/900)
    local l,t=(sw-1440*k)/2,(sh-900*k)/2+22*k
    for _,q in ipairs({{0,0},{.45,.45},{.9,.85}}) do
        local marks,labels=0,0
        local subject={name="Ari Bell",x=q[1],y=q[2],w=.1,h=.15,distance=8.1}
        local function onScreen(x,y) assert(x*k+l>=0 and x*k+l<=sw and y*k+t>=0 and y*k+t<=sh) end
        yard.live(subject,sw,sh,k,l,t,function(x,y,u,z)
            onScreen(x,y) onScreen(u,z)
            assert(math.abs(x-u)==11 and math.abs(y-z)==14)
            marks+=1
        end,function(s,x,y,w,c,f)
            onScreen(x,y) onScreen(x+w,y+f)
            assert(s==subject.name or s=="8 m")
            labels+=1
        end,function(n) return n end)
        assert(marks==4 and labels==2)
    end
end
print("PASS Live view name, distance and two paint strokes at screen edges")
