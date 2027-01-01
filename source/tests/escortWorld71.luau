-- Two independent bodyguard markers through reversals of slot order.
local lib=require("../release/Perpetuity/scripts/lib/inperpetuity_content")
local factory,C,cfg=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local S=factory(C,cfg)
local function noop() end
local function count(t)
    local n=0
    for _ in pairs(t) do n+=1 end
    return n
end
local function run(attached)
    local marks,labels,keys={},{},{}
    local serial,reads=0,0
    local function add(_,h)
        serial+=1
        marks[serial]=h
        return serial
    end
    local tracker={add_coord_blip=add,remove_blip=function(_,id)
        assert(marks[id],"marker double release")
        marks[id]=nil
    end,cleanup=noop,tick=noop,set_blip_coords=function() return true end}
    if attached then tracker.add_entity_blip=add end
    local nav={BlipTracker={new=function() return tracker end},COLORS={RED=1}}
    local function pos(h)
        reads+=1
        return if h=="a" then 4 else 9,10,11
    end
    local vise={
        joaat=function(text) return tonumber(string.match(text,"(%d+)$")) end,
        native={call=function(name,_,id,key)
            if name=="MAP::_BLIP_SET_TEXT_BY_HASH" then
                assert(marks[id] and labels[key])
                keys[marks[id]]=key
            end
            if name=="MAP::DOES_BLIP_EXIST" then return true end
        end},
        gameui={text_set=function(k,v) labels[k]=v return true end,
            text_clear=function(k) assert(labels[k]) labels[k]=nil end,map={}}
    }
    local m=lib.mapMarkers(vise,nav,C,noop,S,cfg)
    local w={t=100}
    local a={h="a",identity={uid=1,name="Briar"}}
    local b={h="b",identity={uid=2,name="Dale"}}
    local first,second=if attached then "a" else 4,if attached then "b" else 9
    local function both()
        m.bodyguard(w,a,pos)
        m.bodyguard(w,b,pos,2)
    end
    both()
    assert(count(marks)==2 and count(labels)==2 and keys[first]~=keys[second])
    assert(labels[keys[first]]:find("Briar") and labels[keys[second]]:find("Dale"))
    for i=1,60 do w.t+=.002 both() end
    assert(serial==2 and reads<6,"recreated stationary shields or read every tick")
    a.needsAid=true
    both()
    assert(labels[keys[first]]:find("First aid") and not labels[keys[second]]:find("First aid"))
    assert(count(marks)==2 and count(labels)==2)
    m.bodyguard(w,b,pos)
    m.bodyguard(w,nil,pos,2)
    assert(count(marks)==1 and count(labels)==1 and labels[keys[second]]:find("Dale"))
    b.missing=true
    m.bodyguard(w,b,pos)
    assert(count(marks)==0 and count(labels)==0)
    b.missing=false
    both()
    m.stop()
    assert(count(marks)==0 and count(labels)==0)
end
run(true)
run(false)
print("PASS attached and coordinate shields, per-guard first aid, migration, stationary budgets and cleanup")
