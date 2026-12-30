-- Short-lived reactions belong to the live ped. The journal only keeps decisions.
return function(w,rt,call,pos,hit)
    local R={}
    local cursors={}
    local seed=w.rng
    local nextReplies={
        "I say where, you go straight there.",
        "You looking for work all of a sudden?",
        "I'm not giving you a street.",
        "We'll manage till they fill the job.",
        "Do I look like I'm hiring?",
        "You'll have to find it yourself.",
        "You'd show up before I got back.",
        "My friends still work there.",
        "I can't tell you which place. I promised.",
        "You want directions? Keep walking.",
        "I'm keeping that place out of this.",
        "They'd know who gave you the address.",
        "Who says we need a boss?",
        "Try asking the night shift.",
        "What would you do if I told you?",
        "Ask me once the job's filled.",
    }
    function R.line(key,owner)
        local pool=if key=="successor" then nextReplies else Replies[key]
        local group=Voices and Voices[owner]
        if group and group[key] then
            -- Space the four local lines across one complete rotation.
            local id=owner.."/"..key
            local n=cursors[id] or 0
            cursors[id]=n+1
            local step=#pool/4+1
            if n%step==0 then return group[key][(math.floor(n/step)+seed)%4+1] end
            key=id.."/shared"
        end
        local index=((cursors[key] or seed)+7)%#pool
        cursors[key]=index
        return pool[index+1]
    end

    local preview,held,watch,shot,blow
    -- Player actions can last a single frame between world scans.
    function R.poll()
        if watch and w.t<=watch then
            if call("PED::IS_PED_SHOOTING","h->b",rt.me) then shot=w.t+.3 end
            if call("PED::IS_PED_PERFORMING_MELEE_ACTION","h->b",rt.me) then blow=w.t+.3 end
        end
    end
    -- Freeze this person's clock only. Keep observing new events during dialogue.
    function R.talking(t)
        if held then
            local elapsed=w.t-held.pausedAt
            held.at+=elapsed
            if held.untilTime then held.untilTime+=elapsed end
            held.pausedAt=nil
        end
        held=t and t.actor.reaction
        if held then held.pausedAt=w.t end
    end
    function R.clear()
        R.talking(nil)
        preview,watch,shot,blow=nil
    end
    -- Only incapacitated people are eligible for questioning. Past encounters
    -- and temperament set their baseline even after the immediate shock fades.
    function R.minimum(p,personal)
        local n=40+math.min(p.grudge or 0,4)*2-4*(p.tier or 0)
        if personal then n+=8 end
        if p.trait=="Cautious" then n+=8 elseif p.trait=="Bold" then n-=6 end
        return n
    end
    function R.sample(h,a,model,x,y,z)
        local now=w.t
        local uid=a and a.identity and a.identity.uid
        local r=if a then a.reaction else preview
        if not r and a and preview and preview.h==h and preview.model==model and now-preview.at<.5 then
            r=preview r.uid=uid preview=nil
        end
        if not r or r.h~=h or r.uid~=uid or (not a and r.model~=model) then
            r={h=h,uid=uid,model=model,shock=0,signal=0,at=now}
        end
        if a then a.reaction=r else preview=r end
        if r.next and now<r.next then return r end
        r.next=now+.10
        if not z then x,y,z=pos(h) end
        if not z then return r end
        local o=a and a.observation
        local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
        local hurt=hit(h,rt.me)
        local d=rt.x and (x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2
        local close=d and d<=3.5^2
        if close then
            local first=not watch or now>watch
            watch=now+.4
            if first then R.poll() end
        end
        local fire=close and shot and now<=shot
        local swing=close and d<=1.8^2 and blow and now<=blow and a and (a.prone or a.rest or (o and o.hurt))
        local fresh=(hurt or (o and o.hurt and not r.seen)) and not r.hurt
            or (o and o.count and r.count and o.count>r.count)
        local loss=type(hp)=="number" and r.hp and hp<r.hp
        if type(hp)=="number" then
            r.hp=hp
        end
        -- Health, attribution and the observed impact count can update one poll
        -- apart. Still count consecutive actual drops in health.
        if r.hitAt and now-r.hitAt<.3 then
            fresh=loss and r.lostHealth
            if loss then r.lostHealth=true end
        elseif loss then fresh=true end
        r.hurt,r.seen=hurt,o and o.hurt
        if o then r.count=o.count end
        local scared=call("PED::_IS_PED_INTIMIDATED","h->b",h)==true
        local fleeing=call("PED::IS_PED_FLEEING","h->b",h)==true
        local nearby=call("MISC::IS_BULLET_IN_AREA","v3,f32,b->b",x,y,z,3.5,true)==true
            or call("MISC::HAS_BULLET_IMPACTED_IN_AREA","v3,f32,b,b->b",x,y,z,3.5,true,true)==true
        local clock=r.pausedAt or now
        local decay=.5*math.max(0,clock-math.max(r.at,r.untilTime or 0))
        local signal=if scared then 16 elseif fleeing then 6 else 0
        -- GTA may clear intimidation when the question list takes input.
        -- Release the old bonus gradually using the same half-point budget.
        local fade=math.min(decay,math.max(0,r.signal-signal))
        r.shock=math.max(0,r.shock-(decay-fade))
        if signal>r.signal then r.untilTime=clock+20 end
        r.signal=math.max(signal,r.signal-fade)
        local n,why=0,nil
        if fresh then
            n,why=40,"Recent hit"
            if r.nearAt and now-r.nearAt<.3 then n-=12 end
            r.nearAt=nil r.hitAt=now r.lostHealth=loss
        elseif ((nearby and not r.nearby) or (fire and not r.fire) or (swing and not r.swing))
            and now-(r.hitAt or -1)>=.3 and now-(r.nearAt or -1)>=.3 then
            n,why=12,if swing then "Close combat" else "Nearby fire"
            r.nearAt=now
        elseif fleeing and not r.fleeing then n,why=10,"Fleeing"
        end
        if why then
            r.shock=math.min(52,r.shock+n)
            r.untilTime=clock+20
            r.reason=why r.cueUntil=now+5
        end
        r.at=clock
        r.nearby,r.fleeing,r.fire,r.swing=nearby,fleeing,fire,swing
        r.extra=math.ceil(r.shock+r.signal)
        r.cue=if now<(r.cueUntil or 0) then r.reason elseif scared then "Intimidated"
            elseif fleeing then "Fleeing" else nil
        return r
    end
    -- Preview only the risk, never whether this person will call the bluff.
    function R.terms(t,choice)
        local rival=t.actor.identity and t.actor.identity.tier
        if rival and t.remembered==choice then return "repeat",-8 end
        if choice==1 then
            return "fear",if rival and t.trait=="Hotheaded" then 3 elseif t.trait=="Bold" then 5 else 13
        elseif choice==2 then
            return "appeal",if t.trait=="Cautious" then 18 elseif t.trait=="Loyal" then 6 else 11
        end
        return "bluff",if rival and t.trait=="Resourceful" then 80 elseif t.trait=="Loyal" or t.trait=="Bold" then 65 else 35
    end
    function R.press(t)
        local a,choice=t.actor,t.sub
        t.sub=nil
        if choice==4 then return end
        if a.pressed then t.prompt=R.line("done") return end
        a.pressed=true
        local kind,value=R.terms(t,choice)
        if kind=="repeat" then
            a.cooperation=value
            t.prompt=if choice==1 then "You yelled the same thing last time. I'm still here."
                elseif choice==2 then "You offered me that deal before. Pick a new one."
                else "Last time you said somebody talked. You still don't have a name."
            return
        end
        if choice==1 then
            a.pressure=value
            t.prompt=R.line("demand")
        elseif choice==2 then
            a.cooperation=value
            t.prompt=R.line("appeal")
        else
            -- A rival's reaction is stable if the conversation is reopened.
            local caught=(t.uid*37+11)%100 < value
            a.cooperation=if caught then -10 else 21
            t.prompt=R.line(if caught then "callBluff" else "bluff")
        end
    end
    return R
end
