-- Exercise the compiled encounter and journal path. No game, profiles or saves.
local Systems,C,cfg=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local library=require("../release/Perpetuity/scripts/lib/inperpetuity_people")
local Journal=require("../src/history")
local S=Systems(C,cfg)
local w=S.new(7777)
w.options={nameRange=40}
local storage={}
local j=Journal.new({get=function(k) return storage[k] end,set=function(k,v) storage[k]=v return true end})
S.bindNames(w,j)
local rt={me=string.rep("P",16),actors={},dirtyAt=1e8,lightReports=true,x=0,y=0,z=0}
local rows={}
local function native(op,sig,a,b)
    local row=rows[a]
    if op=="ENTITY::IS_ENTITY_A_PED" or op=="PED::IS_PED_HUMAN" then return row~=nil end
    if op=="ENTITY::GET_ENTITY_MODEL" then return row.id end
    if op=="PERSCHAR::_GET_PERSCHAR_INDEX_FROM_PED_INDEX" and row.info then return a end
    if op=="PERSCHAR::_GET_PERSCHAR_INFO_HASH" then return row.info end
    if op=="PLAYER::_GET_DISCOVERABLE_NAME_STRING_FOR_ENTITY" then return row.label end
    if op=="PED::_GET_IS_PED_SAYING_HELLO_TO_PED" then return row and row.hello or false end
    if op=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return true end
    return false
end
local target
local function exists(h) return rows[h]~=nil end
local function no() return false end
local function pos() return 6,0,0 end
local P=library.people(C,S,w,j,rt,native,exists,no,pos,no,function() return target end,{},string.upper,function() return 6 end,{})
local function sight(id,name,label,info,hello)
    local h=string.format("%016d",#rows+1)
    table.insert(rows,h)
    rows[h]={id=id,label=label,info=info,hello=hello}
    if hello then
        target=h w.t+=1 P.scan(false)
    else P.sight(h,pos()) end
    local a=assert(P.transient[h])
    local uid=a.identity.uid
    local row=assert(j:lookup(uid))
    assert(row.name==S.displayName(a.identity) and row.status==(if hello then "Met" else "Seen"))
    if name then
        assert(row.name==name and a.nativeName and P.namedResident(h),row.name)
    else
        assert(not a.nativeName and not P.namedResident(h) and row.name:find(" "))
    end
    return row
end
-- VISE 1.2 model_hash64 on cs_mandy, cs_cal, cs_boobie_ike and cs_brian_heder.
local mandy="0x95460BFDB3907738"
local cal="0x78B26FDE46360CD8"
local m=sight(mandy,"Mandy",nil,nil,true)
local c=sight(cal,"Cal Hampton","Stranger")
sight("0X1AC332332A7E7C3F","Boobie Ike","Unknown")
sight("0xB6912A80ED6C91A8","Brian Heder",nil,nil,true)
assert(c.uid~=m.uid and m.uid<2^32 and c.uid<2^32)
-- The same dedicated model does not imply the same saved person. A real
-- per-entity name wins, and only PERSCHAR IDs grant persistent identities.
local other=sight(mandy,"Different Actor","Different Actor")
assert(other.uid~=m.uid and j:lookup(m.uid).name=="Mandy")
local p=sight(cal,"Cal Hampton",nil,12345)
assert(p.uid==2^32+12345 and sight(cal,"Cal Hampton",nil,12345).uid==p.uid)
local id=next(library.ambient)
local first=sight(id)
local second=sight(id)
assert(first.uid~=second.uid and first.name~=second.name)
local unrelated=sight(id,"Bridget Smith","Bridget Smith")
assert(j:save())
local restored=Journal.new(j.storage)
assert(restored:lookup(m.uid).name=="Mandy" and restored:lookup(p.uid).name=="Cal Hampton")
assert(restored:lookup(first.uid).name==first.name and restored:lookup(unrelated.uid).name=="Bridget Smith")
print("PASS story names on contact, sighting and reload, personal label precedence, separate UIDs, shared civilian models")

local site=w.bases[8]
local member=S.identity(w,site.owner)
local actor={h="contact",owner=site.owner,identity=member,role="guard"}
member.grudge=0
P.memory.peace(member)
assert(P.memory.peace(member))
rt.scene={i=8,owner=site.owner,roster={contact=actor}}
assert(P.disposition(actor.h,member.uid)=="Ally")
rt.scene.battle=C.player
assert(P.disposition(actor.h,member.uid)=="Hostile" and S.peaceful(member.uid)=="Ally")
rt.scene.battle=nil
assert(P.disposition(actor.h,member.uid)=="Ally")
print("PASS personal ally, opposing raid post, preserved personal history for ordinary members")
