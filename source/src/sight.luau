local duty=(Extended and Extended.duty) or require("./duty")
-- Short, bounded sweeps along the optical axis. Never run in normal camera
-- mode. Only keep a person near the reticle after consecutive observations.
return function(call,rt,closest,exists,dead,pos,game,log)
    local subject,since,last
    local turn,side=0,0
    local nextLog,checked,visible,clear=0,0,0,0
    local function offset(x,y,z)
        local u,v=game.world_to_screen(x,y,z+.65)
        if not u or not v then return math.huge end
        return ((u-.5)/.045)^2+((v-.5)/.08)^2
    end
    local function valid(x,y,z,pitch,yaw)
        return type(x)=="number" and type(y)=="number" and type(z)=="number" and type(pitch)=="number"
            and type(yaw)=="number" and (x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2<15^2
            and math.abs(pitch)<=180 and math.abs(yaw)<=720
    end
    local function look(people,now,reach,fov,leader,onlyLeader,instant)
        if not now then
            subject=nil
            turn,side,nextLog,checked,visible,clear=0,0,0,0,0,0
            return
        end
        local x,y,z=call("CAMERA::GET_FINAL_RENDERED_CAM_COORD","->v3")
        local pitch,_,yaw=call("CAMERA::GET_FINAL_RENDERED_CAM_ROT","i32->v3",2)
        if not valid(x,y,z,pitch,yaw) then
            x,y,z=call("CAMERA::GET_GAMEPLAY_CAM_COORD","->v3")
            pitch,_,yaw=call("CAMERA::GET_GAMEPLAY_CAM_ROT","i32->v3",2)
            if not valid(x,y,z,pitch,yaw) then subject=nil return end
        end
        -- Rotation is normally in radians even though FOV is in degrees.
        -- Verify against the actual projected crosshair. A second conversion
        -- to radians would send all long-range probes almost due north.
        local a,b=pitch,yaw
        if math.abs(a)>math.pi or math.abs(b)>2*math.pi+.01 then a,b=math.rad(a),math.rad(b) end
        local function errorAt(p,q)
            local r=36*math.cos(p)
            local sx,sy=game.world_to_screen(x-r*math.sin(q),y+r*math.cos(q),z+36*math.sin(p))
            return if sx and sy then (sx-.5)^2+(sy-.5)^2 else math.huge
        end
        local err=errorAt(a,b)
        if err>.035^2 then
            local function check(p,q)
                local e=errorAt(p,q)
                if e<err then a,b,err=p,q,e end
            end
            check(a,-b)
            if err>.035^2 and math.abs(yaw)<=2*math.pi+.01 then
                check(math.rad(pitch),math.rad(yaw))
                check(math.rad(pitch),-math.rad(yaw))
            end
        end
        local u,v,d=-math.sin(b)*math.cos(a),math.cos(b)*math.cos(a),math.sin(a)
        local rightX,rightY=math.cos(b),math.sin(b)
        local seen,n={},0
        local best,bx,by,bz
        local score,depth2=math.huge,math.huge
        local function consider(h)
            if not h or h==rt.me or seen[h] or n>=18 then return end
            n+=1 seen[h]=true
            if not exists(h) or not people.subject(h) then return end
            checked+=1
            local px,py,pz=pos(h)
            if not pz or not people.closeEnough(px,py,pz) then return end
            local error2=offset(px,py,pz)
            if not (error2<=1) or error2>score then return end
            local range2=(px-x)^2+(py-y)^2+(pz-z)^2
            if error2==score and range2>=depth2 then return end
            if call("ENTITY::IS_ENTITY_ON_SCREEN","h->b",h)~=true or dead(h)~=false then return end
            visible+=1
            if call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,h,true,false)~=true then return end
            clear+=1
            best,bx,by,bz,score,depth2=h,px,py,pz,error2,range2
        end
        -- Commit once, after ranking all visible candidates. Never accumulate
        -- time for a bystander while another person is under the reticle.
        local function finish()
            if not best then subject=nil return end
            if best~=subject or now<last or now-last>.26 then subject,since=best,now end
            last=now
            if instant or now-since>=.65 then
                people.sight(best,bx,by,bz)
            end
        end
        -- Always give a visible contract lead a slot, even in a crowd.
        if leader then consider(leader.h) end
        if onlyLeader then finish() return end
        consider(subject)
        consider(people.opticalTarget)
        -- Mission actors can be absent from GTA's ambient search. Reserve
        -- two of the existing slots without increasing the probe budget.
        local rows=rt.actors or {}
        local party=rt.visit and rt.visit.actors or {}
        local count=#rows+#party+(if rt.guards then #rt.guards elseif rt.guard then 1 else 0)
        for k=1,math.min(count,2) do
            local i=(side*2+k-1)%count+1
            local actor=if i<=#rows then rows[i] elseif i<=#rows+#party then party[i-#rows] else duty.at(rt,i-#rows-#party)
            if actor and not actor.down then consider(actor.h) end
        end
        -- Spend the probe budget along the optical axis.
        reach=reach or 150
        local steps=math.ceil((reach+4)/24)
        local gap=reach/steps
        local function probe(depth)
            if n>=18 then return end
            local cx,cy,cz=x+depth*u,y+depth*v,z+depth*d
            local rows=rt.candidates and rt.candidates(cx,cy,cz,16)
            if rows and #rows>0 then
                for _,h in ipairs(rows) do if n>=18 then break end consider(h) end
            else
                local r=math.min(5,depth*.08)
                consider(closest(cx+r*rightX,cy+r*rightY,cz,16,true))
                consider(closest(cx-r*rightX,cy-r*rightY,cz,16,false))
            end
        end
        for _=1,if reach>200 then 4 else 3 do
            probe((turn%steps+.5)*gap)
            turn+=1
        end
        side+=1
        finish()
        if log and now>=nextLog then
            log(string.format("Optics / FOV %.1f / %d m / probes %d / in view %d / clear %d",
                fov or 0,reach,checked,visible,clear))
            nextLog=now+(if nextLog==0 then 1.5 else 8)
            checked,visible,clear=0,0,0
        end
    end
    return look
end
