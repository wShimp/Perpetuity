-- Perpetuity Extended RC20 by Bessv2, MIT (runs.luau and runfield.luau).
-- Adapted to compound IDs, numbered POIs, real site guards, the slot ledger
-- and the two Crew layouts. Campaign data never contains streamed handles.
local kinds={"weed","pills","goods"}
local names={weed="Weed",pills="Pills",goods="Contraband"}
local units={weed="bags",pills="boxes",goods="crates"}
local worth={weed=.95,pills=1.12,goods=1}
local function distance(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
local function near(a,b,r) return distance(a,b)<=r and math.abs(a.z-b.z)<=14 end
local function valid(v,hi) return type(v)=="number" and v>=0 and v<=hi end
local function clock(s) return string.format("%d:%02d",math.floor(s/60),math.floor(s%60)) end
local function loadName(a) return a.n.." "..units[a.kind].." / "..names[a.kind] end
local function product(s)
    local n=s.label
    if n:find("Weed") then return "weed" end
    if n:find("Trap House") or n:find("Lab") or n:find("Meth") then return "pills" end
    for _,word in ipairs({"Shipping","Fishing","Boatworks","Boathouse","Carrier Warehouse","June Warehouse","Cigar"}) do
        if n:find(word) then return "goods" end
    end
end
return function(C,S,cfg,venues)
    local R={}
    local makes,holds,index,poi={},{},{},{}
    for i,s in ipairs(C.sites) do
        if s.retired or not s.compound then continue end
        index[s.compound]=i
        makes[i]=product(s)
        if s.label:find("Storage") or s.label:find("Stash House") or s.label:find("Safehouse") then holds[i]=true end
    end
    for _,p in ipairs(venues or {}) do if p.poi then poi[p.poi]=p end end
    local function enabled(w) return S.enabled(w,"runs") and S.enabled(w,"income") end
    local function name(p) return if S.displayName then S.displayName(p) else p.name end
    local checked
    local function validLoad(a)
        return type(a)=="table" and table.find(kinds,a.kind) and valid(a.n,20) and a.n>=1
            and a.n%1==0 and valid(a.pay,2000) and a.pay%1==0 and a.pay>0
            and index[a.source] and makes[index[a.source]]==a.kind and poi[a.to]
    end
    local function state(w)
        local r=w.runs
        if r and r==checked then return r end
        if type(r)~="table" then r={} w.runs=r end
        if type(r.stock)~="table" then r.stock={} end
        for _,k in ipairs(kinds) do
            if not valid(r.stock[k],60) then r.stock[k]=0 end
        end
        if not valid(r.heat,100) then r.heat=0 end
        if not valid(r.seed,2147483646) or r.seed<1 then r.seed=(w.rng or 1)%2147483646+1 end
        if not valid(r.nextTip,3600) then r.nextTip=1200 end
        if not valid(r.refresh,1500) then r.refresh=1500 end
        if not valid(r.round,10000000) then r.round=0 end
        if not valid(r.done,10000000) then r.done=0 end
        if not valid(r.earned,1e12) then r.earned=0 end
        if type(r.last)~="string" then r.last=nil end
        local t=r.tip
        if t and not (type(t)=="table" and C.groups[t.owner] and t.owner~=C.player and makes[index[t.source]]
            and valid(t.left,900) and valid(t.n,20) and t.n>=1 and t.n%1==0) then r.tip=nil end
        local c=r.courier
        if c and not (validLoad(c) and valid(c.left,3600) and valid(c.uid,1e12)
            and type(c.lost)=="boolean" and type(c.name)=="string") then r.courier=nil end
        local a=r.active
        if a and not (validLoad(a) and (a.stage=="collect" or a.stage=="deliver"
            and type(a.x)=="number" and type(a.y)=="number" and type(a.z)=="number"
            and math.abs(a.x)<20000 and math.abs(a.y)<20000 and math.abs(a.z)<2000
            or a.stage=="take" and t and r.tip and t.source==a.source)) then r.active=nil end
        if not valid(r.sold,60) or not poi[r.buyer] then r.sold=nil r.buyer=nil end
        checked=r
        return r
    end
    local function roll(r,n)
        r.seed=(r.seed*48271)%2147483647
        return r.seed%n+1
    end
    local function works(w,i,owner)
        local b=w.bases[i]
        return b and b.owner==owner and owner~="Vacant" and not b.vacantUntil and not b.tasks
    end
    local function supply(w,kind)
        local source,n,storage=nil,0,0
        for i,s in ipairs(C.sites) do
            if not works(w,i,C.player) then continue end
            if makes[i]==kind then source=source or s n+=1 end
            if holds[i] then storage+=10 end
        end
        return source,n,if n>0 then math.min(60,10+n*10+storage) else 0
    end
    local function sourceOK(w,a)
        if a.stage=="deliver" then return true end
        local i=index[a.source]
        if a.stage=="collect" then return works(w,i,C.player) end
        local t=w.runs.tip
        return t and t.left>0 and works(w,i,t.owner) and S.mapKnown(w,i)
    end
    local function busy(w,uid)
        local c=w.runs and state(w).courier
        return c~=nil and c.uid==uid
    end
    R.busy=busy
    local function idle(w)
        for _,p in ipairs(w.crew or {}) do
            if not p.fallen and not busy(w,p.uid) and not (S.guard and S.guard.active(p.uid)==p.uid)
                and not (S.stillHere and S.stillHere(p.uid)) then return p end
        end
    end
    local function ground(w,p)
        local owner,best=nil,1500
        for i,s in ipairs(C.sites) do
            if s.retired then continue end
            local d=distance(s,p)
            if d<best then owner,best=w.bases[i].owner,d end
        end
        return if owner~=C.player and owner~="Vacant" then owner else nil
    end
    -- Rotate buyer candidates on an independent cycle, never consuming campaign
    -- RNG by opening a menu. Keep one short, medium and long option if available.
    local buyers={}
    local function destinations(w,r,site)
        local avoid=w.job and w.job.hunt and w.job.hunt.label
        local cached=buyers[site.compound]
        if cached and cached.round==r.round and cached.avoid==avoid then return cached.rows end
        local bands={{},{},{}}
        for _,p in ipairs(venues) do
            if not p.poi or p.label==avoid or p.label==site.label then continue end
            local d=distance(p,site)
            if d>=600 then
                table.insert(bands[if d<2500 then 1 elseif d<5000 then 2 else 3],{p=p,d=d})
            end
        end
        local rows={}
        for _,list in ipairs(bands) do
            table.sort(list,function(a,b) return a.d<b.d end)
        end
        local function pick(n)
            local list=bands[n]
            if #list==0 then return end
            local i=(site.compound+r.round)%math.min(8,#list)+1
            table.insert(rows,table.remove(list,i).p)
        end
        pick(1) pick(2) pick(3)
        for _,n in ipairs({2,1,3}) do while #rows<3 and #bands[n]>0 do pick(n) end end
        table.sort(rows,function(a,b) return distance(site,a)<distance(site,b) end)
        buyers[site.compound]={round=r.round,avoid=avoid,rows=rows}
        return rows
    end
    local function quote(w,r,site,kind,n,buyer)
        local list=destinations(w,r,site)
        local p=list[buyer] or list[1]
        if not p then return end
        local km=distance(site,p)/1000
        local owner=ground(w,p)
        local odds=math.clamp(math.floor(6+2.5*math.min(km,8)+(if owner=="Independent" then 14 elseif owner then 30 else 0)+r.heat*.35),5,85)
        local each=(34+9*math.min(km,5.5))*worth[kind]*(if owner and owner~="Independent" then 1.2 elseif owner then 1.1 else 1)
        local demand=if r.buyer==p.poi then 1-math.min(.6,(r.sold or 0)*.025) else 1
        local pay=math.floor(math.clamp(each,35,100)*demand*n/10+.5)*10
        return {source=site.compound,kind=kind,n=n,to=p.poi,pay=pay,odds=math.clamp(math.floor(odds*.45),4,45),
            seconds=math.floor(240+60*math.min(km,40)),km=km,market=#list}
    end
    -- Commit the cargo movement and any resulting earnings together. Do not
    -- send an additional bank request. Both payment modes use the existing ledger.
    local function commit(w,save,change)
        local r=state(w)
        local before=table.clone(r)
        before.stock=table.clone(r.stock)
        local pending=w.pending
        change(r)
        local ok,stored=pcall(save)
        if ok and stored==true then return true end
        w.runs,checked,w.pending=before,before,pending
        return false,"Save failed. No change made."
    end
    local function announce(w,title,msg)
        if S.say then S.say(w,title,msg) end
    end
    local function settle(w,save,field,lost)
        local r=state(w)
        local a=r[field]
        if not a or (field=="active" and a.stage~="deliver") then return end
        local detail=(a.name and a.name.." / " or "")..names[a.kind].." / "..poi[a.to].label
        local note=if lost then detail.." / "..lost else detail.." / +$"..a.pay
        local ok,msg=commit(w,save,function(data)
            data[field]=nil
            data.last=note
            data.heat=math.min(100,data.heat+(if lost then 5 else 8+a.n*.5))
            if not lost then
                data.sold=math.min(60,(if data.buyer==a.to then data.sold or 0 else 0)+a.n)
                data.buyer=a.to
                data.done+=1 data.earned+=a.pay w.pending+=a.pay
            end
        end)
        if ok then announce(w,if lost then "Run lost" else "Delivered",note) end
        return ok,msg
    end
    local function available(w,r,kind)
        local site,_,cap=supply(w,kind)
        local n=math.min(20,math.floor(r.stock[kind]))
        return site,n,cap
    end
    local function rival(w,r)
        local t=r.tip
        if t and t.left>0 then
            local i=index[t.source]
            if works(w,i,t.owner) and S.mapKnown(w,i) then return C.sites[i],makes[i] end
        end
    end
    local function productAt(w,r,t)
        local k=t.product
        if not k then
            for i,kind in ipairs(kinds) do
                local site,n=available(w,r,kind)
                if site and (not k or n>0) then k=i end
                if n>0 and site then break end
            end
        end
        return k or 1
    end
    local function terms(w,r,t)
        local k=productAt(w,r,t)
        local kind=kinds[k]
        local from,n,cap=available(w,r,kind)
        local a=from and quote(w,r,from,kind,n,t.buyer or 1)
        return k,kind,from,n,cap,a
    end
    function R.destination(w,rt)
        if not w.runs or not enabled(w) then return end
        local a=state(w).active
        if not a or not sourceOK(w,a) then return end
        if a.stage=="deliver" and rt and rt.runRecovery then return rt.runRecovery,"Recover" end
        local p=if a.stage=="deliver" then poi[a.to] else C.sites[index[a.source]]
        return p,if a.stage=="deliver" then "Deliver" elseif a.stage=="take" then "Intercept" else "Collect"
    end
    local function dispatch(w,rt,save,a,crew)
        local r=state(w)
        local p=if crew then idle(w) else nil
        if crew then
            if r.courier then return false,"A delivery is still out." end
            if not p then return false,"Hire a free reserve in Crew." end
            a.uid=p.uid a.name=name(p)
            a.pay=math.floor(a.pay*.5/10+.5)*10 a.left=a.seconds
        else a.stage=a.stage or "collect" end
        local ok,why=commit(w,save,function(data)
            if crew then
                data.stock[a.kind]-=a.n
                a.lost=roll(data,100)<=a.odds
                data.courier=a
            else data.active=a end
        end)
        if not ok then return false,why end
        if crew then return true,a.name.." left for "..poi[a.to].label.."." end
        rt.runGPS=true
        return true,if a.stage=="take" then "Intercept the shipment at the marked site." else "Stop at the marked site to load the vehicle."
    end
    function R.choose(w,t,rt,k,save)
        if not enabled(w) then return false,"Enable Operations, income and Drug runs in Gameplay." end
        local r=state(w)
        if r.active then
            if k==1 then rt.runGPS=true t.dump=nil return true,"Delivery icon selected. Existing waypoints stay in place." end
            if k~=2 then return false end
            if r.active.stage=="deliver" and not t.dump then
                t.dump=true
                return false,"The load will be lost. Select again to confirm."
            end
            t.dump=nil
            local ok,why=commit(w,save,function(data) data.active=nil end)
            if ok then R.detach(rt) return true,"Run canceled." end
            return false,why
        end
        local slot,kind,site,n,cap,a=terms(w,r,t)
        if k==1 then t.product=slot%3+1 t.buyer=1 return true end
        if k==2 and a then t.buyer=(t.buyer or 1)%a.market+1 return true end
        if k==5 then
            local p,key=rival(w,r)
            if not p then return false,"No active shipment at a known operation." end
            local steal=quote(w,r,p,key,r.tip.n,1)
            if not steal then return false,"No buyer available." end
            steal.stage="take"
            return dispatch(w,rt,save,steal,false)
        end
        if not site then return false,"Take a site producing "..names[kind]:lower().." first." end
        if not a or n<1 then return false,"No stock ready to load yet." end
        if k==3 or k==4 then return dispatch(w,rt,save,a,k==4) end
        return false
    end
    function R.panel(w,t,rt)
        local rows={}
        local function item(label,value,hint)
            table.insert(rows,{label=label,value=value,hint=hint})
        end
        if not enabled(w) then
            item("Drug runs","Paused","Enable Operations, Operation income and Drug runs in Gameplay. Stock, cargo and delivery times are held.")
            return {rows=rows,summary="On hold",note="Current loads are safe."}
        end
        local r=state(w)
        local a=r.active
        local heat=if r.heat>=65 then "high" elseif r.heat>=30 then "medium" else "low"
        local summary="Heat "..heat.."    /    "..r.done.." delivered    /    $"..r.earned.." earned"
        local note=r.last or "A reserve can run one extra load while you drive."
        if r.courier then
            local c=r.courier
            note=c.name.."  /  "..poi[c.to].label.."  /  "..clock(c.left).." left"
        end
        if a then
            local point,stage=R.destination(w,rt)
            local help=if a.stage=="take" then "Clear the posted defenders, then walk up on foot. Get the load to the buyer by car."
                elseif a.stage=="deliver" then "Stop in the loaded vehicle at the buyer. Lose any wanted level first."
                else "Drive to the site and stop for two seconds without a wanted level."
            item("GPS",if point then stage.." / "..point.label else "Site no longer available",rt.runHint or help)
            item(if a.stage=="deliver" then "Abandon load" else "Cancel run",
                if a.stage=="deliver" then "Lose this cargo" else "No charge","Canceling after pickup loses the cargo.")
            summary=loadName(a).."    /    $"..a.pay.." at "..poi[a.to].label
            if a.stage=="take" and r.tip then summary..="    /    "..clock(r.tip.left) end
            return {rows=rows,summary=summary,note=note,help=help}
        end
        local _,kind,from,n,cap,b=terms(w,r,t)
        local producer=if kind=="weed" then "Weed grows" elseif kind=="pills" then "Labs and trap houses" else "Shipping, fishing and warehouses"
        local detail=if from then from.label.."   /   Loads hold up to 20 "..units[kind].."." else producer.." supply "..names[kind]:lower().."."
        item("Product",names[kind].."   "..math.floor(r.stock[kind]).." / "..cap,detail.." Select to change product.")
        item("Buyer",if b then poi[b.to].label.."   "..string.format("%.1f km",b.km) else "No source",
            if b and r.buyer==b.to then "Demand here is down after your last sale. Select a new buyer or let demand recover."
            else "Select to cycle buyers. Longer trips into rival ground pay more. Heat raises the chance of losing a crew load.")
        item("Drive myself",if b then n.." "..units[kind].."   /   $"..b.pay else "No stock",
            "Load at your site. Stop at the buyer without a wanted level. Losing your car or going down costs the load.")
        local p=idle(w)
        item("Send crew",if r.courier then "Courier out" elseif not p then "No free reserve"
            elseif b then "$"..(math.floor(b.pay*.5/10+.5)*10).."   /   "..b.odds.."% loss   /   "..clock(b.seconds) else "No stock",
            if r.courier then "Your courier returns automatically. Only one can be out at a time."
            elseif p then name(p).." takes half the pay. Only cargo is at risk."
            else "Hire a free recruit or dismiss your bodyguard first.")
        local steal,key=rival(w,r)
        item("Intercept",if steal then steal.label.."   /   "..clock(r.tip.left) else "No shipment",
            if steal then C.groups[r.tip.owner].label.." have "..r.tip.n.." "..units[key]..". Clear the site and collect on foot."
            else "Discover rival producers for a chance to intercept their next shipment.")
        return {rows=rows,summary=summary,note=note,help=detail}
    end
    local function rivalTip(w,r)
        local sites={}
        for i,s in ipairs(C.sites) do
            if not makes[i] or not S.mapKnown(w,i) then continue end
            local b=w.bases[i]
            if b.owner~=C.player and works(w,i,b.owner) and not b.head.due and not (w.claim and w.claim.site==i)
                and not (w.war and w.war.site==i) then table.insert(sites,i) end
        end
        r.nextTip=1200
        if #sites==0 then return end
        local i=sites[roll(r,#sites)]
        local s,b=C.sites[i],w.bases[i]
        r.tip={source=s.compound,owner=b.owner,n=8+roll(r,8),left=900}
        announce(w,"Shipment",C.groups[b.owner].label.." / "..s.label..". Intercept in Crew > Runs within 15 minutes.")
    end
    -- Use confirmed defenders from the normal site simulation. A missed
    -- spawn, a disappearing handle or an unresolved wave is never a win.
    local function cleared(rt,a,owner)
        local s=rt.scene
        if not s or s.i~=index[a.source] or s.owner~=owner or s.battle or s.handoff or s.pendingPost or s.unseen then return false end
        if s.guest and s.guest:pending_count()>0 then return false end
        local present=false
        for _,p in ipairs(rt.actors or {}) do
            if p.owner~=owner or p.role=="raider" then continue end
            if p.unknown or p.unreadable or not p.killed or not p.identity then return false end
            present=true
        end
        return present
    end
    local function production(w,r,dt)
        for _,kind in ipairs(kinds) do
            local _,n,cap=supply(w,kind)
            if n==0 then
                if r.stock[kind]>=1 then announce(w,"Stock lost",names[kind].." went with your last producer.") end
                r.stock[kind]=0
            elseif r.stock[kind]<cap then
                r.stock[kind]=math.min(cap,r.stock[kind]+dt*n*4/600)
            end
        end
        r.heat=math.max(0,r.heat-dt/45)
        if r.sold then
            r.sold-=dt/60
            if r.sold<=0 then r.sold=nil r.buyer=nil end
        end
        r.refresh-=dt
        if r.refresh<=0 then r.round+=1 r.refresh=1500 end
        if r.tip then
            r.tip.left=math.max(0,r.tip.left-dt)
            if not rival(w,r) then r.tip=nil r.nextTip=1500+roll(r,900) end
        elseif not r.active then
            r.nextTip-=dt
            if r.nextTip<=0 then rivalTip(w,r) end
        end
    end
    function R.detach(rt)
        if rt then
            rt.runHold,rt.runHint,rt.runCar,rt.runModel,rt.runGPS,rt.runDrop=nil,nil,nil,nil,nil,nil
            rt.runRecovery,rt.runWarn,rt.production=nil,nil,nil
        end
    end
    function R.death(w,rt,save)
        if not w or not w.runs or not enabled(w) then return end
        local a=state(w).active
        if a and a.stage=="deliver" then
            local ok=settle(w,save,"active","You went down.")
            if ok then R.detach(rt) else rt.runDrop="You went down." end
        end
        rt.runHold=nil
    end
    local function field(w,r,rt,dt,call,save)
        local a=r.active
        local function wait(s)
            rt.runHold=nil
            if rt.runHint~=s then
                rt.runHint=s
                if s and (not rt.runWarn or w.t>=rt.runWarn) then
                    announce(w,"Drug run",s) rt.runWarn=w.t+12
                end
            end
        end
        if not sourceOK(w,a) then
            r.active=nil R.detach(rt)
            announce(w,"Run canceled","The pickup is no longer available.")
            return
        end
        local target=if a.stage=="deliver" then poi[a.to] else C.sites[index[a.source]]
        local close=near(rt,target,if a.stage=="collect" then 64 elseif a.stage=="take" then 38 else 44)
        if a.stage=="deliver" then
            -- In-session ownership always follows the car that took the
            -- load. Save just its last location for streaming and reload.
            local h=rt.runCar
            if h then
                local exists=call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
                if exists==nil then return wait(nil) end
                if not exists or (rt.runModel and call("ENTITY::GET_ENTITY_MODEL","h->u64",h)~=rt.runModel) then
                    rt.runCar=nil
                elseif call("ENTITY::IS_ENTITY_DEAD","h->b",h)==true then
                    rt.runDrop="The vehicle was destroyed."
                end
            end
            if rt.runDrop then
                if settle(w,save,"active",rt.runDrop) then R.detach(rt) end
                return
            end
            if rt.runCar and rt.runCar==rt.car then
                a.x,a.y,a.z=rt.x,rt.y,rt.z
            elseif rt.runCar then
                local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",rt.runCar,true)
                if x and y and z then a.x,a.y,a.z=x,y,z end
            end
            if (not rt.car or rt.car~=rt.runCar) and not near(rt,a,if rt.runCar then 12 else 60) then
                if not rt.runRecovery or distance(rt.runRecovery,a)>25 then
                    rt.runRecovery={x=a.x,y=a.y,z=a.z,label="Parked cargo"}
                end
                return wait("Return to your cargo. Park beside it to change vehicles.")
            end
            if rt.runRecovery then rt.runRecovery=nil rt.runGPS=true end
            if rt.car and rt.car~=rt.runCar then
                local speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",rt.car)
                if not speed or speed>1.5 or call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",rt.car,-1)~=rt.me then
                    return wait("Stop beside the cargo to transfer it.")
                end
                rt.runCar=rt.car rt.runModel=call("ENTITY::GET_ENTITY_MODEL","h->u64",rt.car)
            end
        end
        if not close then return wait(nil) end
        if a.stage=="take" then
            if not cleared(rt,a,r.tip.owner) then return wait("Clear the shipment guards before collecting on foot.") end
            if rt.car then return wait("Exit the vehicle to take the shipment.") end
        else
            if not rt.car or call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",rt.car,-1)~=rt.me then
                return wait("Stop here in the driver's seat.")
            end
            if call("ENTITY::IS_ENTITY_DEAD","h->b",rt.car)~=false then return wait(nil) end
            local speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",rt.car)
            if not speed or speed>1.5 then return wait("Stop for two seconds to transfer the load.") end
        end
        if call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",rt.me)~=0 then return wait("Lose the police before the handoff.") end
        if rt.calmAt and rt.calmAt>w.t or (rt.scene and rt.scene.battle) then return wait("Wait for the fighting to end.") end
        rt.runHold=(rt.runHold or 0)+math.min(dt,.25)
        if rt.runHold<2 then return end
        rt.runHold=nil
        if a.stage=="deliver" then
            if settle(w,save,"active") then R.detach(rt) end
            return
        end
        if a.stage=="collect" and r.stock[a.kind]<a.n then return wait("Stock changed. Cancel and select a new load.") end
        local ok=commit(w,save,function(data)
            data.active=table.clone(a)
            if a.stage=="collect" then data.stock[a.kind]-=a.n
            else data.tip=nil data.nextTip=1500+roll(data,900) end
            data.active.stage="deliver"
            data.active.x,data.active.y,data.active.z=rt.x,rt.y,rt.z
        end)
        if ok then
            rt.runCar,rt.runHint,rt.runGPS=rt.car,nil,true
            if rt.car then rt.runModel=call("ENTITY::GET_ENTITY_MODEL","h->u64",rt.car) end
            announce(w,"Loaded",loadName(a).." to "..poi[a.to].label..". Stop there for $"..a.pay..".")
        end
    end
    function R.tick(w,dt,rt,call,save,play)
        if not enabled(w) or not play or dt<=0 or rt.noSave then rt.runHold=nil return end
        local r=state(w)
        rt.production=(rt.production or 0)+dt
        if rt.production>=1 then production(w,r,rt.production) rt.production=0 end
        local c=r.courier
        if c then
            c.left=math.max(0,c.left-dt)
            if c.left<=0 then
                local p,i=S.crew.find(w,c.uid)
                local lost=if not p or i~=0 or p.fallen then "Courier unavailable."
                    elseif c.lost then "Cargo lost. Courier safe." else nil
                settle(w,save,"courier",lost)
                return
            end
        end
        if r.active then field(w,r,rt,dt,call,save) end
    end
    return R
end
