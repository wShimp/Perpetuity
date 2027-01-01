-- Perpetuity | 3D encounter viewer. World sampling is confined to the game tick.
-- Coordinates are measured at observation, then stored relative to the pelvis in mm.
-- Geometry is derived from those joints. No model assets or entity handles are saved.
local F={}
local tags={
    0x8133DE19,0xE07293B0,0x2B3FA955,0x5F057D66,0x34C53E77,
    0x3363E579,0x052EA8FA,0xA49BBD43,0x0295D8F8,0xB409B89D,0xB35ABA83,
    0x3314F242,0xAF6F89C0,0x3EC3BB37,0x7E92B994,0x364E7F26,0xD1BD2D01,0xAFCE3373,0xC5AE0503,
    0x405767FB,0x501587A3,
}
local old={11816,24816,24818,39317,31086,45509,61163,18905,40269,28252,57005,58271,63931,14201,2108,51826,36864,52301,20781}
-- Preserve joint indices 1–21 and the old direction vector at 22. The only
-- extra sample most rigs need is the exact reported damage bone, at 23.
local extra={}
local function hash(name)
    local n=0
    for c in ("skel_"..name):gmatch(".") do
        n+=c:byte() n+=bit32.lshift(n,10) n=bit32.bxor(n,bit32.rshift(n,6))
    end
    n+=bit32.lshift(n,3) n=bit32.bxor(n,bit32.rshift(n,11))
    return bit32.band(n+bit32.lshift(n,15),0xffffffff)
end
local function parts(region,title,keys,legacy)
    local info={region,title}
    for key in keys:gmatch("%S+") do extra[hash(key)]=info end
    for _,id in ipairs(legacy or {}) do extra[id]=info end
end
parts("Head","Neck","neck0 neck2 neck3 neck_1 neck_2")
parts("Torso","Lower spine","spine_root spine0",{57597,23553})
parts("Torso","Mid spine","spine2",{24817})
parts("Torso","Upper spine","spine4 spine5 spine6")
parts("Tail","Tail","tail1 tail2 tail3")
for i,side in ipairs({"Left","Right"}) do
    local k=if i==1 then "l_" else "r_"
    parts(side.." arm",side.." clavicle",k.."clavicle",{if i==1 then 64729 else 10706})
    for n=0,4 do
        local f=k.."finger"..n
        parts(side.." arm",side.." "..({"thumb","index finger","middle finger","ring finger","little finger"})[n+1],f.."0 "..f.."1 "..f.."2")
    end
end
function F.region(id)
    return extra[id] and extra[id][1]
end
local function joint(id)
    if not id then return end
    return table.find(tags,id) or table.find(old,id)
end
local rigs={}
local function family(r,words)
    for name in words:gmatch("%S+") do rigs[name]=r end
end
family("mammal","Armadillo Bear Boar Bobcat Cat Cattle Chimpanzee Coyote Deer Dog Fox Goat Horse Macaque Monkey Mouse Muskrat Nutria Opossum Otter Panther Pig Rabbit Raccoon Rat Sheep Skunk Squirrel Tiger")
family("reptile","Caiman Crocodile Alligator Iguana Monitor")
family("shell","Tortoise Turtle")
family("frog","Frog Toad")
family("wing","Anhinga Bat Bird Caracara Cardinal Chickadee Chicken Cockatoo Cormorant Crane Crow Dodo Dove Duck Eagle Egret Falcon Finch Flamingo Frigatebird Gallinule Gannet Goose Gull Hawk Heron Ibis Jay Killdeer Loon Mockingbird Oriole Osprey Owl Parakeet Parrot Peafowl Pelican Pigeon Robin Sanderling Sandpiper Sparrow Spoonbill Stork Swan Tern Turkey TurkeyHen Vulture Woodpecker")
family("fin","Dolphin Whale Manatee Shark")
family("ray","Ray Stingray")
family("long","Snake Eel")
family("fish","Barracuda Bass Bluegill Carp Catfish Chubsucker Cobia Damselfish Dolphinfish Drum Fish Frankenfish Gar Grouper Grunt Herring Hogfish Jack Lionfish Mackerel Parrotfish Permit Pickeral Porgy Sailfish Snapper Snook Spadefish Sunfish Swordfish Tarpon Tuna")
family("crab","Crab Lobster Crawfish")
family("insect","Tarantula Fly")
family("bell","Jellyfish")
-- Exact English labels matched against the local ped catalog. No loose
-- suffix matching: a personal name ending in "Dog" is not a species.
local aliases={}
for name in pairs(rigs) do aliases[name:lower()]=name end
local labels=[[
Frog:american bullfrog|southern leopard frog|american green tree frog|bullfrog|pig frog
Toad:cane toad|southern toad
Caracara:northern crested caracara
Cardinal:northern cardinal
Chickadee:carolina chickadee
Cockatoo:yellow-crested cockatoo
Cormorant:double-crested cormorant
Crane:whooping crane
Crow:american crow
Duck:mottled duck|mutated duck|american pekin duck|rare colored duck
Eagle:bald eagle|golden eagle
Egret:great egret
Falcon:american peregrine falcon
Finch:american goldfinch|house finch
Flamingo:american flamingo
Frigatebird:magnificent frigatebird
Gallinule:american purple gallinule
Gannet:northern gannet
Goose:canada goose
Gull:american herring gull|laughing gull|mutated gull
Hawk:red-shouldered hawk|eastern red-tailed hawk
Heron:great blue heron|tricolored heron
Ibis:glossy ibis|american white ibis
Jay:florida blue jay|florida scrub jay
Loon:common loon
Oriole:baltimore oriole|spot-breasted oriole|orchard oriole
Osprey:western osprey
Owl:american barn owl|eastern great horned owl
Parakeet:monk parakeet
Parrot:red-crowned amazon|blue-and-yellow macaw|scarlet macaw
Dove:party dove
Peafowl:indian peafowl
Pelican:eastern brown pelican|mutated pelican|american white pelican
Pigeon:rock pigeon
Robin:american robin
Sandpiper:spotted sandpiper
Spoonbill:roseate spoonbill
Stork:wood stork
Swan:trumpeter swan
Tern:caspian tern
Vulture:black vulture|turkey vulture
Woodpecker:red-cockaded woodpecker|red-bellied woodpecker
Bear:american black bear|legendary bear|polar bear
Boar:legendary boar|rare spotted boar|wild boar
Bobcat:florida bobcat|rare black bobcat
Chimpanzee:western chimpanzee
Coyote:legendary coyote
Fox:gray fox|legendary fox|rare black fox|rare golden fox|american red fox
Goat:alpine goat
Horse:quarter horse
Macaque:rhesus macaque
Monkey:white-headed capuchin
Mouse:house mouse
Muskrat:round-tailed muskrat
Opossum:virginia opossum
Otter:north american river otter
Panther:black panther|florida panther|legendary panther|rare southern black panther
Pig:american yorkshire pig
Rabbit:eastern cottontail|marsh rabbit
Raccoon:northern raccoon
Rat:brown rat
Sheep:gulf coast sheep
Skunk:eastern spotted skunk
Tiger:bengal tiger
Mockingbird:northern mockingbird
Sparrow:house sparrow
Turkey:leonida wild tom|leonida wild turkey|florida wild turkey|florida wild tom|wild turkey|wild tom
TurkeyHen:leonida wild hen|florida wild hen|turkey hen|wild turkey hen
Chicken:hen|wild hen|domestic hen|domestic chicken|rooster|cubalaya chicken|leghorn chicken|cubalaya hen|leghorn hen
Cat:bombay|domestic cat|feral cat|american shorthair cat|american shorthair
Crab:florida stone crab|cuban land crab|blue land crab
Crawfish:louisiana crawfish|crayfish
Lobster:caribbean spiny lobster|spiny lobster
Tarantula:red-knee tarantula|red-kneed tarantula
Fly:blow fly|blowfly
Barracuda:great barracuda
Bass:largemouth bass|rock sea bass|striped bass
Carp:koi
Catfish:channel catfish
Chubsucker:lake chubsucker
Damselfish:yellowtail damselfish
Dolphinfish:mahi-mahi
Drum:black drum
Eel:american eel|green moray|spotted moray
Fish:salt fish|sugar fish
Gar:florida gar
Grouper:black grouper|atlantic goliath grouper|tiger grouper
Grunt:bluestriped grunt
Herring:atlantic thread herring
Jack:greater amberjack
Jellyfish:portuguese man o' war|moon jellyfish
Lionfish:red lionfish
Mackerel:atlantic spanish mackerel
Parrotfish:stoplight parrotfish
Pickeral:redfin pickerel
Porgy:littlehead porgy
Ray:spotted eagle ray|giant oceanic manta ray|southern eagle ray
Sailfish:atlantic sailfish
Shark:blacktip shark|bull shark|great hammerhead shark|nurse shark|tiger shark|hammerhead shark|great white shark
Snapper:northern red snapper|yellowtail snapper
Snook:common snook
Spadefish:atlantic spadefish
Stingray:atlantic stingray
Sunfish:redbreast sunfish
Swordfish:north atlantic swordfish
Tarpon:atlantic tarpon
Tuna:atlantic bluefin tuna|yellowfin tuna
Armadillo:nine-banded armadillo
Bat:big brown bat
Cattle:runaway cow|cow|holstein cattle
Deer:legendary deer|white-tailed deer|rare pileated deer
Dog:boxer|carolina dog|catahoula cur|american foxhound|belgian malinois|doberman pinscher|labrador retriever|rottweiler|german shepherd|american pit bull terrier|chihuahua|stray dog|pit bull|pitbull|pit bull terrier|doberman|labrador|malinois|german shepherd dog|french bulldog|border collie|yorkshire terrier|standard poodle|maltese|foxhound|dachshund|australian shepherd
Dolphin:short-beaked common dolphin|bottlenose dolphin|common bottlenose dolphin
Manatee:florida manatee
Squirrel:eastern gray squirrel
Whale:orca|sperm whale|humpback whale
Alligator:american alligator|legendary alligator|two-headed alligator|gator
Caiman:spectacled caiman
Crocodile:american crocodile|legendary crocodile|mutated crocodile
Iguana:green iguana|rare blue iguana|rare red iguana
Monitor:nile monitor
Snake:eastern coral snake|florida cottonmouth|florida kingsnake|burmese python|eastern diamondback rattlesnake|cottonmouth|corn snake|rattlesnake|python
Tortoise:bedazzled tortoise|gopher tortoise
Turtle:florida box turtle|florida snapping turtle|florida softshell turtle|green sea turtle
]]
for key,words in labels:gmatch("(%a+):([^\n\r]+)") do
    for word in words:gmatch("[^|]+") do aliases[word]=key end
end
local modifiers={juvenile=true,young=true,hatchling=true,baby=true,adult=true,subadult=true,male=true,female=true}
local function species(name)
    if type(name)~="string" then return end
    if rigs[name] then return name end
    local label=name:lower()
    local key=label:gsub("%s*%b()",""):gsub("%s+"," "):match("^%s*(.-)%s*$"):gsub(" #%d+$",""):gsub(" %d+$",""):gsub(",%s*stray$","")
    for _=1,2 do
        local prefix,rest=key:match("^(%a+) (.+)$")
        if not modifiers[prefix] then break end
        key=rest
    end
    -- The field guide uses Leonida where some catalog names still use Florida.
    local kind=aliases[key] or aliases[(key:gsub("^leonida ","florida "))]
    -- Rare plumage can be inserted mid-label (Leonida Wild White Tom).
    -- Keep exact multi-word names such as Black Vulture ahead of variants.
    if not kind then
        local base=key:gsub("^leonida ","florida ")
        for _,word in ipairs({"albino","leucistic","melanistic","white","black","piebald","golden","rare","mutated","legendary"}) do
            base=base:gsub("%f[%a]"..word.." ", "")
            if aliases[base] then kind=aliases[base] break end
        end
    end
    if kind=="Turkey" and label:find("female",1,true) then return "TurkeyHen" end
    return kind
end
-- The name stays on screen, even if a localized or special name needs
-- the catalog's model family to restore its anatomy.
function F.subject(p)
    if p.owner~="Animal" then return false end
    return if rigs[p.rig] and species(p.name)~=p.rig then p.rig else p.name
end
F.species=species
function F.supports(name)
    return rigs[species(name)]~=nil
end
local function v(x,y,z) return {x,y,z} end
local function diff(a,b) return v(a[1]-b[1],a[2]-b[2],a[3]-b[3]) end
local function shift(a,b,t) return v(a[1]+b[1]*t,a[2]+b[2]*t,a[3]+b[3]*t) end
local function cross(a,b)
    return v(a[2]*b[3]-a[3]*b[2],a[3]*b[1]-a[1]*b[3],a[1]*b[2]-a[2]*b[1])
end
local function len(a) return math.sqrt(a[1]^2+a[2]^2+a[3]^2) end
local function unit(a)
    local n=math.max(.0001,len(a))
    return v(a[1]/n,a[2]/n,a[3]/n)
end
local function mid(a,b) return shift(a,diff(b,a),.5) end
local function number(x) return type(x)=="number" and math.abs(x)<50000 end
-- Pairwise duplicate checks run 171 times on a full human pose.
-- Work on the measured components directly, with no temporary vector.
local function d2(a,b)
    return (a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2
end
local function valid(p,animal)
    if not(p[1] and p[5]) then return false end
    local span=d2(p[1],p[5])
    if span<.04^2 or span>(animal and 6^2 or 1.55^2) then return false end
    -- Even a two-joint animal rig has a real length and body axis.
    if animal then return true end
    local n=0
    for i in pairs(p) do if i<=21 then n+=1 end end
    if n<15 or span<.18^2 then return false end
    for _,i in ipairs({1,3,5,6,7,8,9,10,11,12,13,14,16,17,18}) do
        if not p[i] then return false end
    end
    for _,i in ipairs({6,7,9,10,12,13,16,17}) do
        local d=d2(p[i],p[i+1])
        if d<.065^2 or d>.87^2 then return false end
    end
    return true
end
local function resolve(call,h,i,id)
    local raw=id or tags[i]
    local tag=if raw>=0x80000000 then raw-0x100000000 else raw
    local index=call("PED::GET_PED_BONE_INDEX","h,i32->i32",h,tag)
    if not id and (not number(index) or index<0) and old[i] then
        tag=old[i]
        index=call("PED::GET_PED_BONE_INDEX","h,i32->i32",h,tag)
    end
    if number(index) and index>=0 and index<4096 then return tag,index end
end
local function bindingFor(h,a)
    local b=a and a.poseBinding
    if not b then return end
    if b.h==h and b.model==a.model and a.identity and b.uid==a.identity.uid then return b end
    a.poseBinding=nil
end
-- A live posture check, never the pose saved at the time of injury.
function F.lying(call,h,x,y,z,talk,actor)
    local binding=bindingFor(h,actor)
    local function joint(i)
        local tag=if binding then binding[i] else resolve(call,h,i)
        if not tag then return end
        local a,b,c=call("PED::GET_PED_BONE_COORDS","h,i32,v3->v3",h,tag,0,0,0)
        if number(a) and number(b) and number(c) and (a-x)^2+(b-y)^2+(c-z)^2<9 then return v(a,b,c) end
    end
    local hips,head=joint(1),joint(5)
    local span=hips and head and math.sqrt(d2(head,hips))
    if not span or span<.3 or span>1.3 then
        if binding then
            actor.poseBinding=nil
            return F.lying(call,h,x,y,z,talk)
        end
        return
    end
    if math.abs(head[3]-hips[3])>.6*span then return false end
    local function flat(foot)
        if not foot or d2(foot,hips)<.15^2 then return end
        return math.abs(hips[3]-foot[3])<.45 and math.abs(head[3]-foot[3])<.65
    end
    local left=joint(14)
    if binding and (not left or d2(left,hips)<.15^2) then
        actor.poseBinding=nil
        return F.lying(call,h,x,y,z,talk)
    end
    if talk then return flat(left) or flat(joint(18)) end
    return flat(left or joint(18))
end
local function packed(i,p)
    return string.format("%d,%d,%d,%d",i,math.round(p[1]*1000),math.round(p[2]*1000),math.round(p[3]*1000))
end
-- A point between joints is an estimate, never an extra recorded bone.
local function between(p,id)
    local key=extra[id] and extra[id][2]
    if key=="Mid spine" and p[2] and p[3] then return mid(p[2],p[3]) end
    if key=="Lower spine" and p[2] then return mid(p[1],p[2]) end
    if key=="Upper spine" and p[3] then return mid(p[3],p[4] or p[5]) end
    if key=="Neck" and p[4] then return mid(p[4],p[5]) end
end
function F.capture(call,h,animal,source,x,y,z,impact,actor)
    if not (number(x) and number(y) and number(z)) then return end
    impact=impact or (source and source[4])
    local known=source and number(source[1]) and number(source[2]) and number(source[3])
        and (joint(impact) or extra[impact])
    -- Cache only a complete human rig on its live actor. Coordinates,
    -- the reported hit and the shooter are always sampled on this frame.
    local uid=not animal and actor and actor.model and actor.identity and actor.identity.uid
    local binding=uid and bindingFor(h,actor)
    local map=binding or (uid and {h=h,model=actor.model,uid=uid})
    local points,samples={},{}
    local ox,oy,oz
    for i=1,if animal then #tags else 19 do
        local tag,index
        if binding then tag,index=binding[i],binding[i+19]
        else
            tag,index=resolve(call,h,i)
            if map then map[i],map[i+19]=tag,index end
        end
        if index and not samples[index] then
            local a,b,c=call("PED::GET_PED_BONE_COORDS","h,i32,v3->v3",h,tag,0,0,0)
            if number(a) and number(b) and number(c) and (a~=0 or b~=0 or c~=0)
              and (a-x)^2+(b-y)^2+(c-z)^2<(animal and 64 or 9) then
                if i==1 then ox,oy,oz=a,b,c end
                samples[index]=true
                if ox then
                    local p=v(a-ox,c-oz,oy-b)
                    local unique=true
                    for _,q in pairs(points) do if d2(p,q)<.004^2 then unique=false break end end
                    if unique then points[i]=p end
                end
            end
        end
        if i==1 and not ox then break end
    end
    if not valid(points,animal) then
        -- A streamed rig can change. Recover now, once, without carrying
        -- over either joint locations or an invalid binding.
        if binding then
            actor.poseBinding=nil
            return F.capture(call,h,animal,source,x,y,z,impact,actor)
        end
        -- Without a working skeleton the model faces its local +X axis. Save
        -- only the relative source bearing, never synthetic bone positions.
        if not animal or not known then return end
        local a,b=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",h)
        if not (number(a) and number(b)) then return end
        local m=math.sqrt(a*a+b*b)
        if m<.2 or m>1.05 then return end
        local dx,dy=source[1]-x,source[2]-y
        local d=v((dx*a+dy*b)/m,source[3]-z,(dx*b-dy*a)/m)
        if len(d)>.3 then return packed(27,unit(d)) end
        return
    end
    if map then
        for i=1,19 do if not points[i] then map=nil break end end
        actor.poseBinding=map
    end
    local function measure(id)
        local tag,index=resolve(call,h,1,id)
        if not index or samples[index] then return end
        local a,b,c=call("PED::GET_PED_BONE_COORDS","h,i32,v3->v3",h,tag,0,0,0)
        if number(a) and number(b) and number(c) and (a~=0 or b~=0 or c~=0)
            and (a-x)^2+(b-y)^2+(c-z)^2<(animal and 64 or 9) then
            local point=v(a-ox,c-oz,oy-b)
            for j,q in pairs(points) do
                -- Some rigs map unrecognized tags to the pelvis instead of -1.
                if j<=21 and d2(point,q)<.002^2 then return end
            end
            return point
        end
    end
    if animal and points[20] then
        for k=1,3 do points[23+k]=measure(hash("tail"..k)) end
    end
    local at=points[joint(impact)]
    if not at and extra[impact] then
        at=measure(impact)
        points[23]=at
    end
    if not at and known and animal then at=between(points,impact) or v(x-ox,z-oz,oy-y) end
    -- The last impact can land beyond the target. Keep it only if it is
    -- on the reported body segment, including the inner hip on thigh hits.
    if not animal and known and at and source[5] then
        local mark=source[5]
        if number(mark[1]) and number(mark[2]) and number(mark[3]) and (mark[1]~=0 or mark[2]~=0 or mark[3]~=0) then
            local q=v(mark[1]-ox,mark[3]-oz,oy-mark[2])
            local j=joint(impact)
            local limb=j==6 or j==7 or j==9 or j==10 or j==12 or j==13 or j==16 or j==17
            local limit=if j==12 or j==16 then .156 elseif limb then .098 else .205
            local nearest=at
            if limb then
                local axis=diff(points[j+1],at)
                local t=0
                for k=1,3 do t+=(q[k]-at[k])*axis[k] end
                nearest=shift(at,axis,math.clamp(t/len(axis)^2,0,1))
            end
            if len(diff(q,nearest))<=limit then points[28]=q at=q end
        end
    end
    if at and known then
        local direction=diff(v(source[1]-ox,source[3]-oz,oy-source[2]),at)
        if len(direction)>.3 then points[22]=unit(direction) end
    end
    local s={}
    for i,p in pairs(points) do
        table.insert(s,packed(i,p))
    end
    return table.concat(s," ")
end

-- A single compact string keeps the report within VISE's storage node limit.
-- Only distinct observations are appended, never a later change of vital state.
local names={"Pelvis","Lower spine","Upper spine","Neck","Head",
    "Left upper arm","Left forearm","Left hand","Right upper arm","Right forearm","Right hand",
    "Left thigh","Left calf","Left foot","Left toes","Right thigh","Right calf","Right foot","Right toes","Tail","Tail"}
local captions={
    -- VISE_ITEM_CAPTIONS
}
-- Keep the original weapon hash in the report. The 0.9.1 live catalog
-- supplies groups for some items missing from the shipped name list.
-- Resolve only a newly observed item or an opened report, never in draw().
local groups={}
local groupCount=0
function F.caption(id,api)
    if type(id)~="number" or id<=0 or id>4294967295 or id%1~=0 then return end
    if captions[id] then return captions[id] end
    if groups[id]~=nil then return groups[id] or nil end
    api=api or (type(vise)=="table" and vise.weapon)
    if not api or type(api.find)~="function" then return end
    local ok,row=pcall(api.find,id)
    if not ok or type(row)~="table" or row.hash~=id then return end
    local label
    local category=type(row.group)=="string" and row.group:match("^GROUP_([A-Z0-9_]+)$")
    if category and #category<=25 then
        label=if category=="SMG" or category=="MG" then category
            else category:sub(1,1)..category:sub(2):lower():gsub("_"," ")
        label..=" class"
    end
    if groupCount>=128 then table.clear(groups) groupCount=0 end
    groups[id]=label or false
    groupCount+=1
    return label
end
local guns={
    -- PERPETUITY_FIREARMS
}
function F.projectile(item,counted)
    if guns[item] then return true end
    local label=F.caption(item)
    if not label then return counted==true end
    return label=="Pistol class" or label=="Shotgun class" or label=="Rifle class"
        or label=="SMG class" or label=="MG class" or label=="Sniper class"
end
function F.append(r,region,tag,pose,time,item,estimated,severity,projectile)
    local new=table.concat({region or "",tag or 0,math.floor(time),pose or ""},"/")
    if F.caption(item) then new..=(if estimated then "/e" else "/c")..item end
    if projectile then new..="/p" end
    if type(severity)=="number" and severity>=1 and severity<=4 and severity%1==0 then new..="/s"..severity end
    local frames={new}
    for item in (r.track or ""):gmatch("[^|]+") do
        if #frames>=5 then break end
        if item:sub(1,1)~="/" then table.insert(frames,item) end
    end
    r.track=table.concat(frames,"|")
end
local function partName(animal,region,id,j)
    if not animal then return (j and names[j]) or (extra[id] and extra[id][2]) or region end
    local kind=rigs[species(animal)]
    local side,limb=region:match("^(%w+) (%w+)$")
    if limb=="arm" or limb=="leg" then
        local part=if limb=="leg" then "hind leg" else "foreleg"
        if kind=="wing" then part=if limb=="arm" then "wing" else "leg"
        elseif kind=="ray" or kind=="fish" then part="fin"
        elseif kind=="fin" then part=if species(animal)=="Shark" then "fin" else "flipper"
        elseif kind=="crab" then part=if limb=="arm" and species(animal)~="Lobster" then "claw" else "leg"
        elseif kind=="insect" then part=if limb=="arm" and species(animal)=="Fly" then "wing" else "leg"
        elseif kind=="long" or kind=="bell" then return "Body" end
        return side.." "..part
    end
    if region=="Pelvis" and kind~="mammal" and kind~="reptile" then return "Rear body" end
    if region=="Torso" then
        if kind=="mammal" or kind=="reptile" then
            local spine=(j and names[j]) or (extra[id] and extra[id][2])
            if spine=="Upper spine" or spine=="Lower spine" or spine=="Mid spine" then return spine end
        end
        return if kind=="shell" or kind=="crab" then "Shell" else "Body"
    end
    return if j==4 then "Neck" else region
end
function F.details(record,animal)
    if not record or not record.track then return record end
    local r=table.clone(record)
    r.frames={}
    for item in r.track:gmatch("[^|]+") do
        local region,id,t,s=item:match("^([^/]*)/(%d+)/(%d+)/(.*)$")
        if region then
            local severity=s:match("/s([1-4])$")
            if severity then s=s:sub(1,-4) end
            local projectile=s:sub(-2)=="/p"
            if projectile then s=s:sub(1,-3) end
            local kind,key=s:match("/([ce])(%d+)$")
            local caption=key and F.caption(tonumber(key))
            if kind then s=s:match("^([^/]*)") end
            local bone=tonumber(id)
            local j=joint(bone)
            local part=if region~="" then partName(animal,region,bone,j) else nil
            table.insert(r.frames,{region=if region~="" then region else nil,bone=bone,t=tonumber(t),
                joint=j or (if (" "..s):find(" 23,",1,true) then 23 else nil),severity=tonumber(severity),
                projectile=projectile or (key~=nil and F.projectile(tonumber(key),false)),
                part=part,pose=if s~="" then s else nil,caption=caption,equipped=kind=="e"})
        end
    end
    local now=r.frames[1]
    if now then
        r.pose=now.pose r.part=now.part r.caption=now.caption r.equipped=now.equipped
        r.severity=now.severity r.bone=now.bone r.joint=now.joint r.region=now.region
        r.projectile=now.projectile
    end
    return r
end

-- A neutral reference only for records without a usable human pose.
local neutral={
    {0,0,0},{0,.17,-.028},{0,.38,-.033},{0,.55,-.02},{0,.695,.02},
    {.197,.49,0},{.27,.205,-.03},{.352,-.058,.044},{-.197,.49,0},{-.27,.205,-.03},{-.352,-.058,.044},
    {.102,-.037,0},{.131,-.464,.03},{.164,-.872,-.018},{.196,-.94,.137},
    {-.102,-.037,0},{-.131,-.464,.03},{-.164,-.872,-.018},{-.196,-.94,.137}
}
local function decode(pose,animal)
    local p={}
    if type(pose)=="string" and #pose<600 then
        for i,x,y,z in pose:gmatch("(%d+),(%-?%d+),(%-?%d+),(%-?%d+)") do
            local j=tonumber(i)
            local a=v(tonumber(x)/1000,tonumber(y)/1000,tonumber(z)/1000)
            if j>=1 and j<=28 and len(a)<9 then p[j]=a end
        end
    end
    for _,j in ipairs({22,27}) do
        if p[j] and math.abs(len(p[j])-1)>.01 then p[j]=nil end
    end
    if not valid(p,animal) then return if animal then nil else neutral,animal and p[27] end
    -- Orient the initial view from the subject's own left/right axis.
    local axis=if p[6] and p[9] then diff(p[6],p[9]) elseif p[12] and p[16] then diff(p[12],p[16]) else nil
    if animal then axis=diff(p[3] or p[5],p[1]) end
    if axis then
        local a=math.atan2(axis[3],axis[1])
        local c,s=math.cos(a),math.sin(a)
        for _,r in pairs(p) do r[1],r[3]=c*r[1]+s*r[3],-s*r[1]+c*r[3] end
    end
    return p
end
local sides={"Left","Right"}
local worldX,worldZ=v(1,0,0),v(0,0,1)
-- Reference landmarks are proportions of the pelvis-to-skull span, never
-- saved into the encounter. A partial animal rig can drive the same skin.
local stance={}
local function viewKind(name,kind)
    return if name=="Manatee" then "Manatee" else stance[name] or kind
end
for group,list in pairs({
    fowl="Turkey TurkeyHen Chicken Peafowl Dodo",
    wader="Crane Heron Egret Flamingo Ibis Spoonbill Stork Gallinule Killdeer Sanderling Sandpiper",
    water="Swan Goose Duck Pelican Anhinga Cormorant Loon",
}) do
    for bird in list:gmatch("%S+") do stance[bird]=group end
end
local function wildlife(p,name,kind,scaled,shell,link,actual,variant)
    local pelvis=p[1]
    local amphibian=kind=="frog"
    local reptile=kind=="reptile"
    local iguana=name=="Iguana"
    local croc=reptile and name~="Iguana" and name~="Monitor"
    local shellback=kind=="shell"
    local turtle=name=="Turtle"
    local horse,goat=name=="Horse",name=="Goat"
    local sheep,boar=name=="Sheep",name=="Pig" or name=="Boar"
    local bear,rabbit=name=="Bear",name=="Rabbit"
    local ape=name=="Chimpanzee"
    local primate=ape or name=="Macaque" or name=="Monkey"
    local hoof=name=="Cattle" or name=="Deer" or horse or goat or sheep or boar
    local dog=name=="Dog" or name=="Coyote" or name=="Fox"
    local cat=name=="Cat" or name=="Bobcat" or name=="Tiger" or name=="Panther"
    local rodent=name=="Mouse" or name=="Rat" or name=="Muskrat" or name=="Nutria"
    local otter=name=="Otter"
    local masked=name=="Raccoon" or name=="Skunk"
    local small=name=="Squirrel" or name=="Armadillo" or rodent or rabbit or masked or otter or name=="Opossum"
    local wing=kind=="wing"
    local standing=stance[name]
    local wader=standing=="wader"
    local water=standing=="water"
    local hen=name=="Chicken"
    local height=if wader or name=="Swan" then .739 elseif hen then .631 elseif water then .419 else .555
    local bat=name=="Bat"
    local fish=kind=="fish"
    local whale=name=="Whale"
    local manatee=name=="Manatee"
    local shark=name=="Shark"
    local aqua=fish or kind=="fin" or kind=="ray"
    local walking=kind=="mammal" or shellback or amphibian or reptile
    local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
    local function mix(a,b,k) return shift(a,diff(b,a),k) end
    local function perpendicular(a,b) return shift(a,b,-dot(a,b)) end
    -- The thorax on a quadruped ends behind the shoulders. Bone ordering and
    -- handedness vary by rig. Estimate roll from paired upper limbs, orient
    -- dorsal away from the feet, and never reflect a missing pair of legs.
    local center=unit(diff(p[5],pelvis))
    local forward=if not actual or kind=="bell" then worldX else center
    local function pair(i,j)
        if p[i] and p[j] and len(diff(p[i],p[j]))>.027*scaled then return unit(diff(p[i],p[j])) end
    end
    local flank=pair(6,9) or pair(12,16)
    local vertical=v(0,1,0)
    if actual and walking then
        local spine=p[3] or p[2]
        local base=if p[6] and p[9] then mid(p[6],p[9]) else nil
        local hip=if p[12] and p[16] then mid(p[12],p[16]) else pelvis
        local body=spine and unit(diff(spine,pelvis))
        local axis=base and unit(diff(base,hip))
        if axis and dot(axis,center)>.5 then
            forward=if body and dot(body,axis)>.7 then unit(mix(axis,body,.26)) else axis
        elseif body and dot(body,center)>.74 then forward=body end
        if shellback and dot(forward,center)<.95 then forward=unit(mix(forward,center,.68)) end
    end
    local up=perpendicular(vertical,forward)
    if len(up)<.05 then up=perpendicular(worldX,forward) end
    if flank and math.abs(dot(flank,forward))<.75 then
        local normal=unit(cross(forward,flank))
        local down=v(0,0,0)
        if walking then
            for _,i in ipairs({6,9,12,16}) do
                if p[i] and p[i+2] then down=shift(down,diff(p[i+2],p[i]),1/scaled) end
            end
        end
        if (if math.abs(dot(normal,down))>.11 then dot(normal,down)>0 else dot(normal,up)<0) then normal=shift(normal,normal,-2) end
        up=normal
    end
    up=unit(up)
    local left=unit(cross(up,forward))
    if flank and dot(left,flank)<0 then left=shift(left,left,-2) end
    -- A bird's skull sits well above the folded wings. Undo this pitch in
    -- the torso frame, preserving the actual head and measured impact.
    if standing and actual then
        forward=unit(shift(forward,up,-height/math.sqrt(1-height*height)))
        up=unit(perpendicular(up,forward))
    end
    local function at(ref,f,h,w)
        return shift(shift(shift(ref,forward,f*scaled),up,h*scaled),left,(w or 0)*scaled)
    end
    local function pos(f,h,w) return at(pelvis,f,h,w) end
    -- Keep measurement and artwork separate. Reject implausible segment
    -- stretches only for the skin, never edit the saved joint or impact.
    local function measured(i,ref,r)
        if not actual or not p[i] then return ref end
        local d=len(diff(p[i],ref))/scaled
        if d<=r then return p[i] end
        return mix(ref,p[i],r*r/(d*d))
    end
    local function stroke(a,b,g) link(a,b,g,2) end
    local function path(g,t,k,loop)
        for i=2,#t do link(t[i-1],t[i],g,k) end
        if loop then link(t[#t],t[1],g,k) end
    end
    local function fan(center,outline,g)
        local prev
        for _,point in ipairs(outline) do
            link(center,point,g,1)
            if prev then
                stroke(prev,point,g)
                link(mix(center,prev,.58),mix(center,point,.58),g,0)
            end
            prev=point
        end
    end
    -- Sweep elliptical sections in a transported local frame. This avoids
    -- flipping the mesh at a tight elbow, vertical tail or turning neck.
    local function tube(rows,g,n,locked)
        local previous,wide= nil,left
        for i,r in ipairs(rows) do
            local prev,next=(rows[i-1] or r)[1],(rows[i+1] or r)[1]
            local axis=if locked then forward else unit(diff(next,prev))
            if len(axis)<.5 then axis=forward end
            wide=perpendicular(wide,axis)
            if len(wide)<.12 then wide=perpendicular(if math.abs(dot(axis,up))<.85 then up else forward,axis) end
            wide=unit(wide)
            local normal=if locked then up else unit(cross(axis,wide))
            local ring={}
            for j=1,n do
                local a=2*math.pi*(j-1)/n
                local point=shift(shift(r[1],wide,scaled*r[2]*math.cos(a)),normal,scaled*(r[3] or r[2])*math.sin(a))
                ring[j]=point
                if previous then link(previous[j],point,r[4] or g,1) end
            end
            path(r[4] or g,ring,0,true)
            previous=ring
        end
    end
    local function limb(a,b,g,r,t,n)
        shell(a,b,g,{{0,r,r},{.42,r*.82+t*.18,r*.78+t*.22},{1,t,t}},n or 5,up)
    end
    local function oval(a,g,f,h,w,n)
        tube({{at(a,-f,0),w*.22,h*.22},{at(a,-f*.58,0),w*.84,h*.84},
            {a,w,h},{at(a,f*.58,0),w*.84,h*.84},{at(a,f,0),w*.22,h*.22}},g,n or 6,true)
    end
    local function eye(a,r,s)
        local ring={}
        for k=1,8 do
            local t=math.pi*k/4
            ring[k]=at(a,r*math.cos(t),r*.86*math.sin(t),r*s*.23*math.sin(t))
        end
        path("Head",ring,2,true)
        stroke(at(a,-r*.23,0),at(a,r*.23,0),"Head")
    end
    local high=if name=="Deer" or horse then .44 elseif primate then .52 elseif rabbit or goat then .33
        elseif name=="Tiger" or name=="Panther" then .126
        elseif dog or cat or sheep then .24 elseif standing then height elseif wing then .13 elseif hoof then .08
        elseif amphibian then .064 elseif shellback then .036 elseif kind=="bell" then 1 else .01
    local skull=if actual and kind~="bell" then p[5] else pos(if kind=="bell" then 0 else math.sqrt(1-high*high),high)
    local function head(x,y,z) return at(skull,x,y,z) end
    if shellback then
        -- The carapace stays rigid when the neck retracts or a leg moves.
        -- A flat plastron, flared marginal plates and five vertebral scutes
        -- follow a single surface, rather than wrapping the sampled spine.
        local box=variant:find("box",1,true)
        local soft=variant:find("softshell",1,true)
        local tall=if box then .396 elseif soft then .17 elseif turtle then .269 else .39
        local wide=if turtle then .396 else .369
        local rim=-.055
        local function surface(u,z)
            local d=math.max(0,1-u*u-z*z)
            return pos(.318+.516*u,rim+tall*d^.62-.026*u*u,wide*z*(1-.09*u))
        end
        local function panel(poly,growth)
            local u,z=0,0
            for _,a in ipairs(poly) do u+=a[1] z+=a[2] end
            u/=#poly z/=#poly
            local outer,inner={},{}
            for i,a in ipairs(poly) do
                outer[i]=surface(a[1],a[2])
                if growth then inner[i]=surface(u+(a[1]-u)*.66,z+(a[2]-z)*.66) end
            end
            path("Torso",outer,1,true)
            if growth then path("Torso",inner,0,true) end
        end
        local edge,lip,belly={}, {}, {}
        for i=1,24 do
            local a=i*math.pi/12
            local x,z=math.cos(a),math.sin(a)
            local point=surface(x,z)
            edge[i]=point
            lip[i]=at(point,-.013*x,-.041,-.009*z)
            belly[i]=pos(.32+.445*x,-.164+.02*x*x,.278*z)
            local g=if x<-.47 then "Pelvis" else "Torso"
            link(point,lip[i],g,1)
            if i%2==0 then link(lip[i],belly[i],g,0) end
            if not soft then
                local b=a+math.pi/12
                local other=surface(.948*x,.948*z)
                link(point,other,g,0)
                link(other,surface(.948*math.cos(b),.948*math.sin(b)),g,1)
            end
        end
        path("Torso",edge,2,true) path("Torso",lip,1,true) path("Pelvis",belly,1,true)
        for i=1,5 do
            local x=(i-3)*.329
            local w=.334-.031*math.abs(i-3)
            panel({{x-.164,-w*.72},{x,-w},{x+.164,-w*.72},{x+.164,w*.72},{x,w},{x-.164,w*.72}},not soft)
            local l=.27*math.sqrt(1-(x/.875)^2)
            link(pos(.32+.48*x,-.164,-l),pos(.32+.48*x,-.164,l),"Torso",0)
        end
        for s=-1,1,2 do
            for i=1,4 do
                local a,b=(i+1)*math.pi/6,(i-1)*math.pi/6+math.pi/6
                local x=(i-3)*.329
                local function arc(t) return {-.938*math.cos(t),s*.938*math.sin(t)} end
                panel({{x,s*(.334-.031*math.abs(i-3))},{x+.164,s*.218},
                    {x+.329,s*(.334-.031*math.abs(i-2))},arc(a),arc((a+b)*.5),arc(b)},not soft)
            end
        end
        for s=-1,1,2 do
            local t=s*.808
            panel({{t,-.19},{t,.19},{s*.812,.46},{s*.94,0},{s*.812,-.46}},not soft)
        end
        local tail=if turtle then .325 else .222
        tube({{pos(-.062,-.082),.052},{pos(-.154,-.112),.038},
            {measured(21,pos(-tail,-.154,.025),.108),.007}},"Tail",6)
        local neck=measured(4,mix(pos(.644,-.043),skull,.48),.121)
        tube({{pos(.609,-.044),.124,.101},{at(neck,-.068,-.009),.114,.087},{neck,.086,.075},
            {head(-.084,-.017),.076,.072},{head(-.038,.004),.082,.079},{head(.03,.008),.087,.074},
            {head(.085,-.004),.064,.051},{head(.116,-.021),.033,.024},{head(.119,-.038),.012,.008}},"Head",9)
        for i,side in ipairs(sides) do
            local s=if i==1 then 1 else -1
            eye(head(.048,.026,.073*s),.018,s)
            path("Head",{head(.012,-.032,.076*s),head(.084,-.03,.058*s),head(.119,-.038)},2)
            stroke(head(.095,.009,.035*s),head(.102,.006,.032*s),"Head")
            for k=1,2 do
                local hind=k==2
                local g=side..(if hind then " leg" else " arm")
                local j=if hind then 12+(i-1)*4 else 6+(i-1)*3
                local step=(if hind then 1 else -1)*s*.045
                local root=measured(j,pos(if hind then .055 else .587,-.073,.217*s),.114)
                local knee=measured(j+1,pos(if hind then -.018 else .607,-.105,.36*s),.124)
                local pad=measured(j+2,pos((if hind then -.055 else .767)+step,-.235,.392*s),.179)
                local foot=at(pad,if hind then .022 else .054,-.05,s*.016)
                local w=if turtle then .059 else .087
                local endWidth=if hind then w*.99 else w*1.19
                tube({{root,w,.081},{mid(root,knee),w*1.08,.085},{knee,w,.073},
                    {mid(knee,pad),endWidth*.91,if hind then w*.86 else .057},{pad,endWidth,.053},
                    {foot,endWidth*.84,.044}},g,7)
                oval(foot,g,if hind then .083 else .079,.042,endWidth,6)
                for n=-2,2 do
                    local t=n*endWidth*.35
                    local base=at(foot,.048,.018,s*t)
                    local tip=at(base,.061-.009*math.abs(n),-.05,s*t*.32)
                    stroke(base,tip,g)
                    link(tip,at(base,-.012,0,.011*s),g,1)
                end
            end
        end
        return
    end
    local function tail(rows)
        local skin={}
        for i,r in ipairs(rows) do
            local next=rows[i+1]
            table.insert(skin,r)
            if next then
                local center=mid(r[1],next[1])
                local neighbors=mid((rows[i-1] or r)[1],(rows[i+2] or next)[1])
                table.insert(skin,{shift(center,diff(center,neighbors),.125),(r[2]+next[2])*.5,((r[3] or r[2])+(next[3] or next[2]))*.5})
            end
        end
        tube(skin,"Tail",6)
    end
    if not kind then
        -- A previously unseen species has no authored silhouette.
        local function chain(g,...)
            local last
            for _,j in ipairs({...}) do
                if p[j] then
                    if last then limb(last,p[j],g,.034,.025) end
                    last=p[j]
                end
            end
        end
        chain("Torso",1,2,3,4,5)
        chain("Tail",1,20,24,25,26,21)
        for i,side in ipairs(sides) do
            local j,k=6+(i-1)*3,12+(i-1)*4
            chain(side.." arm",j,j+1,j+2)
            chain(side.." leg",k,k+1,k+2,k+3)
        end
        return
    end
    if walking then
        local cow=name=="Cattle"
        local tiger=name=="Tiger"
        local bigcat=tiger or name=="Panther"
        local deer=name=="Deer"
        local squirrel=name=="Squirrel"
        local armored=name=="Armadillo"
        local stout=dog and (variant:find("rottweiler",1,true) or variant:find("bull",1,true) or variant:find("boxer",1,true))
        local toad=name=="Toad"
        local depth=if cow then .279 elseif deer then .189 elseif toad then .289 elseif amphibian then .227 elseif croc then .151 elseif reptile then .121
            elseif stout then .215 elseif small then .186 else .192
        local width=if cow then .203 elseif deer then .124 elseif toad then .421 elseif amphibian then .351 elseif croc then .214 elseif reptile then .176
            elseif small then .184 elseif stout then .169 else .143
        local hip=if amphibian then .093 else 0
        if bear then depth,width=.301,.244
        elseif bigcat then depth,width=if tiger then .231 else .202,if tiger then .176 else .151
        elseif boar or sheep then depth,width=.253,.207
        elseif horse then depth,width=.236,.167
        elseif primate then depth,width=.179,.166
        elseif rabbit then depth,width=.235,.201
        elseif otter then depth,width=.134,.126 end
        local x=if deer or horse or primate then .594 elseif amphibian then .721 elseif small then .702 elseif reptile then .735 else .677
        local shoulder=pos(x,0)
        local curve=measured(2,pos(.238,.024),.129)
        local midline=measured(3,pos(x*.75,.034),.157)
        local rise=math.clamp(dot(diff(midline,pelvis),up)/scaled,-.085,.083)
        local function trunk(a,b,w,h,g)
            local k=math.clamp(a/x,0,1)
            local arch=(if rabbit then .158 elseif bear then .075 elseif small and not otter then .078 else 0)*math.sin(k*math.pi)
            if primate then arch+=.329*k end
            local bend=if k<.5 then mix(pelvis,curve,k*2) else mix(curve,midline,(k-.5)*2)
            local z=dot(diff(bend,pelvis),left)/scaled
            return {pos(a,arch+b*depth+rise*k,z),width*w,depth*h,g}
        end
        if amphibian or reptile then
            local frog=amphibian
            tube({trunk(-.095,0,.46,.54,"Pelvis"),trunk(.026,0,.76,.78,"Pelvis"),trunk(.192,.02,1,.98),
                trunk(.365,0,1.09,1.08),trunk(.554,0,1.03,1),trunk(.72,0,.88,.89),trunk(.815,.02,.73,.76)},"Torso",10,true)
            if reptile then
                for s=-1,if iguana then -1 else 1,2 do
                    local ridge={}
                    for k=if iguana then -4 else 0,if iguana then 14 else 12 do
                        local a=k/12
                        local row=trunk(.763*a,0,1,.77+.26*math.sin(math.pi*a))
                        local o=at(row[1],0,row[3],if iguana then 0 else s*.056)
                        table.insert(ridge,o)
                        local tip=at(o,if iguana then -.044 else -.021,if iguana then .069+.081*a else .022)
                        path("Torso",{o,tip,at(o,.028,-.006)},1)
                    end
                    path("Torso",ridge,1)
                end
            end
            local size=if toad then .379 elseif frog then .331 elseif croc then .153 elseif iguana then .135 else .112
            local length=if frog then .206 elseif name=="Caiman" then .31 elseif croc then .419 else .137
            local y=if toad then .237 elseif frog then .194 elseif iguana then .137 else .097
            local tip=if frog then .38 elseif name=="Alligator" then .659 elseif name=="Caiman" or iguana then .495 else .353
            if iguana then
                fan(head(.081,-.057),{head(.023,-.218),head(-.098,-.31),head(-.179,-.273),
                    head(-.269,-.124),head(-.221,-.068)},"Head")
            end
            tube({{pos(.685,0),width*.89,depth*.88},{head(-.158,0),size*.9,y*.91},
                {head(-.05,0),size,y},{skull,size,y},{head(length*.32,-.012),size*.87,y*.78},
                {head(length*.75,-.026),size*tip*1.23,y*.575},{head(length,-.019),size*tip,y*.48},
                {head(length+.024,-.021),size*tip*.68,y*.21}},"Head",10)
            for s=-1,1,2 do
                local o=head(.008,y*.78,s*size*.7)
                local r=if toad then .052 elseif frog then .072 elseif croc then .035 else .024
                oval(o,"Head",r*1.26,r,r)
                eye(at(o,r*.52,r*.15,s*r*.79),r*.562,s)
                path("Head",{head(-.039,-.036,s*size*.98),head(length*.35,-.04,s*size*.83),
                    head(length*.86,-.041,s*size*tip*1.15),head(length+.022,-.034,s*size*tip*.62)},2)
                if iguana then
                    oval(head(-.066,-.018,s*.123),"Head",.054,.062,.021)
                elseif croc then
                    local nostril=head(length-.018,.023,s*size*tip*.58)
                    path("Head",{head(-.149,.065,.079*s),at(o,-.019,.034),at(o,.038,.029),
                        head(.137,.049,.051*s),head(length*.72,.024,.04*s),nostril,at(nostril,.006,.016),at(nostril,.036,-.014)},2)
                    stroke(head(length+.022,-.034),head(length+.022,-.034,s*size*tip*.62),"Head")
                end
            end
        else
            local tuck=if bear or boar or rabbit or sheep then .997 elseif cow or armored then .88 else .72
            if primate then shoulder=pos(x,.316) end
            tube({trunk(-.158,-.22,.45,.49,"Pelvis"),trunk(-.113,-.225,.85,.832,"Pelvis"),
                trunk(.013,-.141,1,.97,"Pelvis"),trunk(.14,-.091,.9,.876),trunk(.235,-.025,.85,tuck),
                trunk(.367,-.167,.959,.912),trunk(.492,-.242,1.05,1.049),trunk(x-.052,-.217,1.017,1.12),
                trunk(x+.057,-.186,.85,.97),trunk(x+.112,-.12,.62,.64)},"Torso",10,true)
            local n=measured(4,mix(shoulder,skull,.459),.154)
            local neckWidth=if stout or cow then .154 elseif deer then .085 elseif small then .101 else .126
            local hw=if stout then .14 elseif deer then .083 elseif armored then .089 elseif squirrel then .122 else .118
            local snout=if armored then .239 elseif stout then .171 elseif dog then .205 elseif hoof then .235 else .137
            local dip=if hoof then -.121 elseif armored then -.098 elseif squirrel then -.036 else -.06
            local endw=if armored then .013 elseif stout then .081 elseif deer then .042 else .054
            if horse then
                hw,snout,dip,neckWidth=.099,.205,-.242,.132
                for i=0,8 do
                    local a=mix(at(shoulder,-.096,.17),head(-.066,.084),i/8)
                    path("Head",{a,at(a,-.054,.024),at(a,-.057,-.092,.068)},2)
                end
            elseif rabbit then hw,snout,dip=.16,.143,-.082
            elseif boar then
                hw,snout,dip,endw,neckWidth=.162,.198,-.082,.066,.194
                oval(head(.202,-.072),"Head",.027,.061,.069)
            elseif bear then hw,snout,dip,endw,neckWidth=.159,.184,-.061,.081,.203
            elseif cow then hw,snout,dip,endw,neckWidth=.132,.233,-.157,.087,.172
            elseif bigcat then
                hw,snout,dip,endw,neckWidth=if tiger then .154 else .132,.133,-.068,.078,if tiger then .168 else .137
            elseif primate then hw,snout,dip,endw=.159,.136,-.063,.082
            elseif rodent then hw,snout,endw=.121,.185,.021
            elseif goat or sheep then hw,snout,dip=.112,.141,-.123 end
            tube({{pos(x-.135,.012),width*.86,depth*.91},{at(shoulder,-.012,.044),neckWidth*1.17,neckWidth*1.2},
                {n,neckWidth,neckWidth*1.136},{mix(n,skull,.621),hw*.94,hw},{head(-.05,.013),hw,hw},
                {head(.014,.012),hw*1.01,hw*1.064},{head(snout*.364,dip*.207),hw*.834,hw*.814},
                {head(snout*.572,dip*.54),endw*1.164,hw*.514},{head(snout*.919,dip),endw,hw*.437},
                {head(snout,dip+.004),endw*.832,hw*.287}},"Head",9)
            if not armored then oval(head(snout*.966,dip+.027),"Head",.026,.027,endw*.795) end
            for s=-1,1,2 do
                eye(head(hw*.428,hw*.326,s*hw*.883),if squirrel then .022 else .016,s)
                if cat then
                    for n=-1,1 do link(head(.103,-.029,.052*s),head(.151,n*.044,.181*s),"Head",1) end
                end
                path("Head",{head(.021,-hw*.53,s*hw*.803),head(.099,dip-.013,s*endw*1.11),
                    head(snout,dip-.009,s*endw*.804)},2)
                local ear=head(-.048,hw*.766,s*hw*.692)
                if rabbit then
                    local midEar=at(ear,-.117,.178,.032*s)
                    tube({{ear,.029,.039},{midEar,.046,.071},{at(ear,-.218,.337,.068*s),.034,.045},
                        {at(ear,-.231,.367,.067*s),.01,.008}},"Head",7)
                    stroke(ear,at(midEar,-.076,.131,s*.044),"Head")
                    continue
                elseif bigcat then
                    local o=at(ear,-.012,.009,s*.011)
                    local rim={}
                    for i=0,8 do
                        local t=i*math.pi/8
                        table.insert(rim,at(o,.055*math.cos(t),.071*math.sin(t),s*.024*math.sin(t)))
                    end
                    fan(at(o,-.014,-.023,s*.034),rim,"Head")
                    if tiger then
                        fan(head(-.027,-.121,s*.168),{head(-.09,.051,s*.11),head(.028,.003,s*.144),head(.066,-.079,s*.088)},"Head")
                    end
                    continue
                elseif squirrel then
                    oval(at(ear,-.012,.012,.009*s),"Head",.041,.067,.032)
                    continue
                elseif bear or primate or rodent then
                    oval(at(ear,-.027,if primate then -.097 else .008,.032*s),"Head",.072,.073,.036)
                    continue
                elseif goat then
                    local base=head(-.034,.073,.063*s)
                    local curve=at(base,-.056,.132,.025*s)
                    limb(base,curve,"Head",.036,.023)
                    limb(curve,at(base,-.163,.205,.036*s),"Head",.023,.006)
                    fan(head(.034,-.269,.02*s),{head(.001,-.093),head(.064,-.141),head(.114,-.138)},"Head")
                elseif name=="Boar" then
                    limb(head(.125,-.132,.064*s),head(.161,-.034,.094*s),"Head",.023,.003)
                end
                local flap=stout or variant:find("retriever",1,true) or variant:find("hound",1,true)
                local tip=if flap then at(ear,.005,-.102,s*.078)
                    elseif hoof then at(ear,-.099,.076,s*.134) else at(ear,-.058,if armored then .06 else .124,s*.058)
                fan(tip,{at(ear,-.063,-.037),at(ear,-.035,.02,s*.029),at(ear,.027,.011,s*.029),at(ear,.05,-.037),at(ear,-.063,-.037)},"Head")
            end
            if armored then
                for k=1,9 do
                    local a=.142+.036*k
                    local top={}
                    for j=0,8 do
                        local b=math.pi*j/8
                        table.insert(top,pos(a,.067+depth*.986*math.sin(b),width*math.cos(b)))
                    end
                    path("Torso",top,1)
                end
            end
        end
        if croc then
            -- Two dorsal crests meet above the tail blade. Keep them registered
            -- to the measured tail centerline even on an animal curled in death.
            local rows={{pelvis,.165,.132}}
            local last=0
            local joints={20,24,25,26,21}
            for i,t in ipairs({.096,.29,.536,.812,1}) do
                local j=joints[i]
                local pt=measured(j,pos(-1.56*t,-.135*t,.296*math.sin(4.04*t)*t),.34)
                local a=rows[i]
                local w,h=.163*(1-t)^1.4+.004,.123*(1-t)^.6+.009
                rows[i+1]={pt,w,h}
                local n=math.ceil(19*(t-last))
                last=t
                for k=1,n do
                    local u=(k-.5)/n
                    local y=a[3]+(h-a[3])*u
                    for s=-1,if i<4 then 1 else -1,2 do
                        local b=if i<4 then s*.41*(a[2]+(w-a[2])*u) else 0
                        local crest=at(mix(a[1],pt,u),-.016,y*1.166,b)
                        path("Tail",{at(mix(a[1],pt,(k-1)/n),0,y*.81,b),crest,at(mix(a[1],pt,k/n),0,y*.83,b)},2)
                    end
                end
            end
            tail(rows)
        elseif bear or ape or rabbit or name=="Bobcat" then
            if bear then oval(pos(-.147,.016),"Tail",.043,.043,.052)
            elseif not ape then oval(pos(-.167,.023),"Tail",.081,.075,.069) end
        elseif not amphibian then
            local base=measured(20,pos(-.106,.04),.149)
            local a,b,c,d,r,h
            if rodent or name=="Opossum" or otter then
                a,b,c,d=pos(-.316,-.124),pos(-.591,-.258,.088),pos(-.869,-.29,.175),pos(-1.191,-.266,.088)
                r,h=if otter then .118 else .034,if otter then .075 else .021
            elseif bigcat then
                a,b,c,d=pos(-.317,-.066),pos(-.484,-.374,.04),pos(-.692,-.564,.097),pos(-.923,-.456,.162)
                r,h=.062,if tiger then .049 else .038
            elseif masked or name=="Fox" or name=="Coyote" or primate then
                local lift=if name=="Skunk" then .65 elseif primate then -.63 else -.35
                a,b,c,d=pos(-.29,lift*.23),pos(-.51,lift*.62),pos(-.692,lift),pos(-.91,lift*.94)
                r,h=.055,if cat or primate then .033 else .109
            elseif horse then
                a,b,c,d=pos(-.176,.055),pos(-.232,-.232),pos(-.275,-.546),pos(-.4,-.794)
                r,h=.047,.067
            elseif goat or sheep or boar then
                a,b,c,d=pos(-.14,.073),pos(-.216,.071),pos(-.262,.126),pos(-.259,.192)
                r,h=.037,.027
            elseif squirrel then
                a,b,c,d=pos(-.301,.179),pos(-.314,.512),pos(-.031,.691),pos(.418,.515)
                r,h=.071,.144
            elseif reptile then
                a,b,c,d=pos(-.42,-.019,.042),pos(-.86,-.053,.193),pos(-1.32,-.088,.21),pos(-1.67,-.095,-.123)
                r,h=.119,.061
            elseif cat then
                a,b,c,d=pos(-.254,.124),pos(-.297,.419),pos(-.238,.636),pos(-.333,.777)
                r,h=.037,.031
            elseif cow then
                a,b,c,d=pos(-.172,-.078),pos(-.194,-.334),pos(-.216,-.53),pos(-.246,-.716)
                r,h=.024,.016
            elseif deer then
                a,b,c,d=pos(-.155,.035),pos(-.214,-.008),pos(-.263,-.05),pos(-.269,-.108)
                r,h=.046,.056
            elseif armored then
                a,b,c,d=pos(-.247,-.128),pos(-.414,-.209),pos(-.614,-.244),pos(-.861,-.247,.116)
                r,h=.084,.052
            else
                a,b,c,d=pos(-.234,.079),pos(-.37,.175),pos(-.406,.332),pos(-.325,.464)
                r,h=.042,.036
            end
            local tip=measured(21,d,if dog then 1.3 else .52)
            local function follow(i,ref,t)
                local point=ref
                if actual and p[21] and not p[i] then
                    point=mix(base,tip,t)
                    if dog then point=at(point,-.077*math.sin(t*math.pi),.021*math.sin(t*math.pi)) end
                end
                return measured(i,point,.51)
            end
            if squirrel or cat or name=="Dog" then
                -- Interpolate through the tail joints, with a full brush or a heavy, curled tip.
                local keys={pelvis,base,follow(24,a,.25),follow(25,b,.51),follow(26,c,.76),tip}
                local sizes=if squirrel then {r,r,.092,h,.157,.014} else {r,r,h,h*.89,h*.82,h*.66}
                local rows={{pelvis,r}}
                for k=1,5 do
                    local l,r=keys[k],keys[k+1]
                    local u=shift(l,diff(r,keys[k-1] or l),1/6)
                    local v=shift(r,diff(l,keys[k+2] or r),1/6)
                    for i=1,3 do
                        local t=i/3
                        local x,y,z=mix(l,u,t),mix(u,v,t),mix(v,r,t)
                        local w=if squirrel and k==5 then t*t else t
                        table.insert(rows,{mix(mix(x,y,t),mix(y,z,t),t),sizes[k]*(1-w)+sizes[k+1]*w})
                    end
                end
                if cat then
                    local axis=unit(diff(tip,rows[#rows-1][1]))
                    table.insert(rows,{shift(tip,axis,h*.48*scaled),h*.18})
                end
                tube(rows,"Tail",6)
            else
                tail({{pelvis,r},{base,r},{follow(24,a,.25),.5*(r+h)},{follow(25,b,.51),h},
                    {follow(26,c,.76),if cow then .028 else h*.61},{tip,.008}})
            end
        end
        for i,side in ipairs(sides) do
            local s=if i==1 then 1 else -1
            for k=1,2 do
                local hind=k==2
                local g=side..(if hind then " leg" else " arm")
                local j=if hind then 12+(i-1)*4 else 6+(i-1)*3
                local root=measured(j,pos(if hind then hip else x,-.054,s*width*.732),.275)
                local reach=if deer then .942 elseif cow then .769 elseif small then .37 else .678
                local w=if cow then .071 elseif deer then .044 elseif small then .043 else .056
                if horse then reach,w=.911,.059
                elseif goat or sheep then reach,w=.623,.046
                elseif boar then reach,w=.492,.065
                elseif bear then reach,w=.64,.107
                elseif bigcat then reach,w=.617,if tiger then .081 else .068
                elseif primate then
                    reach,w=.56,.068
                    if not hind then root=measured(j,pos(x,.259,s*.149),.27) end
                elseif rabbit then reach,w=.368,if hind then .082 else .041
                elseif otter then reach,w=.238,.044 end
                local knee,ankle,pad
                local step=s*(if hind then -.047 elseif small then -.028 else -.052)
                if amphibian then
                    if hind then
                        knee,ankle,pad=pos(.45,-.108,s*.41),pos(-.09,-.22,s*.474),pos(.082,-.317,s*.51)
                    else
                        knee,ankle,pad=pos(.553,-.178,s*.424),pos(.769,-.299,s*.488),pos(.875,-.319,s*.509)
                    end
                    w=if hind then .104 else .054
                elseif reptile then
                    local z=if hind then .051 else .699
                    local d=if hind then 1 else -1
                    knee=pos(z+.094*d,-.034,s*.254)
                    ankle=pos(z-.111*d+step,-.183,s*.31)
                    pad=at(ankle,-.049*d,-.018,s*.037)
                    w=if croc then (if hind then .074 else .052) elseif hind then .056 else .041
                else
                    local z=if hind then hip else x
                    local spread=s*(width*.812+.018)
                    knee=pos(z+(if hind then .143 else -.103),-.473*reach,spread)
                    ankle=pos(z+(if hind then -.086 else -.015)+step,-(if hind then .721 else .894)*reach,spread)
                    pad=pos(z+(if hind then -.087 else .016)+step,-reach,spread)
                end
                if bear or cow or bigcat then
                    local span=s*width*.874
                    if hind then
                        knee=pos(if bigcat then .153 else .074,-.485*reach,span)
                        ankle=pos((if bear then -.039 else -.077)+step,-(if bear then .842 else .674)*reach,span)
                        pad=pos((if bear then .026 elseif cow then -.043 else .004)+step,-reach,span)
                    else
                        knee=pos(x-.065,-.51*reach,span)
                        ankle=pos(x+step,-.862*reach,span)
                        pad=pos(x+.015+step,-reach,span)
                    end
                elseif rabbit and hind then
                    knee,ankle,pad=pos(.282,-.193,s*.156),pos(-.058,-.311,s*.165),pos(.132,-.364,s*.165)
                elseif primate and not hind then
                    knee,ankle,pad=pos(.542,-.131,s*.202),pos(.803+step,-.426,s*.194),pos(.801+step,-.558,s*.194)
                end
                knee=measured(j+1,knee,.37)
                ankle=measured(j+2,ankle,.42)
                pad=if hind then measured(j+3,pad,.43) elseif actual and p[j+2] then at(ankle,.024,-.058) else pad
                local thigh=if hind then w*1.92 else w*1.49
                if amphibian then thigh=w*1.14 elseif bear then thigh=w*1.54 end
                tube({{root,thigh},{mix(root,knee,.354),thigh*1.026,thigh*1.186},{mix(root,knee,.782),thigh*.708},
                    {knee,w},{mix(knee,ankle,.376),w*.972},{mix(knee,ankle,.829),w*.572},
                    {ankle,w*.618},{pad,w*.554}},g,6)
                if croc then
                    local toes={}
                    for n=-2,if hind then 1 else 2 do
                        local f=n+(if hind then .5 else 0)
                        local toe=at(pad,.147-.035*math.abs(f),-.034,s*(.049*f+.04))
                        table.insert(toes,toe)
                        stroke(pad,toe,g)
                    end
                    if hind then path(g,toes,1) end
                elseif amphibian or reptile then
                    local foot=at(pad,.059,-.022,s*.025)
                    limb(pad,foot,g,.039,.041,4)
                    for n=-2,2 do
                        local toe=at(foot,(if amphibian then .138 else .084)-.023*math.abs(n),.009,n*.044*s)
                        local joint=at(mid(foot,toe),0,.016)
                        path(g,{foot,joint,toe},1)
                        link(at(foot,.016,0,s*.009*n),toe,g,0)
                    end
                elseif bear or bigcat then
                    local foot=at(pad,.035,-.01)
                    oval(foot,g,.092,.049,if bear then .086 else .072,6)
                    for n=-2,2 do
                        local toe=at(foot,.101-.007*n*n,-.02,n*.031)
                        path(g,{at(foot,.035,.032,n*.028),toe,at(foot,.028,-.041,n*.029)},1)
                        if bear then stroke(toe,at(toe,.022,-.018),g) end
                    end
                elseif hoof then
                    tube({{at(pad,-.017,-.029),.025,.036},{at(pad,.012,-.033),.041,.048},
                        {at(pad,.063,-.046),.039,.031},{at(pad,.086,-.059),.026,.018}},g,6,true)
                    stroke(at(pad,.048,-.024),at(pad,.086,-.068),g)
                else
                    local foot=at(pad,.041,-.004)
                    oval(foot,g,.071,.039,.053,5)
                    for n=-1,1 do
                        local claw=at(foot,.083-.012*math.abs(n),-.019,n*.023)
                        path(g,{at(foot,.031,.032,n*.024),claw,at(foot,.029,-.036,n*.025)},1)
                    end
                end
            end
        end
        return
    end
    if kind=="bell" then
        -- Umbrella with a rolled rim, radial canals and trailing oral arms.
        local last
        for _,profile in ipairs({{.022,.111},{.162,.092},{.307,.046},{.411,-.045},{.458,-.176},{.435,-.244},{.369,-.206}}) do
            local row={}
            for k=1,24 do
                local t=k*math.pi/12
                local a=profile[1]
                row[k]=head(a*math.cos(t),profile[2]+.017*math.sin(8*t)*a/.46,a*math.sin(t))
                if last then link(last[k],row[k],"Head",k%2) end
            end
            path("Head",row,1,true)
            last=row
        end
        for j=1,16 do
            local t=j*math.pi/8
            local r=if j%4==0 then .113 else .389
            local prev=head(r*math.cos(t),-.195,r*math.sin(t))
            local strand={{prev,.045}}
            for k=1,14 do
                local d=k/14
                local off=.066*d*math.sin(8*d+t)
                local next=head(r*(1-d*.32)*math.cos(t)+off,-.195-d*(if j%4==0 then .874 else .576+.093*math.sin(j)),
                    r*(1-d*.26)*math.sin(t)+.071*d*math.cos(6*d-t))
                if j%4==0 then
                    if k%2==0 then table.insert(strand,{next,.036*(1.08-d)}) end
                else link(prev,next,"Torso",1) end
                prev=next
            end
            if j%4==0 then tube(strand,"Torso",5) end
        end
        return
    end
    if kind=="long" then
        local snake=name=="Snake"
        local r=if snake then .041 else .074
        local bend=if snake then .34 else .19
        tail({{pelvis,r},{measured(20,pos(-.236,-.012,bend*.763),.299),r*.884},
            {measured(24,pos(-.561,-.016,bend),.566),r*.704},{measured(25,pos(-.882,-.018,bend*.377),.67),r*.572},
            {measured(26,pos(-1.165,-.016,-bend*.246),.753),r*.362},{measured(21,pos(-1.491,-.018,-bend*.351),.94),.006}})
        local rows={{pelvis,r}}
        local back=measured(2,pos(.301,-.013,-bend),.379)
        local chest=measured(3,pos(.624,-.01,-bend*.717),.38)
        local neck=measured(4,head(-.131,-.022,-.068),.173)
        for i=1,17 do
            local t=i/17
            local a,b,c=mix(pelvis,back,t),mix(back,chest,t),mix(chest,neck,t)
            local o=mix(mix(a,b,t),mix(b,c,t),t)
            table.insert(rows,{o,r*(1-.271*t),r*.856})
        end
        tube(rows,"Torso",8)
        tube({{neck,r*.718},{head(-.071,-.005),r*.986,r*.825},{head(-.018,.004),r*1.261,r},
            {skull,r*1.101,r*.919},{head(.056,-.006),r*.879,r*.648},{head(.095,-.007),r*.493,r*.362}},"Head",8)
        for s=-1,1,2 do
            eye(head(.028,r*.47,s*r*.844),r*.221,s)
            path("Head",{head(-.021,-r*.388,s*r*1.063),head(.065,-r*.433,s*r*.779),head(.092,-r*.31,s*r*.381)},1)
        end
        if snake then
            local tip=head(.193,-.018)
            stroke(head(.093,-.017),tip,"Head")
            for s=-1,1,2 do stroke(tip,at(tip,.043,0,s*.014),"Head") end
        end
        return
    end
    if standing then
        local turkey=name=="Turkey"
        local pea=name=="Peafowl"
        local dodo=name=="Dodo"
        local pink=name=="Flamingo"
        local pouch=name=="Pelican"
        local spoon=name=="Spoonbill"
        local smallBird=name=="Killdeer" or name=="Sanderling" or name=="Sandpiper"
        local diver=name=="Anhinga" or name=="Cormorant"
        local coot=name=="Gallinule"
        local broad=turkey or dodo
        local size=if broad then .355 elseif hen or coot then .30 elseif smallBird then .232 elseif wader then .155
            elseif diver then .17 elseif name=="Duck" or name=="Loon" then .254 elseif water then .215 else .267
        local r=if dodo then .154 elseif coot or smallBird then .118 elseif hen or water then .104 elseif wader then .064 else .089
        local base=pos(.542,.061)
        tube({{pos(-.268,.114),.065,.052,"Pelvis"},{pos(-.128,.071),size*.66,size*.59,"Pelvis"},
            {pelvis,size*.91,size*.874,"Pelvis"},{measured(2,pos(.21,-.015),.111),size,size},
            {measured(3,pos(.403,.004),.117),size*.97,size*.99},
            {pos(.547,.016),size*.793,size*.881},{pos(.655,.084),size*.41,size*.456}},"Torso",10,true)
        local neck=measured(4,head(-.136,-.109),.103)
        local t=if hen or dodo then .154 elseif smallBird or coot then .104 elseif wader then .037
            elseif diver or name=="Swan" then .054 elseif water or turkey then .082 else .068
        local bend=at(mid(neck,base),if smallBird or coot then .029 elseif wader then -.125 elseif name=="Swan" then -.069 else .018,.014)
        tube({{base,size*.549},{pos(.608,.146),t*1.19},{bend,t},
            {at(mix(bend,neck,.53),if wader then -.032 else 0,0),t*.89},
            {neck,t*.803},{head(-r*.6,-r*.48),r*.792},{skull,r*.908}},"Torso",8)
        oval(skull,"Head",r*1.18,r,r,8)
        local bill=if pouch then .54 elseif pink or name=="Killdeer" or coot or turkey then .176
            elseif name=="Ibis" or name=="Stork" then .388 elseif spoon then .434
            elseif wader or diver then .314 elseif water or dodo then .276 else .202
        local dip=if pink then -.164 elseif name=="Ibis" then -.181 elseif pouch or dodo then -.108 else -.041
        local endw=if spoon then .087 elseif pink or name=="Duck" then .042 else .004
        tube({{head(r*.79,-.011),r*.61,r*.49},{head(bill*.61,dip*.208),.032,if pouch then .091 elseif pink or dodo then .063 else .029},
            {head(bill*.855,dip*.59),endw*1.16,if spoon then .037 elseif dodo then .051 else .026},
            {head(bill,dip),endw*.63,.009}},"Head",7,true)
        if hen then
            path("Head",{head(-.09,.066),head(-.099,.146),head(-.052,.128),head(-.036,.186),
                head(.006,.143),head(.051,.179),head(.096,.068)},2,true)
            oval(head(.072,-.126),"Head",.026,.059,.029,4)
        elseif turkey or name=="TurkeyHen" then
            -- Lobed throat wattle and soft snood draped over the beak.
            tube({{head(.028,-.058),.021},{head(.013,-.123),.038},{head(-.025,-.172),.027},
                {head(-.04,-.207),.043},{head(-.074,-.254),.016}},"Head",6)
            if turkey then
                tube({{head(.064,.054),.019},{head(.117,.03),.024},{head(.132,-.016,.03),.015},
                    {head(.121,-.076,.041),.007}},"Head",5)
                for i=-1,1 do
                    path("Torso",{pos(.591,-.066,i*.016),pos(.641,-.18,i*.021),pos(.621+i*.018,-.344,i*.012)},2)
                end
            end
        elseif pea then
            for k=-2,2 do
                local endpt=head(-.099+k*.037,.225-.007*k*k)
                stroke(head(-.028,.071),endpt,"Head")
                stroke(endpt,at(endpt,-.022,.015),"Head")
            end
        end
        local endpt=measured(21,if hen then pos(-.541,.431) elseif turkey or pea then pos(-.464,1.116)
            elseif dodo then pos(-.373,.226) elseif standing=="fowl" or diver then pos(-.787,-.037) else pos(-.394,.133),.192)
        if turkey or pea then
            -- A convex fan. Round the individual tips between the two terminal bands.
            local baseTail=pos(-.132,.079)
            local function vane(k,t)
                local a=k*.146
                local endrow=at(mix(baseTail,endpt,math.cos(a)),.145*math.sin(a),0,math.sin(a))
                return at(mix(baseTail,endrow,t),-.142*math.sin(math.pi*t),-.081*(1-math.cos(a))*t)
            end
            for n=-9,9 do
                local edge=vane(n,1)
                local low,high=vane(n-.5,.977),vane(n+.5,.977)
                local shaft={baseTail}
                for _,k in ipairs({.388,.616,.814,.91}) do table.insert(shaft,vane(n,k)) end
                table.insert(shaft,edge)
                path("Tail",shaft,if n%2==0 then 2 else 1)
                path("Tail",{low,edge,high},2)
                path("Tail",{vane(n-.5,.814),low},1)
                for _,t in ipairs({.388,.616,.814,.91}) do
                    link(vane(n-.5,t),vane(n+.5,t),"Tail",if t==.91 then 2 else 1)
                end
                if pea then
                    path("Tail",{vane(n-.256,.754),vane(n,.794),vane(n+.256,.754),vane(n,.674)},2,true)
                end
            end
        end
        for i,side in ipairs(sides) do
            local s=if i==1 then 1 else -1
            local arm,leg=side.." arm",side.." leg"
            eye(head(.041,.023,s*r*.885),r*.182,s)
            path("Head",{head(.08,-.031,s*r*.45),head(bill*.65,dip*.238,s*.033),head(bill,dip)},2)
            if turkey then
                path("Head",{head(-.084,.055),head(0,.095),head(.073,.061),head(.122,.027),head(bill,dip)},2)
                path("Head",{head(.059,-.066),head(.031,-.128),head(.004,-.216),head(-.071,-.263)},2)
                path("Torso",{head(-.08,-.21),pos(.68,.108,s*.055),pos(.642,-.049,s*.136),pos(.51,-.213,s*.172)},2)
            end
            if not turkey and not pea then
                local feathers={}
                for k=0,7 do
                    table.insert(feathers,at(endpt,.0012*k*k,(if hen then -.004 else .001)*k*k,s*.022*k))
                end
                fan(pos(.038,.036,s*.045),feathers,"Tail")
            end
            local j,k=6+(i-1)*3,12+(i-1)*4
            local root=measured(j,pos(.502,size*.479,s*.634*size),.119)
            local elbow=measured(j+1,pos(.243,size*.56,s*size*.874),.105)
            local wrist=measured(j+2,pos(.358,-.051,s*size),.104)
            local tips={}
            for f=0,10 do
                local u=f/10
                local edge=pos(.353-(if turkey then .693 else .59)*u,-size*(.728*math.sin(3.46*u)+(if turkey then u*.9 else 0)),s*size*(1.102-u*u*.709))
                table.insert(tips,edge)
                if f>0 then
                    local notch=mix(wrist,mid(tips[f],edge),.965)
                    path(arm,{tips[f],notch,edge},2)
                    link(wrist,edge,arm,1)
                end
            end
            path(arm,{tips[1],wrist,root,elbow,tips[11]},2)
            local line={}
            for n=1,11 do
                local cover=mix(wrist,tips[n],.56)
                table.insert(line,cover)
                if n%2==1 then link(mix(root,elbow,n/11),cover,arm,1) end
            end
            path(arm,line,1)
            local h=if coot or smallBird then .493 elseif wader then 1 elseif water then .418
                elseif turkey or dodo then .626 else .671
            local z=s*size*.5
            local hip=measured(k,pos(.184,-.044,z),.125)
            local tucked=pink and i==1
            local ankle=measured(k+1,pos(if tucked then .016 else .086-s*.068,-h*(if tucked then .366 else .625),z),.185)
            local foot=measured(k+2,pos(if tucked then .486 else .207-s*.135,if tucked then -.16 else -h,z),.194)
            local scale=if broad then .032 elseif wader and not coot then .017 else .023
            tube({{hip,size*.36},{pos(.276,-h*.303,z),size*.246},{mix(hip,ankle,.84),scale},
                {ankle,scale*1.17},{mix(ankle,foot,.242),scale*.752},{foot,scale*.833}},leg,6)
            local toes={}
            for f=-1,1 do
                local toe=at(foot,(if smallBird then .127 elseif coot then .263 else .209)-.094*math.abs(f),-.026,f*.131)
                table.insert(toes,toe)
                if not water then
                    local knuckle=at(mid(foot,toe),0,.009)
                    path(leg,{foot,knuckle,toe,at(toe,.024,-.011)},2)
                    path(leg,{foot,at(knuckle,0,-.016),toe},1)
                end
            end
            if water then fan(foot,toes,leg)
            else
                path(leg,{foot,at(foot,-.061,.003),at(foot,-.107,-.028)},2)
                if turkey or hen then stroke(mix(foot,ankle,.283),at(foot,-.083,.104),leg) end
            end
        end
        return
    end
    if wing then
        local owl=name=="Owl"
        local falcon=name=="Falcon"
        local parrot=name=="Cockatoo" or name=="Parrot" or name=="Parakeet"
        local eagle=name=="Eagle" or name=="Hawk" or name=="Caracara" or name=="Osprey"
        local raptor=eagle or owl or name=="Vulture"
        local fork=name=="Frigatebird" or name=="Tern"
        local ocean=fork or name=="Gull" or name=="Gannet"
        local crest=name=="Cockatoo" or name=="Cardinal" or name=="Jay"
        local corvid=name=="Crow" or name=="Jay"
        local seed=name=="Finch" or name=="Sparrow" or name=="Cardinal" or name=="Chickadee"
        local hook=parrot or raptor or falcon
        local w=if bat then .131 elseif owl or parrot or seed then .251 elseif ocean then .148 else .202
        local r=if owl then .25 elseif seed or parrot then .181 elseif ocean or name=="Vulture" then .109 else .142
        local bill=if bat then .153 elseif name=="Woodpecker" or ocean then .365 elseif corvid then .31
            elseif hook or name=="Mockingbird" then .287 else .246
        local neck=measured(4,head(-.217,-.052),.163)
        tube({{pos(-.118,0),.051,.036,"Pelvis"},{pelvis,.096,.071,"Pelvis"},{pos(.205,-.016),w*.833,w*.807},
            {measured(2,pos(.381,-.024),.138),w,w*1.101},{measured(3,pos(.568,.01),.147),w*.937,w},
            {pos(.701,.031),w*.786,w*.797},{neck,.094,.113}},"Torso",10)
        local dip=if hook then -.145 else -.046
        local reach=if parrot then .064 elseif hook then .037 else 0
        tube({{neck,.096,.119},{head(-r*.73,-.019),r*.827,r},{skull,r,r},
            {head(r*.67,-.014),r*.76,r*.782},{head(r*.92,-.022),r*.498,r*.431},
            {head(bill*.865+reach,-.028),if hook then .049 else .026,if hook then .062 else .023},
            {head(bill,dip),if bat then .038 else .005,.009}},"Head",8)
        local tail=if bat then .197 elseif owl then .334 elseif seed or name=="Pigeon" then .453
            elseif name=="Mockingbird" or name=="Parakeet" or name=="Jay" then 1.064
            elseif fork then .568 elseif falcon or raptor then .717 else .794
        local tip=measured(21,pos(-tail,-.04),.408)
        local span=if bat then 1 elseif owl then .92 elseif eagle or ocean then 1.32 elseif raptor then 1.158
            elseif seed then .686 elseif parrot or name=="Robin" then .779 else .907
        for i,side in ipairs(sides) do
            local s=if i==1 then 1 else -1
            local arm,leg=side.." arm",side.." leg"
            if owl then
                local brow=head(.107,.066,s*.18)
                eye(brow,.083,s)
                fan(head(-.088,.137,s*.104),{head(-.12,.315,s*.196),head(.015,.184,s*.17),brow},"Head")
            else eye(head(.049,.036,s*r*.852),if raptor then .043 else .032,s) end
            if crest then
                local h=if name=="Cockatoo" then .347 else .271
                fan(head(.094,.084,s*.075),{head(-.048,h*.923,s*.05),head(-.154,h,s*.063),
                    head(-.226,h*.866,s*.036),head(-.146,.119,s*.08)},"Head")
            end
            if bat then
                local ear=head(-.036,.035,.12*s)
                fan(ear,{at(ear,-.093,.041,s*.024),at(ear,-.112,.169,s*.038),at(ear,-.064,.226,s*.044),
                    at(ear,.011,.212,s*.037),at(ear,.052,.09,s*.028),at(ear,.032,-.013)}, "Head")
            else
                path("Head",{head(.106,-.048,s*.062),head(.851*bill+reach,-.056,s*.024),head(bill,dip)},2)
                for k=0,4 do
                    local a=pos(.078,.012,s*k*.018)
                    local b=at(tip,(if fork then -.025 elseif raptor then .012 else .007)*k*k,.013*k,s*(if raptor or fork then .083 else .054)*k)
                    local q=at(b,.041,0,s*.054)
                    path("Tail",{a,b,q,a},1)
                    link(mix(a,b,.595),mix(a,q,.595),"Tail",0)
                end
            end
            local j,k=6+(i-1)*3,12+(i-1)*4
            local root=measured(j,pos(.646,.047,s*.132),.26)
            local elbow=measured(j+1,pos(.327,.156,s*.479*span),.41)
            local wrist=measured(j+2,pos(if ocean then .882 else .691,.214,s*.993*span),.614)
            local backsweep=if ocean or falcon then .902 elseif raptor then .126 else .401
            local outer=at(wrist,-backsweep,if owl or parrot then .226 else -.117,s*1.066*span)
            tube({{root,.073},{elbow,.055},{wrist,.043},{mid(wrist,outer),.024},{outer,.004}},arm,6)
            local heel=measured(k+1,pos(.034,-.132,s*.122),.288)
            local foot=measured(k+2,pos(-.14,-.109,s*.157),.274)
            limb(measured(k,pos(.213,-.068,s*.082),.193),heel,leg,.033,.021)
            limb(heel,foot,leg,.021,.014)
            for f=-1,1 do
                local toe=at(foot,-.097,-.021,f*.04)
                stroke(foot,toe,leg)
                if raptor or falcon then path(leg,{toe,at(toe,.025,-.051),at(toe,.059,-.046)},2) end
            end
            if bat then
                fan(tip,{foot,pelvis},"Tail")
                local prev=foot
                for n=0,4 do
                    local t=n/4
                    local out=at(mix(pos(-.042,-.061,s*.527),outer,t),-.419*math.sin(t*math.pi),-.103*math.sin(t*math.pi))
                    local peak=at(mid(prev,out),.092,.027)
                    path(arm,{prev,peak,out},1)
                    local hinge=at(mix(wrist,out,.459),-.038,.056)
                    path(arm,{wrist,hinge,out},2)
                    link(hinge,peak,arm,0) link(wrist,peak,arm,0)
                    prev=out
                end
                fan(root,{foot,elbow,wrist},arm)
                stroke(wrist,at(wrist,.137,.031,.09*s),arm)
            else
                -- Greater coverts overlap the secondary feathers. The outer
                -- primaries splay apart on soaring birds of prey.
                local slots=raptor and not owl
                local last,prev
                for n=0,16 do
                    local t=n/16
                    local base=if n<4 then mix(root,elbow,n/4) elseif n<8 then mix(elbow,wrist,(n-4)/4) else mix(wrist,outer,(n-8)/9)
                    local x=math.sin(math.pi*t)
                    local f=if slots then .77 elseif ocean or falcon then .034 elseif owl then .612 else .414
                    local lead=if slots then .031*math.sin(n*1.76) else 0
                    local out=at(mix(pos(.041,-.077,s*.157),outer,t),-f*x,-.058*x,s*span*x*(.32+lead))
                    local u=if slots and n>9 then .027 else .048
                    local edge=at(out,.025,-.003,s*span*u)
                    local rib=at(mix(base,edge,.514),-.039,.056)
                    local peak=at(mid(out,edge),-.038,0,s*(if slots and n>9 then .109 else .027))
                    path(arm,{base,out,peak,edge,rib,base},1)
                    if last then
                        local tuck=if slots and n>9 then .28 elseif n>8 then .093 else .032
                        path(arm,{prev,mix(mid(prev,out),base,tuck),out},2)
                        link(last,rib,arm,1)
                    end
                    last,prev=rib,edge
                end
            end
        end
        return
    end
    if kind=="insect" or (kind=="crab" and name~="Crab") then
        local fly,spider,claws=name=="Fly",name=="Tarantula",name=="Crawfish"
        if kind=="crab" then
            -- Six tapering abdominal segments join the tail fan behind
            -- the carapace. Spiny lobsters have feelers instead of pincers.
            local rings={}
            for i=0,6 do
                local t=i/6
                rings[i+1]={pos(-.91+.98*t,-.17*(1-t)^2),.124+.092*t,.079+.083*t}
            end
            tube(rings,"Tail",8)
            tube({{pelvis,.214,.163,"Pelvis"},{pos(.26,.017),.251,.192},{pos(.65,.011),.267,.208},
                {skull,.126,.116},{head(.17,-.03),.013,.021}},"Torso",10)
        else
            oval(pelvis,"Pelvis",.492,.299,.337,9)
            oval(pos(.653,0),"Torso",.366,.237,.278,8)
            if fly then oval(skull,"Head",.201,.222,.311,8) end
        end
        for i,side in ipairs(sides) do
            local s=if i==1 then 1 else -1
            local arm,leg=side.." arm",side.." leg"
            if fly then
                oval(head(.053,.046,s*.19),"Head",.165,.179,.149)
                fan(pos(.752,.182,.17*s),{pos(.26,.35,.847*s),pos(-.295,.446,1.16*s),
                    pos(-.523,.415,1.11*s),pos(-.564,.389,.898*s),pos(-.235,.337,.529*s),pos(.352,.264,.327*s)},arm)
                limb(head(.12,-.127),head(.234,-.301),"Head",.052,.027)
            elseif spider then
                eye(head(-.077,.137,s*.087),.041,s)
                limb(head(-.048,-.079,s*.091),head(.04,-.227,s*.052),"Head",.073,.011)
                tube({{head(-.113,-.064,s*.166),.054},{head(.171,-.081,s*.243),.049},
                    {head(.253,-.211,s*.213),.032}},"Head",5)
            else
                local base=pos(-.887,-.159)
                fan(base,{at(base,-.166,0,s*.266),at(base,-.313,-.034,s*.294),at(base,-.38,-.06,s*.161),
                    at(base,-.322,-.089,s*.079),at(base,-.367,-.108)},"Tail")
                oval(head(0,.092,s*.108),"Head",.052,.053,.047)
                local reach=if claws then .843 else 1.811
                tube({{head(.011,.024,s*.088),.032},{head(.21,.112,s*.167),.022},
                    {head(reach*.62,.221,s*.42),.015},{head(reach,.179,s*.791),.003}},"Head",5)
                if claws then
                    local hand=head(.163,-.055,s*.555)
                    tube({{pos(.695,-.095,.177*s),.071},{head(-.207,-.123,s*.603),.053},
                        {hand,.129,.084},{at(hand,.17,0),.089,.059}},arm,7)
                    for k=-1,1,2 do
                        limb(at(hand,.151,0,k*.061),at(hand,.423,0,k*.127),arm,.06,.011)
                    end
                end
            end
            local n=if fly then 3 elseif name=="Lobster" then 5 else 4
            local r=if spider then .063 elseif fly then .023 else .039
            local span=if spider then 1.4 elseif fly then .89 else .709
            for k=1,n do
                local t=(2*k-n-1)/(n-1)
                local g=if not fly and t>0 and not claws then arm else leg
                local x=if kind=="crab" then .454 else .633
                local reach=span*(1-.38*t*t)
                tube({{pos(x+.225*t,-.07,s*.168),r},{pos(x+.43*t,-.037,s*reach*.53),r*.868},
                    {pos(x+.64*t,span*.174,s*reach*.714),r},{pos(x+span*t,-.225,s*reach),r*.56},
                    {pos(x+span*1.155*t,-.422,s*(reach+.133)),.007}},g,5)
            end
        end
        return
    end
    if kind=="crab" then
        tube({{pos(-.063,0),.413,.076,"Pelvis"},{pelvis,.588,.127,"Pelvis"},{pos(.233,.023),.739,.181},
            {pos(.551,.027),.817,.203},{pos(.762,.036),.751,.176},{pos(.893,.043),.607,.138},
            {skull,.419,.078}},"Torso",12,true)
        for i,side in ipairs(sides) do
            local s=if i==1 then 1 else -1
            local arm,leg=side.." arm",side.." leg"
            local j=6+(i-1)*3
            local a=measured(j,pos(.622,0,s*.541),.343)
            local b=measured(j+1,pos(.844,.021,s*1.078),.444)
            local claw=measured(j+2,pos(1.223,.107,s*.921),.433)
            local r=if i==1 then .208 else .177
            limb(a,b,arm,.154,.114,6)
            tube({{b,.119},{mix(b,claw,.566),r,r*1.231},{claw,r,r*1.167},
                {at(claw,.091,0,-s*.071),r*.763,r*.91}},arm,8)
            for k=-1,1,2 do
                local toe=at(claw,.276,k*.16,-s*.187)
                tube({{at(claw,.046,.089*k),.084},{toe,.06},{at(toe,.135,-k*.112,-s*.136),.007}},arm,6)
            end
            local dot=head(-.012,.117,s*.317)
            limb(head(-.089,.044,s*.311),dot,"Head",.038,.041)
            oval(dot,"Head",.081,.071,.071)
            eye(at(dot,.067,.012,s*.028),.032,s)
            for k=1,4 do
                local a=(k-2.5)*.211
                local root=pos(.313+a,-.016,s*.521)
                local tip=pos(.315+2.337*a,.132,s*1.211)
                tube({{root,.079},{mix(root,tip,.41),.105,.079},{tip,.059},{at(tip,a*.421,-.146,s*.253),.043},
                    {at(tip,a*.678,-.464,s*.418),.008}},leg,5)
            end
        end
        return
    end
    if kind=="ray" then
        local manta=name=="Ray"
        tube({{pelvis,.079,.055,"Pelvis"},{pos(.178,.017),.234,.083},{pos(.449,.032),.368,.142},
            {pos(.682,.039),.354,.148},{head(-.123,.022),.262,.109,"Head"},{skull,.139,.059,"Head"}},"Torso",10,true)
        tail({{pelvis,.047},{measured(20,pos(-.235,0),.146),.029},{measured(24,pos(-.757,-.088,.102),.372),.016},
            {measured(25,pos(-1.153,-.124,.196),.412),.009},{measured(21,pos(-1.548,-.091,.466),.683),.003}})
        for i,side in ipairs(sides) do
            local s=if i==1 then 1 else -1
            local g=side.." arm"
            local j=6+(i-1)*3
            local tip=measured(j+2,pos(if manta then .321 else .466,.203,s*(if manta then 1.409 else .945)),.514)
            local prev
            for k=0,10 do
                local t=k/10
                local a=if manta then .062 else -.104
                local x=if k==10 then .041 else (1-t)^.694
                local o=at(mix(pos(.483,0,s*.158),tip,t),a*math.sin(t*math.pi),-.161*math.sin(t*math.pi))
                local row={}
                for n=1,8 do
                    local q=n*math.pi/4
                    row[n]=at(o,.487*x*math.cos(q),.085*x*math.sin(q))
                    if prev then link(prev[n],row[n],g,1) end
                end
                path(g,row,0,true) prev=row
            end
            if manta then
                tube({{head(-.126,.026,s*.207),.102,.064},{head(.041,-.02,s*.234),.064,.051},
                    {head(.238,-.078,s*.181),.027,.019}},"Head",6)
            end
            eye(head(-.144,.11,.177*s),.024,s)
        end
        return
    end
    if aqua then
        local bill=name=="Sailfish" or name=="Swordfish"
        local long=bill or name=="Gar" or name=="Barracuda" or name=="Pickeral" or name=="Mackerel"
        local disk=name=="Bluegill" or name=="Spadefish" or name=="Sunfish" or name=="Permit" or name=="Damselfish"
        local tuna=name=="Tuna" or name=="Jack"
        local lion,mahi,snake=name=="Lionfish",name=="Dolphinfish",name=="Frankenfish"
        local dolphin=name=="Dolphin"
        local giant=whale or manatee
        local hammer=variant:find("hammerhead",1,true)
        local h=if disk then .336 elseif manatee then .282 elseif giant then .253 elseif long then .112 elseif tuna then .224 elseif shark then .186
            elseif name=="Grouper" then .264 elseif name=="Herring" then .134 else .167
        local w=if disk then .077 elseif giant then .227 elseif shark then .15 elseif dolphin then .133
            elseif long then .078 elseif name=="Catfish" then .133 else .111
        if lion then h,w=.271,.149 elseif snake then h,w=.143,.138 elseif mahi then h,w=.205,.081 end
        local caudal=if giant then -.486 elseif shark or dolphin or snake then -.593 else -.358
        local root=measured(21,pos(caudal,0,.023),.328)
        local depth=if giant then .041 elseif dolphin then .033 elseif shark then .048 else h*.287
        local snout=if bill then .588 elseif name=="Gar" then .342 elseif dolphin then .226 elseif shark then .186
            elseif name=="Barracuda" then .186 else .136
        local jaw=if manatee then .655 elseif giant or shark then .759 elseif dolphin then .369 elseif long then .431 else .591
        if lion then jaw,snout=.793,.161 elseif snake then jaw,snout,depth=.554,.204,.081
        elseif mahi then jaw,snout=.851,.124 end
        local neck=measured(4,pos(.838,0),.15)
        local brow=if mahi then .074 else 0
        tube({{root,if fish or shark then .026 else .082,depth,"Tail"},
            {measured(20,mix(root,pelvis,.49),.179),w*.416,h*.372,"Tail"},
            {pelvis,w*.552,h*.613,"Pelvis"},{pos(.146,.017),w*.736,h*.821,"Pelvis"},
            {measured(2,pos(.312,.018),.139),w*.896,h*.964},{pos(.5,.011),w,h},
            {measured(3,pos(.672,0),.139),w*1.017,h*.996},{neck,w*.916,h*(if whale then .963 else .852)},
            {head(-.076,.004),w*.884,h*(if whale then .921 else .729),"Head"},
            {at(skull,0,brow*.42),w*(if hammer then 1.274 else jaw),h*jaw,"Head"},
            {head(snout*.42,-.011+brow*.55),w*jaw*.863,h*jaw*.817+brow*.427,"Head"},
            {head(snout*.881,-.022),w*jaw*.631,h*jaw*.399,"Head"},
            {head(snout,-.019),if bill then .004 else w*jaw*.341,if bill then .004 else h*jaw*.214,"Head"}},"Torso",12)
        for i,side in ipairs(sides) do
            local s=if i==1 then 1 else -1
            local g=side.." arm"
            local j=6+(i-1)*3
            local fin=measured(j,pos(.691,-h*.223,s*w*.85),.19)
            local endpt=measured(j+2,at(fin,if fish then -.313 else -.396,-.127,s*(if fish then .139 else .362)),.276)
            if manatee then
                local pad=measured(j+2,at(fin,-.098,-.292,s*.206),.19)
                tube({{fin,.079,.071},{mid(fin,pad),.094,.054},{pad,.105,.04},
                    {at(pad,-.071,-.059),.079,.028},{at(pad,-.082,-.078),.021,.014}},g,8)
                oval(head(.102,-.043,s*.062),"Head",.092,.099,.076)
                eye(head(.158,.034,s*.061),.013,s)
                for k=1,4 do
                    local o=head(.149,-.033*k,s*.101)
                    link(o,at(o,.046,-.017,s*.03),"Head",1)
                end
            elseif lion then
                local fanRays={}
                for k=0,12 do
                    local t=k*math.pi/18
                    local tip=at(fin,-.54*math.cos(t),-.445*math.sin(t)+.041,s*(.311+.209*math.sin(t)))
                    table.insert(fanRays,mix(fin,tip,.8))
                    stroke(fin,tip,g)
                end
                fan(fin,fanRays,g)
                local eye=head(-.061,h*.254,s*w*.829)
                path("Head",{eye,at(eye,-.028,.176),at(eye,-.039,.237)},2)
            else
                fan(fin,{at(fin,.063,0),at(mid(fin,endpt),.063,-.025,s*.052),endpt,at(mid(fin,endpt),-.103,.031),
                    at(fin,-.186,-.031,-s*.016)},g)
            end
            if hammer then
                local tip=head(.031,0,s*.389)
                tube({{skull,.092,.093},{mid(tip,skull),.067,.062},{tip,.116,.059}},"Head",7)
                eye(at(tip,.042,.039,s*.051),.021,s)
            else eye(head(-.061,h*.254,s*w*.829),if fish then .024 else .015,s) end
            path("Head",{head(-.091,-.036,s*w*.838),head(.042,-.044,s*w*jaw*.907),head(snout*.93,-.023,s*w*jaw*.39)},2)
            if name=="Catfish" then
                for n=1,3 do
                    local o=head(.096,-.01*n,s*.031)
                    path("Head",{o,at(o,-.083,-.031,s*n*.072),at(o,-.295,-.066,s*n*.109)},1)
                end
            end
            if shark or fish then
                local o=pos(.253,-.743*h,s*w*.403)
                fan(o,{at(o,.127,0),at(o,-.164,-.137,s*.122),at(o,-.091,-.014)},side.." leg")
                for j=1,if shark then 5 else 1 do
                    local a=.819-.024*j
                    path("Head",{pos(a,h*.427,s*w*.862),pos(a-.021,0,s*w*.992),pos(a,-h*.532,s*w*.843)},1)
                end
            end
            local axis=if shark or fish then up else left
            local amount=if shark and i==1 then .404 elseif giant or tuna or mahi then .322 else .247
            local function tip(a,b) return shift(at(root,a,0),axis,s*b*amount*scaled) end
            if manatee then
                if i==1 then
                    tube({{root,.084,.043},{at(root,-.114,.004),.207,.052},{at(root,-.226,.009),.239,.049},
                        {at(root,-.328,.021),.215,.036},{at(root,-.409,.034),.125,.018},{at(root,-.433,.04),.024,.006}},"Tail",12,true)
                end
            elseif snake or lion then
                local rays={}
                for k=0,7 do
                    local t=k*.157
                    table.insert(rays,tip(-.249*math.cos(t),math.sin(t)*(if lion then 1 else .667)))
                end
                table.insert(rays,tip(0,.269))
                fan(root,rays,"Tail")
            elseif mahi then
                fan(root,{tip(.007,.101),tip(-.032,.297),tip(-.297,1),tip(-.207,.475),tip(-.105,0)},"Tail")
            else
                local d=if shark and i==1 then -.426 elseif tuna then -.284 else -.196
                fan(root,{tip(-.073,.524),tip(d,1),tip(d*.816,.556),tip(if tuna then -.061 else -.114,0)},"Tail")
            end
        end
        if lion then
            for k=0,12 do
                local t=k/12
                local a=pos(.059+.748*t,h*(.62+.103*t))
                local peak=at(a,-.21+.242*t,.155+.27*math.sin(t*2.7))
                path("Torso",{a,peak,at(a,.038,0)},2)
            end
        elseif snake or mahi then
            -- A low ribbon on the snakehead, rising into a tall crest on the mahi.
            for s=-1,1,2 do
                local last
                for k=0,19 do
                    local t=k/19
                    local x=caudal+.056+t*((if s<0 then .237 elseif snake then .675 else .856)-caudal)
                    local bottom=if snake then .417 else .211
                    local rib=bottom+(.799-bottom)*math.clamp((x-caudal)/(.304-caudal),0,1)
                    local a=pos(x,s*h*rib)
                    local rise=math.sin(t*math.pi)^.57
                    local b=at(a,-.067*rise,s*rise*(if mahi and s>0 then .166+t^5*.241 else .093))
                    if last then stroke(last,b,"Torso") end
                    link(at(a,0,-s*.038),b,"Torso",1)
                    last=b
                end
            end
        elseif not manatee then
            local sail=name=="Sailfish"
            local top=if sail then .365 elseif shark or whale then .254 elseif tuna then .191 else .126
            local fin={}
            for n=0,10 do
                local t=n/10
                local peak=if sail then 1-(2*t-1)^4 elseif fish and not tuna then math.sin(math.pi*t)^.65 else 1-math.abs(2*t-1)
                local x=if sail then t*.744 else .146+.457*t-peak*(if fish then .074 else .157)
                local a=pos(x,h*(.696+.288*t)+top*peak)
                table.insert(fin,a)
            end
            fan(pos(.378,h*.836),fin,"Torso")
            if shark or tuna or bill then
                for i=1,if shark then 1 else 6 do
                    local o=pos(.043-i*.039,h*(.697-.037*i))
                    fan(o,{at(o,-.044,0),at(o,-.063,if shark then .07 else .03),at(o,.015,0)},"Torso")
                end
            end
        end
    end
end
-- Clip the saved bearing to the wireframe around the recorded hit. A
-- crossing is a display estimate, never evidence of an actual exit wound.
local function crossing(point,dir)
    local lo,hi=math.huge,-math.huge
    local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
    return function(a,b,c)
        if not a then
            -- Only a section that encloses the hit, or lies just under
            -- the measured skin, can contribute a segment.
            if lo<-.008 and hi>=-.035 and hi-lo>.012 then return {lo,hi} end
            return
        end
        local u,v=diff(b,a),diff(c,a)
        local h=cross(dir,v)
        local det=dot(u,h)
        if math.abs(det)<1e-9 then return end
        local offset=diff(point,a)
        local x=dot(offset,h)/det
        if x<-.00001 or x>1.00001 then return end
        local q=cross(offset,u)
        local y=dot(dir,q)/det
        if y<-.00001 or x+y>1.00001 then return end
        local t=dot(v,q)/det
        lo,hi=math.min(lo,t),math.max(hi,t)
    end
end
local function construct(pose,animal,region,tag,projectile)
    local p,bearing=decode(pose,animal)
    local name=species(animal)
    local kind=rigs[name]
    local actual=p~=nil and p~=neutral
    if not p then
        if not kind then return end
        local high=if name=="Deer" then .472 elseif name=="Cattle" then .1
            elseif kind=="wing" then .28 elseif kind=="mammal" then .197 else .008
        p={v(0,0,0),v(.31,.025,if kind=="long" then -.25 else 0),v(.63,0,0),v(.79,high*.66,0),if kind=="bell" then v(0,1,0) else v(1,high,0)}
    end
    local nodes,edges={},{}
    local function node(a)
        if not a.id then nodes[#nodes+1]=a a.id=#nodes end
        return a.id
    end
    -- One vertex dictionary per drawing. Keep the shared reference pose immutable.
    local q={}
    for i,a in pairs(p) do q[i]=v(a[1],a[2],a[3]) end
    p=q
    local function link(a,b,group,grade)
        if a and b then
            local l,r=node(a),node(b)
            edges[#edges+1]={l,r,group and group==region,grade or 1}
        end
    end
    local shoulder=if p[6] and p[9] then mid(p[6],p[9]) else p[3] or mid(p[1],p[5])
    local up=unit(diff(shoulder,p[1]))
    local side=if p[6] and p[9] then unit(diff(p[6],p[9])) else worldX
    local front=unit(cross(side,up))
    local width=if p[6] and p[9] then len(diff(p[6],p[9])) else 0
    local size=if animal then len(diff(p[5],p[1])) else math.clamp(width/.394,.74,1.35)
    local point=actual and region and ((not animal and p[28]) or p[joint(tag)] or (extra[tag] and p[23]))
    local segment
    -- Elliptical sections perpendicular to each local bone. Profiles share
    -- vertices along the limb. Front and rear edges shade independently.
    local function shell(a,b,group,profile,n,reference)
        if not a or not b then return end
        local axis=diff(b,a)
        if len(axis)<.002 then return end
        local axisY=unit(axis)
        local axisX=cross(axisY,reference or front)
        if len(axisX)<.1 then axisX=cross(axisY,if math.abs(axisY[1])<.8 then worldX else worldZ) end
        axisX=unit(axisX)
        local axisZ=cross(axisX,axisY)
        local test=projectile and not animal and group==region and point and p[22] and crossing(point,p[22])
        local prev
        for index,s in ipairs(profile) do
            local row={}
            local center=shift(shift(a,axis,s[1]),axisZ,(s[4] or 0)*size)
            for i=1,n do
                local angle=2*math.pi*(i-1)/n
                local t=shift(shift(center,axisX,s[2]*size*math.cos(angle)),axisZ,s[3]*size*math.sin(angle))
                row[i]=t
                if prev then link(prev[i],t,group,1) end
                if i>1 then link(row[i-1],t,group,0) end
            end
            link(row[n],row[1],group,0)
            if test then
                for i=1,n do
                    local j=i%n+1
                    if prev then
                        test(prev[i],row[i],row[j])
                        test(prev[i],row[j],prev[j])
                    end
                    if index==1 or index==#profile then test(center,row[i],row[j]) end
                end
            end
            prev=row
        end
        if test then
            local span=test()
            if span and (not segment or span[2]>segment[2]) then segment=span end
        end
    end
    local function result()
        local source=bearing or p[22]
        local estimate
        -- Earlier animal reports can retain a measured bearing but lack the
        -- optional damage joint. Derive a display anchor for this frame only.
        if animal and region and not point and source then
            estimate=between(p,tag)
            if not estimate then
                local count=0
                local sum=v(0,0,0)
                for _,e in ipairs(edges) do
                    if e[3] then
                        count+=1
                        sum=shift(sum,mid(nodes[e[1]],nodes[e[2]]),1)
                    end
                end
                if count>0 then estimate=shift(v(0,0,0),sum,1/count) end
            end
        end
        if point then
            -- Concentrate the accent at the selected joint. A measured hand
            -- impact should not paint an entire upper arm as damaged.
            local radius=size*(if animal then .17 else .125)
            for _,edge in ipairs(edges) do
                if edge[3] then
                    local a,b=nodes[edge[1]],nodes[edge[2]]
                    edge[3]=len(diff(a,point))<=radius or len(diff(b,point))<=radius
                end
            end
        end
        local partial=actual and kind and (not p[2] or not p[3] or (kind=="mammal" or kind=="reptile" or kind=="frog"
            or kind=="wing" or kind=="shell") and not (p[6] and p[8] and p[9] and p[11] and p[12] and p[14] and p[16] and p[18]))
        local anchor=point or estimate
        return {nodes=nodes,edges=edges,hit=if anchor then node(anchor) else nil,actual=actual,partial=partial,segment=segment,
            source=if anchor then source else nil,kind=viewKind(name,kind),estimated=estimate~=nil}
    end
    if animal then
        wildlife(p,name,kind,size,shell,link,actual,if type(animal)=="string" then animal:lower() else "")
        return result()
    end
    local function bone(a,b,g)
        link(a,b,g,2)
    end
    local neck=p[4] or mid(shoulder,p[5])
    local pelvis=p[1]
    local spine=pelvis
    for i=2,4 do
        if p[i] then bone(spine,p[i],"Torso") spine=p[i] end
    end
    bone(spine,p[5],"Head")
    bone(shoulder,neck,"Torso")
    bone(shoulder,p[3],"Torso")
    bone(p[12],p[16],"Pelvis")
    do
        shell(pelvis,shoulder,"Torso",{{.06,.127,.094},{.29,.118,.091},{.5,.15,.11},{.73,.176,.119,.01},{.94,.192,.093},{1.10,.069,.065}},10)
        shell(pelvis,shoulder,"Pelvis",{{-.19,.08,.063},{-.07,.137,.095},{.08,.13,.097}},8)
        local vertical=unit(diff(p[5],neck))
        local facing=unit(cross(side,vertical))
        local cap=shift(p[5],vertical,.112*size)
        shell(neck,cap,"Head",{{.15,.043,.054,.03},{.32,.077,.095,.02},{.58,.087,.108},{.8,.079,.098},{.98,.036,.042}},10)
        shell(shoulder,neck,"Head",{{0,.069,.061},{1,.052,.057}},8)
        -- Orbital rings, jaw hinges and clavicles follow the captured axes.
        local function facePoint(x,y,z)
            return shift(shift(shift(p[5],side,x*size),vertical,y*size),facing,z*size)
        end
        local chin=facePoint(0,-.084,.085)
        for s=-1,1,2 do
            local last
            for i=0,8 do
                local a=i*math.pi/4
                local point=facePoint(s*(.036+.023*math.cos(a)),.013+.017*math.sin(a),.107-.009*math.cos(a))
                link(last,point,"Head",1) last=point
            end
            local jaw=facePoint(.059*s,-.062,.046)
            link(jaw,chin,"Head",2) link(jaw,facePoint(.071*s,-.006,.008),"Head",1)
            link(shift(shoulder,front,.071*size),if s==1 then p[6] else p[9],"Torso",2)
        end
        -- Curved ribs from the thoracic spine to the sternum.
        for i=1,6 do
            local t=.44+i*.075
            local origin=shift(pelvis,diff(shoulder,pelvis),t)
            for s=-1,1,2 do
                local last=shift(origin,front,-.086*size)
                for k=1,5 do
                    local angle=k*math.pi/5
                    local r=shift(shift(shift(origin,side,s*(.112+.024*math.sin(i*.48))*size*math.sin(angle)),front,-.09*size*math.cos(angle)),up,-.025*size*math.sin(angle))
                    link(last,r,"Torso",0) last=r
                end
            end
        end
    end
    for n,limb in ipairs(sides) do
        local a,b=6+(n-1)*3,12+(n-1)*4
        local arm=limb.." arm"
        local leg=limb.." leg"
        bone(shoulder,p[a],arm)
        bone(p[a],p[a+1],arm) bone(p[a+1],p[a+2],arm)
        bone(pelvis,p[b],"Pelvis")
        bone(p[b],p[b+1],leg) bone(p[b+1],p[b+2],leg) bone(p[b+2],p[b+3],leg)
        shell(p[a],p[a+1],arm,{{-.05,.038,.045},{.25,.051,.054},{.96,.031,.03}},6)
        shell(p[a+1],p[a+2],arm,{{0,.032,.031},{.29,.041,.04},{1,.022,.022}},6)
        shell(p[b],p[b+1],leg,{{-.07,.056,.07},{.24,.079,.081},{.66,.058,.065},{1,.044,.049}},6)
        shell(p[b+1],p[b+2],leg,{{0,.045,.042},{.29,.054,.06,-.01},{.72,.033,.04},{1,.027,.03}},6)
        shell(p[b+2],p[b+3],leg,{{0,.032,.04},{.61,.047,.031},{1.18,.045,.023}},6,up)
        local wrist=p[a+2]
        local palm=unit(diff(wrist,p[a+1]))
        local knuckles=shift(wrist,palm,.088*size)
        local spread=unit(cross(palm,front))
        shell(wrist,knuckles,arm,{{0,.019,.022},{.46,.031,.028},{1,.039,.016}},6)
        for k=1,4 do
            local root=shift(knuckles,spread,(k-2.5)*.017*size)
            local tip=shift(root,palm,(.084-.009*math.abs(k-2))*size)
            link(root,shift(tip,spread,(k-2.5)*.006*size),arm,1)
        end
        link(mid(wrist,knuckles),shift(knuckles,spread,(if n==1 then -.06 else .06)*size),arm,1)
    end
    return result()
end
-- The pose does not change as the camera moves. Only transform the vertices.
local cache
local cool={{.24,.48,.44},{.31,.60,.54},{.38,.70,.57},{.46,.79,.62},{.59,.90,.71},{.70,.98,.76},{.91,1,.88}}
local warm={{.43,.30,.11},{.65,.44,.14},{.83,.56,.18},{1,.69,.20},{1,.78,.24},{1,.86,.4},{1,.94,.69}}
local hot={{.39,.105,.12},{.58,.16,.15},{.78,.19,.17},{.93,.24,.22},{1,.33,.29},{1,.46,.42},{1,.70,.58}}
local canvas={.036,.069,.092}
local grid={.068,.126,.158}
local bracket={.22,.42,.46}
local function clip(a,b,u,v,x,y,r,t)
    if a>=x and a<=r and b>=y and b<=t and u>=x and u<=r and v>=y and v<=t then return a,b,u,v end
    local dx,dy=u-a,v-b
    local lo,hi=0,1
    if dx==0 then if a<x or a>r then return end
    else
        local l,h=(x-a)/dx,(r-a)/dx
        lo,hi=math.max(lo,math.min(l,h)),math.min(hi,math.max(l,h))
    end
    if dy==0 then if b<y or b>t then return end
    else
        local l,h=(y-b)/dy,(t-b)/dy
        lo,hi=math.max(lo,math.min(l,h)),math.min(hi,math.max(l,h))
    end
    if hi>=lo then return a+lo*dx,b+lo*dy,a+hi*dx,b+hi*dy end
end
local function elevation(kind)
    return if kind=="wing" or kind=="ray" or kind=="crab" or kind=="insect" then .68
        elseif kind=="shell" or kind=="frog" or kind=="Manatee" then .36
        elseif kind=="long" or kind=="reptile" then .39 else .148
end
-- Each capture is already aligned along the spine or shoulders. Keep it
-- recognisable while avoiding a sight line straight down the incoming path.
function F.openAngle(record,animal)
    local name=species(animal)
    local kind=viewKind(name,rigs[name])
    local preferred=if name=="Turkey" or name=="Peafowl" then .72 elseif kind=="shell" or kind=="Manatee" or kind=="reptile" then -.72 elseif kind=="wing" then -.26 else .38
    if not record or not record.region or not record.pose then return preferred end
    local p,relative=decode(record.pose,animal)
    local d=relative or (p and p[22])
    if not d then return preferred end
    local tilt=elevation(kind)
    local rise=math.sqrt(1-tilt*tilt)
    local function depth(a)
        return math.abs(rise*(d[3]*math.cos(a)-d[1]*math.sin(a))+tilt*d[2])
    end
    if depth(preferred)<.72 then return preferred end
    local best,score=preferred,math.huge
    for i=-9,9 do
        local a=i*.1
        local cost=depth(a)^2+.24*(math.abs(a)-math.abs(preferred))^2
        if cost<score then best,score=a,cost end
    end
    return best
end
local function project(model,cx,cy,w,h,yaw,zoom,ox,oy,k)
    local c,s=math.cos(yaw),math.sin(yaw)
    local tilt=elevation(model.kind)
    local rise=math.sqrt(1-tilt*tilt)
    local low,high,left,right,near,far=math.huge,-math.huge,math.huge,-math.huge,-math.huge,math.huge
    for _,a in ipairs(model.nodes) do
        local z=a[3]*c-a[1]*s
        a.u=a[1]*c+a[3]*s
        a.v=-rise*a[2]+tilt*z
        a.d=rise*z+tilt*a[2]
        low,high=math.min(low,a.v),math.max(high,a.v)
        left,right=math.min(left,a.u),math.max(right,a.u)
        far,near=math.min(far,a.d),math.max(near,a.d)
    end
    local focus=if model.hit then model.nodes[model.hit] else nil
    local src=model.source
    local du,dv,projection
    if src and focus then
        du=src[1]*c+src[3]*s
        dv=-rise*src[2]+tilt*(src[3]*c-src[1]*s)
        projection=math.sqrt(du*du+dv*dv)
        local d=.20*math.max(right-left,high-low)/math.max(.12,projection)
        local u,b=focus.u+du*d,focus.v+dv*d
        left,right=math.min(left,u),math.max(right,u)
        low,high=math.min(low,b),math.max(high,b)
    end
    local scale=math.min((w-32)/math.max(.001,right-left),(h-32)/math.max(.001,high-low))*zoom
    local mx,my=(left+right)*.5,(low+high)*.5
    if focus and zoom>1 then
        local t=math.min(1,(zoom-1)*1.25)
        mx+=(focus.u-mx)*t my+=(focus.v-my)*t
    end
    for _,a in ipairs(model.nodes) do
        a.u=cx+(a.u-mx)*scale a.v=cy+(a.v-my)*scale
        if k then a.px=ox+a.u*k a.py=oy+a.v*k end
    end
    local span=math.max(.001,near-far)
    local bands=model.bands
    if not bands then
        bands={}
        for i=1,14 do bands[i]={} end
        model.bands=bands
    end
    for _,b in ipairs(bands) do table.clear(b) end
    local x,y=cx-w*.5,cy-h*.5
    -- The fitted projection at normal zoom already leaves a 16px
    -- margin around every node. Only magnified views need clipping.
    local fitted=zoom==1 and w>=32 and h>=32
    for _,e in ipairs(model.edges) do
        local a,b=model.nodes[e[1]],model.nodes[e[2]]
        local depth=((a.d+b.d)*.5-far)/span
        local i=math.clamp(math.floor(depth*6)+e[4],1,7)+(if e[3] then 7 else 0)
        -- With screen coordinates on the vertices no edge copy is needed.
        if not k and fitted then
            e[5],e[6],e[7],e[8]=a.u,a.v,b.u,b.v
        elseif not k then
            e[5],e[6],e[7],e[8]=clip(a.u,a.v,b.u,b.v,x+6,y+6,x+w-6,y+h-6)
            if not e[5] then continue end
        end
        table.insert(bands[i],e)
    end
    model.du,model.dv,model.projection=du,dv,projection
    model.scale=scale
    model.cx,model.cy,model.w,model.h,model.yaw,model.zoom=cx,cy,w,h,yaw,zoom
    model.ox,model.oy,model.k=ox,oy,k
end
function F.draw(line,dot,rect,x,y,w,h,record,animal,dead,yaw,zoom,stroke,ox,oy,k)
    local pose,region,tag=record.pose,record.region,record.bone
    if not cache or pose~=cache.pose or region~=cache.region or tag~=cache.tag or animal~=cache.animal or record.projectile~=cache.projectile then
        cache={pose=pose,region=region,tag=tag,animal=animal,projectile=record.projectile,
            model=construct(pose,animal,region,tag,record.projectile)}
    end
    local model=cache.model
    if not model then return end
    local large=w>400
    local cx,cy=x+w*.5,y+h*.5
    -- F3 redraws every frame. Only reproject, sort and clip if the view changed.
    if not stroke or zoom~=1 or w<32 or h<32 then stroke,ox,oy,k=nil,nil,nil,nil end
    if model.cx~=cx or model.cy~=cy or model.w~=w or model.h~=h or model.yaw~=yaw or model.zoom~=zoom
        or model.ox~=ox or model.oy~=oy or model.k~=k then
        project(model,cx,cy,w,h,yaw,zoom,ox,oy,k)
    end
    local src,bands=model.source,model.bands
    local focus=if model.hit then model.nodes[model.hit] else nil
    local du,dv,projection=model.du,model.dv,model.projection
    local color=if dead then hot else warm
    local nodes=model.nodes
    local thickness=(k or 1)*(if large then 1.25 else 1)
    local light,accent,strong=math.max(1,.92*thickness),math.max(1,1.45*thickness),math.max(1,1.85*thickness)
    for i,band in ipairs(bands) do
        local tint=if i>7 then color[i-7] else cool[i]
        if stroke then
            local r,g,b=tint[1],tint[2],tint[3]
            local px=if i>7 then accent else light
            for _,e in ipairs(band) do
                local a,c=nodes[e[1]],nodes[e[2]]
                stroke(a.px,a.py,c.px,c.py,r,g,b,1,if e[4]==2 then strong else px)
            end
            continue
        end
        for _,e in ipairs(band) do
            local weight=(if e[4]==2 then 1.85 elseif e[3] then 1.45 else .92)*(if large then 1.25 else 1)
            line(e[5],e[6],e[7],e[8],tint,weight)
        end
    end
    if src and focus then
        local k=(if large then 174 else 73)*math.min(zoom,1.5)/math.max(.12,projection)
        local stroke=if large then 3 else 2
        for i=0,13 do
            local a,b=i/14,(i+.7)/14
            local u,v,r,t=clip(focus.u+k*du*a,focus.v+k*dv*a,focus.u+k*du*b,focus.v+k*dv*b,x+8,y+8,x+w-8,y+h-8)
            if u then line(u,v,r,t,canvas,stroke+2) line(u,v,r,t,color[7],stroke) end
        end
        if model.segment then
            -- Project the actual 3D segment with the body. Looking down
            -- the line naturally foreshortens it to the impact marker.
            local a,b=model.segment[1]*model.scale,model.segment[2]*model.scale
            local u,v,r,t=clip(focus.u+du*a,focus.v+dv*a,focus.u+du*b,focus.v+dv*b,x+8,y+8,x+w-8,y+h-8)
            if u and (u-r)^2+(v-t)^2>1 then
                line(u,v,r,t,canvas,7)
                line(u,v,r,t,{1,.36,.12},4.5)
                line(u,v,r,t,{1,.95,.58},2)
            end
        end
        if large and projection>.12 then
            local scale=1/projection
            for n=-1,1,2 do
                local a,b,u,v=clip(focus.u+du*14*scale,focus.v+dv*14*scale,focus.u+(du*27-dv*7*n)*scale,focus.v+(dv*27+du*7*n)*scale,x+8,y+8,x+w-8,y+h-8)
                if a then line(a,b,u,v,color[7],2.7) end
            end
        end
    end
    if focus and math.abs(focus.u-cx)<w/2-12 and math.abs(focus.v-cy)<h/2-12 then
        local r=if large then 10 else 6
        if model.estimated then
            for a=-1,1,2 do for b=-1,1,2 do
                line(focus.u+r*a,focus.v,focus.u,focus.v+r*b,canvas,5)
                line(focus.u+r*a,focus.v,focus.u,focus.v+r*b,color[7],2.5)
            end end
        else
            dot(focus.u,focus.v,r,color[6]) dot(focus.u,focus.v,r-2,canvas) dot(focus.u,focus.v,r*.38,color[7])
        end
        if large and not model.estimated and math.abs(focus.u-cx)<w/2-26 and math.abs(focus.v-cy)<h/2-26 then
            for k=-1,1,2 do
                line(focus.u+k*13,focus.v,focus.u+k*19,focus.v,color[7],1.65)
                line(focus.u,focus.v+k*13,focus.u,focus.v+k*19,color[7],1.65)
            end
        end
    end
    return if model.partial then "Partial pose" elseif model.actual then "Recorded pose" else "Reference pose",
        src~=nil,focus~=nil and not model.estimated,model.estimated,model.segment~=nil
end
return F
