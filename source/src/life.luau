local duty=Duty or require("./duty")
-- Adapted from Bessv2's Perpetuity Extended RC20 (MIT).
-- routine, tail, natural, talkcircle, scenecircle, known and leadbook.
-- The host owns all game handles. Only knowledge, dates and promises persist.
local Life={}
local day=86400
local nobody=string.rep("\0",16)
local function data(w)
    local d=w.life
    if type(d)~="table" then d={} w.life=d end
    if type(d.notes)~="string" or #d.notes>3200 then d.notes="" end
    return d
end
-- Bound the journal by bytes, dropping whole old entries. A lead is attached
-- to its source. It never authorizes a route to a subsequent owner.
local function keep(w,uid,text,site,subject)
    if not uid or not text then return end
    local d=data(w)
    local id="~"..uid.."|"
    local tail=d.notes:gsub(id.."[^~]*","")
    local value=id..(site or 0).."|"..(subject or 0).."|"..text:gsub("[~|%c]"," ")..tail
    local cut=value:find("~",3001,true)
    if #value>3200 then cut=value:sub(1,3201):match(".*()~") end
    d.notes=if cut then value:sub(1,cut-1) else value
end
function Life.note(w,uid)
    local d=w.life
    if type(d)~="table" or type(d.notes)~="string" or #d.notes>3200 or not uid then return end
    local n,id,line=d.notes:match("~"..uid.."|(%d+)|([%dv]+)|([^~]+)")
    if not n then return end
    if d.signer==uid and not d.pact and line:sub(1,13)=="No new raids " then
        return "The agreement ended when your crew took their site."
    end
    if id=="v" then
        local b=w.bases[tonumber(n)]
        if not b or not b.head or not b.head.due then return "That vacancy is no longer open." end
    elseif id~="0" then
        local b=w.bases[tonumber(n)]
        if not b or not b.head or b.head.due or b.head.uid~=tonumber(id) then return "That officer has left the post." end
    end
    return line
end
function Life.intel(w,p,site,body,kind)
    local b=site and w.bases[site]
    if kind=="tip" or kind=="name" or kind=="memorial" then
        keep(w,p.uid,body,site,if kind=="name" and b and b.head then (if b.head.due then "v" else b.head.uid) else nil)
    end
end
local orders={"stand_cellphone_gangvibe","stand_wait","stand_checkmap","stand_inspect"}
local function distance(a,b)
    return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2)
end
function Life.hunt(S,rt,party,call,exists,dead,pos,spots)
    local H={}
    local function alive(h)
        return h and exists(h) and dead(h)==false and call("PED::IS_PED_INCAPACITATED","h->b",h)~=true
    end
    local function busy(h)
        return call("PED::IS_PED_IN_COMBAT","h,h->b",h,nobody)==true
            or call("PED::IS_PED_FLEEING","h->b",h)==true or call("PED::IS_PED_SHOOTING","h->b",h)==true
    end
    local function walk(h,p)
        call("TASK::TASK_GO_TO_COORD_ANY_MEANS","h,v3,f32,h,b,u32,f32->",h,p.x,p.y,p.z,1,nobody,false,0,-1)
    end
    local function guards(g,fn)
        local n=0
        for _,a in ipairs(g.actors) do
            if a.h~=g.lead and alive(a.h) and not busy(a.h) then n+=1 fn(a,n) end
        end
    end
    local function idle(h,p)
        party.npc.set_ambient_wander(h,{x=p.x,y=p.y,z=p.z,radius=2.2,min_length=1.2,time_between_walks=10})
    end
    local function pose(h,name,p,ms)
        local f=party.npc.set_scenario
        if f then
            local ok,started=pcall(f,h,name,{duration_ms=ms,keep_blocking=true})
            if ok and started then return true end
        end
        idle(h,p)
    end
    local function accompany(g,a,n)
        local l=g.life
        if not l.along or l.along==a.h then
            call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",a.h,g.lead,95000,2.2+n*.8,1.2)
        end
    end
    local function move(g,p,t)
        local l=g.life
        l.walking,l.last,l.checkAt,l.sitAt,l.since=p,g.center,t+9,nil,t
        l.tracked,l.observed,l.missed=0,nil,0
        walk(g.lead,p)
        guards(g,function(a,n) accompany(g,a,n) end)
    end
    local function pause(g,p,t)
        local l=g.life
        l.walking=nil
        l.untilTime=t+(if l.quiet then 120 else 28+(g.hunt.seed%11)+l.stop*2)
        if g.plan and not l.quiet then
            local stop=g.plan.stops[l.stop]
            l.untilTime=t+stop[3]
            l.alternate=false
            l.sitAt=t+1.6
            pose(g.lead,stop[4],p,stop[3]*1000)
        elseif p==g.anchor and not p.interior then
            call("TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD","h,v3,f32,i32,b,b,b,b->",g.lead,p.x,p.y,p.z,6,30000,false,false,false,false)
            l.sitAt=t+6
        else
            pose(g.lead,orders[1+(g.hunt.seed+l.stop)%#orders],p,math.floor(1000*(l.untilTime-t)))
        end
    end
    -- Start the short circuit before identification. Each stop is a hint,
    -- never permission to put a person inside a building or in traffic.
    local function circuit(g,l)
        local h,a=g.hunt,g.anchor
        if a.interior then return end
        local index=1+(l.stop+l.tries)%#g.plan.stops
        local stop=g.plan.stops[index]
        l.tries+=1
        local x,y=h.x+stop[1],h.y+stop[2]
        local p=party.walkable(x,y,a.z,nil,"roam") or party.walkable(x,y,a.z,nil,"mesh")
        if p and not p.interior and math.abs(p.z-a.z)<2.75 and distance(p,g.center)>6
            and distance(p,rt)>8 and (p.x-h.x)^2+(p.y-h.y)^2<(h.radius-8)^2
            and call("PATH::IS_POINT_ON_ROAD","v3->b",p.x,p.y,p.z)==false
            and (not party.routeClear or party.routeClear(p)) then
            l.stop=index
            return p
        end
    end
    -- Legacy tours and requests for a quiet spot still use radial probes.
    local function probe(g,l,quiet)
        local a,h=g.anchor,g.hunt
        if a.interior then return end
        local r=if quiet then 46 else ({22,38,29})[l.stop]
        local start=if quiet then math.atan2(a.y-rt.y,a.x-rt.x) else h.seed*.41421*6.283+l.stop*2.1
        local theta=start+({0,.7,-.7,1.45,-1.45,3.1})[l.tries+1]
        l.tries+=1
        local p=party.walkable(a.x+r*math.cos(theta),a.y+r*math.sin(theta),a.z,nil,"roam")
        if p and not p.interior and math.abs(p.z-a.z)<2.75 and distance(p,a)>r*.55
            and distance(p,g.center)>10 and distance(p,rt)>10
            and (p.x-h.x)^2+(p.y-h.y)^2<(h.radius-8)^2
            and call("PATH::IS_POINT_ON_ROAD","v3->b",p.x,p.y,p.z)==false
            and (not g.plan or not party.routeClear or party.routeClear(p)) then return p end
    end
    local function journey(g,w,l,visible)
        local t=w.t
        if l.walking then
            local p=l.walking
            if distance(p,g.center)<=3 then
                if l.lure then l.quiet=true
                elseif not l.returning and not g.hunt.tailed and visible and l.observed and l.tracked>=1 then
                    l.stops+=1
                    if l.stops>=2 then
                        g.hunt.tailed=true rt.dirtyAt=w.t
                        keep(w,g.job.uid,"Followed their routine without being noticed.")
                        S.say(w,"Following",g.job.name.." knows this route. Watch for a chance to draw them away.")
                    end
                end
                l.returning,l.observed=nil,nil
                pause(g,p,t)
            elseif t>=l.checkAt then
                if distance(g.center,l.last)<2 or t-l.since>100 then
                    if l.lure then S.say(w,"Following","The route is blocked. Try again after they settle.") end
                    l.walking,l.lure,l.quiet,l.along,l.observed=nil,nil,nil,nil,nil
                    if g.plan then pause(g,g.center,t)
                    else l.untilTime=t+30 idle(g.lead,g.center) end
                else l.last,l.checkAt=g.center,t+9 end
            end
            return
        end
        if l.sitAt and t>=l.sitAt then
            l.sitAt=nil
            if call("PED::IS_PED_USING_ANY_SCENARIO","h,b->b",g.lead,false)~=true then
                if g.plan and not l.quiet then
                    if l.alternate then l.untilTime=t
                    else
                        l.alternate,l.sitAt=true,t+1.6
                        pose(g.lead,g.plan.stops[l.stop][5],g.center,math.max(1000,math.floor(1000*(l.untilTime-t))))
                    end
                else pose(g.lead,orders[1+g.hunt.seed%#orders],g.center,26000) end
            end
        end
        if l.quiet then
            if t>=l.untilTime then
                l.quiet,l.along,l.lure,l.returning,l.stop=nil,nil,nil,true,1
                move(g,g.anchor,t)
            end
            return
        end
        if (not g.plan and not g.hunt.found) or (t<l.untilTime and not l.request) then return end
        local p
        if g.plan and not l.request and l.tries<3 then p=circuit(g,l)
        elseif l.stop==4 and not l.request then p=g.anchor
        else p=probe(g,l,l.request) end
        if not p and l.tries<6 and not g.anchor.interior then return end
        l.tries=0
        if not p then
            if l.request then S.say(w,"Following","No quiet route nearby. Try again after they move.") end
            l.request,l.stays,l.untilTime=nil,true,t+30
            if g.plan then
                l.stop=l.stop%#g.plan.stops+1
                pause(g,g.center,t)
                return
            end
            pose(g.lead,orders[1+(math.floor(t/30)+g.hunt.seed)%#orders],g.center,30000)
            return
        end
        l.stays=nil
        if l.request then
            l.lure,l.along,l.request=true,false,nil
            guards(g,function(a,n)
                if n==1 then l.along=a.h
                else
                    local x,y,z=pos(a.h)
                    if z then pose(a.h,"stand_guard_unarmed",{x=x,y=y,z=z},180000) end
                end
            end)
        elseif not g.plan then l.stop=l.stop%4+1 end
        move(g,p,t)
    end
    local function warn(g,w,l,event)
        local h,d=g.lead,math.huge
        guards(g,function(a)
            local x,y,z=pos(a.h)
            if not z then return end
            local r=distance({x=x,y=y,z=z},rt)
            if r<d then h,d=a.h,r end
        end)
        if event=="step" and h~=g.lead then
            call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",h,rt.me,3500,3,1.1)
        elseif event=="calm" then
            guards(g,function(a,n) accompany(g,a,n) end)
        else
            if h~=g.lead or not l.walking then
                call("TASK::TASK_TURN_PED_TO_FACE_COORD","h,v3,i32->",h,rt.x,rt.y,rt.z,2500)
            end
            if event=="warn" then S.say(w,if h==g.lead then g.job.name else "Security","That's close enough. Back off.") end
        end
    end
    function H.tick(g,w,dt,open,sight)
        if g.riding or g.aboard then g.life=nil return end
        if open or g.ended or g.alert or not g.ready or not g.anchor or not g.center or not party.walkable then return end
        local l=g.life
        if not l and not S.enabled(w,"routines") then return end
        if l then
            l.dt+=dt
            if l.dt<.25 then return end
            dt=math.min(.5,l.dt) l.dt=0
        end
        if not alive(g.lead) or busy(g.lead) then g.life=nil return end
        if not S.enabled(w,"routines") then
            if l then
                idle(g.lead,g.center)
                l.along=nil
                guards(g,function(a,n) accompany(g,a,n) end)
                g.life=nil
            end
            return
        end
        if not l then
            l={stop=g.firstStop or 1,dt=0,tries=0,stops=0,level=0,stage=0}
            g.life=l
            pause(g,g.anchor,w.t)
            return
        end
        local d=distance(rt,g.center)
        local visible=false
        l.here=d<=60 and g.hunt.found
        if not l.here then
            if l.stage~=0 then warn(g,w,l,"calm") end
            l.stops,l.stage,l.level,l.close,l.observed,l.request=0,0,0,nil,nil,nil
        else
            local seen=sight or (d<30 and spots(g.lead,30))
            local up=(if d<12 then .05 else 0)+(if seen then .07 else 0)
            if d<25 and (call("ENTITY::GET_ENTITY_SPEED","h->f32",rt.me) or 0)>3.2 then up+=.05 end
            if seen and call("WEAPON::IS_PED_ARMED","h,i32->b",rt.me,4)==true then up+=.25 end
            l.level=math.clamp(l.level+dt*(if up>0 then up else -.045),0,1)
            if l.stage==3 then
                l.close=if d<8 then (l.close or 0)+dt else 0
                if l.close>=12 then g.alert=true return end
            end
            if l.level>=1 and l.stage<3 then l.stage=3 warn(g,w,l,"warn")
            elseif l.level>=.72 and l.stage<2 then l.stage=2 warn(g,w,l,"step")
            elseif l.level>=.38 and l.stage<1 then l.stage=1 warn(g,w,l,"look")
            elseif l.level<.3 and l.stage>0 then l.stage=0 l.close=nil warn(g,w,l,"calm") end
            visible=up==0 and l.stage<2 and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,g.lead,true,false)==true
            l.clear=visible
            if l.request and (not visible or rt.car) then l.request=nil l.tries=0 end
            if l.walking then
                if up>0 then l.observed=false
                elseif visible then
                    l.missed=0
                    l.tracked+=dt
                    if l.observed==nil then l.observed=true end
                else
                    l.missed+=dt
                    if l.missed>2 then l.tracked=0 end
                end
            end
        end
        journey(g,w,l,visible)
    end
    local function eligible(g)
        local l=g and g.life
        return l and l.here and not g.riding and not g.ended and not g.alert and l
    end
    function H.can(g,w)
        local l=eligible(g)
        return l and l.clear and g.job==w.job and g.hunt.tailed and l.stage==0 and not l.walking
            and not l.request and not l.lure and not g.anchor.interior and not rt.car and S.enabled(w,"routines")
    end
    function H.lure(g,w)
        if not H.can(g,w) or not alive(g.lead) or busy(g.lead) or distance(rt,g.center)>60 then return false end
        g.life.request=true g.life.tries=0
        return true
    end
    function H.status(g)
        if g and (g.seated or g.aboard) and g.plan and g.hunt.found and not g.alert and not g.ended then
            return if g.plan.mode=="heli" then "Airborne" elseif g.plan.mode=="boat" or g.plan.mode=="airboat" then "On the water" else "On the road"
        end
        local l=eligible(g)
        if not l then return end
        if l.stage==3 then return "Back off before they attack." end
        if l.stage>0 then return "Suspicion "..math.floor(100*l.level).."%   /   Drop back" end
        if l.quiet then return "Waiting   /   "..math.max(0,math.ceil(l.untilTime-g.world.t)).."s" end
        if l.lure then return "Heading to a quiet spot" end
        if l.request then return "Checking the route" end
        if g.anchor.interior or l.stays then return "Staying put" end
        if g.hunt.tailed then
            if l.walking then return "Routine known   /   Wait for the next stop" end
            if not l.clear then return "Keep them in sight without being spotted." end
            if rt.car then return "Approach on foot." end
            return
        end
        return "Follow unseen   /   "..l.stops.." of 2 stops"
    end
    return H
end

-- Street and crew conversations adapted from Bessv2's scenecircle.
-- No cash transfers or changes to the broker's story.
local function A(line,topic) return {line,act="tell",topic=topic,to="told"} end
local function L(line,lead,to) return {line,lead=lead,to=to} end
local bye={"I'll leave you to it.",act="leave"}
local truce={"Your people and me. Can we leave it here?",act="truce",note="Personal truce",to="agreed"}
local list={}
local function add(id,nodes) list[id]={id=id,nodes=nodes} end
-- Five temperaments, one easy talk each. They tell you one thing if you ask right.
local function calm(trait,open,ask,told,agreed,extra)
    local nodes={
        open={say=open,ask={{ask[1],to="ask"},truce,{ask[2],to="cold"},bye}},
        ask={say=ask[3],ask={A("Is something planned?","orders"),A("Where would I find {officer}?","locate"),
            A("Which place has nobody in charge?","successor"),truce,bye}},
        cold={say=ask[4],ask={{"Fair enough.",act="leave"},{"Then remember me.",act="enemy",note="They'll hold a grudge"}}},
        told={say="{tip} "..told,ask={truce,{"I was never here.",act="leave"}}},
        agreed={say=agreed,ask={{"Good. Look after yourself.",act="leave"}}},
    }
    if extra then extra(nodes) end
    add("calm"..trait,nodes)
end
calm("Cautious","I don't want any trouble. I'm on a break. Is that all right? Am I allowed a break?",
    {"Take your time. I've a question.","Break's over.","If it's a quick one. And if you keep your voice down, and smile, like we're cousins.","Okay. I'm going. I'm walking slowly, so you can see me doing it."},
    "Now laugh, like I said something funny.","A truce. Yes. Can I tell people, or is it the quiet kind?")
calm("Loyal","I know who you are. My people know I'm here. That's not a threat, it's just true.",
    {"I respect that. Can I ask you something?","Your people aren't much.","You can ask. If it hurts my people I won't say it. If it saves one of them, I might.","You'd say that about somebody's family? I'll remember it. I remember everything about them."},
    "I told you so there's less blood. That's the only reason.","You and me, then. I'll put my name to it. That's worth more than you think.")
calm("Bold","You walked right up to me. Nobody walks right up to me. I like it. What do you want?",
    {"Something you know.","I wanted a closer look. Not much.","Straight question gets a straight answer. One. I've got a reputation.","Ha! Say it louder, there's people who missed it. I'll see you again."},
    "Tell them I said it. No, don't. No, tell them.","Deal. Shake. Harder than that. Good.")
calm("Hotheaded","What? What are you looking at? Is it my jacket? Because I'll take it off and we'll see.",
    {"It's a good jacket. Can I ask you something?","It's a bad jacket.","It is a good jacket. My girl picked it. Okay. Ask, before I get annoyed again.","I knew it. I KNEW it was the jacket. You're on my list. I've got an actual list."},
    "Why'd I tell you that? You're easy to talk to. It's annoying.","Fine. Truce. But if you say anything about the jacket, it's off.")
calm("Resourceful","I've been working out what you'd ask me since you crossed the road. I've got it down to three.",
    {"Then you'll have an answer ready.","Guess again.","I have. I'll give you one free, so you'll come back when it isn't.","Then I was wrong. I don't like being wrong. I'll be sure to be right next time."},
    "That one's free. Next time bring something I don't know.","That was my first guess, you know. I had it ready. Truce.")
-- What happened between you two, and how it ends.
add("past",{
    open={say="You. I still sleep on the one side because of you. I've thought about what I'd say, and now it's gone.",ask={
        {"Say it badly, then.",to="badly"},{"It was the job.",to="job"},{"I could finish it.",to="threat"},bye}},
    badly={say="You looked at me after. Everybody else just runs. I couldn't work out if that was better or worse.",ask={
        {"I'm sorry it was you.",act="truce",note="Personal truce",to="over"},{"It was worse.",to="job"}}},
    job={say="It was my job, too. I was meant to stand by a door. That's all I'd done, that day. I'd stood by a door.",ask={
        {"Then let's both be done with it.",act="truce",note="Personal truce",to="over"},

        {"Find another door.",act="enemy",note="They'll hold a grudge"}}},
    threat={say="There it is. I wondered if I'd be scared. I'm mostly tired. You go first, or walk away.",ask={
        {"I'm walking.",act="truce",note="Personal truce",to="over"},{"Another day.",act="enemy",note="They'll hold a grudge"}}},
    over={say="Okay. That's it, then. I had a whole speech. It had a part about my mother.",ask={{"Tell her it's finished.",act="leave"}}},
})
add("friend",{
    open={say="Look who it is. I told them you'd walk past and not shoot anybody, and they bet me. So thank you. I'm up forty dollars.",ask={
        {"What are people saying?",to="ask"},{"Spend it on something stupid.",act="leave"}}},
    ask={say="For you? I'll say what I heard, and you'll say you heard it from a waiter.",ask={
        A("Is something planned?","orders"),A("Where would I find {officer}?","locate"),A("Which place has nobody in charge?","successor"),
        {"Just how you are.",to="fine"}}},
    fine={say="Nobody asks that. I'm all right. My feet hurt. You go on, you're ruining my reputation.",ask={bye}},
    told={say="{tip} That was the waiter, remember.",ask={{"Good waiter.",act="leave"}}},
})
-- Your crew's own trouble. Help with it, or don't.
add("crewCautious",{
    open={say="Can I say something, and you don't turn around? My landlord changed the locks. I've been sleeping at the site. I check the doors anyway, so.",ask={

        {"Then the site's yours. Pick a room.",act="trust",note="They'll trust you more",to="room"},
        {"Sort it out on your own time.",act="leave"}}},
    room={say="The one with no windows. Thank you. That sounds sad. It isn't, I'd love that one.",ask={{"It's yours.",act="leave"}}},
})
add("crewLoyal",{
    open={say="My nephew asked me for a job. With us. He's sixteen, and he's got my walk. I said I'd ask you. I want you to say no.",ask={
        {"No. Tell him it came from me.",act="trust",note="They'll trust you more",to="no"},

        {"We could use him.",to="use"}}},
    no={say="He'll hate you for a year. I'll love you for it longer than that.",ask={{"I can live with a year.",act="leave"}}},
    use={say="I hear you. I'll tell him you're full up. I've never lied to you before, so I'm saying it out loud.",ask={{"You're right. We're full.",act="trust",note="They'll trust you more"},{"Fine.",act="leave"}}},
})
add("crewBold",{
    open={say="So I bet a guy I could eat eleven eggs. Then I bet him everything else. I'm telling you before he does, he's got a loud voice.",ask={
        {"How many did you eat?",to="ten"},

        {"You'll work it off.",act="leave"}}},
    ten={say="Ten. TEN. It was the tenth that got me, it looked at me. I owe him two hundred and an apology to his cat.",ask={

        {"I'd have bet on you.",act="trust",note="They'll trust you more"},
        {"Go and say sorry to the cat.",act="leave"}}},
})
add("crewHotheaded",{
    open={say="I hit a guy. It was before work, so it doesn't count. He parked across my mom's drive. Now he's got a lawyer. For a NOSE.",ask={
        {"How's your mom?",to="mom"},

        {"That one's yours.",act="leave"}}},
    mom={say="She made him soup. After! She's standing there with the soup, looking at me. I'd rather have the lawyer.",ask={
        {"Do what she'd do. Take him some.",act="trust",note="They'll trust you more",to="soup"},

        {"She's right, you know.",act="leave"}}},
    soup={say="Soup. To HIM. ...Okay. But I'm not blowing on it for him.",ask={{"That'd be going too far.",act="leave"}}},
})
add("crewResourceful",{
    open={say="I've been offered another job. Same work, other side, better boots. I thought you'd want to hear it before I decided not to.",ask={
        {"Why aren't you taking it?",to="why"},

        {"Then go.",to="go"}}},
    why={say="They asked me what I'd do for them. You've never asked. You just stand in front of me when it's loud. I noticed that. I notice things.",ask={
        {"I'll keep standing there.",act="trust",note="They'll trust you more"},{"Don't make it a speech.",act="leave"}}},
    go={say="No. I already said no, I just wanted to see your face. It moved. A little bit, on the left.",ask={
        {"It's an old injury.",act="leave"},{"I'm glad you stayed.",act="trust",note="They'll trust you more"}}},
})
-- Someone is selling your crew's hours.
add("leak1",{
    open={say="Can I ask you something odd? Before we go anywhere, my phone rings. No voice. Then we get there, and they're ready for us.",ask={
        L("How long before?","leak","hour"),

        {"You think it's one of us.",to="us"}}},
    hour={say="An hour. Every time. I started writing it down. I haven't shown anybody but you, because I don't know who I'd be showing.",ask={{"Keep writing. Tell nobody.",act="leave",note="Give it a day"}}},
    us={say="I think it's somebody who knows what time we eat. That's a short list, and I like everyone on it.",ask={
        L("When does the phone ring?","leak","hour"),{"Leave it with me.",act="leave"}}},
})
add("leak2",{
    open={say="I did something. I told each of them a different hour. Ice man, laundry, the kid with the food. One of them was wrong in the right way.",ask={
        L("Which hour came back?","leaktwo","kid"),{"You should have asked me first.",to="asked"}}},
    asked={say="Then you'd have been on the list. You were on it. I took you off yesterday. I'm sorry, I was being thorough.",ask={
        L("Good. So who was it?","leaktwo","kid")}},
    kid={say="The food. The kid only carries it, though. Somebody asks him what we ordered, and for how many, and when. He thinks it's a survey.",ask={
        {"Who asks him?",to="who"}}},
    who={say="I know the voice he described. I know it really well. Give me a day before I say it. If I say it, it's true.",ask={{"One day.",act="leave",note="Give it a day"}}},
})
add("leak3",{
    open={say="It's my brother. He owes the wrong people. An office bought the debt, and all they want is when we eat. He cried. He's never cried in front of me.",ask={
        {"What do you want to do?",to="want"},{"What did they pay him?",to="cash"}}},
    want={say="I want you to be angry, so I can be the other thing. He's my little brother. I taught him to swim. I'd take him to my aunt's, tonight.",ask={
        L("Take him. Tonight. We never knew.","leakend","aunt"),{"And the money he took?",to="cash"}}},
    cash={say="Five hundred. He hasn't spent it. It's in a sock. He kept the sock where he could see it.",ask={
        L("Take him to your aunt's. Keep the sock.","leakend","aunt"),
        {"He owes you an apology, not a debt.",lead="leakend",to="aunt"}}},
    aunt={say="I'll drive him. I'll be back by morning. I'll be back every morning, boss, for as long as you want me.",ask={
        {"Drive carefully.",act="trust",note="They'll trust you more"}}},
})
-- A family wants out.
add("out1",{
    open={say="Don't look at me. Look at the wall. My boss hasn't slept since spring. Last night, over dinner, there was a question: what would it take to stop?",ask={
        L("Stop what?","out","stop"),{"Why tell me?",to="me"},{"Tell your boss to ask me.",to="me"}}},
    me={say="Because you're the only one who hasn't got a cousin in it. And because I'm the one who drives the boss home, and I'm tired of the radio being off.",ask={
        L("Stop the raids, you mean?","out","stop")}},
    stop={say="All of it. The corners, the funerals. If it gets out that I said this, I'm the next funeral. Let me take it back to the boss. Give it a day.",ask={
        {"Take it back. I'll listen.",act="leave",note="Give it a day"}}},
})
add("out2",{
    open={say="I asked. You've got two questions to answer. Would you leave our dead alone? And would you come if we called? I'm to bring back exactly what you say.",ask={
        L("I've never bothered the dead.","outtwo","dead"),L("Depends who's calling.","outtwo","call"),{"What do I get?",to="get"}}},
    get={say="We stop coming for your places. All of us. You'd get a night's sleep. The boss said to say it like that: a night's sleep.",ask={
        L("Then the answer's yes to both.","outtwo","dead")}},
    dead={say="I'll say it in your voice. I've been practicing it. Tomorrow, or the day after. Find one of us standing around. It might be me.",ask={{"I'll look for you.",act="leave",note="Give it a day"}}},
    call={say="Ha. The boss will like that. That's almost word for word what the boss would say. Find one of us tomorrow. It might be me.",ask={{"I'll look for you.",act="leave",note="Give it a day"}}},
})
add("out3",{
    open={say="It's yes. If you'll say yes. {gang} won't plan new raids on you. If you take one of our places, it's over, and nobody will ever ask twice. That's all of it.",ask={
        {"Then it's yes.",lead="outend",act="pact",note="Stops new raids on you",to="yes"},
        {"Why should I believe you?",to="why"},
        {"No. I'm not finished with you.",lead="outend",act="enemy",note="They'll hold a grudge",to="no"}}},
    why={say="You shouldn't. But the boss slept last night. I heard the snoring from the car. Nobody can fake that.",ask={
        {"Then it's yes.",lead="outend",act="pact",note="No more raids from them",to="yes"},
        {"Snoring's not enough.",lead="outend",act="enemy",note="They'll hold a grudge",to="no"}}},
    yes={say="I'm going to turn the radio on, driving home. I don't even care what's playing.",ask={{"Turn it up.",act="leave"}}},
    no={say="Then I'll leave it off. You know, I'd told my mother. I shouldn't have told her.",ask={{"No. You shouldn't.",act="leave"}}},
})


local story={
    leak={1,"The phone rings an hour before every raid. Ask this guard again in a day."},
    leaktwo={2,"Someone is checking the crew's food orders. Ask this guard tomorrow."},
    leakend={3,"The guard's brother sold the schedule to work off a debt. He's leaving town."},
    out={1,"Their boss wants the war to stop. Speak to this family again in a day."},
    outtwo={2,"The family is weighing your answer. Meet a member of this family tomorrow."},
    outend={3,"You declined the family's offer of peace."},
}
local idleGroups={Hangout=true,Tip=true,Survivor=true,Reunion=true}
local function stage(n)
    return if type(n)=="number" and n>0 and n<=3 and n%1==0 then n else 0
end
local function after(d,key,now)
    return type(d[key])~="number" or d[key]>now or now-d[key]>=day
end
local function guardScene(S,w,p)
    local d=if type(w.life)=="table" then w.life else {}
    if (p.trust or 1)<2 or not after(d,"guardAt",w.world) then return end
    local step=stage(d.hours)
    if step<3 then
        -- Keep one witness through all three chapters. A dead/dismissed
        -- speaker's replacement starts at the beginning with their own facts.
        if step>0 and d.witness~=p.uid then
            if d.witness and S.crew.find(w,d.witness) then return end
            step=0
        end
        return list["leak"..(step+1)]
    end
    if type(d.done)=="string" and d.done:find("|"..p.uid.."|",1,true) then return end
    return list["crew"..tostring(p.trait)] or list.crewCautious
end
local function streetScene(S,w,p,owner,memory)
    local d=if type(w.life)=="table" then w.life else {}
    local bond=memory.status(p.uid)
    if not bond and ((p.grudge or 0)>0 or p.hurtAt or p.motive) then return list.past end
    local step=stage(d.offer)
    if step<3 and (w.rep or 0)>=5 and S.enabled(w,"raids") and #S.land(w,owner)>0 then
        if step>0 and (not w.families[d.family] or #S.land(w,d.family)==0) then step=0 end
        if step==0 or (d.family==owner and after(d,"sentAt",w.world)) then
            return list["out"..(step+1)]
        end
    end
    if bond then return list.friend end
    return list["calm"..tostring(p.trait)] or list.calmCautious
end
-- A peaceful conversation borrows the existing question controls. No
-- directed tasks, hostility edits, focus locks or synthetic damage events.
function Life.talk(C,S,w,rt,call,exists,dead,pos,norm,memory)
    local D={}
    local function safe(a,reach)
        if not a or not a.identity or not a.identity.uid or a.identity.fallen or a.needsAid or a.aidCheck
            or a.down or a.against or a.fought or not exists(a.h) or dead(a.h)~=false then return end
        local x,y,z=pos(a.h)
        local u,v,q=pos(rt.me)
        if not q or not z or (x-u)^2+(y-v)^2+(z-q)^2>reach^2 then return end
        local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",a.h))
        if model=="" or (a.model and norm(a.model)~=model) then return end
        if call("PED::IS_PED_INCAPACITATED","h->b",a.h)~=false
            or call("PED::IS_PED_IN_COMBAT","h,h->b",a.h,nobody)~=false
            or call("PED::IS_PED_FLEEING","h->b",a.h)==true
            or call("PED::IS_PED_SHOOTING","h->b",a.h)==true
            or call("PED::IS_PED_SHOOTING","h->b",rt.me)==true
            or call("PED::IS_PED_IN_COMBAT","h,h->b",rt.me,nobody)==true
            or call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,a.h,true,false)~=true then return end
        return model,(x-u)^2+(y-v)^2+(z-q)^2
    end
    local function street()
        local e,v=w.event,rt.visit
        if not e or not e.approached or e.rival or e.scout or e.job or e.field or e.chatted or not w.families[e.owner]
            or not S.enabled(w,"street") or not S.live(w,e) then return end
        if not idleGroups[e.kind] and not (e.kind=="Meeting" and (v or rt.enc or {}).heard) then return end
        local a
        if v and v.e==e and not v.broken and not v.settled then
            for _,actor in ipairs(v.actors) do if actor.h==v.lead then a=actor break end end
        elseif rt.enc and not v then a=rt.enc end
        if a and a.owner==e.owner and a.identity and a.identity.uid==e.person then return a,e end
    end
    local function who()
        if rt.car or rt.homeUse or (rt.scene and rt.scene.battle) or not S.enabled(w,"questions") then return end
        local a,e=street()
        local model=a and safe(a,3.5)
        if model then return a,model,streetScene(S,w,a.identity,a.owner,memory),e end
        local best,range,script
        for i=1,2 do
            a=duty.at(rt,i)
            if not a or not a.identity or a.owner~=C.player or S.crew.find(w,a.identity.uid)~=a.identity then continue end
            local scene=guardScene(S,w,a.identity)
            if scene then
                local key,distance=safe(a,2.5)
                if key and (not range or distance<range) then
                    best,model,range,script=a,key,distance,scene
                end
            end
        end
        if best then return best,model,script end
    end
    function D.near()
        local a=who()
        if a then return "Talk to "..S.displayName(a.identity) end
    end
    local function show(t,id)
        local node=t.scene.nodes[id]
        t.prompt=node.say:gsub("{gang}",function() return t.group end):gsub("{tip}",function() return t.tip end)
        t.items={} t.row=1
        for _,item in ipairs(node.ask) do
            local row=table.clone(item)
            if row.topic=="locate" then row[1]="Who runs one of your places?" end
            if row.act=="leave" then row.leave=true end
            if row.act=="trust" and (t.actor.identity.trust or 1)>=5 then row.note="Already trusted" end
            if row.act=="trust" and not S.enabled(w,"income") then row.note="Trust gains paused" end
            table.insert(t.items,row)
        end
    end
    function D.begin()
        local a,model,scene,e=who()
        if not a or not scene then return end
        local p=a.identity
        local t={chat=true,actor=a,h=a.h,uid=p.uid,owner=a.owner,site=if e then e.site else 0,scene=scene,event=e,
            model=model,name=S.displayName(p),group=C.groups[a.owner].label,rank=if e then a.post or "Member" else "Bodyguard",
            trait=p.trait or "Cautious",chances={}}
        show(t,"open")
        return t
    end
    function D.valid(t)
        if rt.car or rt.homeUse or not S.enabled(w,"questions") or (rt.scene and rt.scene.battle) then return false end
        local a=t.actor
        if not a or a.h~=t.h or a.owner~=t.owner or not a.identity or a.identity.uid~=t.uid or safe(a,4)~=t.model then return false end
        if not t.event then return duty.member(rt,a) and S.crew.find(w,t.uid)==a.identity end
        local e=t.event
        if e~=w.event or e.person~=t.uid or e.owner~=t.owner or not S.enabled(w,"street") or not S.live(w,e) then return false end
        local v=rt.visit
        if not ((rt.enc==a and not v) or (v and v.e==e and a.h==v.lead and not v.broken and table.find(v.actors,a))) then return false end
        if e.ends then e.ends=math.max(e.ends,w.t+10) end
        if v and v.leaveAt then v.leaveAt=math.max(v.leaveAt,w.t+5) end
        return true
    end
    local function clue(t,topic)
        if not S.enabled(w,"sites") then return end
        local id=t.owner
        if topic=="locate" then
            local i=S.findLead(w,id,t.uid)
            if not i then return end
            local b=w.bases[i]
            local text=S.displayName(b.head).." runs "..C.sites[i].label.."."
            b.tipUid=b.head.uid
            if w.seek==b.head.uid then w.seek=nil end
            memory.lead(t.actor.identity,i,true)
            keep(w,t.uid,text,i,b.head.uid)
            return text,"Officer marked on Map"
        elseif topic=="orders" then
            local e=w.war or w.plan
            if e and S.enabled(w,"wars") and (e.attacker==id or w.bases[e.site].owner==id) and S.mapKnown(w,e.site) then
                local text=C.groups[e.attacker].label.." are moving on "..C.sites[e.site].label.." "..(if w.war then "now." else "at "..S.raidTime(w)..".")
                keep(w,t.uid,text)
                return text,"Raid report saved"
            end
        elseif topic=="successor" then
            for i,b in ipairs(w.bases) do
                if b.owner==id and b.head.due and not b.tasks and S.mapKnown(w,i) then
                    local text=C.sites[i].label.." has nobody in charge."
                    keep(w,t.uid,text,i,"v")
                    return text,"Vacancy reported"
                end
            end
        end
    end
    function D.reply(t)
        if not D.valid(t) then return end
        local row=t.items[t.row]
        if not row or row.leave then return end
        local p,a=t.actor.identity,row.act
        local d=data(w)
        if a=="tell" then
            local text,label=clue(t,row.topic)
            if not text then t.prompt="I don't have anything new on that. What else?" return end
            t.tip,t.revealed=text,label.."   /   People"
        elseif a=="truce" then
            memory.peace(p,false)
            t.revealed=memory.status(t.uid) or "Truce"
        elseif a=="enemy" then
            memory.offend(p,t.site)
            t.revealed="They'll remember this."
        elseif a=="trust" then
            if S.enabled(w,"income") and (p.trust or 1)<5 then
                p.trust=(p.trust or 1)+1
                if p.trust==5 then p.trustProgress=nil end
                if p.trust>=3 and not p.nickname and S.trusted then S.trusted(p,true) end
            end
            t.revealed="Trust   "..p.trust.." / 5"
        elseif a=="pact" then
            if not S.enabled(w,"raids") then return end
            d.pact,d.signer=t.owner,t.uid
            t.revealed="No new raids   /   Existing orders still stand"
        end
        if row.lead then
            local fact=story[row.lead]
            if t.event then d.offer,d.family,d.sentAt=fact[1],t.owner,w.world
            else d.hours,d.witness=fact[1],p.uid end
            local body=if a=="pact" then "No new raids from "..t.group.." unless you take one of their sites." else fact[2]
            keep(w,t.uid,body)
            t.revealed=t.revealed or "Lead saved in People"
        end
        if a or row.lead then
            if t.event then
                t.event.chatted=true
                if rt.visit and (a=="truce" or a=="enemy") then rt.visit.settled=true end
            else
                d.guardAt=w.world
                if t.scene.id:sub(1,4)=="crew" then
                    d.done="|"..p.uid.."|"..(if type(d.done)=="string" then d.done:sub(1,500) else "")
                end
            end
            rt.dirtyAt=w.t
        end
        if row.to then show(t,row.to)
        else
            t.prompt=t.revealed or "See you around."
            t.revealed=nil
            t.items={{"Leave",leave=true}} t.row=1
        end
    end
    return D
end
return Life
