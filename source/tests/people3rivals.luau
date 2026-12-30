-- Standalone Luau test with a synthetic actor per tier.
local rivals=require("../src/rivals")
local rows={}
local function call(k,s,h,a)
    local row=rows[h]
    if k=="PED::IS_PED_HUMAN" then return true end
    if k=="PED::IS_PED_A_PLAYER" then return h=="player" end
    if k=="PED::IS_PED_INCAPACITATED" then return false end
    if k=="PED::GET_PED_MAX_HEALTH" then return row.max end
    if k=="ENTITY::GET_ENTITY_HEALTH" then return row.hp end
    if k=="PED::GET_PED_ACCURACY" then return row.aim end
    if k=="PED::SET_PED_MAX_HEALTH" then row.max=a end
    if k=="ENTITY::SET_ENTITY_HEALTH" then row.hp=a end
    if k=="PED::SET_PED_ACCURACY" then assert(s=="h,i32->") row.aim=a end
    if k=="PED::SET_PED_COMBAT_ABILITY" then assert(s=="h,i32->") row.ability=a end
    assert(k~="PED::SET_PED_COMBAT_ATTRIBUTES")
end
local apply=rivals(call,function(h) return rows[h]~=nil end,nil,{me="player"})
local function person(id,tier,trait,aim,hurt,special,job)
    local row={hp=100,max=100,aim=aim}
    rows[id]=row
    local a={identity={uid=id,tier=tier,trait=trait},h=id}
    apply(a,hurt,job,special)
    return row,a
end
assert(not person(8,3,"Bold").ability,"A personal rival alone is still an ordinary fighter")
local one=person(1,1,"Cautious",nil,nil,nil,{active=true,rank="Enforcer",uid=1})
local two=person(2,2,"Resourceful",nil,nil,nil,{active=true,rank="Captain",uid=2})
local three,a=person(3,3,"Bold",nil,nil,"Boss")
assert(one.aim==42 and one.ability==1 and one.max==200)
assert(two.aim==61 and two.ability==2 and two.max==300)
assert(three.aim==80 and three.ability==2 and three.max==400)
three.hp=3
apply(a,false,nil,"Boss")
assert(three.hp==3)
local body=person(4,3,"Bold",93,nil,"Bodyguard")
assert(body.aim==93 and body.max==200 and body.ability==2)
assert(not person(5,2,"Bold",nil,true,"Boss").ability)
assert(not person("player",3,"Bold",nil,nil,"Boss").ability)
assert(not person(7,nil,"Bold").ability)
print("PASS special roles only, preserved marksmanship, no restacking or player buffs")
