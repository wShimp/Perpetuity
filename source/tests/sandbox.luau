-- Standalone, offline, on the same eleven modules as the installer.
local package=require("../release/Perpetuity/scripts/InPerpetuity")
local Systems,C,cfg,_,Display=table.unpack(package)
local people=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local personnel=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local content=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
local B=require("../release/Perpetuity/scripts/lib/inperpetuity_extended").sandbox
local opt,wall=people.options,personnel.wallOptions
local S=Systems(C,cfg)
local function no() return false end
local pad={gate=no,down=no,pressed=no,bind=function() return "F3" end,move=function() return 0,0 end}
local first=S.new(720)
local guesses=0
local host={language=function() guesses+=1 return "es-MX" end}
opt.load(first,pad,C,host)
assert(first.options.language=="es" and guesses==1)
first.options.language="en"
opt.load(first,pad,C,host)
assert(first.options.language=="en" and guesses==1,"must respect saved language")
for _,tag in ipairs({"fr-CA","FR","zh-CN",false}) do
    first.options={}
    opt.load(first,pad,C,{language=function() return tag end})
    assert(first.options.language==(if tag=="fr-CA" or tag=="FR" then "fr" else "en"))
end
first.options={}
opt.load(first,pad,C,{language=function() error("offline") end})
assert(first.options.language=="en")
print("PASS language detection, saved preferences, unsupported and unavailable host")
local w=S.new(721)
w.options={nameSize=100,easy=true,sbOptics=true,sbGod="true",sbWin=1}
opt.load(w,pad,C)
assert(w.options.sbOptics==nil,"old instant optics settings must be dropped")
local flags={"sbGod","sbAmmo","sbAim","sbWin","sbEmpty","sbClaim","sbIncome","sbWages","sbTrust","sbHome"}
local ui={tab=7,category=1,features=1,pointer={free=true,hover="cat:5"},
    progress={row=function()return {"Saving","Per save",""} end},updates={state="Idle"}}
local saves,fail,updates=0,false,0
S.guard={assists=function() updates+=1 end}
local function apply()
    opt.apply(ui,w,S,cfg,{},function() saves+=1 return not fail end,pad,{})
end
local function view()
    local v={}
    opt.view(v,w,S,cfg,ui,"test",{},pad,C)
    if not ui.classic then wall.view(ui,v) end
    return v
end
local function click(id,dx,dy)
    ui.pointer.free=id~=nil ui.pointer.hover=id
    local x,y,enter=wall.input(ui,dx or 0,dy or 0,id~=nil)
    opt.input(ui,y,x,enter,pad,C,apply)
    return view()
end
local v=click("cat:5")
assert(v.category==5 and v.sandbox and #v.settings==#flags+1 and saves==0)
local locale=personnel.modules.locale
for _,lang in ipairs({"fr","es"}) do
    locale.select(lang,C)
    assert(locale.text("Sandbox")~="Sandbox")
    for _,row in ipairs(v.settings) do
        assert(locale.text(row[1])~=row[1] and locale.text(row[3])~=row[3],lang.." "..row[1])
    end
end
locale.select("en",C)
for i,key in ipairs(flags) do
    assert(v.settings[i][2]=="Off" and not w.options[key],key)
    v=click("opt:"..i)
    assert(v.settings[i][2]=="On" and w.options[key],key)
end
assert(saves==#flags and updates==3,"only guard switches should refresh the active pair")
local saved=table.clone(w.options)
opt.load(w,pad,C)
for i,k in ipairs(flags) do assert(w.options[k]==true,k) end
assert(w.options.easy and w.options.nameSize==100)
fail=true
local prior=w.options
assert(click("opt:1").optionError and w.options==prior)
assert(click("opt:"..(#flags+1)).optionError and w.options==prior and updates==3)
fail=false
assert(not click("opt:"..(#flags+1)).optionError)
for i,k in ipairs(flags) do assert(w.options[k]==nil) end
assert(w.options.easy and w.options.nameSize==100)
local other=S.new(725)
opt.load(other,pad,C)
assert(not other.options.sbGod and updates==4)
S.guard=nil
w.options=saved
assert(click(nil,-1).category==4)
assert(click(nil,1).category==5 and click(nil,0,1).selected==1)
local K=personnel.modules.gameplay.classic(personnel,people,content,Display)
ui={tab=7,option=29,tabs=false,classic=true}
local function key(name)
    K.input.controls(ui,w,S,C,{},nil,pad,.016,function(k,p) return k==name or p==name end,{action=apply})
end
key("A")
assert(view().sandbox and view().settings[1][2]=="On")
key("A") assert(not w.options.sbGod and w.options.sbAmmo)
key("DOWN") key("ENTER") assert(not w.options.sbAmmo and w.options.sbAim)
key("B") assert(not ui.sandbox and ui.option==29)
print("PASS Sandbox / 10 switches, rollback, reset, campaign isolation and both input paths")

local function holdings(seed)
    local state=S.new(seed)
    state.options={}
    local base=S.land(state,"Independent")[1]
    assert(S.change(state,base,C.player,state.bases[base].head.uid,"Dispute"))
    return state,base
end
local function raid(seed,attacker,defender,result,assist)
    local state=holdings(seed)
    state.options.sbWin=assist
    local i=S.land(state,defender)[1]
    local f=state.families[attacker]
    local supplies,men=f.supply,f.men
    state.war={site=i,uid=state.bases[i].head.uid,attacker=attacker,lost=1,defeated=1,support=0}
    local outcome=S.resolve(state,result)
    assert(not state.war and f.supply<supplies and f.men<men)
    return state.bases[i].owner,outcome
end
for i=1,18 do
    local owner,result=raid(i,C.player,"M7",nil,true)
    assert(owner==C.player and result=="taken")
    owner,result=raid(i,"M7",C.player,nil,true)
    assert(owner==C.player and result=="held")
    assert(raid(i,"M7","S4S",nil,true)==raid(i,"M7","S4S",nil,false))
end
assert(raid(72,C.player,"M7",false,true)==C.player)
assert(raid(72,"M7",C.player,true,true)==C.player)
assert(raid(72,C.player,"M7",false,false)=="M7")
assert(raid(72,"M7",C.player,true,false)=="M7")
print("PASS live and remote raids / both sides, losses honored, unrelated wars unchanged")

local function claim(attack,assist,expected)
    local state=holdings(37)
    local i=S.land(state,"M7")[1]
    local b=state.bases[i]
    state.options[assist]=true
    if attack then state.war={site=i,attacker=C.player,uid=b.head.uid} end
    assert(S.takedown(state,i,b.head.uid,{{uid=504001,unnamed=true}}))
    local cl=state.claim
    cl.roll=100
    assert((S.odds(cl,state)==100)==expected)
    assert((S.progress(cl,state):find("100%%")~=nil)==expected)
    assert(not S.secure(state,i,0,0))
    local finished,won=S.secure(state,i,0,cfg.exitRange)
    assert(finished and won==expected and not state.claim)
end
claim(true,"sbWin",true)
claim(false,"sbWin",false)
claim(false,"sbClaim",true)
assert(S.odds({vacant=true,guards={}}, {options={sbClaim=true}})==0)
print("PASS takeover roll, live raid credit, exit boundary and vacancy gate")

local state,i=holdings(199)
local o=state.options
o.sbEmpty=true
assert(B.empty(state,i))
assert(not B.empty(state,i,{i=i}))
assert(B.empty(state,i,{i=i,quiet=true}))
for _,k in ipairs({"claim","war","job"}) do
    state[k]={site=i,active=true}
    assert(not B.empty(state,i))
    state[k]=nil
end
state.bases[i].tasks=2 assert(not B.empty(state,i)) state.bases[i].tasks=nil
o.sbEmpty=nil assert(not B.empty(state,i))
local M=S.crew
local p=state.bases[i].head
p.originCrew="Civilian" p.trust=1 p.trait="Resourceful"
local before=M.budget(state)
assert(before.gross>0 and before.wages>0)
o.sbIncome=true o.sbWages=true
local after=M.budget(state)
assert(after.gross==2*before.gross and after.wages==0 and after.wage==0)
do
    local view=require("../src/siteview")
    local sites={crew=M,located=no}
    local map={kind=function() return "Operation" end,timing=no}
    local rival=S.land(state,"Independent")[1]
    assert(view.operation(state,C,sites,map,{},i,no,no).rate==after.gross)
    assert(view.operation(state,C,sites,map,{},rival,no,no).rate==C.sites[rival].rate)
    local sample=holdings(201)
    sample.options.sbIncome=true
    local site=S.land(sample,"Independent")[1]
    local base=sample.bases[site]
    assert(S.change(sample,site,C.player,base.head.uid,"Takeover"))
    sample.world=base.vacantUntil
    S.update(sample,0,0,0)
    local received=false
    for _,msg in ipairs(sample.feed) do
        if msg.text==C.sites[site].label.." is yours. $"..M.rate(sample,site).." per cycle." then received=true end
    end
    assert(received,"arrival must announce the owner's actual site rate")
    print("PASS Sandbox income on the map and takeover notice")
end
local raw=state.pending
state.signingFees=50
assert(M.takeHome(state,500,1,1)==450 and state.pending==raw)
o.sbTrust=true
M.paid(state,i,1) assert(p.trust==2)
state.hq=i M.paid(state,i,1) assert(p.trust==4)
M.paid(state,i,1) assert(p.trust==5)
state.homeMoveAt=state.world+3600
assert(M.homeWait(state))
o.sbHome=true assert(not M.homeWait(state))
o.sbHome=nil assert(M.homeWait(state))
print("PASS site exceptions, double output, payroll, Trust and home cooldown")

local seen,visible,center=0,true,true
local look=content.sight(function(k)
    if k:find("CAMERA::",1,true) then return 0,0,0 end
    if k:find("ON_SCREEN",1,true) then return true end
    return visible
end,{x=0,y=0,z=0,me=1},no,function()return true end,no,function()return 0,10,0 end,
    {world_to_screen=function()return if center then .5 else .8,.5 end})
local watcher={subject=function()return true end,closeEnough=function()return true end,sight=function()seen+=1 end}
local function lens(t) look(watcher,t,150,30,{h=2},true,true) end -- obsolete extra arg cannot bypass dwell
lens(0) assert(seen==0)
visible=false lens(.1) assert(seen==0)
visible=true center=false lens(.2) assert(seen==0)
center=true lens(.3) lens(.5) lens(.7) lens(.94) assert(seen==0)
lens(.97) assert(seen==1)
print("PASS optics requires uninterrupted focus even after an upgrade")
