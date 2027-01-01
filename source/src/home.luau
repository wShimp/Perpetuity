-- Owned businesses have one physical interaction per station. World handles,
-- pending choices and animations live only on the running scene.
local props=HomeProps
local upgrades=Upgrades
if not props then
    local loader=require
    props=loader("./homeprops")
    upgrades=loader("./upgrades")
end
local H={sweep=props.sweep,shutdown=props.shutdown}
local zero=string.rep("\0",16)
local breeds={
    {"Rottweiler","0x3CD15BC7AE86F886","Tank"},
    {"Pit bull","0x93E7B25792C942F7","Pepper"},
    {"Doberman","0x72FA12A8666EFEF6","Scout"},
    {"German shepherd","0x1CFE14F55D98CE23","Radar"},
    {"Catahoula cur","0x757D29DD008C9A10","Gumbo"},
}
local names={locker="Site locker",manager="Site manager",bed="Sleep",coffee="Coffee",snack="Snack"}
local function breed(model)
    for i,r in ipairs(breeds) do if model==r[2] then return i end end
    return 0
end
local function dollars(n)
    return "$"..(tostring(n):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""))
end
local function dist(a,b)
    if not a or not b or not a.z or not b.z then return math.huge end
    return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2)
end
local function quiet(c,s)
    local w,r=c.w,c.rt
    local b=s and w.bases[s.i]
    if not b or b.owner~=c.C.player or s.owner~=b.owner or b.vacantUntil or s.handoff or b.head.uid~=s.uid
        or s.battle or w.claim or r.car or (w.war and w.war.site==s.i)
        or w.t<(s.combatUntil or 0) or w.t<(r.calmAt or 0) then return false end
    local h,n=r.me,c.call
    return c.exists(h) and c.dead(h)==false and n("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",h)==0
        and n("PED::IS_PED_IN_COMBAT","h,h->b",h,zero)==false
        and n("PED::IS_PED_SHOOTING","h->b",h)==false and n("PED::IS_PED_IN_MELEE_COMBAT","h->b",h)==false
        and n("PED::COUNT_PEDS_IN_COMBAT_WITH_TARGET_WITHIN_RADIUS","h,v3,f32,i32->i32",h,r.x,r.y,r.z,100,0)==0
end
local function onFoot(c)
    return c.call("PED::IS_PED_ON_FOOT","h->b",c.rt.me)==true and
        c.call("PED::IS_PED_USING_ANY_SCENARIO","h,b->b",c.rt.me,false)==false
end
local function station(c,s,k)
    if k=="manager" then
        local h=c.rt.focus
        local p=h and s.roster[h]
        if not p or p.role~="head" or p.down or p.prone or p.killed or p.owner~=s.owner or not p.identity or p.identity.uid~=s.uid
            or not c.exists(h) or c.dead(h)~=false then return end
        local x,y,z=c.pos(h)
        if z then return {x=x,y=y,z=z,h=h} end
    else
        local p=s.homeProps and s.homeProps[k]
        if p and (if props.valid then props.valid(c,p) else c.exists(p.h)) then return p end
    end
end
local function sight(c,p)
    return c.call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",c.rt.me,p.h,true,false)==true
end
local function restReason(c)
    local w=c.w
    if w.war or w.plan or w.claim then return "A turf war is pending." end
    if w.job and w.job.active then return "Finish your contract before sleeping." end
    if w.event and w.event.approached then return "Finish the encounter first." end
    if c.rt.noClock then return "The clock is unavailable." end
end
function H.clear(c,s)
    local r=c.rt
    r.homeHint=nil r.homeUse=nil r.homeAt=nil
    r.homeNear=nil r.homeGuide=nil
    if s then props.clear(c,s) end
end
-- Use finite tasks. No control lock, forced weapon change, camera, teleport
-- or unconditional clear-tasks call when ownership or the player changes.
local function begin(c,t,key)
    local s,w,r=c.rt.scene,c.w,c.rt
    local p=station(c,s,key)
    local sleep=key=="bed"
    if p and (dist(r,p)>2.9 or not sight(c,p)) then
        t.msg=names[key].."   /   "..math.ceil(dist(r,p)).." m"
        r.homeGuide={key=key,h=p.h,site=s.i,expires=w.t+24}
        return
    end
    if sleep then
        t.msg=restReason(c)
        if t.msg then return end
        if t.confirm~="sleep" then t.confirm="sleep" return end
    elseif r.refreshments and (r.refreshments[key] or 0)>w.t then
        t.msg="Ready in "..math.ceil(r.refreshments[key]-w.t).."s"
        return
    end
    if not onFoot(c) then t.msg="Stand up first." return end
    local me=r.me
    local anchor={x=r.x,y=r.y,z=r.z}
    local duration=if sleep then 11500 else 6500
    local hash=if sleep then 0xCFA764BC elseif key=="coffee" then 0x68AA60CB else 0xA399EA23
    local started
    if sleep and p and p.restZ then
        -- A real bed needs a verified level upper surface, not its origin.
        -- Never snap the player to a distant or obstructed bed.
        if math.abs(p.restZ-r.z)>1.65 then t.msg="Move closer to the bed." return end
        started=pcall(c.vise.native.call,"TASK::TASK_START_SCENARIO_AT_POSITION",
            "h,u32,f32,f32,f32,f32,i32,b,b,i32,f32,b->",me,hash,p.x,p.y,p.restZ,p.heading or 0,duration,false,true,0,-1,false)
        anchor=p
    else
        started=c.NPC.set_scenario(me,hash,{duration_ms=duration,play_enter_anim=true,keep_blocking=true})
    end
    if not started then t.msg="Activity unavailable." return end
    r.homeHint=nil r.homeNear=nil r.homeGuide=nil
    r.homeUse={key=key,h=me,start=w.t,anchor=anchor,site=s.i,hours=t.hours}
    return true
end
local function complete(c,a)
    local n,r,key=c.call,c.rt,a.key
    if key=="bed" then
        local before=n("CLOCK::_GET_SECONDS_SINCE_BASE_YEAR","->i32")
        if not before or restReason(c) then return end
        n("CLOCK::ADD_TO_CLOCK_TIME","i32,i32,i32->",a.hours,0,0)
        local now=n("CLOCK::_GET_SECONDS_SINCE_BASE_YEAR","->i32")
        if not now or now-before<a.hours*3600-5 then return end
    end
    if key~="coffee" then
        local hp=n("ENTITY::GET_ENTITY_HEALTH","h->i32",a.h)
        local cap=n("PED::GET_PED_MAX_HEALTH","h->i32",a.h)
        if hp and cap and hp>0 and hp<cap then
            local add=if key=="bed" then cap else math.max(1,math.floor(cap*.15))
            n("ENTITY::SET_ENTITY_HEALTH","h,i32,u64,u64,b,b->",a.h,math.min(hp+add,cap),"0x0000000000000000","0x0000000000000000",false,false)
        end
    end
    if key~="snack" then n("PED::CHANGE_PED_STAMINA","h,f32->b",a.h,100.0) end
    r.refreshments=r.refreshments or {}
    r.refreshments[key]=c.w.t+90
end
function H.update(c,s)
    local r,w=c.rt,c.w
    r.homeHint=nil
    if not s or s.owner~=c.C.player or s.handoff or s.battle or w.bases[s.i].owner~=c.C.player or s.uid~=w.bases[s.i].head.uid then
        if s and s.homeProps then props.clear(c,s) end
        r.homeUse=nil r.homeNear=nil r.homeGuide=nil
        return
    end
    if dist(r,s.center)<=65 then props.update(c,s)
    elseif s.homeProps then props.clear(c,s) end
    local a=r.homeUse
    if a then
        local now=w.t
        if a.site~=s.i or a.h~=r.me or now-a.start>14 or dist(r,a.anchor)>3.2 or not quiet(c,s)
            or (a.key=="bed" and restReason(c)) then r.homeUse=nil return end
        if c.call("TASK::IS_PED_ACTIVE_IN_SCENARIO","h,b->b",r.me,false)==true then
            a.since=a.since or now
            local wait=if a.key=="bed" then 7 else 3
            if now-a.since>=wait then
                r.homeUse=nil
                complete(c,a)
            else
                r.homeHint={text=names[a.key],progress=(now-a.since)/wait}
            end
        elseif a.since or now-a.start>3 then r.homeUse=nil end
        return
    end
    if c.ui.open or c.ui.talk or r.car or r.ask or (w.event and w.event.approached) then return end
    if w.t<(r.homeAt or 0) then r.homeHint=r.homeNear return end
    r.homeAt=w.t+.18
    r.homeNear=nil
    local best=2.85
    for _,k in ipairs({"locker","coffee","snack","bed","manager"}) do
        -- Fixed stations have known interaction points. Only validate a
        -- prop if it can beat the nearest visible interaction. The manager
        -- can move and still needs a current position.
        if k~="manager" and dist(r,s.homeProps and s.homeProps[k])>=best then continue end
        local p=station(c,s,k)
        local d=dist(r,p)
        if d<best and sight(c,p) then
            best=d
            r.homeNear={text=names[k],site=s.i,key=k,h=p.h}
        end
    end
    -- Leave the context control to GTA when the player is standing at a
    -- wardrobe or weapon locker, even if the toolbox is also in range.
    if r.homeNear then
        for _,key in ipairs({"clothes","guns"}) do
            local cabinet=s.homeProps and s.homeProps[key]
            if cabinet and dist(r,cabinet)<best and props.valid(c,cabinet) and sight(c,cabinet) then
                r.homeNear=nil
                break
            end
        end
        if r.homeNear and not (quiet(c,s) and onFoot(c)) then r.homeNear=nil end
    end
    local g=r.homeGuide
    if g then
        local target=station(c,s,g.key)
        if w.t>=g.expires or g.site~=s.i or not target or target.h~=g.h or s.battle or w.claim then
            r.homeGuide=nil
        elseif r.homeNear and r.homeNear.h==g.h then
            r.homeGuide=nil
        else
            local dx,dy=target.x-r.x,target.y-r.y
            local direction=(if math.abs(dy)>.42*math.abs(dx) then (if dy>=0 then "N" else "S") else "")
                ..(if math.abs(dx)>.42*math.abs(dy) then (if dx>=0 then "E" else "W") else "")
            g.x,g.y,g.z=target.x,target.y,target.z+(target.height or .8)+.35
            g.text=names[g.key].."   /   "..direction.."   "..math.ceil(dist(r,target)).." m"
            r.homeNear=g
        end
    end
    r.homeHint=r.homeNear
end

-- Guard settings are stored on the owned branch and expire with that post.
-- Numbers in the left column are live staffing, not the requested target.
local function numbers(c,t,outside)
    local w,r=c.w,c.rt
    t.normal,t.live,t.target=outside.guardCount(w,r)
    t.held=w.families[c.C.player].funds
    t.income=c.S.crew.rate(w,t.i)
    local dog=r.scene.kennel and r.scene.kennel.pet
    t.dogOnDuty=dog and not dog.down and t.animal and c.exists(dog.h) and c.dead(dog.h)==false
        and r.scene.kennel.model==t.animal:upper()
end
function H.open(c,outside,hint)
    local w,r=c.w,c.rt
    local s=r.scene
    if not hint or not hint.key or not s or s.i~=hint.site or not quiet(c,s) or not onFoot(c) then return end
    local p=station(c,s,hint.key)
    if not p or hint.h~=p.h or dist(r,p)>3 or not sight(c,p) then return end
    local b=w.bases[s.i]
    local t={house=true,i=s.i,uid=s.uid,handle=p.h,entry=hint.key,row=1,hours=6,
        title=c.C.sites[s.i].label,manager=c.S.displayName(b.head),
        dog=math.max(1,breed(b.watchDog)),animal=b.watchDog,pet=b.watchName}
    numbers(c,t,outside)
    t.posts=math.clamp(t.target,2,5)
    t.bought=math.max(t.normal,b.paidPosts or 0)
    t.rows={{"Guards","guards"},{"Guard dog","dog"},{"Name","name"},{"Sleep","bed"},
        {"Coffee","coffee"},{"Snack","snack"}}
    for i,it in ipairs(t.rows) do if it[2]==hint.key then t.row=i end end
    return t
end
local function quote(t,k)
    if k=="dog" and t.animal~=breeds[t.dog][2] then return 1800 end
    if k=="guards" and t.posts>t.bought then return (t.posts-t.bought)*1250 end
    return 0
end
local function commit(c,t,k,save)
    local w,r=c.w,c.rt
    local b=w.bases[t.i]
    local amount=quote(t,k)
    local row=breeds[t.dog]
    local reason=if k=="dog" then "Guard dog" else "Guard posts"
    if amount>0 then
        if t.held<amount then t.msg="Short by "..dollars(amount-t.held) t.confirm=nil return end
        local key=k.."/"..amount.."/"..t.held.."/"..t.posts.."/"..t.dog
        if t.confirm~=key then t.confirm=key return end
    end
    t.confirm=nil
    local count,bought,dog,name=b.postCount,b.paidPosts,b.watchDog,b.watchName
    if t.animal~=dog or t.pet~=name or t.held~=w.families[c.C.player].funds then
        t.msg="Site changed. Reopen the locker."
        return
    end
    local function apply()
        if k=="guards" then
            b.postCount=t.posts b.paidPosts=math.max(t.bought,t.posts)
        else b.watchDog=row[2] b.watchName=row[3] end
    end
    local function undo() b.postCount,b.paidPosts,b.watchDog,b.watchName=count,bought,dog,name end
    local ok,why
    if amount>0 then
        ok,why=upgrades.spend(w,c.S,c.C,r,amount,reason,save,apply,undo)
    else
        apply()
        ok=save(true)
        if not ok then undo() end
    end
    if ok then
        if k=="guards" then
            t.target=t.posts t.bought=b.paidPosts
            t.msg="New guard shift starts on your next visit."
        else
            t.animal=b.watchDog t.pet=b.watchName
            t.msg=t.pet.."   /   "..row[1]
        end
        t.held=w.families[c.C.player].funds
    else t.msg=why or "Could not save. No change made." end
end
local function typing(c,t,Name,dx,dy,accept,back,hit,save)
    local draft=t.edit
    if back then t.edit=nil return end
    if hit then
        local row,col=hit:match("^key:(%d+):(%d+)$")
        if row then draft.row=tonumber(row) draft.col=tonumber(col) draft.side=0 end
    end
    local text=Name.navigate(draft,dx,dy,accept)
    if text==nil then return end
    if text==false then t.edit=nil return end
    if #text>18 then draft.warning="18 characters maximum" return end
    local b=c.w.bases[t.i]
    if not b.watchDog or b.watchDog~=t.animal or t.pet~=b.watchName then t.edit=nil return end
    b.watchName=text
    if not save(true) then
        b.watchName=t.pet
        draft.warning="Could not save. No change made."
    else
        t.edit=nil t.pet=text t.msg=nil
    end
end
function H.input(c,t,pointer,bridge,pad,pressed,dt,outside,Name,save)
    local s=c.rt.scene
    local b=c.w.bases[t.i]
    if not s or not b or s.i~=t.i or s.uid~=t.uid or s.battle or s.handoff or s.owner~=c.C.player
        or b.owner~=s.owner or b.head.uid~=t.uid or c.rt.car or c.w.claim then return true end
    t.pointer=t.pointer or pointer.new(false)
    t.gamepad=c.ui.gamepad t.changed=false
    local dx,dy,enter,back=bridge.sample(t,pad,dt,pressed)
    -- Validate every commitment. Poll the expensive combat scan at 10 Hz
    -- while browsing. A single missed ray can't erase a name in progress.
    t.check=(t.check or 0)-dt
    if enter or t.check<=0 then
        if not quiet(c,s) or not onFoot(c) then return true end
        local p=station(c,s,t.entry)
        if not p or p.h~=t.handle or dist(c.rt,p)>4 then return true end
        t.check=.1
        if not sight(c,p) then
            if back or t.obscured then return true end
            t.obscured=true
            return
        end
        t.obscured=nil
    end
    c.ui.gamepad=t.gamepad
    c.ui.changed=c.ui.changed or t.changed
    local m=t.pointer
    local hit=m.free and m.hover or nil
    if enter and (m.click or (m.free and t.gamepad)) and not hit then enter=false end
    if t.edit then
        typing(c,t,Name,dx,dy,enter,back,hit,save)
        return
    end
    if back then return true end
    if m.wheelMoved and dy==0 then dy=-math.sign(m.zoom) m.free=false hit=nil end
    local old=t.row
    if hit and (m.moved or enter) then
        local row,offset=hit:match("^station:(%d+):(%-?%d+)$")
        if row then
            t.row=tonumber(row)
            if enter and offset~="0" then dx=tonumber(offset) enter=false end
        elseif m.click then return end
    end
    if dy~=0 then t.row=(t.row+dy-1)%#t.rows+1 end
    if dx~=0 or t.row~=old then t.msg=nil t.confirm=nil end
    local k=t.rows[t.row][2]
    if dx~=0 then
        if k=="guards" then t.posts=math.clamp(t.posts+dx,2,5)
        elseif k=="dog" then t.dog=(t.dog-1+dx)%#breeds+1
        elseif k=="bed" then t.hours=(t.hours-1+dx)%8+1 end
    end
    if c.w.t>=(t.refresh or 0) then
        t.refresh=c.w.t+.5
        local funds=t.held
        numbers(c,t,outside)
        if funds~=t.held then t.confirm=nil end
    end
    if not enter then return end
    c.ui.changed=true
    pad.gate()
    t.msg=nil
    if k=="guards" then
        if t.posts==t.target then t.msg="Choose the guard count with left or right."
        else commit(c,t,k,save) end
    elseif k=="dog" then
        if breeds[t.dog][2]==t.animal then t.msg=t.pet
        else commit(c,t,k,save) end
    elseif k=="name" then
        if t.animal then
            t.edit=Name.open(t.pet)
            t.edit.text=t.pet
            t.edit.pet=true t.edit.side=0
            table.clear(m.hits)
        else t.msg="Choose a guard dog first." end
    else return begin(c,t,k) end
end

local prompts={
    guards="Guards start next visit. Your manager is counted separately.",
    dog="Choose a breed. The new guard replaces the current dog at this site.",
    name="Name your guard dog. Renaming is free.",
    bed="Rest here to advance time and recover health and stamina.",
    coffee="Recover stamina. The crew supplies the coffee.",
    snack="Recover up to 15% of your health.",
}
local function value(t,k)
    if k=="guards" then return tostring(t.posts)
    elseif k=="dog" then return breeds[t.dog][1]
    elseif k=="name" then return t.pet or "No guard dog"
    elseif k=="bed" then return tostring(t.hours)..(if t.hours==1 then " hour" else " hours")
    elseif k=="coffee" or k=="snack" then return "On the house"
    end
end
function H.draw(v,rect,dot,line,label,face,paragraph,width,image,control,Name,colors,white,body,muted,mint,gold,night,translate)
    local t=v.talk
    local tone=colors.Crew or mint
    if t.edit then
        rect(-1800,-500,5200,2000,night,0,.9)
        label("Name your guard dog",143,67,950,tone,face(43,3))
        Name.draw(t.edit,rect,dot,line,label,paragraph,face,nil,colors,night,muted,white,muted,tone,mint,body,image,v.hit)
        return
    end
    local y=437
    for i=1,11 do rect(-1800,y-233+i*18,5200,18,night,0,.08*i-.02) end
    rect(-1800,y-17,5200,1900,night,0,.88)
    local f=if width(t.title,face(38,2))>477 then face(30,2) else face(38,2)
    label(t.title,30,y,478,white,f)
    image("swipe",27,y+49,310,7,.95,tone)
    local function stat(title,s,at,color)
        label(title,32,y+at,208,tone,face(24,2))
        label(s,235,y+at,264,color or body,face(21),1,title=="Guard dog")
    end
    label("Site manager",32,y+77,445,tone,face(24,2))
    label(t.manager,32,y+108,462,white,face(25,true))
    stat("Income",dollars(t.income),168)
    stat("Crew reserves",dollars(t.held),204)
    stat("Guards on duty",tostring(t.live),260,white)
    stat("Next shift",tostring(t.target),296)
    if t.pet then
        stat("Guard dog",t.pet,332)
        label(if t.dogOnDuty then "On duty" else "Off duty",34,y+365,460,if t.dogOnDuty then mint else muted,face(20))
    end
    local current=t.rows[t.row][2]
    local price=quote(t,current)
    local hint=t.msg or (if t.confirm=="sleep" then "Confirm sleep"
        elseif t.confirm then "Confirm purchase   /   "..dollars(price).."   /   "..dollars(t.held-price).." left"
        elseif price>0 then dollars(price).."   /   "..(if t.held>=price then dollars(t.held-price).." left" else "Short by "..dollars(price-t.held))
        else prompts[current])
    if current=="dog" and t.pet and price>0 and not t.msg then
        local old=translate("Current dog").."   "..t.pet.."   /   "..translate("Replace with").."   "..translate(breeds[t.dog][1]).."?"
        label(old,550,y,845,gold,if width(old,face(22,true),true)>844 then face(19,true) else face(22,true),0,true)
        label(hint,550,y+27,845,if t.confirm or price>t.held then gold else white,face(22,true))
    else
        paragraph(hint,550,y,845,if t.msg or t.confirm or price>t.held then gold else white,face(22,true),26,2)
    end
    for i,row in ipairs(t.rows) do
        local k=row[2]
        local yy=y+60+49*(i-1)
        local active=t.row==i
        local choose=k=="guards" or k=="dog" or k=="bed"
        local x=if choose then 1254 else 1384
        local locked=k=="name" and not t.pet
        local tint=if active then tone elseif locked then muted else body
        if v.hit then v.hit("station:"..i..":0",527,yy,x-527,46) end
        if active then
            dot(535,yy+21,4,tone)
            image("swipe",548,yy+36,242,6,.97,tone)
        end
        label(if k=="dog" then "Breed" elseif k=="name" and not t.pet then "Current dog" else row[1],552,yy+4,305,tint,face(28,2))
        label(value(t,k),902,yy+6,349,if active then white elseif locked then muted else body,face(22),1,k=="name" and t.pet~=nil)
        if choose then
            for _,d in ipairs({-1,1}) do
                if k=="guards" and (t.posts+d<2 or t.posts+d>5) then continue end
                local px=if d==-1 then 1299 else 1368
                local hot=v.pointer and v.pointer.free and v.pointer.hover=="station:"..i..":"..d
                if v.hit then v.hit("station:"..i..":"..d,px-31,yy,62,46) end
                for _,a in ipairs({-1,1}) do
                    line(px+7*d,yy+22,px-6*d,yy+22+10*a,if hot then gold else tint,3)
                end
            end
        end
    end
    local p=v.buttons
    local mouse=v.pointer and v.pointer.free and not p
    if not mouse then control(525,853,243,if p then "D-pad" else "WASD","Move",tone,0) end
    control(776,853,310,if p then p.accept elseif mouse then "LMB" else "Enter",if t.confirm then "Confirm" else "Select",tone,.5)
    control(1094,853,308,if p then p.back elseif mouse then "RMB" else "Backspace","Leave",tone,1)
end
function H.valid(b)
    for _,v in pairs({post=b.postCount,paid=b.paidPosts}) do
        if type(v)~="number" or v%1~=0 or v<2 or v>5 then return false end
    end
    if not b.watchDog then return b.watchName==nil end
    return breed(b.watchDog)>0 and type(b.watchName)=="string" and #b.watchName<=18 and b.watchName:find("%S")~=nil
        and not b.watchName:find("[^%w '.,!@$&()_+?=%-]")
end
return H
