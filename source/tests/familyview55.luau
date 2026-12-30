-- Standalone from tests/ via luau familyview55.luau
local render=require("../src/familyview")
local names,marks,highlight,projects={},0,0,0
local function bounds(x,y,w,h)
    assert(x>=0 and y>=108 and x+w<=1440 and y+h<=790, `Outside crew wall at {x}, {y}, {w}, {h}`)
end
local function rect(x,y,w,h,c)
    bounds(x,y,w,h)
    error("Unexpected frame on the crew wall")
end
local function line(x,y,a,b) bounds(x,y,0,0) bounds(a,b,0,0) end
local function dot(x,y,r,c)
    bounds(x-r,y-r,2*r,2*r)
    if x>=485 and x<600 and y>=370 and y<430 and r==6 and c=="accent" then highlight+=1 end
end
local function badge(kind,x,y,r) dot(x,y,r) marks+=1 end
local function face(size) return size end
local function width(text,f) return #text*f*.53 end
local function label(text,x,y,w,c,f)
    assert(type(text)=="string" and not text:find("PRIVATE",1,true),tostring(text))
    bounds(x,y,w,f)
    names[text]=(names[text] or 0)+1
end
local function paragraph(text,x,y,w,c,f,pitch,maximum)
    assert(maximum>=1)
    label(text,x,y,w,c,f)
    local height=math.min(math.ceil(width(text,f)/w),maximum)*pitch
    bounds(x,y,w,height)
    return y+height
end
local function locator(x,y,w,h,z)
    bounds(x,y,w,h)
    return function(pin)
        projects+=1
        return x+32+(pin.id%6)*59,y+38+math.floor(pin.id/6)*59
    end
end
local function draw(t,m)
    table.clear(names)
    marks,highlight,projects=0,0,0
    render({title="Guardia Brothers",tree=t,memory=m},
        rect,line,dot,label,paragraph,label,face,width,badge,{GB="accent"},
        "ink","panel","rule","white","body","muted","blue","mint","red","gold","pink","lilac",
        {Bold="Stronger in turf wars"},{Bold="Improves daily income"},locator)
    assert(names["$5,000"] and names["-$105"] and names["+$140"] and names["$40"])
    assert(names["Guardia Brothers"]==1 and not names["View Tree"])
end

local checked=0
for _,crew in ipairs({false,true}) do
    local t={crew=crew,id="GB",posts={},pins={},profile="A profile with a long description    /    Twice as long as a normal profile",
        members=11,supply=81,rate=140,upkeep=40,reserve=5000,cashLabel="Patrol / 3 people",cashChange="-$105",cashGain=false,
        pressure=9,stance="At war (-56)",results="1 win   /   4 losses",crewNote="Home   /   Farm Fix Meth Lab"}
    draw(t,nil)
    assert(names[if crew then "No assignments" else "No sites held"])
    for n=1,38 do
        t.siteCount=n
        t.pins[n]={id=n,dx=if n%2==0 then 7 else 0,dy=0}
        t.lieutenants=math.clamp(math.ceil((n-2)/4),0,6)
        t.posts[n]={name="Officer "..n,site="PRIVATE",unknown=true,war=true,down=true,planned=true,job=true}
        for i,p in ipairs(t.posts) do
            p.role=if crew then "Foreman" elseif i==1 then "Boss" elseif i==2 then "Captain"
                elseif i<=2+t.lieutenants then "Lieutenant" else "Enforcer"
        end
        for i,p in ipairs(t.posts) do
            t.selected=i
            t.operation={id=i,index=i,site="Public site "..i,leader="Officer unidentified",
                status="Raid tip",kind="Planned",timing="3m",rate=114,distance="440 m",
                warning=if i%2==0 then "GPS unavailable" else nil}
            t.focus=true
            t.trait="Bold   /   3 wins"
            t.temper="Bold"
            t.grudge=if crew then "Trust   3 / 5" else "Grudge   3 / 5"
            t.history="No prior contact"
            t.pinned=true
            p.sought=i%2==0
            draw(t,{rival=true,arc="PRIVATE",bond="PRIVATE"})
            assert(names[p.name]==1,`Officer {i}/{n} should appear once`)
            for k,other in ipairs(t.posts) do
                assert(names[other.name]==(if math.abs(k-i)<=1 then 1 else nil),"Unexpected name outside the officer arc")
            end
            assert(not names[t.operation.site] and not names["GPS unavailable"] and projects==0)
            assert(names[t.trait] and names[t.history] and names[t.grudge] and names["Rival"])
            assert(names[if crew then "Improves daily income" else "Stronger in turf wars"])
            assert(names[if p.sought then "Ask a family member for a lead." else "Location unknown. Seek a lead."])
            assert(not names["Pinned"] and not names["Turf war"] and marks==0 and highlight==1)
            p.unknown=false
            p.site="Biker Hideout"
            draw(t,{arc="Old rivalry",bond="Sibling",detail="Knows the captain"})
            assert(names[p.name]==1 and names[p.site] and names["Down"] and names["Pinned"])
            assert(names["Old rivalry"] and names["Knows the captain"] and marks==1 and highlight==1)
            -- Map focus uses the independently selected public site. Even a
            -- known officer's details cannot leak in from the previous view.
            t.focus=false
            draw(t,{arc="PRIVATE",bond="PRIVATE",rival=true})
            local op=t.operation
            assert(projects==n and names[op.site]==1 and names[op.distance] and names[op.leader])
            assert(names["Raid tip   /   3m"] and names["$114"])
            if op.warning then assert(names[op.warning]) end
            for _,other in ipairs(t.posts) do assert(not names[other.name]) end
            assert(not names[p.site] and not names["Down"] and not names["Rival"] and not names[t.grudge])
            assert(marks==0 and highlight==0)
            t.focus=true
            p.due=7200
            t.temper=nil
            t.trait="Leadership vacant"
            t.history=if crew then "The post will stay open until a replacement takes command." else "A new leader must reconnect with suppliers before you can take over."
            t.grudge="2h"
            draw(t,{arc="PRIVATE",bond="PRIVATE"})
            assert(names["Vacant"]==1 and not names[p.name] and names[t.history] and names[t.grudge] and names[t.trait])
            p.unknown=true
            p.site="PRIVATE"
            p.due=nil
            checked+=1
        end
    end
end
print(`Families passed {checked} selections per view, officer arcs, hidden sites, GPS warnings, vacancies and empty families`)
