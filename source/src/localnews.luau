-- Read-only local coverage for the current free-roam session. All published
-- facts live in the slot's existing News archive. No phone delivery calls.
local areas={
    -- Selected named points from the VISE world POI catalog, not district boundaries.
    {"Ambrosia",-2677,3249},{"Balsero",-2864,781},{"Big Mud",-4240,4356},
    {"Big Pine",-4700,-2461},{"Buckskin Swamp",-4225,923},{"Dalton Island",1772,-888},
    {"Downtown",36,135},{"Draper Island",-7413,5068},{"Gloriana Key",673,-1839},
    {"Hamlet",-2238,-3329},{"La Perle",-637,1945},{"Leaf Links Golf Course",764,2309},
    {"Manatees Stadium",-1545,-210},{"Millport",-735,6164},{"Moreau Sawmill",-3520,7559},
    {"Mount Hailes Golf Course",-1137,5274},{"Ocean Beach",1420,1321},{"Port Gellhorn",-5613,5045},
    {"Salton",-1328,-424},{"Vice Beach",1353,2246},{"Vice City Airport Central",-2208,150},
    {"Waning Sands",-293,3651},
}
-- Only models whose presence on a road makes a story.
local wildlife={
    ["0XCC163C23E5B4C53A"]="Alligator",["0X4F1EA219DAA1FD01"]="Crocodile",
    ["0XB6F798137791350D"]="Crocodile",["0X886820B8B82C3E9E"]="Crocodile",
    ["0XF5D268E5D381D898"]="Burmese python",
}
local function valid(n,low,high)
    return type(n)=="number" and n>=low and n<=high
end
local function point(x,y,z)
    return valid(x,-10156,4712) and valid(y,-8574,10742) and valid(z,-1000,3000)
end
local function near(a,x,y,z,r)
    return (a.x-x)^2+(a.y-y)^2+(a.z-z)^2<=r*r
end
local function nearby(x,y)
    local best,range=nil,300^2
    for _,q in ipairs(areas) do
        local d=(x-q[2])^2+(y-q[3])^2
        if d<range then best,range=q[1],d end
    end
    return best
end

return function(S,w,rt,call)
    local desk={}
    -- Active play, per campaign. Never queue a missed story for later.
    local last=w.press or {}
    local latest=-math.huge
    for _,e in ipairs(w.news) do
        if e.localReport and e.time then last[e.who]=math.max(last[e.who] or 0,e.time) end
    end
    for _,at in pairs(last) do latest=math.max(latest,at) end
    local function ready(kind)
        return w.t-latest>=1200 and (not last[kind] or w.t-last[kind]>=3600)
    end
    local function publish(kind,title,place,text,context)
        local e={who=kind,time=math.floor(w.t),world=math.floor(w.world),place=place,
            headline=title,text=text,context=context,localReport=true}
        S.fileReport(w,e)
        last[kind]=w.t latest=w.t w.press=last
        return e
    end
    local function clock()
        local h=call("CLOCK::GET_CLOCK_HOURS","->i32")
        local m=call("CLOCK::GET_CLOCK_MINUTES","->i32")
        if not valid(h,0,23) or not valid(m,0,59) then return end
        return string.format("%d:%02d %s",(h+11)%12+1,m,if h>=12 then "PM" else "AM")
    end
    local function when()
        local stamp=clock()
        return if stamp then " at "..stamp else ""
    end
    -- Street hashes are resolved only when a report is ready. Never display
    -- raw IDs, placeholder labels or distant landmarks as an address.
    local function address(x,y,z)
        local area=nearby(x,y)
        local street,cross=buffer.create(16),buffer.create(16)
        call("PATH::GET_STREET_NAME_AT_COORD","v3,buf,buf->",x,y,z,street,cross)
        local key=buffer.readu32(street,0)
        local name
        if key~=0 and key~=4294967295 then
            local out=buffer.create(256)
            local n=call("VISE::_GET_TEXT_LABEL","u32,buf,i32->i32",key,out,256)
            if valid(n,2,42) then
                local word=buffer.readstring(out,0,n)
                if word:find("%a") and not word:find("[%c~|_<>]") and validLabel(word)
                    and not word:find("^0[xX]") and word:lower()~="null" and word:lower()~="unknown" then name=word end
            end
        end
        local label=name or area
        local where=if label then "near "..label else "in Leonida"
        return label or "Leonida",where,name
    end
    function desk.road(x,y,z)
        local _,_,name=address(x,y,z)
        return name
    end
    -- The People journal owns the identity. Keep only field notes here,
    -- never game handles, duplicate names, or a second list of characters.
    function desk.spotted(h,uid,x,y,z,place)
        if not point(x,y,z) then return end
        local d=math.floor(math.sqrt((x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2)+.5)
        local activity=if call("PED::IS_PED_SHOOTING","h->b",h)==true then "Firing a weapon"
            elseif call("PED::IS_PED_FLEEING","h->b",h)==true then "Fleeing"
            elseif call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",h,false,false,false)==true then "In a vehicle"
            elseif call("WEAPON::IS_PED_ARMED","h,i32->b",h,4)==true then "Carrying a firearm"
            elseif call("TASK::IS_PED_RUNNING","h->b",h)==true then "Running"
            else "On foot"
        local key=string.format("%.0f",uid)
        local prior=w.sightings or ""
        local times=tonumber(prior:match("~"..key.."|(%d+)|")) or 0
        local stamp=clock() or ""
        local location=place or address(x,y,z)
        if activity=="In a vehicle" and Extended then
            Extended.vehicles.observe(w,uid,h,call,location,rt)
        end
        local entry=table.concat({key,math.min(times+1,999),location,stamp,d,activity},"|")
        local rows={"~"..entry}
        for row in prior:gmatch("~([^~]+)") do
            if row:match("^(%d+)|")~=key then table.insert(rows,"~"..row) end
            if #rows>=64 then break end
        end
        w.sightings=table.concat(rows)
    end
    function desk.notes(uid)
        if not w.sightings then return end
        local key=string.format("%.0f",uid)
        local n,place,stamp,d,activity=w.sightings:match("~"..key.."|(%d+)|([^|~]+)|([^|~]*)|(%d+)|([^~]+)")
        if not n then return end
        local text=activity.." at "..d.." m"..(if stamp~="" then " around "..stamp else "").."."
        if n~="1" then text..=" Spotted "..n.." times." end
        return {where=place,text=text}
    end
    local function update(e,body)
        -- Keep the original dateline, headline and position in the archive.
        e.context="Update"..when().."   /   "..body
        rt.newsWritten=nil
    end

    local state={}
    -- Follow an episode only while the readings support it. A published
    -- story can receive one closing line, never another row or a new date.
    local function observe(kind,active,clear,radius,clearRadius)
        local a=state[kind]
        local x,y,z=rt.x,rt.y,rt.z
        if a and radius and not near(a,x,y,z,radius) then a=nil state[kind]=nil end
        if a and a.story then
            if clear and clearRadius and not near(a,x,y,z,clearRadius) then state[kind]=nil return end
            a.quiet=if clear then a.quiet+1 else 0
            if a.quiet>=3 then state[kind]=nil return a,false end
            return
        end
        if not active or not ready(kind) then state[kind]=nil return end
        if not a then
            a={x=x,y=y,z=z,count=0,quiet=0,first=clock(),area=nearby(x,y)}
            state[kind]=a
        end
        a.count+=1
        return a,true
    end
    local function weather(rain)
        if not valid(rain,0,1) then state.Weather=nil return end
        local a,start=observe("Weather",rain>=.75,rain<=.01,nil,200)
        if not a then return end
        if not start then
            update(a.story,"The rain has cleared near "..a.story.place..".")
            return
        end
        -- Ordinary rain is scenery. Require an unbroken run of observations
        -- across two named places at least two kilometres apart.
        if not a.area then
            a.area=nearby(rt.x,rt.y)
            a.x,a.y,a.z,a.first,a.count=rt.x,rt.y,rt.z,clock(),1
            return
        end
        if a.count<9 then return end
        local km=math.sqrt((rt.x-a.x)^2+(rt.y-a.y)^2)/1000
        if km<2 then return end
        local finish=nearby(rt.x,rt.y)
        if not finish or finish==a.area then return end
        local span=math.floor(km*10)/10
        local body="It was already pouring near "..a.area..(if a.first then " at "..a.first else "").."."
        a.story=publish("Weather","No outrunning this downpour",finish,
            body.." Some "..span.." km away, it was still coming down near "..finish..when()..
            ". If the plan was to drive out of the rain, that was the wrong direction.")
        a.x,a.y,a.z=rt.x,rt.y,rt.z
    end
    local function fire(count,rain)
        if not valid(count,0,10000) then state.Fire=nil return end
        local a,start=observe("Fire",count>=3,count==0,12,12)
        if not a then return end
        if not start then
            update(a.story,"There are no longer any visible flames at the scene.")
            return
        end
        if a.count==1 then a.initial=count end
        a.wet=if valid(rain,.60,1) then (a.wet or 0)+1 else 0
        local soaking=a.wet>=5
        if a.count<5 or not (soaking or count>=math.max(10,a.initial*3)) then return end
        local place,where=address(rt.x,rt.y,rt.z)
        if place=="Leonida" then return end
        local first=if a.first then " at "..a.first else ""
        local title=if soaking then "Fire burns through driving rain" else "Flames spread in tight quarters"
        local body=if soaking then "Anyone counting on the weather to put out the fire "..where.." was in for a wait. The downpour showed no sign of letting up"..when()..". Neither did the flames."
            else "Several pockets of fire were spotted "..where..first..". A second look"..when().." turned up at least three times as many in the same patch of ground."
        a.story=publish("Fire",title,place,body)
    end
    local function police(level)
        if not valid(level,0,5) or level%1~=0 then state.Search=nil return end
        local a,start=observe("Search",level>=4,level==0)
        if not a then return end
        if not start then
            update(a.story,"The search is over.")
            return
        end
        if a.count==1 then
            a.origin=address(a.x,a.y,a.z)
            a.car=rt.car~=nil
            return
        end
        local km=math.sqrt((rt.x-a.x)^2+(rt.y-a.y)^2)/1000
        if a.count<5 or km<.8 or a.origin=="Leonida" then return end
        local place=address(rt.x,rt.y,rt.z)
        if place=="Leonida" or place==a.origin then return end
        local first=if a.first then " at "..a.first else ""
        local title="Manhunt reaches "..place
        local body="A police search near "..a.origin..first.." had reached "..place.." by "..(clock() or "the next report").."."
        if a.car and not rt.car and call("PED::IS_PED_ON_FOOT","h->b",rt.me)==true then
            title="Manhunt continues on foot"
            body="Police were looking for someone in a vehicle near "..a.origin..first..". By the time the search reached "..place..", the person they were after was on foot."
        elseif not a.car and rt.car then
            body..=" The person police were looking for was last seen in a vehicle."
        else
            body..=" The two sightings were "..string.format("%.1f",km).." km apart as the crow flies."
        end
        a.story=publish("Search",title,place,body)
    end

    local nextSample,previous=0,nil
    function desk.sample(cal)
        if type(cal)~="number" then cal=nil end
        if previous and cal and (cal<previous or cal-previous>300) then
            state={} nextSample=w.t+5
        end
        previous=cal
        if w.t<nextSample then return end
        nextSample=w.t+5
        if not point(rt.x,rt.y,rt.z) then state={} return end
        local rain=call("MISC::GET_RAIN_LEVEL","->f32")
        police(call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",rt.me))
        fire(call("FIRE::GET_NUMBER_OF_FIRES_IN_RANGE","v3,f32->i32",rt.x,rt.y,rt.z,60),rain)
        weather(rain)
    end
    function desk.sighting(model,x,y,z)
        local species=wildlife[model]
        if not species or not point(x,y,z) or not ready("Wildlife") then return end
        if call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,z)~=true then return end
        local place,where=address(x,y,z)
        if place=="Leonida" then return end
        local article=if species=="Alligator" then "An " else "A "
        local title=species.." on the road "..where
        local body=article..species:lower().." was spotted on the roadway "..where..when().."."
        if species=="Burmese python" then
            body..=" For once, a long line on the pavement was a perfectly good reason to turn around."
        elseif species=="Crocodile" then
            body..=" The usual advice about leaving a car length in front of you seems a little stingy."
        else
            body..=" In Leonida, the question of who has the right of way occasionally settles itself."
        end
        publish("Wildlife",title,place,body)
    end
    return desk
end
