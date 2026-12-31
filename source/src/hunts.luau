-- The letter sequence and the place draw are independent. A new cycle
-- reshuffles all fifty locations without advancing the territory RNG.
local legacy=Districts or require("./districts")
local places=Venues or require("./venues")
local files=Cases or require("./cases")
local tips=Tips or require("./tips")
local plans=if Extended then Extended.huntPlans else require("./huntplans")
local looks={
    "0x37E46824DE0001A9","0xFD8BE3600D59CC8B","0x58F87C69C353258B","0x69BE63292F881387",
    "0xBE1A87B5EF38F084","0x96826311FB061B98","0x702D0B73C40FB133","0x667AC671EED6C152",
    "0xC0234446BB032630","0xF383E91505DB5484","0xF39D3B1F29BBFC0D","0x8BC9CD70406E92B4",
    "0x063E0E008CDC82EE","0x3B629271B16A085E","0xD8AB84D6E479A62A","0x5E71AA00C46D8770",
    "0xE3A0F6A3A5986648"
}
local H={}
local rates={1,2.25,4,7,12}
-- Active flow includes unlocked side content from earlier chapters. Only
-- the furthest main-story node is evidence for a new quote.
local function snapshot(api)
    if api.flow_refresh and not api.flow_refresh() then return end
    local count=api.flow_active_count()
    if type(count)~="number" or count%1~=0 or count<1 or count>4096 then return end
    local chapters={}
    for _,m in ipairs(api.list_missions()) do
        if m.category=="Story" and rates[m.chapter] and type(m.node)=="number" and m.node>0 then
            chapters[m.node]=m.chapter
        end
    end
    local latest=0
    for i=0,count-1 do
        local n=chapters[api.flow_active_node(i)]
        if n then latest=math.max(latest,n) end
        if latest==5 then break end
    end
    if latest>0 then return latest end
end
function H.chapter(api,w)
    local previous=if rates[w.storyRate] then w.storyRate else 1
    if api then
        local ok,result=pcall(snapshot,api)
        if ok and result then
            w.storyRate=math.max(previous,result)
            return w.storyRate
        end
    end
    return previous
end
function H.quote(base,chapter)
    local fee=math.min(25000,math.floor(base*(rates[chapter] or 1)/25+.5)*25)
    return fee,math.floor(fee/50+.5)*25
end
function H.make(w,chapter,prior,storyApi)
    w.searchSeed=w.searchSeed or w.rng
    local seed=(w.searchSeed+math.floor((w.dogSent-1)/100)*104729)%2147483646+1
    local function draw(n)
        seed=(seed*48271)%2147483647
        return seed%n+1
    end
    local order={}
    for i=1,#places do
        local k=draw(i)
        order[i]=order[k] order[k]=i
    end
    local index=order[chapter]
    local h=table.clone(places[index])
    h.edition=2
    h.tip,h.poi,h.area=nil,nil,nil
    local story=files[chapter]
    for _=1,chapter do draw(50) end
    local team=if chapter==1 then 2 elseif chapter%5==0 then 4 else draw(3)+1
    -- The quote and rank still use the original difficulty draw. A bike
    -- with a single passenger cannot bring an invisible four-person escort.
    local plan=plans[index]
    h.index,h.seed,h.found,h.guards=index,seed,false,plan.guards or team
    h.activity=1
    local pool={"quiet","clean","cold","fast"}
    local a=table.remove(pool,draw(#pool))
    local b=table.remove(pool,draw(#pool))
    if chapter==1 then a,b="quiet","clean"
    elseif chapter%4==2 then b="study"
    elseif chapter%4==3 then b="identify"
    elseif chapter%4==0 then b="solo" end
    local fee=math.floor((650+team*300+w.rep*10+draw(10)*25)/25)*25
    local rate=if prior then prior.storyRate else H.chapter(storyApi,w)
    local reward
    fee,reward=H.quote(fee,rate)
    w.serial+=1
    local j={site=0,uid=w.serial,owner="Civilian",name=story.name,model=looks[(chapter*7+math.floor(w.searchSeed/97))%#looks+1],
        fee=fee,reward=reward,storyRate=rate,rank=if team==4 then "Boss" elseif team==3 then "Captain" else "Member",
        issued=w.t,active=false,chapter=chapter,bonuses={a,b},hunt=h,
        flags={quiet=true,cold=true,clean=true,fast=true}}
    if prior then
        j.active=prior.active==true
        j.fee,j.reward=prior.fee,prior.reward
        j.bonuses=table.clone(prior.bonuses)
        for k,key in ipairs(j.bonuses) do
            if key=="public" then j.bonuses[k]="identify" end
        end
    end
    for _,key in ipairs(j.bonuses) do j.flags[key]=true end
    return j
end
local function venue(h)
    return (if h.edition==2 then places else legacy)[h.index]
end
function H.plan(h)
    if h.activity==1 and h.edition==2 and places[h.index] and places[h.index].label==h.label then return plans[h.index] end
end
function H.valid(j)
    local h=j.hunt
    return type(h)=="table" and j.site==0 and j.owner=="Civilian" and files[j.chapter] and j.name==files[j.chapter].name
        and venue(h) and venue(h).label==h.label and type(h.seed)=="number" and type(h.guards)=="number"
        and type(h.radius)=="number" and type(h.x)=="number" and type(h.y)=="number" and type(h.z)=="number" and type(j.model)=="string"
end
function H.restoreRadius(j)
    -- Closed replies omit the actor model. The venue identity alone is
    -- sufficient to restore its search bounds, never its payment terms.
    local h=type(j)=="table" and j.hunt
    local v=type(h)=="table" and venue(h)
    if v and v.label==h.label then
        h.radius,h.limit=v.radius,v.limit
        if not h.found then h.field=nil h.street=nil end
    end
end
function H.archive(site)
    if type(site)~="number" then return end
    return if site>200 then places[site-200] else legacy[site-100]
end
local backgrounds={}
for _,p in ipairs(files) do backgrounds[p.name]=p.life end
function H.life(name) return backgrounds[name] end
-- Orient the reader from the map landmark. The first lead is the intended
-- meeting point. A different verified landing supersedes it, never the pin.
local bearings={"east","northeast","north","northwest","west","southwest","south","southeast"}
function H.sector(h,x,y)
    local dx,dy=x-h.x,y-h.y
    local distance=math.sqrt(dx*dx+dy*dy)
    if distance<18 then return "right by the pin" end
    local bearing=bearings[math.floor(math.atan2(dy,dx)*4/math.pi+.5)%8+1]
    local band=distance/h.radius
    return bearing.." of the pin, "..(if band<.33 then "still close in" elseif band<.66 then "about halfway out" else "toward the edge")
end
-- Only the enclosure gets the bearing. Other UI surfaces use this reminder.
H.reminder="Check John Dog's email for directions."
-- Adapted from Bessv2's Perpetuity Extended steps.luau (MIT). Only the
-- F3 hint changes. Never expose the position of an unidentified target.
function H.returnHint(h,rt,live)
    if not h.found or live or not rt.x or not rt.y then
        rt.returningTo=nil
        return
    end
    local x,y=h.lastX or h.x,h.lastY or h.y
    -- Use a smaller radius on the return trip so the prompt stays steady
    -- when the player is right on the edge of the search area.
    local limit=h.radius+(if rt.returningTo==h then 60 else 135)
    if (rt.x-x)^2+(rt.y-y)^2>limit^2 then
        rt.returningTo=h
        return "Return to the target's last known location."
    end
    rt.returningTo=nil
end
local function directions(h,onFoot)
    if h.field then return "Look "..h.field.."." end
    if not h.seed then return nil end
    local plan=H.plan(h)
    if plan then
        local first=if plan.route and not onFoot then plan.route[1] else plan.stops[1]
        return "I'd start "..H.sector(h,h.x+first[1],h.y+first[2]).."."
    end
    local angle=(h.seed*.61803399%1)*6.283185
    local limit=h.limit or 55
    local r=limit*(.53+.38*(h.seed*.1732%1))
    return "I'd start "..H.sector(h,h.x+r*math.cos(angle),h.y+r*math.sin(angle)).."."
end
function H.brief(h,chapter,onFoot,disabled)
    local p=files[chapter]
    local num=({[0]="Travelling alone.",[1]="One guard.",[2]="Count on two guards.",[3]="Count on three guards.",[4]="Count on four guards."})[h.guards]
    local clue=directions(h,onFoot)
    local route=if clue then clue:gsub("the pin",function() return h.label end) else h.label.."."
    if h.street then route..=" The nearest road is "..h.street.."." end
    -- A receipt points straight at a catalog row. Only a live job has an
    -- index, and the earlier catalog kept the tip in a separate array.
    local v=h.index and venue(h)
    local tip=h.tip or (v and v.tip) or tips[h.index or table.find(legacy,h)]
    local color=if tip then " "..tip else ""
    local plan=H.plan(h)
    local action=plan and not disabled and (onFoot and plan.fallback or plan.activity)
    return p.name..". "..route..(if action then " "..action else "")..color..(if num then " "..num else "").."  "..p.life.." "..p.lie
end
return H
