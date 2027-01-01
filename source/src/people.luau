-- Campaign identities for roster posts. Incidental encounters only follow the current entity.
local function people(C,S,w,journal,rt,call,exists,dead,pos,hit,closest,modelRole,norm,range,NPC)
    local P={poses={}}
    journal.rivalIds={}
    local memory=Connections(C,S,w,journal.rivalIds)
    local chat=Extended.life.talk(C,S,w,rt,call,exists,dead,pos,norm,memory)
    local harden,targetTier=Rivals(call,exists,NPC,rt,function() return S.enabled(w,"tough") end)
    S.targetTier=targetTier
    P.memory=memory
    -- Uninjured encounters never evict a saved injury report.
    local recent={}
    local sitePoseAt
    local function rememberPose(h,a,site)
        if rt.lightReports then return end
        local uid=a.identity.uid
        if P.poses[uid] or journal:detail(uid) then return end
        -- Streamed groups can all cross 60 m in one update. Only defer
        -- reference poses. Reports sample fresh injuries immediately.
        if site then
            if sitePoseAt==w.t then a.waitPose=uid return end
            sitePoseAt=w.t
        end
        local x,y,z=pos(h)
        local pose=Figure.capture(call,h,a.owner=="Animal",nil,x,y,z,nil,a)
        if not pose then return end
        P.poses[uid]=pose
        table.insert(recent,uid)
        if #recent>96 then P.poses[table.remove(recent,1)]=nil end
    end
    local transient={}
    local identified,observing={},false
    P.identified=identified P.transient=transient P.campaign=w
    -- Keep the same short window as Recruit. One compact string costs a
    -- single storage node and cannot carry a live entity across a reload.
    local faces={}
    if type(w.metLooks)=="string" then
        for uid,hex,sex,preset in w.metLooks:gmatch("(%d+):(%x+)%.?([mf]?)%.?(%x*)") do
            local id="0X"..hex
            if Ambient[id] then
                table.insert(faces,{uid=tonumber(uid),model=id,sex=sex,outfit=tonumber(preset,16)})
                if #faces==36 then break end
            end
        end
    end
    local function outfit(h)
        local n=call("PED::_GET_EQUIPPED_OUTFIT_FOR_PED","h->u32",h)
        if type(n)=="number" and n>0 and n<0xffffffff and n%1==0 then return n end
    end
    local function metLook(uid,id,h)
        for n,row in ipairs(faces) do
            if row.uid==uid then table.remove(faces,n) break end
        end
        if id then
            local male=call("PED::IS_PED_MALE","h->b",h)
            table.insert(faces,1,{uid=uid,model=id,sex=if male==false then "f" elseif male then "m" else "",outfit=outfit(h)})
            if #faces>36 then table.remove(faces) end
        end
        local fields={}
        for n,row in ipairs(faces) do
            fields[n]=row.uid..":"..row.model:sub(3).."."..row.sex.."."..(if row.outfit then string.format("%X",row.outfit) else "")
        end
        w.metLooks=if #fields>0 then table.concat(fields,",") else nil
    end
    journal.personalName=S.personalName
    local nativeName=Names(call,S.factionLabels)
    local function encounter(h,owner,model)
        local name,info,identified,faction=nativeName(h,model)
        if owner=="Civilian" and faction and not name and call("PED::_IS_PED_A_COP","h->b",h)~=true then owner=faction end
        -- Reserve a separate UID range only for confirmed persistent records.
        -- Two people with the same name or ped model remain distinct.
        local male,x,y
        if not name and owner~="Animal" then
            male=call("PED::IS_PED_MALE","h->b",h)
            if owner=="Civilian" then x,y=pos(h) end
        end
        local person=S.identity(w,owner,if info and name then 4294967296+info else nil,male,x,y,name)
        if owner=="Animal" then person.rig=Species[model] end
        local a={h=h,identity=person,owner=owner,model=model,t=w.t}
        if name and info then
            local hire,site=S.crew.find(w,person.uid)
            if hire then
                a.identity=hire a.owner=C.player a.crewSite=site
                a.post=if site>0 then "Foreman" else "Reserve"
            end
        end
        if name then journal.names[name:lower()]=true a.nativeName=true
        elseif owner=="Animal" then person.name=(Species[model] or "Animal").." #"..person.uid
        elseif faction then
            -- Keep the generated name. A personal label may still localize later.
            if identified then a.nameAt=w.t+1 end
        elseif identified or model=="0X56B067BC55B53E42" or model=="0X942F5BDE1F19E3B2" then
            person.name=if model=="0X56B067BC55B53E42" or model=="0X942F5BDE1F19E3B2" then "Club dancer" else "Stranger"
            a.nameAt=w.t+1
        end
        transient[h]=a
        return a
    end
    function P.namedResident(h,model)
        local a=transient[h]
        if model and Species[model]=="Dog" then
            -- A discoverable breed (e.g. Rottweiler) is not a personal
            -- name. Still leave persistent characters and named pets alone.
            local name,persistent=nativeName(h)
            if persistent then return true end
            if not name and a and a.nativeName and a.model==model then name=a.identity.name end
            return name~=nil and Figure.species(name)~="Dog"
        end
        if a and a.nativeName then return true end
        local name,persistent,_,label=nativeName(h,model or norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h)))
        return name~=nil or persistent~=nil,label
    end
    local pending={}
    local tracked,locked,since,expires,nextTime,clean=nil,nil,0,0,0,0
    local departing=false
    -- Recover a queued move, including personal injuries the previous build
    -- already saved against a named employee. Never infer one from GTA mood.
    for _,r in ipairs(table.clone(w.links or {})) do
        if r.leaveSite then departing=true
        elseif ((r.harm or 0)>0 or (r.slights or 0)>0) and S.hostile(r.uid) then
            local entry=journal:lookup(r.uid)
            if entry and entry.owner==C.player and entry.status~="Departed" and entry.status~="Dead" then
                local base=w.bases[entry.site]
                local p=S.crew.find(w,r.uid) or (base and base.owner==C.player and S.roster(w,entry.site,r.uid))
                local report=journal:detail(r.uid)
                -- Earlier temporary guards had no roster record. Require
                -- their exact journal ID and the player's own injury report.
                if not p and base and base.owner==C.player and entry.role=="Member" and entry.status=="Wounded"
                    and report and report.personal and report.outcome~="Dead" then p=entry end
                if p and not (report and report.outcome=="Dead") and memory.disgruntled(p,entry.site,p.look) then departing=true end
            end
        end
    end
    local reports=Reports(w,journal,rt,call,pos,hit)
    local reactions=Reactions(w,rt,call,pos,hit)
    P.talking=reactions.talking
    local function react(h,a)
        if a.owner==C.player or not w.families[a.owner] then return end
        local r=a.reaction
        if r and r.h==h and r.uid==a.identity.uid and r.next and w.t<r.next then return end
        local x,y,z=pos(h)
        if z and (x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2<=18^2 then reactions.sample(h,a,a.model,x,y,z) end
    end
    P.downed=reports.downed
    local function escort(h)
        return Extended.duty.byHandle(rt,h)
    end
    -- Keep a hired reserve pinned while the same ped is streamed. A cold
    -- cache, a failed native read or distance alone must never create a twin.
    local function reserveHandle(h,a)
        local live=call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
        if live~=true then return live end
        local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
        return (if model~="" then model==a.model else nil),true
    end
    -- This reference only blocks a duplicate. Taking control still requires
    -- a fresh, positive identity and safety check in recallReserve.
    local function keepReserve(h,a)
        if not h or not a or a.crewSite~=0 or a.owner~=C.player or h~=a.h
            or not a.model or a.model=="" or a.lastState=="Dead" or not a.identity then return false end
        local p,i=S.crew.find(w,a.identity.uid)
        if i~=0 or p~=a.identity or p.fallen then return false end
        local same,existsNow=reserveHandle(h,a)
        return same~=false and (not existsNow or dead(h)~=true)
    end
    local function present(h,a)
        if a.crewSite==0 then return reserveHandle(h,a)~=false end
        return exists(h) and norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))==a.model
    end
    S.stillHere=function(id,ignore)
        if S.guard and S.guard.active(id)==id then return true end
        local a=w.war
        if a and a.bossUid==id and S.away and S.away(w,a.origin) then return true end
        if pending[id] then return true end
        if rt.scene then
            if rt.scene.uid==id then return true end
            for _,p in ipairs(rt.scene.line or {}) do if p.uid==id then return true end end
        end
        if rt.visit then
            for _,a in ipairs(rt.visit.actors) do if a.identity and a.identity.uid==id then return true end end
        end
        for h,a in pairs(transient) do
            if a==ignore or a.identity.uid~=id then continue end
            if present(h,a) then return true end
            transient[h]=nil
        end
        for _,a in ipairs(rt.actors or {}) do if a.identity and a.identity.uid==id then return true end end
        return false
    end
    function P.reunion(a)
        if not a.identity.look and exists(a.h) then
            local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",a.h))
            local spec=modelRole[model]
            if spec and spec.owner==a.owner then a.identity.look=model end
        end
        if a.identity.look and exists(a.h) and norm(a.identity.look)==norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",a.h)) then
            a.identity.guardOutfit=outfit(a.h)
        end
        journal:record({uid=a.identity.uid,name=a.identity.name,owner=a.owner,role=a.post or "Member",
            site=0,status="Met",t=math.floor(w.t),reunion=true})
    end
    rt.deathRole=function(uid)
        local row=journal:lookup(uid)
        return row and row.role
    end
    local function record(person,owner,role,site,status,handle)
        if status=="Dead" then
            if owner==C.player then S.crew.dead(w,person.uid) end
            local mine,killer=Extended.bonds.source(w,rt,transient,handle,person.uid,call,exists,norm)
            if mine and C.groups[owner] and owner~=C.player and owner~="Vacant" and S.loss then S.loss(w,person,owner,site) end
            memory.death(person,mine,site,killer,w.families[owner]~=nil)
        end
        if not journal:record({uid=person.uid,name=person.name,owner=owner,role=role,rig=person.rig,
                site=site,status=status,t=math.floor(w.t)}) then return end
        if not C.groups[owner] then return end
        local where=if site>0 then site else nil
        local name=S.displayName(person).." of "..C.groups[owner].label
        if status=="Dead" then
            S.news(w,"Death",(if person.tier then "Your rival " else "")..name.." died."..(if where then " The last known posting was "..C.sites[site].label.."." else ""),where,S.context(person),{person=person})
        elseif status=="Wounded" then S.news(w,"Injury",name.." was wounded.",where,nil,{person=person}) end
    end
    local function departures()
        if not departing or rt.scene or rt.visit or rt.enc then return end
        departing=false
        for _,r in ipairs(w.links or {}) do
            if not r.leaveSite then continue end
            if not S.hostile(r.uid) then memory.clearDeparture(r) continue end
            departing=true
            local site=C.sites[r.leaveSite]
            if site and (rt.x-site.x)^2+(rt.y-site.y)^2<range^2 then continue end
            local p,i=S.crew.defect(w,r)
            if p==nil then continue end
            memory.clearDeparture(r)
            if p then
                local owner=w.bases[i].owner
                memory.departed(p,owner)
                record(p,owner,"Member",i,"Met")
                return
            end
        end
    end
    S.onCrew=function(p,i,status)
        local released=status=="Released"
        if status=="Joined" and p.originCrew=="Civilian" then
            for _,a in ipairs(faces) do
                if a.uid==p.uid then
                    p.guardModel,p.guardOutfit=a.model,a.outfit
                    if a.sex~="" then p.female=a.sex=="f" or nil end
                    metLook(p.uid)
                    break
                end
            end
        end
        if released then
            for _,r in ipairs(w.links or {}) do
                if r.uid==p.uid then memory.clearDeparture(r) break end
            end
        end
        local role=if i>0 then "Foreman" elseif released then "Former crew" else "Reserve"
        for _,a in pairs(transient) do
            if a.identity.uid==p.uid then
                a.owner=if released then p.originCrew or "Civilian" else C.player
                a.identity=p a.post=role a.crewSite=if released then nil else i
            end
        end
        local state=if released then "Departed" elseif i>0 then "Promoted" else "Met"
        record(p,C.player,role,i,state)
    end
    S.onPromotion=function(i,person,role)
        memory.post(person,i,role)
        if journal.index[person.uid] then record(person,w.bases[i].owner,role,i,"Promoted") end
    end
    S.onRecruit=function(i,p)
        memory.recruit(p,i)
        local r=journal:detail(p.uid,true)
        r.joined=C.groups[w.bases[i].owner].label
        r.outcome="Recruited"
        record(p,w.bases[i].owner,"Member",i,"Promoted")
    end
    S.onDisplaced=function(i)
        local b=w.bases[i]
        local line={b.head}
        for _,p in ipairs(b.vets or {}) do table.insert(line,p) end
        for k,person in ipairs(line) do
            if person.tier and not person.fallen and not pending[person.uid] then
                S.displace(w,i,person,b.owner)
            end
            if journal.index[person.uid] then
                record(person,b.owner,if k==1 then S.rank(w,i) else "Member",i,"Departed")
            end
        end
    end
    -- Attach no handles to the campaign. A missing actor leaves a last known position,
    -- not a timer. Check the actual person even if the site changed hands first.
    function P.injury(id)
        if not pending[id] then return end
        local r=journal:detail(id)
        return if r and r.outcome=="Incapacitated" then "Incapacitated" else "Wounded"
    end
    local function watch(a,i)
        local id=a.identity.uid
        if a.watched==id or a.owner==C.player or a.owner=="Animal" then return end
        local x,y,z=pos(a.h)
        if not z then return end
        local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",a.h))
        if model=="" then return end
        local n=0
        for k,v in pairs(pending) do
            if v.h==a.h and k~=id then pending[k]=nil else n+=1 end
        end
        if n>=64 and not pending[id] then return end
        a.watched=id
        pending[id]={h=a.h,person=a.identity,owner=a.owner,model=model,i=i,x=x,y=y,z=z,role=a.post,
            personal=a.lastState=="Wounded" or a.injured~=nil}
    end
    S.defer=function(i,g)
        if not pending[g.uid] then
            for _,a in ipairs(rt.actors) do
                if a.identity and a.identity.uid==g.uid and exists(a.h) and dead(a.h)==false then
                    watch(a,i) break
                end
            end
        end
        if not pending[g.uid] then
            local b,p=w.bases[i],C.sites[i]
            pending[g.uid]={person=S.roster(w,i,g.uid) or S.identity(w,b.owner,g.uid),
                owner=b.owner,model=g.look,i=i,x=p.x,y=p.y,z=p.z,personal=g.personal==true}
        end
        return true
    end
    function P.outcomes()
        for id,v in pairs(pending) do
            local h,i=v.h,v.i
            if h and exists(h) then
                if norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))~=v.model then
                    pending[id]=nil continue
                end
                local killed=dead(h)
                if killed then
                    pending[id]=nil
                    record(v.person,v.owner,v.role or "Member",i or 0,"Dead",h)
                    journal:detail(id,true).outcome="Dead"
                    if i and w.bases[i].owner==v.owner then
                        if w.bases[i].head.uid==id then S.successor(w,i,id) else S.replace(w,i,id) end
                    end
                    continue
                end
                if killed~=false then continue end
                -- The player may already be looking at somebody else when a
                -- local gets back up. Keep checking only pending falls.
                local a=transient[h]
                if a and a.identity.uid==id and a.proneAt and a.postureAt~=w.t then
                    reports.observe(h,a,false,false)
                end
                local x,y,z=pos(h)
                if not z then continue end
                v.x,v.y,v.z=x,y,z
            else v.h=nil end
            if (v.x-rt.x)^2+(v.y-rt.y)^2+(v.z-rt.z)^2<range^2 then continue end
            if i and w.claim and w.claim.site==i then continue end
            pending[id]=nil
            if v.owner=="Civilian" then S.localSurvivor(w,v.person,v.x,v.y,v.model)
            elseif v.owner==C.player then continue
            elseif not i then
                local branch=S.streetSurvivor(w,v.owner,v.person,v.model,v.x,v.y,true)
                if h and transient[h] then transient[h].branch=branch end
            else S.remember(w,i,id,v.model,if w.bases[i].owner~=v.owner then v else nil,v.personal) end
        end
    end
    local function discontent(a,i)
        if a.owner~=C.player then return end
        local model=a.model or norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",a.h))
        if memory.disgruntled(a.identity,a.crewSite or i,if model~="" then model else nil) then
            departing=true
            rt.dirtyAt=math.min(rt.dirtyAt or math.huge,w.t+1)
        end
    end
    -- Warn can produce a threat reaction without the directed insult signal.
    -- Watch only the locked person. Existing fear, a greeting, ambient speech
    -- at lock-on and combat do not count as a new directed warning.
    local exchange
    local function sampleWarning(h)
        if not h or h==rt.me or not exists(h) or call("ENTITY::IS_ENTITY_A_PED","h->b",h)~=true
            or call("PED::IS_PED_HUMAN","h->b",h)~=true then exchange=nil return end
        local line=call("AUDIO::_GET_PLAYING_SPEECH_CONTEXT","h->u32",rt.me)
        local threat=call("PED::IS_PED_RESPONDING_TO_THREAT","h->b",h)
        if type(line)~="number" or type(threat)~="boolean" then exchange=nil return end
        local e=exchange
        if not e or e.h~=h then exchange={h=h,line=line,threat=threat} return end
        if line~=0 and line~=e.line then e.said=w.t end
        if e.said and (w.t-e.said>1 or call("PED::_GET_IS_PED_SAYING_HELLO_TO_PED","h,h->b",rt.me,h)
            or call("PED::_GET_IS_PED_SAYING_HELLO_TO_PED","h,h->b",h,rt.me)) then e.said=nil end
        if threat and not e.threat and e.said then
            e.said=nil
            if call("PED::IS_PED_IN_COMBAT","h,h->b",h,rt.me)==false
                and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,h,true,false)==true
                and not hit(h,rt.me) then e.at=w.t end
        end
        e.line,e.threat=line,threat
    end
    local function warned(h)
        return exchange and exchange.h==h and exchange.at and w.t-exchange.at<=.6
    end
    local function negative(h)
        -- The reverse direction can be an unprompted NPC insult.
        return call("PED::_GET_IS_PED_INSULTING_PED","h,h->b",h,rt.me)==true or warned(h)
    end
    local function verbal(a,i,active)
        local warning=active and warned(a.h)
        if active and (not a.lastInsult or w.t-a.lastInsult>3.5)
            and not (a.slightAt and (warning or a.warnedLast) and w.t-a.slightAt<1.25) then
            a.slightAt=w.t a.warnedLast=warning
            memory.offend(a.identity,i,warning)
            discontent(a,i)
            rt.dirtyAt=math.min(rt.dirtyAt or math.huge,w.t+1)
        end
        a.lastInsult=if active then w.t else nil
    end
    -- Damage flags can stay true long after contact. Require a fresh edge
    -- or new damage from this player before counting another injury.
    local function resentment(a,i,hurt,health,source)
        if not hurt then a.hitActive=nil return end
        local hp=health or call("ENTITY::GET_ENTITY_HEALTH","h->i32",a.h)
        local count=a.observation and a.observation.count
        local more=(hp and a.hitHP and hp<a.hitHP) or (count and a.hitCount and count>a.hitCount)
        if not a.hitActive or more then
            local by=source or call("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY","h->h",a.h)
            local personal=by==rt.me or (rt.car and by==rt.car)
            local unknown=not by or by==0 or by==string.rep("\0",16)
            if (personal or (unknown and not a.hitActive)) and (not a.hitAt or w.t-a.hitAt>=.15) then
                memory.hurt(a.identity,i)
                if a.spared then a.spared=nil a.watched=nil end
                discontent(a,i)
                a.hitAt=w.t
            end
        end
        a.hitActive=true a.hitHP=hp a.hitCount=count
    end
    local function observe(a,i,role,killed,hurt)
        if not a.identity then return end
        if not killed and not hurt and not a.fought and a.owner~=C.player and w.t>=(a.checkFight or 0) then
            a.checkFight=w.t+.5
            if hit(rt.me,a.h) or call("PED::IS_PED_IN_COMBAT","h,h->b",a.h,rt.me)==true then
                a.fought=true
                memory.fight(a.identity,if a.street then 0 else i)
            end
        end
        a.post=role
        if killed==false and a.owner~=C.player then
            local j=w.job
            local target=j and j.active and j.site==i and j.owner==a.owner and j.uid==a.identity.uid
            if a.checked~=a.identity.uid then
                local escort=j and j.active and a.escort==j.uid and j.site==i and j.owner==a.owner
                local b=w.bases[i]
                local boss=role=="Boss" and b and b.owner==a.owner and b.head.uid==a.identity.uid
                if target or escort or boss then harden(a,hurt,target and j,if boss then "Boss" elseif escort then "Bodyguard" else nil) end
            end
        end
        if killed then pending[a.identity.uid]=nil end
        if not a.lastState and not hurt and not killed then
            local prior=journal:detail(a.identity.uid)
            if prior and (prior.outcome=="Incapacitated" or prior.outcome=="Wounded") then
                journal:detail(a.identity.uid,true).outcome="Returned"
            end
        end
        local health,source=reports.observe(a.h,a,killed,hurt)
        if not killed then
            if a.h==tracked or a.lastInsult then verbal(a,if a.street then 0 else i,negative(a.h)) end
            resentment(a,if a.street then 0 else i,hurt,health,source)
            react(a.h,a)
        end
        local state=if killed then "Dead" elseif hurt then "Wounded" else "Seen"
        if state=="Seen" then
            if a.lastState and (a.lastState~="Seen" or a.waitPose~=a.identity.uid or sitePoseAt==w.t) then return end
            local x,y,z=pos(a.h)
            if not z or (x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2>60^2 then return end
            a.waitPose=nil
            rememberPose(a.h,a,not a.street)
        end
        if state==a.lastState then return end
        a.lastState=state
        record(a.identity,a.owner,role,i,state,a.h)
    end
    function P.search(a,killed,damaged,j)
        transient[a.h]=nil
        local hurt=not killed and (damaged or call("PED::IS_PED_INCAPACITATED","h->b",a.h)==true)
        if killed==false and j==w.job and j.active then
            harden(a,hurt,j,if a.huntLead==false then "Bodyguard" else nil)
        end
        if killed or hurt then
            local state=if killed then "Dead" else "Wounded"
            if state~=a.lastState then
                a.lastState=state
                record(a.identity,a.owner,a.post,0,state,a.h)
            end
        end
        if a.lastState~="Dead" or not a.logged then reports.observe(a.h,a,killed,hurt) end
        if killed then a.logged=true end
    end
    function P.guard(a,killed)
        transient[a.h]=nil
        if killed then
            observe(a,0,"Bodyguard",true,hit(a.h,rt.me) or hit(a.h,rt.car))
            rt.dirtyAt=w.t
        else
            rememberPose(a.h,a)
        end
    end
    -- A returning name belongs to a compatible person. A differently
    -- staffed post can leave a veteran in reserve for a later visit.
    local function casting(h)
        local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
        local woman=C.womanModel(model)
        return not woman and call("PED::IS_PED_MALE","h->b",h)~=false,woman
    end
    local function fresh(h,owner,male,woman)
        if male==nil then male,woman=casting(h) end
        local person=S.identity(w,owner,nil,male)
        if woman then person.look=norm(woman) end
        return person
    end
    function P.site(s,p,killed,mine)
        local seen=transient[p.h]
        if p.station and p.staff and seen and not p.identity and seen.model==p.model and not seen.nativeName
            and not seen.crewSite and seen.lastState~="Dead" and seen.owner==s.center.owner then
            p.identity=seen.identity p.post="Member" p.unnamed=true
        end
        if s.battle and seen and not p.identity and p.role=="guard" and seen.owner==p.owner
            and seen.model==norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",p.h)) then
            p.identity=seen.identity
        end
        transient[p.h]=nil
        local i=s.i
        local b=w.bases[i]
        -- Borrowed posts are ordinary members. Keep the real manager and
        -- veteran list intact, and skip diary entries for passing the gate.
        if p.staff then
            if not p.identity then
                p.identity=fresh(p.h,p.owner)
                p.unnamed=true
                p.post="Member"
            end
            if not mine and not p.lastState and not hit(rt.me,p.h) and not (p.h==tracked and negative(p.h))
                and not call("PED::_GET_IS_PED_SAYING_HELLO_TO_PED","h,h->b",rt.me,p.h) then return end
        end
        if p.role=="head" then p.identity=b.head
        elseif not p.identity then
            if p.role=="raider" then p.identity=fresh(p.h,p.owner)
            elseif rt.focus or b.head.due or killed or mine or (p.h==tracked and negative(p.h)) or (w.claim and w.claim.site==i) then
                if not s.line then s.line=S.line(w,i) end
                local first=1
                if s.guardModel and s.line[1]==s.returningGuard and not w.claim
                    and (p.resident or norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",p.h))~=norm(s.guardModel)) then
                    first=2
                end
                local male,woman=casting(p.h)
                local index
                for k=first,#s.line do
                    if C.isWoman(s.line[k])~=male then index=k break end
                end
                p.unnamed=index==nil or nil
                p.identity=if index then table.remove(s.line,index) else fresh(p.h,p.owner,male,woman)
            end
        end
        if not p.identity then return end
        if p.arrived and p.post=="Raider" then
            local report=pending[p.identity.uid]
            if report then report.i=i report.role="Member" end
            p.lastState=nil
        end
        local role=if p.role=="head" then S.rank(w,i)
            elseif p.role=="raider" then "Raider" else "Member"
        observe(p,i,role,killed,mine)
        -- Visiting attackers go back to their own family after the fight.
        if mine and killed==false then watch(p,if role=="Raider" then nil else i) end
        if role=="Member" and not killed and p.lastState and not p.known and not (p.staff and p.owner==C.player) then
            Extended.bonds.post(C,S,w,s,p,memory,pos,dead)
            S.contact(w,i,p.identity)
            p.known=true
        end
        if killed and p.role~="head" and p.role~="raider" then S.replace(w,i,p.identity.uid) end
    end
    -- Keep an encounter pedestrian's identity while the same live handle
    -- belongs to ambient population. The transient cache already expires
    -- departed actors and validates models before subsequent interactions.
    function P.detach(a)
        if not a or not a.identity or a.lastState=="Dead" then return end
        if a.crewSite==0 then
            if keepReserve(a.h,a) then
                a.t=w.t a.awaiting=nil
                transient[a.h]=a
            end
            return
        end
        if not exists(a.h) or dead(a.h)~=false then return end
        local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",a.h))
        if model=="" or (a.model and norm(a.model)~=model) then return end
        if a.lastState or identified[a.h]==a.identity.uid then
            a.model=model a.t=w.t a.awaiting=nil
            transient[a.h]=a
        end
    end
    function P.familiar(h,model)
        local a=transient[h]
        return a and a.model==model
    end
    function P.street(e,a,lead)
        if not exists(a.h) then return end
        a.street=true
        transient[a.h]=nil
        local b=w.bases[e.site]
        local role=if a.civilian then "Civilian" else "Member"
        if lead then
            if e.kind=="Defection" and a.identity then role="Defector"
            elseif e.person==b.head.uid then a.identity=b.head role=S.rank(w,e.site)
            else a.identity=S.roster(w,e.site,e.person) if not a.identity then return end end
            a.owner=e.owner
        elseif e.quiet and e.friend and e.friend>0 then
            a.identity=S.roster(w,e.site,e.friend)
            if not a.identity then return end
            a.owner=e.owner
        elseif not a.identity then
            a.owner=if a.other then e.rival else e.owner
            a.identity=fresh(a.h,a.owner)
        end
        local gone=dead(a.h)
        local hurt=hit(a.h,rt.me) or hit(a.h,rt.car)
        -- A marker can be present for minutes. Staging alone is neither
        -- recognition nor a return from an old injury.
        a.awaiting=e.pendingDiscovery and not e.approached
        if a.awaiting and not gone and not hurt and not hit(rt.me,a.h) and a.h~=locked
            and identified[a.h]~=a.identity.uid then return end
        observe(a,if lead then e.site else 0,role,gone,hurt)
        if hurt and gone==false then watch(a,if a.owner==b.owner then e.site else nil) end
        -- Defectors leave the branch. A new patrol leader joins it only on
        -- real contact, without replacing an established veteran.
        local recruit=lead and a.identity==e.member and e.kind~="Defection" and not gone and #(b.vets or {})<8
        if (not lead or recruit) and a.owner==b.owner and a.lastState then
            if gone then
                if not a.removed then S.replace(w,e.site,a.identity.uid) a.removed=true end
            elseif not a.known then
                S.contact(w,e.site,a.identity)
                a.known=true
            end
        end
    end

    local target=buffer.create(16)
    -- Reserve only the actual escort passenger. The other occupants
    -- remain ordinary raiders and cannot inherit the boss's name.
    local function passenger(h)
        local v=rt.scouts
        local p=v and v.boss
        if p and (not h or p.h==h) and v.attack==w.war and w.bases[p.branch].head==p.identity
            and w.bases[p.branch].owner==p.owner then return p end
    end
    local function boarding(h)
        return rt.scouts and rt.scouts.reserved and rt.scouts.reserved.h==h
    end
    local function managed(h)
        if passenger(h) or boarding(h) then return true end
        if escort(h) then return true end
        if rt.scene and (rt.scene.roster[h] or (rt.scene.hold and rt.scene.hold[h])
            or (rt.scene.dogs and rt.scene.dogs[h] and rt.scene.dogs[h].purchased)) then return true end
        if rt.enc and (rt.enc.h==h or rt.enc.peer==h) then return true end
        if rt.visit then for _,a in ipairs(rt.visit.actors) do if a.h==h then return true end end end
        return false
    end
    local function reserveCandidate(uid)
        local p,i=S.crew.find(w,uid)
        if not p or i~=0 or p.fallen or pending[uid] or S.hostile(uid) then return end
        for h,a in pairs(transient) do
            if a.identity~=p or a.crewSite~=0 or a.owner~=C.player or a.h~=h then continue end
            if a.nativeName or a.down or a.prone or a.injured or a.lastState=="Dead"
                or a.needsAid or a.aidCheck or a.killed or not a.model or a.model=="" then return end
            return a
        end
    end
    -- Preserve the existing return preference on a blocked call. This never
    -- adopts a ped or authorizes another attempt during this session.
    function P.deferGuard(uid)
        if not uid or (S.guard and S.guard.active(uid)==uid) then return false end
        local a=reserveCandidate(uid)
        return a~=nil and keepReserve(a.h,a)
    end
    -- Only an exact, safe, live hire may be borrowed in place. A refused
    -- adoption stays in stillHere, blocking any equivalent fresh spawn.
    function P.recallReserve(uid)
        local a=reserveCandidate(uid)
        if not a then return end
        local h=a.h
        if managed(h) or (rt.outside and rt.outside[h]) or not P.subject(h) or dead(h)~=false
            or norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))~=a.model
            or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false
            or call("PED::_IS_PED_A_COP","h->b",h)~=false
            or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false then return end
        local name,key=nativeName(h,a.model)
        if not name and not key then return a end
    end
    local function affiliation(h,id)
        local a=rt.outside and rt.outside[h]
        if a and a.model==id then return a end
        a=transient[h]
        return if a and a.model==id then a else modelRole[id]
    end
    -- Resolve the same faction used for a nameplate, without creating
    -- an identity, marking a sighting or relying on a visible label.
    function P.raidOwner(h,id)
        if managed(h) then return end
        local a=affiliation(h,id)
        if a and (a.nativeName or a.crewSite) then return end
        local name,persistent,_,label=nativeName(h,id)
        if name or persistent then return end
        return if a and a.owner~="Civilian" then a.owner else label
    end
    -- Recheck live handles and models even for previously identified NPCs.
    function P.streetMember(h)
        if not P.subject(h) or dead(h)~=false then return end
        local x,y,z=pos(h)
        if not z or (x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2>32^2 then return end
        local id=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
        if id=="" then return end
        local group=P.raidOwner(h,id)
        if group and group~=C.player and w.families[group] then return group end
    end
    -- An actual attack matters even if the attacker has no gang label.
    -- Keep this independent of the journal, interaction lock and discoveries.
    local protectAt,turn,offset=0,0,0
    local zero=string.rep("\0",16)
    local playerWatch,carWatch={},{}
    -- A cop flag can flicker during a dismount. For these exact handles
    -- and models, a missing flag can only prevent orders, never grant them.
    local law,slots,lawAt={},{},0
    local function seenOfficer(h,id,cop)
        local row=law[h]
        if not cop then return row and row.id==id and w.t<row.untilAt end
        if not row then
            lawAt=lawAt%16+1
            if slots[lawAt] then law[slots[lawAt]]=nil end
            slots[lawAt],row=h,{}
            law[h]=row
        end
        row.id,row.untilAt=id,w.t+3.5
    end
    local suspect,shot,shotUntil
    local function willing(r)
        return not r.playerHarm and not (r.identity and S.hostile and S.hostile(r.identity.uid))
    end
    local function liveCrew(r)
        local h=r.h
        return not r.down and not r.killed and r.owner==C.player and exists(h) and dead(h)==false
            and r.model and r.model~="" and norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))==norm(r.model)
            and (not rt.outside or rt.outside[h]~=r or
                (r.transferred and r.group and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==r.scripted))
    end
    -- The game's damage flag can persist for the rest of a visit. Sample
    -- the source and health together, never replay an old hit on a timer.
    local function damage(r,h)
        local by=call("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY","h->h",h)
        local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
        local changed=by~=r.watchBy
        local loss=type(hp)=="number" and type(r.watchHP)=="number" and hp<r.watchHP
        -- The vehicle can lose health to a curb long after the last shot.
        -- Don't let either incidental contact or an old shooter trigger fire.
        local new=r.watchPed==h and (if h==rt.car then loss and changed else loss or changed)
        r.watchPed,r.watchBy,r.watchHP=h,by,hp
        if new and by and by~=zero and by~=rt.me and by~=h and hit(h,by) then return by,loss and changed end
    end
    local function attacking(h,v)
        return v and (call("PED::IS_PED_IN_COMBAT","h,h->b",h,v)==true
            or call("PED::_IS_PED_TARGETTING_ENTITY","h,h,b->b",h,v,false)==true)
    end
    -- The player's existing party keeps its formation. Suspend only our
    -- companion's buddy behaviour while a specific combat order is live.
    local function follow(r)
        if not r.waiting then call("PED::_SET_ENABLE_BUDDY_MODE","h,b->",r.h,true) end
        r.guardFight=nil r.against=nil r.nextTask=nil r.protecting=nil r.strictFight=nil r.fightModel=nil
    end
    local function stopFlight(r)
        if w.t<(r.flightAt or 0) or r.needsAid or r.prone or r.ride or r.aidCheck or r.waiting
            or call("PED::IS_PED_FLEEING","h->b",r.h)~=true
            or call("PED::IS_PED_INCAPACITATED","h->b",r.h)~=false
            or call("PED::IS_PED_RAGDOLL","h->b",r.h)==true or call("TASK::IS_PED_IN_WRITHE","h->b",r.h)==true
            or call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",r.h,true,false,false)==true then return end
        r.flightAt=w.t+2
        call("TASK::CLEAR_PED_TASKS","h,b->",r.h,true)
        r.against=nil r.nextTask=nil r.supportAt=nil
        return true
    end
    local function guardOrder(r,h,engage,strict,id)
        if r.waiting or r.holdFire or r.ride then return end
        if not r.guardFight then call("PED::_SET_ENABLE_BUDDY_MODE","h,b->",r.h,false) end
        stopFlight(r)
        engage(r,h)
        if r.against==h then
            r.guardFight=h
            r.fightModel=id
            r.strictFight=if strict then h else nil
        else follow(r) end
    end
    local function standDown(r)
        if r.passengerTarget then
            -- Cancel only this passenger's secondary task. Never touch the
            -- driver's tasks, steering, vehicle engine or ammunition.
            call("TASK::CLEAR_PED_SECONDARY_TASK","h->",r.h)
            r.passengerTarget,r.volleyAt=nil,nil
        end
        if r.strictFight then
            if r.guardFight==r.strictFight and not r.ride and not r.prone and not r.needsAid and not r.aidCheck
                and call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",r.h,true,false,false)==false then
                call("TASK::CLEAR_PED_TASKS","h,b->",r.h,false)
                follow(r)
            end
            r.strictFight=nil
        end
    end
    local function cover(r,h,id,v,cop)
        local ride=r.ride
        if not ride or not ride.aboard or not rt.car or ride.car~=rt.car or not ride.seat or ride.seat<0
            or call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",rt.car,ride.seat)~=r.h
            or call("PED::IS_PED_SITTING_IN_VEHICLE","h,h->b",h,rt.car)~=false then return end
        if v and not cop then
            -- A few seconds to finish getting out and reacquire the same
            -- attacker on foot. Never extend the timer from memory alone.
            local m=r.intercept or {}
            m.h,m.model,m.untilAt,m.checked=h,id,w.t+3.5,turn
            r.intercept=m
        else r.intercept=nil end
        if r.passengerTarget~=h or w.t>=(r.volleyAt or 0) then
            r.passengerTarget,r.volleyAt=h,w.t+1
            call("TASK::TASK_VEHICLE_SHOOT_AT_PED","h,h,f32->",r.h,h,1.0)
        end
        return true
    end
    function P.protect(s,engage,visitor)
        if w.t<protectAt or (not rt.guard and (not s or s.owner~=C.player)) then return end
        protectAt=w.t+.25
        if s then s.watchVisitor=nil s.coverScan=protectAt end
        local members,team={},{}
        local function add(r)
            if r and r.owner==C.player and not r.down and r.h~=rt.me and not team[r.h] then
                team[r.h]=r
                table.insert(members,r)
            end
        end
        if s and s.owner==C.player then
            for _,r in ipairs(rt.actors) do if s.roster[r.h]==r then add(r) end end
            for _,r in pairs(rt.outside or {}) do if r.site==s.i then add(r) end end
            for _,r in pairs(s.dogs or {}) do add(r) end
        end
        local n=#members
        local guards=rt.guards or {rt.guard}
        local body,peer,awake
        for _,r in ipairs(guards) do
            add(r)
            if not liveCrew(r) or not willing(r) then
                r.intercept,r.watchPed=nil,nil
                continue
            end
            if not body then body=r.h else peer=r.h end
            if r.waiting or r.holdFire or r.prone or r.needsAid or r.aidCheck then
                standDown(r)
                r.intercept,r.watchPed=nil,nil
            else awake=true end
        end
        local battle=s and s.owner==C.player and s.battle
        local previous=battle and s.intruders
        if battle then s.intruders={} end
        if n==0 and not awake then
            -- No dispatchable defenders. Don't run the crowd search or
            -- replay stale hits when the player releases Hold Fire.
            playerWatch.watchPed,carWatch.watchPed,suspect,shot=nil,nil,nil,nil
            return
        end
        turn+=1
        local queue,seen,fresh,injury={},{},{},{}
        local function offer(h,victim)
            if not h or h==zero or h==rt.me or h==rt.car or team[h] or escort(h)
                or (s and s.hold and s.hold[h]) then return end
            if victim then fresh[h]=victim end
            if not seen[h] then seen[h]=true table.insert(queue,h) end
        end
        local function watchDamage(r,h)
            local by,confirmed=damage(r,h)
            if not by then return end
            if confirmed then injury[by]=h end
            offer(by,h)
        end
        -- Native victim and attacker must agree. Getting too close, braking,
        -- being in a police car or trying to enter a free seat proves nothing.
        local function checkJack(v)
            if not awake or call("PED::IS_PED_BEING_JACKED","h->b",v)~=true then return end
            local h=call("PED::GET_PEDS_JACKER","h->h",v)
            if h and h~=zero and exists(h) and call("ENTITY::IS_ENTITY_A_PED","h->b",h)==true
                and call("PED::IS_PED_JACKING","h->b",h)==true
                and call("PED::GET_JACK_TARGET","h->h",h)==v
                and call("PED::_IS_PED_A_COP","h->b",h)==false then offer(h,v) end
        end
        local function watch(r,h)
            watchDamage(r,h)
            if r.station then return end
            -- A registered opponent gives us a lead beyond proximity
            -- range. Confirm their own hostile intent before responding.
            offer(call("PED::GET_CURRENT_TARGET_FOR_PED","h->h",h))
            offer(call("PED::GET_MELEE_TARGET_FOR_PED","h->h",h))
            if r.against and w.t<(r.defenseUntil or 0) then offer(r.against) end
        end
        watchDamage(playerWatch,rt.me)
        if awake and rt.car then watchDamage(carWatch,rt.car) else carWatch.watchPed=nil end
        checkJack(rt.me)
        -- Check opponents even in a crowd before the player draws or
        -- takes damage. A candidate still has to show hostile intent.
        offer(call("PED::GET_MELEE_TARGET_FOR_PED","h->h",rt.me))
        offer(call("PED::GET_CURRENT_TARGET_FOR_PED","h->h",rt.me))
        for _,r in ipairs(guards) do
            if r.h~=body and r.h~=peer then continue end
            checkJack(r.h)
            watch(r,r.h)
            if r.intercept then
                if w.t>r.intercept.untilAt or not exists(r.intercept.h) or dead(r.intercept.h)~=false then r.intercept=nil
                else offer(r.intercept.h) end
            end
            if r.passengerTarget then offer(r.passengerTarget) end
            local former=r.guardFight
            if former and not r.ride and exists(former) and dead(former)==false then
                -- Reacquire through the same current identity, hostility and
                -- visibility checks as a new order, even after a panic task.
                if not r.strictFight and not r.waiting and not r.holdFire and stopFlight(r) then follow(r) end
                offer(former)
            elseif not former and not rt.car and stopFlight(r) then
                -- A panic task can displace buddy mode before a foe is known.
                follow(r)
            end
        end
        if shot and w.t<=shotUntil then offer(shot) else shot=nil end
        -- Mod-owned raid and contract actors need no ambient discovery.
        if body and s then
            for _,actor in ipairs(rt.actors) do
                if not actor.down and not actor.prone and actor.owner~=C.player then offer(actor.h) end
            end
        end
        local witness
        for k=1,math.min(n,3) do
            local r=members[1+(math.floor((turn-1)/2)+k-1)%n]
            if liveCrew(r) then
                witness=witness or r.h
                watch(r,r.h)
            end
        end
        -- A mechanic on a borrowed compound post is a protected member,
        -- never an extra fighter. Only watch one such post per pass.
        local staff=s and s.owner==C.player and not s.handoff and s.hold
        local function worker(h)
            local r=staff and staff[h]
            return r and r.h==h and r.site==s.i and r.staff and r.station and r.resident and r.homePost
                and r.group and liveCrew(r) and call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)==r.group
        end
        local post
        if staff then
            local h=s.watchStaff
            h=(h and staff[h] and next(staff,h)) or next(staff)
            s.watchStaff=h
            if h and worker(h) then post=h watch(staff[h],h) end
        end
        offer(suspect) suspect=nil
        offer(visitor) offer(tracked)
        if battle then
            for _,h in ipairs(s.flank or {}) do offer(h) end
            s.flank=nil
            for h in pairs(previous or {}) do offer(h) end
        end
        -- Move a single small search between the player and a rotating
        -- crew post. One ally standing closer must not mask an assailant.
        local function location(r)
            if r.coverAt~=turn then
                r.coverX,r.coverY,r.coverZ=pos(r.h)
                r.coverAt=turn
            end
            return r.coverX,r.coverY,r.coverZ
        end
        local x,y,z=rt.x,rt.y,rt.z
        local center=playerWatch
        if turn%2==0 and (witness or body) then
            local member=team[witness or (turn%4==0 and peer) or body]
            x,y,z=location(member)
            -- Close escorts share the player's sweep. A distant post must
            -- finish its own pages even if every other search is elsewhere.
            if z and (x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2>4^2 then center=member end
        end
        if z then
            local list,page
            if rt.candidates then list,page=rt.candidates(x,y,z,16,center.watchOffset or offset,6) end
            if page then center.watchOffset,offset=page,page end
            if list and #list>0 then
                if page then
                    for _,h in ipairs(list) do offer(h) end
                else
                    local count=math.min(6,#list)
                    for k=1,count do offer(list[(offset+k-1)%#list+1]) end
                    offset=(offset+count)%#list
                end
            else offer(closest(x,y,z,24)) end
            -- The population index stops at 16 m. Rotate a perimeter
            -- probe through the rest of the visible engagement range.
            local angle=turn*2.399963
            offer(closest(x+17*math.cos(angle),y+17*math.sin(angle),z,11))
        end
        local function friend(v)
            return v and (v==rt.me or v==rt.car or (team[v] and liveCrew(team[v])) or worker(v))
        end
        local function victim(h,cop)
            -- A known bystander target beats a historical damage flag or a
            -- remembered opponent from the passenger seat.
            local melee=call("PED::GET_MELEE_TARGET_FOR_PED","h->h",h)
            if melee and melee~=zero then
                if friend(melee) and (not cop or call("PED::IS_PED_IN_MELEE_COMBAT","h->b",h)==true) then return melee end
                return nil,true
            end
            local aim=call("PED::GET_CURRENT_TARGET_FOR_PED","h->h",h)
            if aim and aim~=zero then
                if not friend(aim) then return nil,true end
                if (not cop and (attacking(h,aim) or call("PED::IS_PED_IN_MELEE_COMBAT","h->b",h)==true))
                    or call("PED::IS_PED_SHOOTING","h->b",h)==true then return aim end
                return if cop then injury[h] else fresh[h]
            end
            if cop then return injury[h] end
            if fresh[h] then return fresh[h] end
            if attacking(h,rt.me) then return rt.me end
            if attacking(h,body) then return body end
            if attacking(h,peer) then return peer end
            if attacking(h,witness) then return witness end
            if attacking(h,post) then return post end
        end
        -- The raid director already owns the roster's fights. Only escorts
        -- can respond to a second target when no unassigned post is present.
        local coordinated=battle
        if coordinated then
            for i=1,n do
                local r=members[i]
                if s.roster[r.h]~=r then coordinated=false break end
            end
        end
        -- Before reading a victim, true means any potential attack. Once
        -- identified, a new threat to the guard can override a live task.
        local function engaged(r,h,v)
            if w.t<(r.supportAt or 0) then return true end
            if w.t>=(r.nextTask or 0) then return false end
            if r.against==h or not v then return true end
            if v==true or not r.protecting or r.h==v then return false end
            -- A positive read only keeps the current task. Never cache a
            -- failed read, which could authorize a new order on stale data.
            if r.busyTurn==turn and r.busyFoe==r.against then return true end
            if exists(r.against) and dead(r.against)==false then
                r.busyTurn,r.busyFoe=turn,r.against
                return true
            end
        end
        local function ready(r,h,v)
            return (r.h==body or r.h==peer) and not r.holdFire and not r.waiting and r.coverTurn~=turn
                and (v or not (r.defensive or (r.ride and h~=shot)))
        end
        local function needed(h,v)
            for _,r in ipairs(guards) do
                if r.intercept and r.intercept.h==h then return true end
                if ready(r,h,v) and not (r.prone or r.needsAid or r.aidCheck)
                    and (r.ride or r.strictFight==h or not engaged(r,h,v)) then return true end
            end
        end
        local function respond(h,v,u,b,q,guardOnly,id,cop,carry)
            for i,r in ipairs(members) do
                local hired=i>n
                if (guardOnly and not hired) or (carry and r~=carry) then continue end
                if hired and not ready(r,h,v or carry) then continue end
                if r.station and not v and h~=shot then continue end
                -- The assault coordinator assigns these fighters, including
                -- late arrivals. Don't also give them a conflicting order.
                if battle and s.roster[r.h]==r and (s.roster[h] or s.intruders[h]) then continue end
                if r.prone or r.needsAid or r.aidCheck or r.intruder or (r.ride and not hired) then continue end
                local busy=engaged(r,h,v)
                -- Validate allies before their first position read. Recheck
                -- them before issuing an order when a sight line opens up.
                if (busy and not r.ride and r.strictFight~=h)
                    or (not hired and r.coverAt~=turn and not liveCrew(r)) then continue end
                local ax,ay,az=location(r)
                local limit=if hired and (h==shot or r.ride) then 55 elseif v or carry then 38 else 24
                if not az or (u-ax)^2+(b-ay)^2+(q-az)^2>limit^2
                    or call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",r.h,h,true,false)~=true
                    or not liveCrew(r)
                    or call("PED::IS_PED_INCAPACITATED","h->b",r.h)~=false then continue end
                if r.ride then
                    if not carry and cover(r,h,id,v,cop) then r.coverTurn=turn end
                    continue
                end
                if hired then
                    if call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",r.h,true,false,false)==true then continue end
                    if r.passengerTarget then standDown(r) end
                    r.coverTurn=turn
                    if busy then continue end
                end
                r.supportAt=w.t+1
                -- Let the dog react naturally to a visible attacker or rival.
                -- It must not receive human combat or bodyguard orders.
                if r.dog then r.defenseUntil=w.t+3 continue end
                r.protecting=v~=nil or carry~=nil
                if s and s.roster[r.h]==r then r.intruder=h
                elseif hired and engage then
                    guardOrder(r,h,engage,cop or r.defensive or carry,id)
                    if not carry then r.intercept=nil end
                elseif engage then engage(r,h) end
            end
        end
        -- Respond to actual attacks before assigning a guard to a passing
        -- enemy. A shared native security or criminal group never suffices.
        local rivals={}
        local count=0
        for _,h in ipairs(queue) do
            if not exists(h) or call("ENTITY::IS_ENTITY_A_PED","h->b",h)~=true
                or call("PED::IS_PED_HUMAN","h->b",h)~=true then continue end
            local killed=dead(h)
            if killed~=false then
                if killed and law[h] then law[h].untilAt=0 end
                continue
            end
            local id=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
            local a=s and s.roster[h]
            local ownActor=a and not a.resident and not a.down and (not a.model or norm(a.model)==id)
            local peaceful
            if rt.visit then
                for _,actor in ipairs(rt.visit.actors) do
                    if actor.h~=h then continue end
                    a=actor
                    ownActor=not actor.resident and not actor.down
                    peaceful=rt.visit.e.quiet or actor.kind=="contact" or actor.peaceful
                    break
                end
            end
            a=a or affiliation(h,id)
            if id=="" or (a and (a.owner==C.player or a.nativeName
                or (a.identity and S.peaceful and S.peaceful(a.identity.uid)))) then continue end
            local u,b,q
            if s and s.bind and not s.roster[h] then
                u,b,q=pos(h)
                if not q or s.bind(h,id,u,b,q) then continue end
            end
            local cop=call("PED::_IS_PED_A_COP","h->b",h)
            if seenOfficer(h,id,cop==true) or (not cop and a and a.post=="Police officer") then continue end
            -- Keep officer memory and compound registration even on cooldown.
            -- Direct hits, seat intercepts and strict disengagement stay live.
            local escortsOnly=(n==0 and not battle) or (coordinated and s.roster[h])
            if escortsOnly and not needed(h,true) then continue end
            if (s and s.roster[h] and s.roster[h].owner==C.player)
                or (not ownActor and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false)
                or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or (cop~=false and (cop~=true or not awake))
                or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false
                or (not cop and call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)==0x4FC29B0A) then continue end
            local v,other=victim(h,cop)
            if escortsOnly and not needed(h,v) then continue end
            if not q then u,b,q=pos(h) if not q then continue end end
            local name,persistent,_,label=nativeName(h,id)
            if name or persistent then continue end
            if cop then
                -- A pursuit, an aimed weapon or a dismount is not a shot.
                -- Only escorts may intervene, and only while under attack.
                if v and (v==rt.me or v==rt.car or v==body or v==peer) then respond(h,v,u,b,q,true,id,true) end
                continue
            end
            local owner=if a and w.families[a.owner] then a.owner else label
            local rival=owner and owner~=C.player and w.families[owner] and S.relation(w,C.player,owner)<0
            if not peaceful and not other then
                for _,r in ipairs(guards) do
                    local m=r.intercept
                    if m and m.h==h and m.model==id and call("PED::_IS_PED_INTIMIDATED","h->b",h)~=true then
                        m.checked=turn
                        if not v and not r.ride then respond(h,nil,u,b,q,true,id,false,r) end
                    end
                end
            end
            if battle and not s.roster[h] then
                -- A streamed guard may still have the old uniform. Only
                -- explicit aggression can implicate an unassigned entrant.
                local c=s.center
                if v and rival and not peaceful and not (rt.outside and rt.outside[h])
                    and (u-c.x)^2+(b-c.y)^2<=62^2 and math.abs(q-c.z)<=12 and count<6 then
                    local r=previous and previous[h]
                    if not r or r.owner~=owner or r.model~=id then r={h=h,owner=owner,model=id} end
                    r.untilTime=w.t+.45 r.victim=v
                    s.intruders[h]=r
                    count+=1
                elseif not v then
                    if h==shot and rival and not peaceful and body then
                        -- Preserve the companion's response to the player's
                        -- shot without pulling the whole post into that fight.
                        respond(h,nil,u,b,q,true,id)
                    end
                    continue
                end
            end
            if v then respond(h,v,u,b,q,false,id) continue end
            if peaceful then continue end
            if rival then
                if h==shot then respond(h,nil,u,b,q,false,id) else table.insert(rivals,{h,u,b,q}) end
            end
        end
        for _,o in ipairs(rivals) do respond(o[1],nil,o[2],o[3],o[4]) end
        for _,r in ipairs(guards) do
            if r.h~=body and r.h~=peer then continue end
            if r.intercept and r.intercept.checked~=turn then r.intercept=nil end
            if r.coverTurn~=turn and (r.passengerTarget or r.strictFight) and liveCrew(r) then standDown(r) end
        end
    end
    -- Use the same affiliation as the overhead label, including Independent.
    -- Resolve posts first. A shared GTA security group is never a rival by
    -- itself. Only defenders who actually see this entrant react.
    function P.defend(s,h,engage)
        -- A rotating probe can arrive between two crowd samples.
        if h then s.watchVisitor=h end
        P.protect(s,engage,s.watchVisitor)
        if s.owner==C.player then return end
        if not h or h==rt.me or managed(h) or not exists(h) then return end
        local id=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
        local a=affiliation(h,id)
        if id=="" or (a and (a.nativeName or a.owner==s.owner or not w.families[a.owner])) then return end
        local x,y,z=pos(h)
        local c=s.center
        if not z or (x-c.x)^2+(y-c.y)^2+(z-c.z)^2>40^2 then return end
        if s.bind and s.bind(h,id,x,y,z) then return end
        if dead(h)~=false or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false
            or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::_IS_PED_A_COP","h->b",h)~=false
            or call("PED::IS_PED_HUMAN","h->b",h)~=true or call("PED::IS_PED_INCAPACITATED","h->b",h)~=false then return end
        -- GTA sometimes identifies a faction on an otherwise generic model.
        local name,persistent,_,label=nativeName(h,id)
        local owner=if a then a.owner else label
        if name or persistent or not owner or owner==s.owner or not w.families[owner] or S.relation(w,s.owner,owner)>=0 then return end
        for _,r in ipairs(rt.actors) do
            if r.owner~=s.owner or r.down or r.intruder or w.t<(r.nextTask or 0) or not exists(r.h) then continue end
            if r.resident and not r.staff and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",r.h)~=false then continue end
            if s.owner~=C.player and call("PED::IS_PED_IN_COMBAT","h,h->b",r.h,rt.me) then continue end
            local u,v,q=pos(r.h)
            if q and (u-x)^2+(v-y)^2+(q-z)^2<=24^2 and call("PED::IS_PED_INCAPACITATED","h->b",r.h)==false
                and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",r.h,h,true,false)==true then
                r.intruder=h
            end
        end
    end
    local function check(h,held,direct)
        if w.features and not S.enabled(w,"ambient") then return end
        -- sampleTarget has just checked existence, ownership and player damage.
        if not direct and (not h or h==rt.me or managed(h) or not exists(h)) then return end
        if not call("ENTITY::IS_ENTITY_A_PED","h->b",h) or call("PED::IS_PED_A_PLAYER","h->b",h) then return end
        local human=call("PED::IS_PED_HUMAN","h->b",h)
        if type(human)~="boolean" then return end
        local hurt=direct or hit(h,rt.me) or hit(h,rt.car)
        local a=transient[h]
        -- A damage flag can stay true for minutes. Check every new hit at
        -- render rate, but poll social signals once per world step.
        local social=human and (not direct or not a or a.aimAt~=w.t)
        local hello=not hurt and human and (call("PED::_GET_IS_PED_SAYING_HELLO_TO_PED","h,h->b",h,rt.me)
            or call("PED::_GET_IS_PED_SAYING_HELLO_TO_PED","h,h->b",rt.me,h))
        local fought=social and (hit(rt.me,h) or call("PED::IS_PED_IN_COMBAT","h,h->b",h,rt.me)==true)
        if fought then suspect=h end
        local insult=social and negative(h)
        local hostile=fought or insult
        local met=hello or hostile
        if not a then
            for _,v in pairs(pending) do if v.h==h then return end end
        end
        if not a and not hurt and not met and not held then return end
        local id=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
        if id=="" then return end
        local s=rt.scene
        if s and s.bind and (human or Species[id]=="Dog") then
            local resident=s.bind(h,id,pos(h))
            if human and resident then
                P.site(s,resident,dead(h),hurt)
                return
            end
        end
        if a and id~=a.model then transient[h]=nil a=nil end
        local killed=dead(h)
        if not a then
            if not hurt and not met and (not held or killed~=false or
                call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,h,true,false)~=true) then return end
            local spec=affiliation(h,id)
            local owner=if not human then "Animal" elseif spec then spec.owner else "Civilian"
            a=encounter(h,owner,id)
            if not human and killed==false and held and rt.localNews and
                call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,h,true,false)==true then
                rt.localNews.sighting(id,pos(h))
            end
            -- Keep civilian filtering and behavior. Resolve the job once, even with labels off.
            if a.owner=="Civilian" and call("PED::_IS_PED_A_COP","h->b",h)==true then
                a.post="Police officer"
            end
        elseif a.nameAt and w.t>=a.nameAt then
            local name=nativeName(h,id)
            if name then
                a.identity.name=name a.nativeName=true a.nameAt=nil
                if a.lastState then record(a.identity,a.owner,a.post or (if a.owner=="Civilian" then "Local" else "Member"),0,a.lastState) end
            else a.nameAt=w.t+5 end
        end
        if s and (not s.battle or s.owner==C.player) and w.families[a.owner] and a.owner~=s.owner then s.visitor=h end
        a.t=w.t
        if direct then a.aimAt=w.t end
        local health,source=reports.observe(h,a,killed,hurt)
        if human and killed==false then
            if social then verbal(a,0,insult) end
            resentment(a,0,hurt,health,source)
        end
        if human and not killed and (hurt or held or a.observation) then react(h,a) end
        if human and hurt and killed==false and not a.injured then
            a.injured=w.t watch(a)
        elseif fought and not killed and not a.fought then
            a.fought=true
            memory.fight(a.identity,0)
        end
        if killed and a.injured then
            pending[a.identity.uid]=nil
            S.forgetLocal(w,a.identity.uid)
            if a.branch then S.replace(w,a.branch,a.identity.uid) end
            a.injured=nil
        end
        local status=if killed then "Dead" elseif hurt or a.injured then "Wounded" elseif a.owner=="Civilian" and hostile then "Seen" elseif met then "Met" else a.lastState or "Seen"
        if status~=a.lastState and a.lastState~="Dead" then
            a.lastState=status
            if a.owner=="Civilian" and not a.post and Ambient[id] then
                if status=="Met" then metLook(a.identity.uid,id,h)
                elseif status=="Dead" and #faces>0 then metLook(a.identity.uid) end
            end
            if status=="Met" or status=="Seen" then rememberPose(h,a) end
            record(a.identity,a.owner,if not human then "Wildlife" elseif a.crewSite then a.post elseif a.owner=="Civilian" then a.post or "Local" else "Member",a.crewSite or 0,status,h)
            if killed and a.crewSite and a.crewSite>0 and w.bases[a.crewSite].owner==C.player then
                S.successor(w,a.crewSite,a.identity.uid)
            end
        end
    end
    -- Only the game's explicit defeat source can earn a win. Never substitute
    -- the nearest ped, last damage source or the officer who owns the site.
    function P.defeat(me)
        local h=call("PED::GET_PED_SOURCE_OF_DEATH","h->h",me)
        if h==me or not exists(h) or dead(h)~=false or call("ENTITY::IS_ENTITY_A_PED","h->b",h)~=true
            or call("PED::IS_PED_HUMAN","h->b",h)~=true or call("PED::_IS_PED_A_COP","h->b",h)==true
            or call("PED::IS_PED_A_PLAYER","h->b",h)==true then return end
        local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
        if model=="" then return end
        local s=rt.scene
        local a=s and s.roster[h]
        if s and s.hold and s.hold[h] then return end
        local scene=a and s.i
        if a and not a.identity then P.site(s,a,false,false) end
        if not a and rt.visit then
            for _,row in ipairs(rt.visit.actors) do if row.h==h then a=row break end end
        end
        if not a and rt.enc then
            a=if rt.enc.h==h then rt.enc elseif rt.enc.peer==h then rt.enc.contact else nil
        end
        local job=if a and not scene then w.event else nil
        if boarding(h) then return end
        a=a or escort(h) or passenger(h) or transient[h]
        if not a then
            local spec=rt.outside and rt.outside[h]
            if not spec or spec.model~=model then spec=modelRole[model] end
            if not spec or spec.owner==C.player or P.namedResident(h) then return end
            a=encounter(h,spec.owner,model)
        end
        local owner=a.owner
        if owner==C.player or not w.families[owner] or a.lastState=="Dead"
            or (a.model and norm(a.model)~=model) then return end
        local i=scene or (job and job.site) or a.branch
        if not i or w.bases[i].owner~=owner then i=S.home(w,owner,rt.x,rt.y) end
        if not i then return end
        local b=w.bases[i]
        local p=a.identity or fresh(h,owner)
        if p.fallen then return end
        local role=if p.uid==b.head.uid then S.rank(w,i) else "Member"
        pending[p.uid]=nil
        record(p,owner,role,i,"Met")
        return S.victory(w,i,p,model,scene)
    end
    -- Follow the active target on game ticks between the regular world scans.
    -- A brief loss of focus during the hit must not discard the subject.
    local aimed,untilTime
    function P.sampleTarget()
        reactions.poll()
        buffer.fill(target,0,0)
        if call("PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT","i32,buf->b",0,target) then
            aimed=buffer.readstring(target,0,16) untilTime=w.t+.25
        elseif aimed and w.t>untilTime then aimed=nil end
        local h=aimed or locked or rt.focus
        local valid=h and h~=rt.me and exists(h)
        local mine=valid and hit(h,rt.me)
        if rt.guard or (rt.scene and rt.scene.owner==C.player) then
            local firing=call("PED::IS_PED_SHOOTING","h->b",rt.me)==true
            local chosen=if firing then call("PED::GET_CURRENT_TARGET_FOR_PED","h->h",rt.me) else nil
            if not chosen or chosen==zero then chosen=aimed end
            if (chosen==h and valid and (firing or mine)) or
                (firing and chosen and chosen~=h and chosen~=rt.me and exists(chosen)) then
                shot=chosen shotUntil=w.t+1.5
            end
        end
        if not mine then return end
        if not managed(h) then
            local a=transient[h]
            -- Recheck identity and death. Wildlife may still need a late hit.
            if a and not rt.scene and a.lastState=="Dead" and not a.nameAt
                and a.observation and a.observation.final and dead(h)==true
                and norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))==a.model then a.t=w.t return end
            check(h,false,true)
            return
        end
        local function observeTarget(a)
            if not a or not a.identity or a.down then return end
            if a.model and norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))~=norm(a.model) then return end
            local killed=dead(h)
            reports.observe(h,a,killed,true)
            if killed==false then react(h,a) end
        end
        local body=escort(h)
        if body then observeTarget(body) return end
        if rt.scene and rt.scene.hold and rt.scene.hold[h] then observeTarget(rt.scene.hold[h]) return end
        for _,a in ipairs(rt.actors) do if a.h==h then observeTarget(a) return end end
        if rt.visit then for _,a in ipairs(rt.visit.actors) do if a.h==h then observeTarget(a) return end end end
        if rt.enc then observeTarget(if rt.enc.h==h then rt.enc else rt.enc.contact) end
    end
    -- Optional diagnostics distinguish a directed negative response from
    -- ambient fear. Only sample the current interaction, never a town scan.
    local lastSignal
    local function traceInteraction(h)
        if not h or not exists(h) then lastSignal=nil return end
        local speech=call("AUDIO::_GET_PLAYING_SPEECH_CONTEXT","h->u32",rt.me)
        if type(speech)~="number" then return end
        local bad=negative(h)
        if speech==0 and not bad then lastSignal=nil return end
        local msg=string.format("Interaction / line %08X / negative %s / greeting %s / threat %s",
            speech,tostring(bad),tostring(call("PED::_GET_IS_PED_SAYING_HELLO_TO_PED","h,h->b",h,rt.me)==true),
            tostring(call("PED::IS_PED_RESPONDING_TO_THREAT","h->b",h)==true))
        if msg~=lastSignal then journal.log(msg) lastSignal=msg end
    end
    function P.scan(optical)
        buffer.fill(target,0,0)
        local active=call("PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY","i32,buf,b,b->b",0,target,false,false)
        -- Native targeting can give us one extra candidate beyond the local
        -- population index. A lens sighting never starts a conversation.
        P.opticalTarget=if optical then (if active then buffer.readstring(target,0,16) else aimed) else nil
        local h=if active and not optical then buffer.readstring(target,0,16) else nil
        if locked~=h then since=w.t locked=h exchange=nil end
        if locked then
            tracked=locked
            expires=w.t+2
        elseif w.t>expires then tracked=nil end
        if w.t<nextTime then return end
        nextTime=w.t+.25
        sampleWarning(locked)
        for _,guard in ipairs(rt.guards or {rt.guard}) do
            if not guard.identity or not liveCrew(guard) then continue end
            local foe=guard.guardFight
            if foe and willing(guard) then
                local x,y,z=pos(guard.h)
                if not exists(foe) or dead(foe)~=false or guard.needsAid
                    or (guard.fightModel and norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",foe))~=guard.fightModel)
                    or (z and (rt.x-x)^2+(rt.y-y)^2+(rt.z-z)^2>55^2)
                    or (w.t>=(guard.nextTask or 0) and not attacking(guard.h,foe)) then follow(guard) end
            end
            local hurt=hit(guard.h,rt.me) or hit(guard.h,rt.car)
            if hurt or tracked==guard.h then
                verbal(guard,0,negative(guard.h))
                resentment(guard,0,hurt)
            end
        end
        if w.options.diagnostics then traceInteraction(tracked) end
        check(tracked,locked~=nil and w.t-since>=.5)
        h=closest(rt.x,rt.y,rt.z,10)
        if h~=tracked then check(h,false) end
        P.outcomes()
        if w.t>=clean then
            clean=w.t+3
            departures()
            for h in pairs(identified) do if not exists(h) then identified[h]=nil end end
            local n=0
            for key,a in pairs(transient) do
                if a.crewSite==0 and present(key,a) then continue end
                if (w.t-a.t>90 and not identified[key]) or n>=64 or not exists(key) then transient[key]=nil identified[key]=nil else n+=1 end
            end
        end
    end
    function P.validTalk(t)
        if t.chat then return chat.valid(t) end
        local h=t.h
        if transient[h]==t.actor then t.actor.t=w.t end
        if not exists(h) or dead(h)~=false or t.actor.down or not t.actor.identity or t.actor.identity.uid~=t.uid
            or norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))~=t.model then return false end
        local canTalk,down=reports.canTalk(h,t.actor)
        if not canTalk then return false end
        t.down=down
        local x,y,z=pos(h)
        local u,v,q=pos(rt.me)
        return z and q and (x-u)^2+(y-v)^2+(z-q)^2<=3.5^2
            and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,h,true,false)==true
    end
    -- Keep the labels, chance calculations and input actions in the same order.
    local questions={
        {"What is your crew planning?",topic="orders"},
        {"Locate an officer",topic="locate"},
        {"Press for an answer",press=true},
        {"Which site is short-handed?",topic="successor"},
        {"Leave",leave=true},
    }
    local mercy=table.clone(questions)
    table.insert(mercy,#mercy,{"Spare the target   /   Truce, $0 payment",mercy=true})
    local function eligible(t)
        local s=rt.scene
        return t.down==true and s and s.i==t.site and s.owner==t.owner and s.roster[t.h]==t.actor
            and t.actor.role=="head" and not t.actor.street and w.bases[s.i].head.uid==t.uid
            and w.job and w.job.site==s.i and S.canSpare and S.canSpare(w,t.uid)
    end
    function P.canSpare(t)
        return P.validTalk(t) and eligible(t)
    end
    function P.spared(t)
        local a=t.actor
        -- The release replaces this one injury's escape credit. The hit flag
        -- may stay latched for several seconds. A fresh hit can still break peace.
        pending[t.uid]=nil
        a.watched=t.uid a.spared=true
        a.hitActive=hit(a.h,rt.me) or hit(a.h,rt.car)
        a.hitHP=call("ENTITY::GET_ENTITY_HEALTH","h->i32",a.h)
        a.hitCount=a.observation and a.observation.count
        a.hitAt=nil
        if not a.identity.look then a.identity.look=t.model end
    end
    local approaches={{"Demand a straight answer"},{"Offer a way out"},{"Say someone already talked"},{"Back to questions"}}
    local function fear(t)
        local p=t.actor.identity
        local history=journal:detail(t.uid) or {}
        local r=reactions.sample(t.h,t.actor,t.model)
        local base=reactions.minimum(p,history.personal)
        t.fear=math.clamp(base+(r.extra or 0)+(t.actor.pressure or 0),1,100)
        t.cue=r.cue
        t.trust,t.loyalty=S.attitude(p,t.role)
        local read=S.rivalRead(p.uid)
        if read then t.trust+=read.trust end
        local cooperation=t.trust+(t.actor.cooperation or 0)
        t.cooperation=cooperation
        t.resolve=math.clamp(t.fear+cooperation,1,100)
        for i,item in ipairs(questions) do
            if not item.topic then continue end
            local row=t.chances[i] or {}
            t.chances[i]=row
            local odds,why,value=S.questionChance(w,p,t.owner,t.role,item.topic,t.resolve,history,t.loss)
            if item.topic=="locate" then
                local i=S.findLead(w,t.owner,p.uid,t.loss)
                t.lookup=if why=="told" then "Officer location" elseif i then "Where is "..w.bases[i].head.name.."?" else "Locate an officer"
            end
            row.odds,row.reason=odds,why
            row.seconds=if why=="wait" then value else nil
            row.required=if (why=="fear" or why=="repeatAsk") and value<=100 then value else nil
        end
        t.press=t.actor.pressed==true
    end
    function P.refresh(t)
        if t.chat then return end
        reactions.poll()
        local rows=if eligible(t) then mercy else questions
        if rows~=t.items then
            if t.items[t.row].leave or t.items[t.row].mercy then t.row=#rows end
            t.items=rows
        end
        if t.updated~=w.t then fear(t) t.updated=w.t end
    end
    -- GTA may give an object (for example, a pickup) interaction priority.
    -- Prefer the selected eligible person, then the closest visible rival.
    -- Previewing the hint must never allocate a new campaign identity.
    -- Aim, a pickup and nearest-ped queries can alternate between two people.
    -- Keep each short posture hold independent without creating a journal row.
    local unseen={}
    local function evidence(h,model)
        local n,oldest,at=0,nil,math.huge
        for handle,row in pairs(unseen) do
            if w.t-row.sampled>.8 then unseen[handle]=nil
            else
                n+=1
                if row.sampled<at then oldest,at=handle,row.sampled end
            end
        end
        local row=unseen[h]
        if not row or row.model~=model then
            if not row and n>=8 then unseen[oldest]=nil end
            row={h=h,model=model}
            unseen[h]=row
        end
        row.sampled=w.t
        return row
    end
    local function candidate(retry)
        buffer.fill(target,0,0)
        local chosen=call("PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY","i32,buf,b,b->b",0,target,false,false) and buffer.readstring(target,0,16)
        local aim=call("PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT","i32,buf->b",0,target) and buffer.readstring(target,0,16)
        local u,v,q=pos(rt.me)
        if not q then return end
        local picked=chosen or aim
        if retry and picked and picked~=retry.h and picked~=retry.pick and exists(picked)
            and call("ENTITY::IS_ENTITY_A_PED","h->b",picked)==true then return end
        local found,best,reason,priority=nil,math.huge,nil,math.huge
        local checked,waiting={}
        local function consider(h,a)
            if not h or h==rt.me or checked[h] or (retry and retry.h~=h) or (best<0 and h~=chosen) then return end
            checked[h]=true
            if a and (not a.identity or a.owner==C.player or not w.families[a.owner]) then return end
            if not exists(h) then return end
            local x,y,z=pos(h)
            if not z then return end
            local d=(x-u)^2+(y-v)^2+(z-q)^2
            local score=if h==chosen then -2 elseif h==aim then -1 else d
            if score>=best or (d>7^2 and score>=0) or call("ENTITY::IS_ENTITY_A_PED","h->b",h)~=true then return end
            local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
            if model=="" or (a and a.model and norm(a.model)~=model) then return end
            if retry and (model~=retry.model or (retry.uid and (not a or a.identity.uid~=retry.uid))
                or (x-retry.x)^2+(y-retry.y)^2+(z-retry.z)^2>.55^2) then return end
            local spec=a or modelRole[model]
            if not spec or spec.owner==C.player or not w.families[spec.owner] then return end
            local function reject(msg)
                if score<priority then reason=msg priority=score end
            end
            if d>3.5^2 then return reject("Move within 3.5 m of the rival.") end
            local gone=dead(h)
            if gone then return reject("This rival is dead.") end
            if gone~=false or (a and a.down) then return reject("This rival is unavailable.") end
            -- A pickup can hold the interaction lock over a scripted resident.
            -- Track their posture without writing a person to the journal.
            local sample=a or evidence(h,model)
            local ready,down,prompt=reports.canTalk(h,sample,hit(h,rt.me) or hit(h,rt.car))
            if not ready and not prompt then return reject("This rival is alive but not down.") end
            if call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,h,true,false)~=true then
                return reject("Get a clear view of the downed rival.")
            end
            if not ready then
                if not waiting or score<waiting.score then
                    waiting={h=h,model=model,uid=a and a.identity.uid,x=x,y=y,z=z,score=score,prompt=prompt,pick=picked}
                end
                return
            end
            found={h=h,actor=a,model=model,owner=spec.owner,down=down,sample=sample}
            best=score
        end
        for _,a in ipairs(rt.actors) do consider(a.h,a) end
        local boss=passenger()
        if boss then consider(boss.h,boss) end
        if rt.visit then for _,a in ipairs(rt.visit.actors) do consider(a.h,a) end end
        if rt.enc then
            consider(rt.enc.h,rt.enc)
            if rt.enc.contact then consider(rt.enc.peer,rt.enc.contact) end
        end
        for h,a in pairs(transient) do if not managed(h) then consider(h,a) end end
        local function nearby(h)
            if h and not managed(h) then consider(h,transient[h]) end
        end
        if retry then nearby(retry.h)
        else
            nearby(chosen)
            nearby(aim)
            local nearest
            if best>=0 then nearest=closest(u,v,q,3.5) nearby(nearest) end
            if not found then
                nearest=closest(u,v,q,3.5,true) or nearest
                nearby(nearest)
            end
            -- A corpse or bystander can win both closest-ped queries.
            if not found and rt.candidates and (picked or nearest) then
                for _,h in ipairs(rt.candidates(u,v,q,3.5) or {}) do nearby(h) end
            end
        end
        return found,if waiting then waiting.prompt else reason,waiting
    end
    local hintAt,hint=0,false
    function P.hint()
        if w.t>=hintAt then
            local found,_,pending=candidate()
            if found then reactions.sample(found.h,found.actor,found.model) end
            hint=if found then "Question" elseif not pending then chat.near() else nil
            hintAt=w.t+.2
        end
        return hint
    end
    -- Prefer a question the witness can actually answer. On a quieter day
    -- aim at a reachable threshold. Never preselect a truce or a departure.
    local function nextTopic(t)
        local closest,need
        for i,item in ipairs(t.items) do
            local ch=item.topic and t.chances[i]
            if ch and ch.odds>0 then t.row=i return end
            if ch and ch.required and (not need or ch.required<need) then
                closest,need=i,ch.required
            end
        end
        if closest then t.row=closest end
    end
    function P.question(retry)
        local found,reason,waiting=candidate(retry)
        if not found and not retry and not waiting then
            local t=chat.begin()
            if t then
                if not journal.index[t.uid] then record(t.actor.identity,t.owner,t.rank,t.site,"Met") end
                return t
            end
        end
        if not found then return nil,reason or "No downed rival nearby.",waiting end
        local h,model,source=found.h,found.model,found.actor
        if not source then
            source=encounter(h,found.owner,model)
            local s=found.sample
            source.rest=s.rest
            source.checkHandle=h
            if found.down then
                source.postureAt,source.prone,source.proneAt=s.postureAt,s.prone,s.proneAt
                source.proneX,source.proneY,source.proneZ=s.proneX,s.proneY,s.proneZ
            end
            unseen[h]=nil
        end
        source.h=h
        local person=source.identity
        local owner=source.owner
        local i,role=0,"Member"
        for k,b in ipairs(w.bases) do
            if b.head.uid==person.uid then i=k role="Officer" break end
        end
        if i==0 and rt.scene and rt.scene.roster[h] then i=rt.scene.i end
        local t={h=h,actor=source,uid=person.uid,model=model,owner=owner,role=role,site=if source.street then 0 else i,
            items=questions,approaches=approaches,chances={},down=found.down,
            name=S.displayName(person),group=C.groups[owner].label,row=1,trait=person.trait,
            rank=if role=="Officer" then S.rank(w,i) else role}
        reports.observe(h,source,false,hit(h,rt.me),found.down)
        if not journal.index[t.uid] then record(person,owner,t.rank,i,"Wounded") end
        t.loss=Extended.bonds.recall(w,t.uid)
        P.refresh(t)
        nextTopic(t)
        t.prompt=reactions.line(if t.fear>=55 then "greeting" else "guarded",owner)
        local remembered=memory.tactic(person)
        if type(remembered)=="number" and remembered<=3 and approaches[remembered] and not source.pressed then
            t.remembered=remembered
            t.prompt=if remembered==1 then "Same routine as last time? I remember how that went."
                elseif remembered==2 then "I told you what I knew last time. What changed?"
                else "You already tried that on me. Ask me straight."
            -- Repetition is shown in the risk column, leaving the tactic readable.
        end
        local read=S.rivalRead(t.uid)
        if read then
            t.motive=read.tag
            t.prompt=if read.tag=="Betrayed" then "You promised me a way out last time."
                elseif read.tag=="Revenge" then "Leave my friend's name out of this."
                elseif read.tag=="Survived a hit" then "Same client as last time?"
                elseif read.tag=="Defector" then "I don't work for you anymore."
                elseif read.tag=="Overconfident" then "Look at us. Other way around this time."
                elseif read.tag=="Wary" then "You keep leaving me alive. Why?"
                elseif read.tag=="Spared" then "You could've collected on me. I remember."
                else t.prompt
        end
        t.prompt=Extended.bonds.greeting(t.loss,S.peaceful(t.uid)) or t.prompt
        return t
    end
    function P.reply(t,gamepad)
        if t.chat then return chat.reply(t) end
        local a=t.actor
        local item=t.items[t.row]
        if item.press then
            if t.sub then
                if not a.pressed and t.sub<=3 then memory.tactic(a.identity,t.sub) end
                local before=t.resolve
                local back=t.sub==4
                reactions.press(t)
                if not back then
                    fear(t)
                    if not (t.pointer and t.pointer.free) then nextTopic(t) end
                    local d=t.resolve-before
                    t.result="Willingness   "..before.." > "..t.resolve.."   ("..(if d>0 then "+" else "")..d..")"
                    t.revealed=nil
                    return
                end
            elseif a.pressed then t.prompt=reactions.line("done") t.revealed=nil
            else
                t.sub=1
                t.preview={}
                for i=1,3 do
                    local kind,n=reactions.terms(t,i)
                    t.preview[i]=if kind=="repeat" then "Recognized   -8 willingness" elseif kind=="bluff" then n.."% bluff risk"
                        elseif kind=="fear" then "+"..n.." fear" else "+"..n.." cooperation"
                end
            end
        elseif item.topic then
            t.result=nil
            local row=t.chances[t.row]
            if row and (row.reason=="fear" or row.reason=="repeatAsk") then
                t.revealed=nil
                t.prompt=if not row.required then "I'm done talking about that."
                    elseif t.press then "You've got my answer. Ask me something else."
                    else "You're going to have to give me a reason."
                return
            end
            local r=journal:detail(t.uid,true)
            if not t.asked then
                t.asked=true
                memory.question(a.identity,t.site)
            end
            local site,body,key=S.question(w,a.identity,a.owner,t.role,item.topic,t.resolve,r,t.loss)
            Extended.life.intel(w,a.identity,site,body,key)
            t.prompt=if site or key=="memorial" then body elseif key and key~="noVacancy" and key~="noLead" then reactions.line(key,a.owner) else body
            if key=="memorial" then t.revealed="Funeral marked on map"
            elseif site then
                t.revealed=if item.topic=="locate" then "Officer marked on map"
                    elseif item.topic=="orders" then "Raid marked on map  /  "..(if gamepad then "Menu" else w.options and w.options.menuKey or "F3").." > Map  /  "..C.sites[site].label
                    else "Vacancy marked on map"
            else t.revealed=nil end
            fear(t)
            return site
        end
        fear(t)
    end
    -- GTA VI eAcquaintanceType is directional. Zero means no relationship.
    local relations={[0]="No relation","Respects you","Likes you","Ignores you","Dislikes you","Hates you"}
    function P.disposition(h,uid,rival)
        local bond=memory.status(uid)
        -- A personal truce survives a faction battle. During the attack,
        -- report the opposing duty instead of marking an enemy as friendly.
        local s=rt.scene
        local a=s and s.roster and s.roster[h]
        if bond and a and a.identity and a.identity.uid==uid and a.owner~=C.player and not a.down
            and ((s.battle==C.player and a.owner==s.owner and a.role~="raider")
                or (s.owner==C.player and s.battle==a.owner and a.role=="raider")
                or call("PED::IS_PED_IN_COMBAT","h,h->b",h,rt.me)==true) then return "Hostile" end
        if bond then return bond end
        if rival then return "Rival" end
        local native=relations[call("PED::GET_RELATIONSHIP_BETWEEN_PEDS","h,h->u32",h,rt.me)]
        if native=="Hates you" then return native end
        return S.hostile(uid) or native
    end
    local function matches(a,h)
        local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
        if model=="" then return false end
        if a.model and norm(a.model)~=model then transient[h]=nil return false end
        a.model=a.model or model
        return call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",rt.me,h,true,false)==true
    end
    -- Limit recognition by apparent size. A narrower camera view also works
    -- through optics without a list of equipment or special camera modes.
    local faceRange2=C.nameRanges[1]^2
    -- A deliberate look counts as Seen. Keep the real identity if a crew,
    -- mission or ambient observer already knows this person. Never force a
    -- greeting, hostility, recruitment eligibility or questioning from a sighting.
    -- Interaction targets and spatial queries include scenery and vehicles.
    -- Ped-specific natives alone can return convincing answers for either.
    function P.subject(h)
        return h~=rt.me and exists(h) and call("ENTITY::IS_ENTITY_A_PED","h->b",h)==true
            and call("ENTITY::IS_ENTITY_A_VEHICLE","h->b",h)==false
            and call("ENTITY::IS_ENTITY_AN_OBJECT","h->b",h)==false
            and call("PED::IS_PED_A_PLAYER","h->b",h)==false
            and call("PED::IS_PED_HUMAN","h->b",h)==true
    end
    function P.sight(h,x,y,z)
        if boarding(h) or not P.subject(h) then return end
        local model=norm(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
        if model=="" then return end
        local a,site=nil,0
        local boss=passenger(h)
        if boss then a=boss site=boss.branch end
        a=escort(h) or a
        if not a and rt.scene then
            local s=rt.scene
            a=s.roster[h] or (s.hold and s.hold[h]) or (s.bind and s.bind(h,model,x,y,z))
            if a then
                site=s.i
                if not a.identity and a.staff then P.site(s,a,false,false) end
            end
        end
        if not a and rt.visit then for _,p in ipairs(rt.visit.actors) do if p.h==h then a=p break end end end
        if not a and rt.enc then
            if rt.enc.h==h then a=rt.enc elseif rt.enc.peer==h then a=rt.enc.contact end
        end
        if not a then
            for _,p in ipairs(rt.actors) do if p.h==h then a=p break end end
        end
        if not a then
            if w.features and not S.enabled(w,"ambient") then return end
            a=transient[h]
            if not a or a.model~=model then
                local spec=affiliation(h,model)
                a=encounter(h,if spec then spec.owner else "Civilian",model)
                if a.owner=="Civilian" and call("PED::_IS_PED_A_COP","h->b",h)==true then a.post="Police officer" end
            end
            a.t=w.t
        end
        if not a.identity or a.down or a.lastState=="Dead" or (a.model and norm(a.model)~=model) then return end
        local person=a.identity
        local key=person.uid
        if identified[h]==key and w.t<(a.nextSight or 0) then return end
        local prior=journal:lookup(key)
        if prior and prior.status=="Dead" then return end
        local role=a.post or (if a==escort(h) then "Bodyguard" elseif a.owner=="Civilian" then "Local" else "Member")
        if rt.officer and rt.officer.h==h and rt.officer.i>0 then site=rt.officer.i role=S.rank(w,site) end
        if site==0 and a.crewSite then site=a.crewSite end
        if prior then
            prior.t=math.floor(w.t) prior.reunion=true
            if a.station and a.staff then prior.owner=a.owner end
            if prior.status=="Seen" and site~=0 then prior.site=site prior.role=role end
            journal:record(prior)
        else
            record(person,a.owner,role,site,"Seen",h)
        end
        if transient[h]==a then a.lastState=a.lastState or "Seen" end
        identified[h]=key
        a.nextSight=w.t+60
        if rt.localNews then
            local place=if site>0 and C.sites[site] and S.mapKnown and S.mapKnown(w,site) then C.sites[site].label else nil
            rt.localNews.spotted(h,key,x,y,z,place)
        end
        rt.dirtyAt=math.min(rt.dirtyAt,w.t+1)
    end
    function P.lens(optical,retained,reach)
        observing=optical
        if optical then faceRange2=(reach or 150)^2 return end
        if retained then faceRange2=w.options.nameRange^2 return end
        local fov=call("CAMERA::GET_FINAL_RENDERED_CAM_FOV","->f32")
        if type(fov)~="number" or not (fov>=1 and fov<180) then
            fov=call("CAMERA::GET_GAMEPLAY_CAM_FOV","->f32")
        end
        local zoom=if type(fov)=="number" and fov>=1 and fov<45
            then math.min(8,math.tan(math.rad(22.5))/math.tan(math.rad(fov/2))) else 1
        faceRange2=(w.options.nameRange*zoom)^2
    end
    function P.closeEnough(x,y,z,h)
        local range2=if h and identified[h] and not observing then w.options.nameRange^2 else faceRange2
        return z and (x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2<=range2
    end
    -- Never substitute a nearby pedestrian or retain the last lock after release.
    function P.contact()
        local h=locked
        if not h or h==rt.me then return end
        local a=if not w.features or S.enabled(w,"ambient") then transient[h] else nil
        a=passenger(h) or a
        if rt.scene and rt.scene.hold then a=rt.scene.hold[h] or a end
        a=escort(h) or a
        for _,p in ipairs(rt.actors) do if p.h==h then a=p break end end
        if rt.visit then for _,p in ipairs(rt.visit.actors) do if p.h==h then a=p break end end end
        if rt.enc then
            if rt.enc.h==h then a=rt.enc elseif rt.enc.peer==h then a=rt.enc.contact end
        end
        if not a or not a.identity or a.owner=="Animal" or a.down or a.lastState=="Dead"
            or not exists(h) or not P.closeEnough(pos(h)) or dead(h)~=false or not matches(a,h) then return end
        local name=S.displayName(a.identity)
        if a.post=="Police officer" then name="Officer "..name end
        return {h=h,uid=a.identity.uid,name=name,owner=a.owner,disposition=P.disposition(h,a.identity.uid,a.identity.tier)}
    end
    -- The slow scan resolves identity and sight lines. Only reproject its small visible set per tick.
    -- The generic projection helper allocates two buffers per nameplate
    -- per frame. Keep one pair per People instance for this synchronous call.
    local sx,sy=buffer.create(8),buffer.create(8)
    function P.project(_,t,fresh)
        local h=t.h
        if not fresh then
            if not exists(h) then t.x=nil return end
            -- A hidden label still checks for re-entry on every frame.
            -- Never gate a target's identification on visibility hints.
            if t.offscreen and not t.job and call("ENTITY::IS_ENTITY_ON_SCREEN","h->b",h)==false then return end
        end
        local x,y,z=t.wx,t.wy,t.wz
        local animal=t.owner=="Animal" or t.dog
        if not fresh then x,y,z=pos(h) end
        if not P.closeEnough(x,y,z,h) then t.x=nil return end
        if animal then z+=.7 else
            local a,b,c=call("PED::GET_PED_BONE_COORDS","h,i32,v3->v3",h,0x34C53E77,0,0,0)
            if type(a)=="number" and type(b)=="number" and type(c)=="number"
                and (a-x)^2+(b-y)^2+(c-z)^2<4 and a*a+b*b+c*c>.0001 and math.abs(c-z)>.01 then
                x,y,z=a,b,c+.23
            else z+=1.12 end
        end
        buffer.fill(sx,0,0) buffer.fill(sy,0,0)
        local on=call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD","v3,buf,buf->b",x,y,z,sx,sy)
        t.offscreen=on==false
        if on~=true then t.x,t.y=nil,nil return end
        t.x,t.y=buffer.readf32(sx,0),buffer.readf32(sy,0)
        if observing and t.x and t.y and ((t.x-.5)/.36)^2+((t.y-.5)/.395)^2>1 then t.x=nil end
    end
    function P.focusContact()
        if locked and not transient[locked] then check(locked,true) end
    end
    function P.tags(leader,gangOnly,retained)
        local tags,seen={},{}
        if leader then
            seen[leader.h]=true seen[leader.uid]=true
            table.insert(tags,leader)
        end
        local function add(h,a)
            if a.awaiting and a.identity and identified[h]~=a.identity.uid and h~=locked then return end
            if a.huntLead then return end
            local exterior=rt.outside and rt.outside[h]
            if exterior and a==transient[h] and not a.nativeName and a.model==exterior.model then
                a.owner=exterior.owner
                a.post="Member"
            end
            if (retained or observing) and (not a.identity or identified[h]~=a.identity.uid) then return end
            if (observing or retained) and not P.subject(h) then
                if not keepReserve(h,transient[h]) then transient[h]=nil end
                identified[h]=nil
                return
            end
            local dog=rt.scene and rt.scene.dogs and rt.scene.dogs[h]
            if dog and dog.model~=a.model then dog=nil end
            if gangOnly and not dog and not C.groups[a.owner] then return end
            if not a.identity or a.down or a.lastState=="Dead" or not h or h==rt.me or seen[h]
                or seen[a.identity.uid] or (not observing and w.t<(a.tagAfter or 0)) then return end
            seen[h]=true
            if not (observing or retained) and not exists(h) then
                if not keepReserve(h,transient[h]) then transient[h]=nil end
                return
            end
            local x,y,z=pos(h)
            if not P.closeEnough(x,y,z,h) then
                if not z or (x-rt.x)^2+(y-rt.y)^2+(z-rt.z)^2>130^2 then a.tagAfter=w.t+.5 end
                return
            end
            if (observing and call("ENTITY::IS_ENTITY_ON_SCREEN","h->b",h)~=true) or dead(h)~=false or not matches(a,h) then return end
            local uid=a.identity.uid
            seen[uid]=true
            if transient[h]==a then a.t=w.t end
            local group=C.groups[a.owner]
            local info=if group then group.label.." / "..(a.post or "Member") elseif a.owner=="Animal" then "Wildlife" else a.post or "Civilian"
            if dog and C.groups[dog.owner] then info=C.groups[dog.owner].label.." / Guard dog" end
            if dog and dog.purchased then
                table.insert(tags,{h=h,uid=uid,wx=x,wy=y,wz=z,name=dog.identity.name,owner=dog.owner,info=info,dog=true})
                return
            end
            local note=journal:detail(uid)
            local state=P.injury(uid)
            if a.needsAid and a==escort(h) then info..=if a.usedAid then " / Down" else " / Needs aid"
            elseif state then info..=" / "..state
            elseif note and note.outcome=="Incapacitated" then info..=" / Incapacitated"
            elseif note and note.personal then info..=" / Remembers you"
            elseif a.lastState=="Wounded" then info..=" / Wounded"
            elseif a.lastState=="Met" and not group then info..=" / Met" end
            table.insert(tags,{h=h,uid=uid,wx=x,wy=y,wz=z,name=S.displayName(a.identity),owner=if dog then dog.owner else a.owner,dog=dog~=nil,
                info=info,disposition=if a.owner~="Animal" then P.disposition(h,uid,a.identity.tier) else nil})
        end
        for _,guard in ipairs(rt.guards or {rt.guard}) do add(guard.h,guard) end
        local pet=rt.scene and rt.scene.kennel and rt.scene.kennel.pet
        if pet then add(pet.h,pet) end
        local boss=passenger()
        if boss then add(boss.h,boss) end
        for _,a in ipairs(rt.actors) do add(a.h,a) end
        if rt.scene and rt.scene.hold then
            for h,a in pairs(rt.scene.hold) do add(h,a) end
        end
        if rt.visit then for _,a in ipairs(rt.visit.actors) do add(a.h,a) end end
        if rt.enc then
            add(rt.enc.h,rt.enc)
            if rt.enc.contact then add(rt.enc.peer,rt.enc.contact) end
        end
        if not w.features or S.enabled(w,"ambient") then
            for h,a in pairs(transient) do if not managed(h) then add(h,a) end end
        end
        table.sort(tags,function(a,b)
            if a==leader or b==leader then return a==leader and b~=leader end
            return a.uid<b.uid
        end)
        return if #tags>0 then tags else nil
    end
    function P.clear()
        reactions.clear()
        table.clear(identified) observing=false P.opticalTarget=nil
        unseen={}
        -- Same-campaign stops return borrowed guards just before clear().
        -- Retain only exact, still-rostered reserves. A campaign switch
        -- constructs a new People instance with its own empty cache.
        for h,a in pairs(transient) do
            if not keepReserve(h,a) then transient[h]=nil end
        end
        table.clear(pending)
        protectAt=0 suspect=nil shot=nil table.clear(playerWatch) table.clear(carWatch)
        table.clear(law) table.clear(slots) lawAt=0
        tracked=nil locked=nil aimed=nil hintAt=0 hint=false exchange=nil
    end
    return P
end
return people
