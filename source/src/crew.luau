-- One record per hire. Reserves live in w.crew, managers occupy the actual head post.
return function(C,S)
    local loadModule=require
    local upgrade=Upgrades or loadModule("./upgrades")
    local pocket=if Extended then Extended.circumstances else loadModule("./circumstances")
    local M={limit=12,upgrades=upgrade,capacity=upgrade.capacity}
    local duty=if Extended then Extended.duty else loadModule("./duty")
    local gear=if Extended then Extended.guardGear else loadModule("./guardgear")
    duty.install(M,S)
    gear(M,S,C)
    -- Payroll is for named hires only. A posted recruit still earns a wage.
    -- Local scripted guards and the automatic relief manager are not hires.
    local wage,signing=8,50
    local function cycleWage(w) return if w.options and w.options.sbWages then 0 else wage end
    local crew=C.player
    local function name(p)
        return if S.displayName then S.displayName(p) else p.name
    end
    local function manager(b)
        if b.owner==crew and b.head.originCrew and not b.head.fallen then return b.head end
        return nil
    end
    function M.find(w,id)
        for n,p in ipairs(w.crew or {}) do if p.uid==id then return p,0,n end end
        for i,b in ipairs(w.bases) do if b.head.uid==id and manager(b) then return b.head,i end end
        return nil
    end
    -- Never let an unavailable or untrusted model turn every recruit into
    -- the first man on the roster. The fallback is stable for this UID.
    -- A crew identity lives in the campaign as small selections. Only the
    -- active campaign's catalog gets display and spawn data, never vice versa.
    M.palette={
        {"Mint",0x5EF5C4},{"Coral",0xFF816B},{"Sky",0x6AC6FF},{"Violet",0xCA9DFF},
        {"Gold",0xFFD258},{"Rose",0xFF94C0},{"Lime",0xB0E65B},{"Pearl",0xECE4D0},
    }
    M.marks={
        {"Pennant",{"hexagon",0x7F,0x7E,0x7C,0x7E,0x7F,0x60,0x60,0x60}},
        {"Bolt",{"shield",0x0E,0x1C,0x38,0x7E,0x3C,0x18,0x30,0x20}},
        {"Anchor",{"circle",0x18,0x24,0x18,0x7E,0x18,0x99,0x7E,0x18}},
        {"Skull",{"rounded",0x3C,0x7E,0xFF,0x99,0x99,0xFF,0x5A,0x5A}},
        {"Eye",{"hexagon",0x00,0x3C,0x66,0x99,0x99,0x66,0x3C,0x00}},
        {"Star",{"circle",0x18,0x18,0x7E,0xFF,0x3C,0x3C,0x66,0x42}},
    }
    -- Alternative ambient models are from the same verified civilian
    -- catalog as the original crew. No story actors or mission characters.
    M.looks={
        {"Mixed"},
        {"Streetwear","0x2D0764B63AE0CB7E","0xDA38B803052ADE88"},
        {"Hip-hop","0xCB497456903293DE","0x09BA59DF13C72376"},
        {"Downtown","0xF469F100A0C99134","0x3BB7CAE8B80323BC"},
        {"Nightlife","0x5811C7659F82FBAB","0xD7BEF0BF9AEDC957"},
        {"Formal","0x37E46824DE0001A9","0x05FE32FB3876D61D"},
        {"Sportswear","0x8663B8E201A1154E","0x5398651FC7A6673A"},
    }
    M.styles={"Original"}
    for i=2,#M.looks do M.styles[i]=M.looks[i][1] end
    table.insert(M.styles,"Crew look")
    M.options={
        {key="crewColor",label="Color",items=M.palette},
        {key="crewMark",label="Emblem",items=M.marks},
        {key="crewLook",label="Crew look",items=M.looks},
        {key="crewDress",label="Recruits",items={{"Keep original looks"},{"Follow crew look"}}},
    }
    function M.rgb(hex)
        return {bit32.rshift(hex,16)/255,bit32.extract(hex,8,8)/255,bit32.band(hex,255)/255}
    end
    function M.identity(w)
        local g=C.groups[crew]
        g.hex=(M.palette[w.crewColor] or M.palette[1])[2]
        g.tint=M.rgb(g.hex)
        g.crest=(M.marks[w.crewMark] or M.marks[1])[2]
        g.uniform=if M.looks[w.crewLook] then w.crewLook else 1
        g.matchRecruits=w.crewDress==2
        local pair=M.looks[g.uniform]
        g.outfits=if g.uniform>1 then {pair[2],pair[3]} else nil
    end
    function M.uniform(owner,model)
        local g=C.groups[owner]
        if owner~=crew or not g.outfits then return model end
        return g.outfits[if C.womanModel(model) or model==g.outfits[2] then 2 else 1]
    end
    local function look(p)
        local g=C.groups[crew]
        if p.style==#M.styles or (not p.style and g.matchRecruits) then return g.uniform or 1 end
        return if M.looks[p.style] then p.style else 1
    end
    function M.model(p,ambient)
        local pool=if C.isWoman(p) then C.women[crew] else C.groups[crew].models
        local choice=look(p)
        if choice>1 then return M.looks[choice][if C.isWoman(p) then 3 else 2] end
        local id=type(p.guardModel)=="string" and p.guardModel:upper()
        if id and #id==18 and id:match("^0X%x+$") then
            local hash="0x"..id:sub(3)
            local gang=C.groups[p.originCrew]
            if C.womanModel(hash) or C.members[hash] or ambient[id] or table.find(pool,hash)
                or gang and gang.models and table.find(gang.models,hash) then return hash end
        end
        local n=if pool==C.women[crew] then #pool else #pool-#C.women[crew]
        return pool[1+p.uid%n]
    end
    function M.dress(p,h,model,call,ambient)
        if M.model(p,ambient):upper()~=model:upper() then return end
        local choice=look(p)
        local key=if choice==1 then "guardOutfit" elseif choice==2 then "streetOutfit" elseif choice==3 then "hipOutfit" else "outfit"..choice
        local preset=p[key]
        local function valid(n) return type(n)=="number" and n>0 and n<0xffffffff and n%1==0 end
        if key=="guardOutfit" then
            if not p.guardModel then p.guardModel=model:upper() end
            if type(p.guardModel)~="string" or p.guardModel:upper()~=model:upper() then return end
        end
        if valid(preset) then
            call("PED::_SET_PRESET_OUTFIT_FOR_PED","h,u32->b",h,preset)
        else
            -- Older saves and alternate looks have no captured preset yet.
            local n=call("PED::_GET_EQUIPPED_OUTFIT_FOR_PED","h->u32",h)
            if valid(n) then p[key]=n end
        end
    end
    -- Stock game item IDs. Purchases belong to one recruit and travel
    -- with their identity between reserves and assignment.
    M.arms={{label="Standard kit"},{label="Girardi AZ1200",hash=0x2E40179C,rounds=40,price=400},
        {label="Vom Feuer VF5",hash=0x9B877501,rounds=150,price=600},
        {label="Duke 556",hash=0x298D4E30,rounds=180,price=900}}
    function M.cost(p,index)
        local item=M.arms[index]
        if not item or not item.price or bit32.btest(p.arsenal or 0,2^index) then return 0 end
        return item.price
    end
    -- Quote exactly the current list of hires. A new recruit, a death or
    -- a changed balance invalidates a pending group purchase.
    function M.kitQuote(w,index)
        local rows=M.list(w)
        local price,buy=0,0
        local f=w.families[crew]
        local fields={index,f.funds}
        for _,row in ipairs(rows) do
            local p=row.person
            local n=M.cost(p,index)
            if n>0 then price+=n buy+=1 end
            table.insert(fields,p.uid)
            table.insert(fields,n)
        end
        local why=if upgrade.included(w,index) then "Already included. Select Crew issue."
            elseif #rows==0 then "Hire someone first."
            elseif S.guard and S.guard.active() then "Dismiss your bodyguard before changing all kits."
            elseif price>f.funds then "Not enough crew reserves." else nil
        return {rows=rows,price=price,buy=buy,key=table.concat(fields,","),why=why}
    end
    function M.kit(w,index,quote,save)
        local item=M.arms[index]
        if not item then return false,"Choose a kit." end
        local q=M.kitQuote(w,index)
        if q.why then return false,q.why end
        if q.key~=quote then return false,"Roster or reserves changed. Review the total again." end
        local f=w.families[crew]
        local funds,change,reason=f.funds,f.change,f.reason
        if q.price>0 then S.bank.post(f,-q.price,"Crew kits") end
        for _,row in ipairs(q.rows) do
            local p=row.person
            row.arm,row.bits=p.arm,p.arsenal
            p.arm=index
            if item.price then p.arsenal=bit32.bor(p.arsenal or 0,2^index) end
        end
        if not save or not save(true) then
            for _,row in ipairs(q.rows) do row.person.arm,row.person.arsenal=row.arm,row.bits end
            f.funds,f.change,f.reason=funds,change,reason
            return false,"Could not save. No kits changed."
        end
        return true,item.label.." ready for "..#q.rows.." hires."
    end
    function M.identityChoice(w,row,index,save)
        local option=M.options[row]
        if not option or not option.items[index] then return false,"Choose a setting." end
        local old=w[option.key]
        w[option.key]=if index==1 then nil else index
        if not save or not save(true) then
            w[option.key]=old
            return false,"Could not save. No change made."
        end
        M.identity(w)
        return true,option.label.." saved."
    end
    function M.equip(w,p,key,index,save)
        local current,site=M.find(w,p.uid)
        local item=if key=="style" then M.styles[index] elseif key=="arm" then M.arms[index] else nil
        if not item or current~=p or site~=0 or p.fallen or S.guard and S.guard.active(p.uid)==p.uid then
            return false,"Choose an off-duty reserve."
        end
        if key=="arm" and upgrade.included(w,index) then return false,"Already included. Select Crew issue." end
        local cost=if key=="arm" then M.cost(p,index) else 0
        local f=w.families[crew]
        if cost>f.funds then return false,"Not enough crew reserves." end
        local funds,change,reason,old,bits=f.funds,f.change,f.reason,p[key],p.arsenal
        if cost>0 then
            S.bank.post(f,-cost,item.label)
            p.arsenal=bit32.bor(bits or 0,2^index)
        end
        p[key]=index
        if not save or not save(true) then
            f.funds,f.change,f.reason,p[key],p.arsenal=funds,change,reason,old,bits
            return false,"Could not save. No change made."
        end
        return true,if key=="arm" then item.label.." ready for bodyguard duty." else item.." selected for the next call."
    end
    function M.list(w)
        local rows={}
        for _,p in ipairs(w.crew or {}) do table.insert(rows,{person=p,site=0}) end
        for i,b in ipairs(w.bases) do
            if manager(b) then table.insert(rows,{person=b.head,site=i}) end
        end
        table.sort(rows,function(a,b) return a.person.uid<b.person.uid end)
        return rows
    end

    local function busy(w,i)
        return (w.war and w.war.site==i) or (w.plan and w.plan.site==i) or (w.claim and w.claim.site==i)
    end
    local function present(id) return S.stillHere and S.stillHere(id) end
    local function candidate(w,r)
        if not r or not r.uid or r.uid<=0 or r.status=="Dead" or r.status=="Wounded" or r.waiting then
            return nil,"Unavailable."
        end
        local id,owner=r.uid,r.owner
        local civil=owner=="Civilian"
        local bond
        if civil then
            if r.role~="Local" or not r.name or r.name=="" or r.name=="Stranger" or r.name=="Club dancer" then
                return nil,"Only named locals can join."
            end
            if r.status~="Met" then return nil,"Meet this person first." end
            if S.hostile and S.hostile(id) then return nil,"They still hold a grudge." end
        else
            if owner==crew then
                return nil,if r.status=="Departed" then "Left your crew." else "Already in your crew."
            end
            if not w.families[owner] then return nil,"Unavailable." end
            bond=S.peaceful and S.peaceful(id)
            if not bond then return nil,"Make peace at a reunion first." end
        end
        if w.job and w.job.uid==id or w.event and (w.event.person==id or w.event.friend==id)
            or not civil and present(id) then return nil,"Wait until the encounter ends." end
        local count=0
        for _,p in ipairs(w.crew or {}) do
            if p.uid==id then return nil,"Already in your crew." end
            count+=1
        end
        local pool,slot
        for i,b in ipairs(w.bases) do
            if b.head.uid==id then return nil,"Already holds a senior post." end
            if manager(b) then count+=1 end
            for n,p in ipairs(b.vets or {}) do
                if p.uid~=id then continue end
                if b.owner~=owner or busy(w,i) or pool then return nil,"Still on duty." end
                pool,slot=b.vets,n
            end
        end
        if count>=M.capacity(w) then return nil,"Your crew is full." end
        for n,p in ipairs(w.displaced or {}) do
            if p.uid~=id then continue end
            if p.family~=owner or pool then return nil,"Still on duty." end
            pool,slot=w.displaced,n
        end
        if not civil and not pool then return nil,"No longer in touch." end
        local p=if pool then pool[slot] else S.identity(w,owner,id)
        if p.fallen or p.due then return nil,"Unavailable." end
        local eager=S.enabled and S.enabled(w,"income") and pocket.eager(w,id)
        return p,nil,pool,slot,if bond=="Ally" or eager then 2 else 1
    end
    -- Menu previews never alter the person, the source roster or the campaign RNG.
    function M.offer(w,r)
        local p,reason,_,_,trust=candidate(w,r)
        if not p then return nil,reason end
        local preview=table.clone(p)
        preview.originCrew=r.owner
        preview.trust=trust
        if r.owner=="Civilian" then preview.name=r.name end
        return preview
    end
    local function reserve(w,p,why)
        w.crew=w.crew or {}
        table.insert(w.crew,p)
        if S.onCrew then S.onCrew(p,0,why) end
    end
    local function say(w,text)
        S.say(w,"Crew",text)
        return true,text
    end
    function M.hire(w,r)
        local p,why,pool,n,trust=candidate(w,r)
        if not p then return false,why end
        if pool then
            table.remove(pool,n)
            if pool==w.displaced and #pool==0 then w.displaced=nil end
        else p.name=r.name end
        S.forgetLocal(w,p.uid)
        p.originCrew=r.owner
        p.trust=trust
        p.trustProgress=nil
        if p.look then p.guardModel=p.look end
        if S.hired then S.hired(p) elseif S.retireRival then S.retireRival(p) end
        p.family,p.origin,p.look,p.tier,p.grudge=nil,nil,nil,nil,0
        p.oldRank,p.rankAt=nil,nil
        reserve(w,p,"Joined")
        w.signingFees=(w.signingFees or 0)+signing
        return say(w,name(p).." joined. $"..signing.." from operation income, then $"..cycleWage(w).." per cycle.")
    end
    function M.release(w,id)
        if S.runs and S.runs.busy(w,id) then return false,"On a delivery. Wait for the courier to return." end
        local p,_,n=M.find(w,id)
        if not p then return false,"Select a recruit." end
        if not n then return false,"Recall this manager first." end
        if S.guard and S.guard.active(id)==id then return false,"Dismiss this bodyguard first." end
        if present(id) then return false,"Wait until the encounter ends." end
        p.guardReturn,p.guardStance=nil,nil
        table.remove(w.crew,n)
        if S.onCrew then S.onCrew(p,0,"Released") end
        return say(w,name(p).." left your crew.")
    end
    function M.protected(w,i)
        return w.hq==i and w.bases[i]~=nil and w.bases[i].owner==crew
    end
    function M.homeWait(w)
        if w.options and w.options.sbHome then return nil end
        local minutes=math.ceil(((w.homeMoveAt or 0)-w.world)/60)
        if minutes>0 then return string.format("%dh %02dm",math.floor(minutes/60),minutes%60) end
        return nil
    end
    function M.homeBlock(w,i)
        local b=w.bases[i]
        if not b or b.owner~=crew or C.sites[i].retired then return "Choose an owned site." end
        if w.hq==i then return "Already home." end
        if w.war and w.war.site==i then return "Raid in progress here." end
        if w.plan and w.plan.site==i then return "A raid is scheduled here." end
        if busy(w,i) or w.hq and busy(w,w.hq) then return "Wait for the handoff or raid to end." end
        local wait=M.homeWait(w)
        return if wait then "Home can move in "..wait.."." else nil
    end
    function M.home(w,i)
        local why=M.homeBlock(w,i)
        if why then return false,why end
        w.hq=i
        w.homeMoveAt=w.world+86400
        return say(w,C.sites[i].label.." is now home.")
    end

    local function locked(w,i)
        local b=w.bases[i]
        if not b or b.owner~=crew then return "Choose an owned site." end
        if busy(w,i) then return "Wait until the raid ends." end
        if present(b.head.uid) then return "Leave the site before changing managers." end
        return nil
    end
    -- Put the previous foreman back on duty if they still serve here.
    function M.relief(b)
        for n,p in ipairs(b.vets or {}) do if p.relief then return p,n end end
        return nil
    end
    local function relieve(w,i)
        local b=w.bases[i]
        local replacement,n=M.relief(b)
        if n then table.remove(b.vets,n) end
        S.city.track(w,i)
        b.head=replacement or S.newMember(w,crew)
        b.head.relief=nil
        S.city.track(w,i)
        if S.onPromotion then S.onPromotion(i,b.head,"Foreman") end
    end
    -- Resolve away from the scene. Reserve a place before removing anyone
    -- from a post so a full family cannot evict a veteran or lose the mover.
    function M.defect(w,r)
        local id=r.uid
        if S.runs and S.runs.busy(w,id) then return nil end
        if r.dead then return false end
        if present(id) then return nil end
        local p,from,n=M.find(w,id)
        local at=if from and from>0 then from else r.leaveSite
        if not C.sites[at] then at=w.hq or S.land(w,crew)[1] end
        if busy(w,at) then return nil end
        local base,site=w.bases[at],C.sites[at]
        if base and base.owner==crew then p=p or S.roster(w,at,id) end
        if p and p.fallen then return false end
        local prior=(p and p.originCrew) or r.priorCrew or (site and site.owner)
        local to,best,home
        for i,b in ipairs(w.bases) do
            if b.owner==crew or b.vacantUntil then continue end
            if S.roster(w,i,id) then return false end
            if b.head.due or b.tasks or busy(w,i) then continue end
            local q=C.sites[i]
            local d=if site then (site.x-q.x)^2+(site.y-q.y)^2 else i
            local original=b.owner==prior
            if not to or original and not home or original==home and d<best then
                to,best,home=i,d,original
            end
        end
        if not to then return nil end
        local target=w.bases[to]
        local full=target.vets and #target.vets>=8
        if full and w.displaced and #w.displaced>=18 then return nil end
        if not p then
            p=S.identity(w,crew,id,nil,nil,nil,r.name)
            p.trait=r.leaveTrait or p.trait
        elseif n then table.remove(w.crew,n)
        elseif base.head.uid==id then relieve(w,at)
        else S.replace(w,at,id) end
        if p.originCrew=="Civilian" then p.recruited=true end
        p.guardReturn,p.guardStance=nil,nil
        p.originCrew,p.trust,p.trustProgress,p.relief=nil,nil,nil,nil
        p.look,p.grudge,p.hurtAt=r.leaveModel or p.look,math.max(1,p.grudge),w.t
        if full then p=S.displace(w,at,p,target.owner) else S.contact(w,to,p) end
        S.say(w,"Crew",name(p).." defected to "..C.groups[target.owner].label..".")
        return p,to
    end
    -- Check the same live constraints before signing a new recruit for a post.
    function M.postBlock(w,id,from,i)
        if S.runs and S.runs.busy(w,id) then return "On a delivery. Wait for the courier to return." end
        if from==i then return "Already managing this site." end
        if S.guard and S.guard.active(id)==id then return "Dismiss this bodyguard first." end
        return locked(w,i) or (from>0 and locked(w,from))
            or (present(id) and "Let this person leave the scene first.")
    end
    function M.assign(w,id,i)
        local p,from,n=M.find(w,id)
        if not p then return false,"Select a recruit." end
        local why=M.postBlock(w,id,from,i)
        if why then return false,why end
        p.guardReturn,p.guardStance=nil,nil
        if from>0 then relieve(w,from) else table.remove(w.crew,n) end
        local b=w.bases[i]
        local prior=b.head
        S.city.track(w,i)
        b.head=p
        S.city.track(w,i)
        if prior.originCrew then
            if not prior.fallen then reserve(w,prior,"Reserve") end
        elseif not prior.due then
            for _,q in ipairs(b.vets or {}) do q.relief=nil end
            prior.relief=true
            S.contact(w,i,prior)
        end
        if S.onCrew then S.onCrew(p,i,"Manager") end
        return say(w,name(p).." now runs "..C.sites[i].label..".")
    end
    function M.recall(w,i)
        local why=locked(w,i)
        if why then return false,why end
        local p=manager(w.bases[i])
        if not p then return false,"No manager assigned." end
        relieve(w,i)
        reserve(w,p,"Reserve")
        return say(w,name(p).." returned to reserve.")
    end
    -- Called after the old roster is logged, just before the site changes owner.
    function M.lost(w,i)
        if w.hq==i then w.hq=nil w.homeMoveAt=nil end
        local p=manager(w.bases[i])
        if p then reserve(w,p,"Reserve") end
    end
    function M.dead(w,id)
        local p,_,n=M.find(w,id)
        if p then
            p.fallen=true
            p.guardReturn,p.guardStance=nil,nil
            if n then table.remove(w.crew,n) end
        end
    end

    -- Shared by the Crew preview and the one-time bodyguard spawn.
    function M.guardHealth(p)
        local base=if p.trait=="Loyal" then 3 else 2
        return base+(math.clamp(p.trust or 1,1,5)-1)*.25
    end
    function M.guardAim(p,w,normal)
        if not normal and w and w.options and w.options.sbAim then return 100 end
        local base=if p.trait=="Bold" then 100 else 60+7*(math.clamp(p.trust or 1,1,5)-1)
        return upgrade.aim(w,base)
    end
    -- Income per cycle and extra defense points in off-screen disputes only.
    function M.role(p)
        local level=(p.trust or 1)-1
        if p.trait=="Resourceful" then
            return p.trait,15+level,level
        elseif p.trait=="Cautious" or p.trait=="Loyal" then
            return p.trait,10+level,4+level
        end
        return p.trait,5+level,8+level
    end
    -- The foreman's actual contribution also includes experience and recent injuries.
    function M.personal(w,p,defending)
        if not p or p.due then return 0 end
        local n=math.min(4,p.wins or 0)
        if p.trait=="Bold" then n+=2 end
        if defending and p.trait=="Loyal" then n+=4 end
        if p.hurtAt and not p.lastWin and w.t-p.hurtAt<300 then n-=4 end
        return n
    end
    function M.multiplier(w) return if w.options and w.options.sbIncome then 2 else 1 end
    function M.output(w,i,p)
        local extra,points=0,0
        if p and p.originCrew and not p.fallen then
            local _,money,defense=M.role(p)
            extra,points=money,defense
        end
        return (C.sites[i].rate+extra)*M.multiplier(w),points+(if M.protected(w,i) then 4 else 0)
    end
    function M.rate(w,i)
        local rate=M.output(w,i,manager(w.bases[i]))
        return rate
    end
    -- Preview one full income cycle. Do not scan People or mutate a preview.
    function M.budget(w,preview)
        local idle=#(w.crew or {})+(if preview then 1 else 0)
        local count,gross=idle,0
        for i,b in ipairs(w.bases) do
            if b.owner~=crew or C.sites[i].retired then continue end
            if manager(b) then count+=1 end
            if not b.vacantUntil and not b.tasks then gross+=M.rate(w,i) end
        end
        local wages=count*cycleWage(w)
        local net=math.max(0,gross-wages)
        local fees=(w.signingFees or 0)+(if preview then signing else 0)
        return {gross=gross,count=count,reserves=idle,wages=wages,net=net,fees=fees,
            next=math.max(0,net-fees),wage=cycleWage(w),signing=signing}
    end
    -- Different sites pay at different offsets. Charge one roster per
    -- ten-minute campaign window, sharing the deduction across its receipts.
    -- Missed wages expire with the window. Only the one-time fee carries.
    -- This never touches a pending transaction, contract reward or bank account.
    function M.takeHome(w,gross,period,cycles,wages)
        if gross<=0 then return 0 end
        -- Each cycle in this run has identical receipts. Complete any open
        -- window first, then charge each new one independently. An unpaid
        -- portion may carry to another site in the same window only.
        local rate=gross/cycles
        local fresh=if w.wagePeriod then math.clamp(period-w.wagePeriod,0,cycles) else cycles
        local net=rate*(cycles-fresh)
        if fresh<cycles and period>=w.wagePeriod then
            local left=w.wageLeft or 0
            net-=math.min(rate,left)
            w.wageLeft=if left>rate then left-rate else nil
        end
        if fresh>0 then
            local cost=wages or M.budget(w).wages
            net+=math.max(0,rate-cost)*fresh
            w.wageLeft=if cost>rate then cost-rate else nil
            w.wagePeriod=period
        end
        local fees=w.signingFees or 0
        w.signingFees=if fees>net then fees-net else nil
        return math.max(0,net-fees),gross-net
    end
    function M.defense(w,i)
        local b=w.bases[i]
        if b.owner~=crew then return 0 end
        local _,points=M.output(w,i,manager(b))
        return points
    end
    function M.trustStep(w,i)
        return (if w.hq==i then 2 else 1)*(if w.options and w.options.sbTrust then 4 else 1)
    end
    function M.paid(w,i,elapsed)
        local p=manager(w.bases[i])
        if not p then return end
        local progress=(p.trustProgress or 0)+elapsed*M.trustStep(w,i)
        p.trust=math.min(5,p.trust+math.floor(progress/4))
        p.trustProgress=if p.trust<5 and progress%4>0 then progress%4 else nil
        if p.trust>=3 and not p.nickname and S.trusted then S.trusted(p) end
    end
    -- Record the actual due windows, not the frame that observed them.
    -- A site has at most five rates as its manager advances through Trust.
    function M.accrue(w,i,first,elapsed,changes)
        local p=manager(w.bases[i])
        local amount=0
        for phase=1,5 do
            local span=elapsed
            if phase<5 and p and p.trust<5 then
                local step=M.trustStep(w,i)
                span=math.clamp(math.ceil((4-(p.trustProgress or 0))/step),1,elapsed)
            end
            local rate=M.rate(w,i)
            changes[first]=(changes[first] or 0)+rate
            first+=span
            changes[first]=(changes[first] or 0)-rate
            amount+=rate*span
            M.paid(w,i,span)
            elapsed-=span
            if elapsed<=0 then break end
        end
        return amount
    end
    function M.settle(w,changes)
        local dates={}
        for period in pairs(changes) do table.insert(dates,period) end
        table.sort(dates)
        local rate,net,withheld=0,0,0
        local wages=M.budget(w).wages
        for k=1,#dates-1 do
            local date,after=dates[k],dates[k+1]
            rate+=changes[date]
            local cycles=after-date
            if rate>0 then
                local take,paid=M.takeHome(w,rate*cycles,after-1,cycles,wages)
                net+=take withheld+=paid
            end
        end
        if withheld>0 then pocket.payroll(w,M.list,withheld) end
        return net
    end
    return M
end
