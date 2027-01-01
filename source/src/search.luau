-- Private client security. Never use a gang hostility table or the raid director.
return function(S,rt,party,call,exists,dead,pos,hit,responsible,engage,spots,inCombat,sample)
    local R={}
    local current,retry
    local life=Extended.life.hunt(S,rt,party,call,exists,dead,pos,spots)
    local drives=party.drives
    function R.onFoot(h)
        return current and current.hunt==h and current.rideFallback and not current.aboard
    end
    function R.detail()
        if not current or not current.ready then return "Contract target" end
        for _,a in ipairs(current.actors) do
            if a.slot~=0 and not a.loss and exists(a.h) and dead(a.h)==false then return "Under escort" end
        end
        return "Contract target"
    end
    function R.follow() return life.status(current) end
    function R.canLure(w) return life.can(current,w) end
    function R.lure(w) return life.lure(current,w) end
    function R.clear()
        if rt.visit and rt.visit.hunt then rt.visit=nil end
        current=nil retry=nil
        party.clear()
    end
    function R.near(w)
        local j=current and current.ended and current.job or w.job
        if not j or not j.active or not j.hunt then return false end
        local h=j.hunt
        -- Never drop a moving party because the player crossed the original
        -- search boundary while following them. A distant pin alone can't
        -- maintain a pursuit after the player has actually left.
        local c=current and current.job==j and current.center
        if c and (current.riding or current.seated or current.aboard or current.alert) and
            (rt.x-c.x)^2+(rt.y-c.y)^2<200^2 then return true end
        return (h.x-rt.x)^2+(h.y-rt.y)^2<(h.radius+135)^2
    end
    local function actor(w,g,a)
        if a.identity then return end
        local j=g.job
        local lead=a.h==g.lead
        a.huntLead=lead
        a.owner="Civilian"
        a.street=true
        a.post=if lead then "Contract target" else "Private security"
        if lead then
            a.identity=S.identity(w,a.owner,j.uid,true,nil,nil,j.name)
        else
            local key="guard"..a.slot
            local id=j.hunt[key]
            local p=S.identity(w,a.owner,id,true,a.p.x,a.p.y,j.hunt[key.."Name"])
            j.hunt[key],j.hunt[key.."Name"]=p.uid,p.name
            a.identity=p
        end
    end
    local function hostile(a)
        if dead(a.h)~=false or call("PED::IS_PED_INCAPACITATED","h->b",a.h)==true then return end
        if not a.against or not inCombat(a.h) and (a.retry or 0)<=current.world.t then
            a.against=nil
            a.retry=current.world.t+1.25
            engage(a,rt.me)
        end
    end
    function R.tick(w,people,dt,open,loading)
        if not loading then retry=nil end
        if current and current.untilTime and w.t>=current.untilTime then R.clear() return end
        local j=current and current.ended and current.job or w.job
        local g=party.tick(w,j,dt)
        if g and current~=g then rt.witnesses={} end
        current=g
        rt.visit=g
        if not g then return end
        g.e=g.e or {site=0,owner="Civilian",person=j.uid,hunt=true}
        local h=j.hunt
        local x,y,z
        if g.lead then x,y,z=pos(g.lead) end
        if z then
            g.center={x=x,y=y,z=z}
            if h.found then h.lastX,h.lastY,h.lastZ=x,y,z
            elseif not g.ended and not g.alert and not (g.plan and g.plan.route and not g.seated
                and not g.rideFallback and S.enabled(w,"routines")) and (not g.reported or
                (w.t>=(g.reportAfter or 0) and (x-g.reported.x)^2+(y-g.reported.y)^2>26^2)) then
                g.reported=g.center
                g.reportAfter=w.t+3
                h.field=S.hunts.sector(h,x,y)
                local waterOrAir=(g.seated or g.aboard) and g.plan and (g.plan.mode=="heli" or g.plan.mode=="boat" or g.plan.mode=="airboat")
                h.street=if waterOrAir then nil else rt.localNews and rt.localNews.road and rt.localNews.road(x,y,z)
                rt.dirtyAt=w.t
            end
        end
        if z and not g.reminded and not h.found and not g.ended and w.options.searchTips~=false
            and (rt.x-h.x)^2+(rt.y-h.y)^2<=h.radius^2 then
            g.reminded=true
            S.say(w,"Contracts",if w.options.names==1 then "Turn on names to identify the target." else S.hunts.reminder)
        end
        if loading then
            -- Complete only the explicitly requested placement. Leave
            -- detection, combat, rewards and job progression for free roam.
            for _,a in ipairs(g.actors) do actor(w,g,a) end
            if g.ready or g.ended then retry=nil end
            return
        end
        g.scan=g.scan or 0
        local sight,harm,assault=false,false,false
        for _,a in ipairs(g.actors) do
            actor(w,g,a)
            local killed=dead(a.h)
            local damage=hit(a.h,rt.me) or hit(a.h,rt.car) or (rt.guard and hit(a.h,rt.guard.h))
                or (rt.guards and rt.guards[2] and hit(a.h,rt.guards[2].h))
            if damage or (killed and responsible(a.h)) then
                assault=true
                if a.h~=g.lead then harm=true end
            end
            if not killed then
                if inCombat(a.h) then g.alert=true end
                if spots(a.h,17) then sight=true end
            end
            people.search(a,killed,damage,j)
        end
        -- A fatal first hit can earn Stay unseen. The surviving detail still
        -- reacts immediately, before closing that contract and issuing pay.
        if drives and g.plan and g.plan.mode~="foot" and g.ready and not g.rideFallback then
            if g.ended or g.alert or assault then
                if g.riding then drives.interrupt(g) end
            elseif not open and z and (g.riding or S.enabled(w,"routines")) then
                local was=g.seated
                g.riding=drives.tick(g,g.plan,dt)
                if not g.riding then g.rideFallback=true end
                if was~=g.seated or g.rideFallback then
                    g.reported=nil
                    if not h.found then h.field,h.street=nil,nil end
                    if not g.seated then g.life=nil end
                end
            end
        end
        -- An interrupted boarding request or a traffic handoff may leave
        -- an actor seated. Wait until they're out before assigning foot AI.
        if g.rideFallback and z and not g.ended and (not g.checkedSeat or (g.aboard and w.t>=g.checkedSeat)) then
            g.aboard=call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",g.lead,false,false,false)==true
            g.checkedSeat=w.t+.5
        end
        if not assault and z then life.tick(g,w,dt,open,sight) end
        local detected=g.alert or (assault and not g.ended)
        if assault then g.alert=true end
        if g.alert then
            for _,a in ipairs(g.actors) do
                local aboard=g.plan and g.plan.route
                    and call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",a.h,false,false,false)==true
                if not aboard and not (g.riding and a.h==g.lead) then hostile(a) end
            end
        end
        if g.ended and g.untilTime then return end
        g.aware=math.clamp((g.aware or 0)+(if sight then dt else -dt*2),0,2)
        g.seen=g.seen or g.aware>=.65 or detected
        if assault and not j.hunt.found then j.flags.identify=false end
        local contact=g.seen or assault or j.hunt.found or (z and (rt.x-x)^2+(rt.y-y)^2+(rt.z-z)^2<=55^2)
        if contact then
            j.contactClock=true
            S.contracts.contact(j,rt.guard~=nil)
            if j.flags.clean and g.center and table.find(j.bonuses,"clean") and sample(g,g.lead) then harm=true end
            local stars=call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",rt.me)
            S.observe(w,0,g.seen,harm,stars and stars>0)
        end
        if dead(g.lead)==true then
            -- Close once, after issuing tasks even on a lethal first shot.
            g.ended=true
            g.untilTime=w.t+25
            if responsible(g.lead) then S.completeHunt(w,j)
            else S.pass(w) S.say(w,"Contracts","Target lost. No fee.") end
            rt.dirtyAt=w.t
        elseif j.hunt.found then
            S.contracts.survey(w,g,j,rt,g.lead,call,pos,open)
        end
    end
    function R.retry(w)
        if not w.job or not w.job.active or not w.job.hunt or not R.near(w) then
            return false,"Get closer to the search area first."
        end
        if rt.scene or (rt.visit and not rt.visit.hunt) or w.claim then
            return false,"Leave the operation before retrying."
        end
        if not current then retry=w.job end
        return party.retry(w,w.job)
    end
    function R.pending(w,dt)
        if not retry then return end
        if retry~=w.job or not R.near(w) or rt.scene or (rt.visit and not rt.visit.hunt) then retry=nil return end
        R.tick(w,nil,dt,true,true)
    end
    function R.lead(w)
        local g=current
        if not g or g.job~=w.job or g.ended or not g.center or not exists(g.lead) or dead(g.lead)~=false then return end
        local p=g.center
        return g.lead,p.x,p.y,p.z
    end
    function R.identify(w,t,people)
        local j=w.job
        if not j or not j.hunt or j.hunt.found or j.uid~=t.uid or not t.job
            or not t.x or not t.y or t.x<=0 or t.x>=1 or t.y<=0 or t.y>=1 or R.lead(w)~=t.h then return end
        j.hunt.found=true
        j.hunt.lastX,j.hunt.lastY,j.hunt.lastZ=t.wx,t.wy,t.wz
        people.sight(t.h,t.wx,t.wy,t.wz)
        rt.dirtyAt=w.t
        S.say(w,"Contracts",j.name.." identified. Target marked.")
    end
    return R
end
