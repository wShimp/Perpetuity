-- Synthetic data only. VISE tags, optional objectives and a waiting offer.
local Tag=require("../src/campaigntags")
local Progress=require("../src/progress")
local G=require("../src/fieldguide")
local markers=require("../src/markers")
local raw={["SAVE0001.campaign"]={jobs=25},["SARC0001.campaign"]={jobs=16}}
local gen,tag,err=1,nil,nil
local db={get=function(k)return raw[k] end,set=function(k,v) raw[k]=v return true end,
    keys=function() local a={} for k in pairs(raw) do table.insert(a,k) end return a end}
local mock={storage=db,gameui={save_get=function()return gen,tag,err end,
    save_set=function(_,g,v) assert(g==gen) tag=v return true end}}
local t=Tag(mock)
local write=mock.gameui.save_set
mock.gameui.save_set=function()return false end
for _=1,4 do assert(not t.create(1,nil)) end
assert(raw.PerpetuityTagCounter1==2)
mock.gameui.save_set=write
assert(t.create(1,nil)=="SAVE0002" and tag=="SAVE0002")
assert(not t.create(1,nil) and not t.create(2,tag))
err="not_read"
assert(not t.create(1,tag))
err=nil
local old=tag
local p=Progress.open(mock,old,"campaign",print)
p.split=function()return t.create(1,old) end
local edit={}
p.choose(edit)
assert(#edit.choices==5)
p.select(edit,-1)
assert(edit.choices[edit.cursor].split)
local function saved() return true end
assert(not p.commit(edit,saved,false) and tag==old)
assert(p.commit(edit,saved,false) and tag=="SAVE0003" and p.owner==old)
assert(Progress.open(mock,tag,"campaign",print).owner==tag)
assert(raw["SARC0001.campaign"].jobs==16 and raw["SAVE0001.campaign"].jobs==25)
gen,tag=2,"SARC0001"
assert(select(3,t.read()) and not t.create(2,tag),"never trust an inherited physical slot name")
local reset,status,sent
mock.events={on=function(_,f)reset=f end,emit=function(_,v)sent=v.open end}
mock.exports={provide=function(_,f) status=f end}
local tries,clears=0,0
mock.native={call=function(n,_,id)
    if n=="VISE::_SHOW_OBJECTIVE" then tries+=1 return if tries==1 then 0 else 42 end
    if n=="VISE::_CLEAR_OBJECTIVE" then assert(id==42) clears+=1 end
    if n=="MAP::DOES_BLIP_EXIST" or n=="MAP::_IS_STORED_ROUTE_TO_BLIP" then return true end
end}
local g=G.open(mock,"test")
g.menu(true)
assert(sent and status().menu_open)
reset()
assert(g.restore() and not g.restore())
g.menu(false)
local w={t=0,options={},job={uid=11,fee=100,name="Kai",hunt={x=101,y=230,z=3,label="Docks"}}}
local rt={x=10,y=14}
g.tick(w,rt,{})
assert(tries==0)
w.options.guidance=true
g.tick(w,rt,{})
w.t=1 g.tick(w,rt,{}) assert(tries==1)
w.t=2 g.tick(w,rt,{}) assert(tries==2)
w.options.guidance=false g.tick(w,rt,{}) assert(clears==1)
local created,removed=0,0
local captions=0
mock.joaat=function(s) return if s=="perpetuity_map_site_41" then 6141 else 6100 end
mock.gameui.text_set=function(key,detail)
    assert(key==6141 and detail:find("Kai")) captions+=1 return true
end
mock.gameui.text_clear=function() end
local tracker={add_coord_blip=function()created+=1 return 77 end,
    remove_blip=function(_,id) assert(id==77) removed+=1 end}
local map=markers(mock,{BlipTracker={new=function()return tracker end},COLORS={YELLOW=1}},{player="Crew",sites={}},print)
assert(not map.offer(w,true,0,0,false))
map.relabel()
assert(captions==2,"offers need their own officer-safe caption and a language refresh")
w.t+=.5 assert(map.offer(w,true,8,0,false) and not w.job.active)
w.t+=.5 assert(not map.offer(w,true,16,0,false))
map.offer(w,false,0,0,false)
assert(created==1 and removed==1)
print("PASS independent VISE tags, split confirmation, legacy migration, objective retry, map offers")
