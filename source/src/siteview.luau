-- Site presentation. Reads the active roster, never discovers or spawns peds.
local M={}
-- North up, one scale in meters. Center of the 1.0.2.1 XY clamp in VISE's
-- leonida_tour. The stencil and this fallback share one 304 x 380 frame.
local unit=.01925
function M.project(s)
    return 152+(s.x+2722)*unit,190+(1084-s.y)*unit
end
M.unit=unit
-- Decimated fallback generated from the registered terrain by geography.cjs.
local shore,landColor={.52,.64,.61},{.19,.27,.255}
local coastline={
    {119,29,124,30,112,33,108,44,106,42,100,46,99,50,103,52,93,51,109,33,119,29},
    {163,31,172,36,167,38,165,33,158,35,155,41,162,44,162,48,157,50,150,47,151,40,146,40,148,33,163,31},
    {170,42,179,52,177,58,170,58,165,54,170,42},
    {129,46,144,50,142,53,144,56,157,54,163,58,168,56,169,61,186,64,190,75,186,80,195,85,196,92,205,96,205,123,214,141,214,146,211,146,213,148,210,148,213,150,208,150,211,153,203,163,205,172,216,172,224,166,229,169,230,176,234,175,230,167,225,166,227,164,237,171,235,174,238,176,239,173,227,161,233,154,241,166,246,169,248,189,246,209,248,229,233,217,232,208,221,212,208,208,205,201,202,201,199,211,205,208,200,219,205,220,207,215,219,219,220,215,223,214,233,222,234,225,220,226,224,238,227,234,229,242,217,253,206,250,204,258,193,270,195,261,203,255,199,256,192,243,203,238,208,239,208,246,205,246,207,250,221,243,220,239,211,241,209,238,210,232,220,231,219,227,201,220,195,223,197,226,188,243,189,250,181,255,186,264,183,265,180,258,177,260,180,255,176,260,182,268,173,273,179,274,179,282,175,279,177,287,169,284,172,276,161,283,165,270,161,266,164,270,163,279,158,281,157,294,161,293,158,297,163,308,170,310,168,318,152,336,139,343,136,341,147,333,162,313,163,308,159,306,157,297,154,300,156,303,150,304,145,312,147,306,156,295,155,284,152,300,145,307,140,302,145,299,143,294,141,300,141,294,139,299,135,297,140,292,138,287,141,294,142,289,147,288,141,287,142,283,139,286,140,281,141,283,139,271,139,278,135,280,139,281,138,286,133,284,134,281,132,284,129,281,128,287,129,281,126,282,129,280,127,278,129,276,128,271,139,270,141,265,135,269,134,264,121,265,123,263,119,261,120,265,118,263,117,266,103,262,99,255,100,249,103,251,105,248,100,249,102,247,92,245,93,241,87,238,80,220,67,214,60,203,64,202,61,200,62,195,64,200,77,197,85,204,87,202,83,197,66,191,62,175,54,174,78,151,78,148,73,146,77,145,77,142,68,145,68,149,61,156,54,149,57,142,68,139,76,129,73,116,59,123,49,119,38,122,41,115,48,115,59,106,83,107,88,100,91,83,103,72,111,71,111,64,114,67,119,65,116,57,120,55,118,52,122,53,121,49,129,46},
    {184,49,184,60,179,58,180,55,183,57,182,53,184,49},
    {94,54,97,65,89,69,92,60,86,61,86,58,94,54},
    {100,55,105,54,109,66,99,66,98,55,100,55},
    {172,69,165,73,169,73,174,79,176,75,171,73,172,69},
    {77,77,79,91,84,93,77,102,65,101,64,98,75,86,77,77},
    {215,85,220,90,210,109,208,102,212,102,215,85},
    {171,104,159,112,154,108,155,117,151,118,155,118,155,128,163,134,178,122,177,110,171,104},
    {81,108,74,109,73,114,77,129,84,117,93,117,95,121,94,116,82,114,81,108},
    {206,111,213,111,214,124,224,145,220,148,209,129,206,111},
    {46,124,53,126,54,131,50,133,46,130,46,124},
    {26,143,28,151,24,154,26,143},
    {223,148,227,149,226,156,222,151,223,148},
    {216,152,222,152,227,160,220,154,211,153,216,152},
    {214,155,220,156,224,161,215,169,207,165,209,159,214,155},
    {22,156,26,171,23,170,19,159,22,156},
    {124,158,116,164,121,164,119,177,122,161,126,159,124,158},
    {167,162,162,163,162,169,168,169,167,162},
    {133,170,131,174,121,179,124,184,119,181,121,183,118,189,121,190,114,192,125,193,124,190,126,193,135,193,129,193,130,189,134,189,141,195,141,177,140,175,140,181,138,178,135,183,137,172,133,170},
    {189,172,175,185,159,192,181,184,182,180,189,172},
    {205,173,198,183,202,197,200,200,211,199,215,208,231,208,226,191,229,183,233,182,231,182,231,177,226,179,222,173,205,173},
    {213,182,216,183,216,191,214,190,213,182},
    {36,190,39,190,35,196,36,206,41,204,40,216,44,220,46,217,42,215,49,219,51,214,53,220,49,224,42,224,37,218,33,202,36,190},
    {142,195,140,201,133,202,147,204,149,202,141,199,142,195},
    {220,197,224,201,217,206,214,201,220,197},
    {119,198,111,204,119,201,133,202,119,198},
    {88,202,86,204,90,208,108,210,151,240,133,225,108,210,111,205,108,208,100,208,97,204,91,207,88,202},
    {176,202,175,208,183,223,176,202},
    {131,214,127,215,127,220,131,222,131,214},
    {92,214,90,218,96,221,103,219,112,222,104,214,92,214},
    {64,220,66,224,71,226,68,221,81,228,80,239,88,253,86,258,95,267,88,257,93,254,102,273,79,260,79,257,83,258,79,255,82,253,81,250,76,246,76,234,72,231,73,229,61,225,64,220},
    {199,226,207,230,196,237,199,226},
    {238,228,250,237,245,237,243,245,234,244,232,236,236,233,231,235,229,232,231,229,238,228},
    {142,251,139,255,144,257,140,264,145,259,153,263,141,254,150,251,142,251},
    {108,265,115,269,115,266,120,266,121,270,112,272,108,265},
    {126,265,130,265,133,269,129,267,124,274,121,266,126,265},
    {103,266,114,275,113,281,116,272,123,273,122,279,122,276,118,278,121,280,118,285,118,281,110,285,110,278,108,280,105,274,106,278,103,278,104,271,101,268,103,266},
    {190,266,193,267,185,273,186,280,183,275,183,283,177,289,181,281,180,270,190,266},
    {161,284,162,288,177,289,160,290,161,284},
    {132,285,134,285,134,293,137,288,133,295,129,294,130,287,134,287,132,285},
    {187,285,185,294,176,308,171,310,170,303,177,300,177,296,187,285},
    {132,297,134,298,128,301,134,301,133,304,138,307,143,306,143,313,129,310,128,306,133,304,128,305,127,300,132,297},
    {70,320,78,323,84,334,82,340,79,338,79,345,79,341,84,340,115,349,120,348,116,341,122,340,121,347,127,348,128,352,102,354,99,350,106,349,91,343,67,351,56,349,54,347,59,342,61,331,70,320},
    {55,326,57,336,53,343,47,342,55,326}
}
local landBands={}
do
    local cuts={}
    for y=1.5,380,3 do
        table.clear(cuts)
        for _,p in ipairs(coastline) do
            for k=3,#p,2 do
                local lo,hi=p[k-1],p[k+1]
                if (lo<=y)~=(hi<=y) then
                    table.insert(cuts,p[k-2]+(p[k]-p[k-2])*(y-lo)/(hi-lo))
                end
            end
        end
        table.sort(cuts)
        for j=2,#cuts,2 do
            table.insert(landBands,{cuts[j-1],y-1.5,cuts[j]-cuts[j-1]})
        end
    end
end
M.coastline,M.bands,M.shore,M.land=coastline,landBands,shore,landColor

-- One north-up projection for site details and Crew. Keep the water,
-- coastline and pins at the same aspect ratio at both sizes.
function M.locator(rect,line,label,face,muted,x,y,w,h,z,image)
    local ox,oy=x+w*.5-152*z,y+h*.5-190*z
    if not image or not image("terrain",ox,oy,304*z,380*z,1) then
        for _,b in ipairs(landBands) do rect(ox+z*b[1],oy+z*b[2],z*b[3],3*z+.46,{.48,.355,.13},0,.56) end
        for _,p in ipairs(coastline) do
            for j=3,#p,2 do line(ox+z*p[j-2],oy+z*p[j-1],ox+z*p[j],oy+z*p[j+1],{1,.802,.37},1.5*z) end
        end
    end
    local u,t=x+w-32,y+46
    label("N",u-21,t-26,42,muted,face(18,true),.5)
    line(u,t,u,t+20,muted,2)
    line(u-6,t+9,u,t,muted,2)
    line(u+6,t+9,u,t,muted,2)
    u,t=x+w-22,y+h-25
    label("2 km",u-1000*unit*z-31,t-27,62,muted,face(18),.5)
    line(u-2000*unit*z,t,u,t,muted,2)
    line(u-2000*unit*z,t-5,u-2000*unit*z,t+1,muted,2)
    line(u,t-5,u,t+1,muted,2)
    return function(s)
        local a,b=M.project(s)
        return ox+z*a,oy+z*b
    end
end

-- The public site list and the family map share a single disclosure rule.
function M.operation(w,C,S,map,rt,i,dist,timeLeft)
    local p,b=C.sites[i],w.bases[i]
    local kind=map.kind(w,i,rt.pin)
    local status=if kind=="War" then "Turf war" elseif kind=="Planned" then "Raid tip" elseif kind=="Intel" then "Officer located" elseif kind=="Operation" then "" else kind
    if S.away and S.away(w,i) then status="Leader in convoy" end
    return {id=i,owned=b.owner==C.player,site=p.label,store=p.storefront,owner=b.owner,
        label=if b.vacantUntil then "Secured" else C.groups[b.owner].label,kind=kind,timing=map.timing(w,i,kind),
        leader=if kind=="Objectives" then "Finish GTA objectives ("..(b.tasks or w.claim.tasks)..") before the 24h handoff."
            elseif b.vacantUntil then timeLeft(b.vacantUntil) elseif b.head.due then "Vacant   /   "..timeLeft(b.head.due)
            elseif S.located(w,i) then S.rank(w,i).."   /   "..S.displayName(b.head) else "Officer unidentified",
        rate=if b.owner==C.player then S.crew.rate(w,i) else p.rate,distance=dist(i),status=if w.hq==i and status=="" then "Home" else status}
end

-- Sort the public pins geographically, independently of the intelligence list.
-- Separate crowded blocks once per ownership change. Only the drawn dots move.
local cached
function M.pins(C,land)
    if cached and cached.world==C and #land==#cached.land then
        local same=true
        for k,i in ipairs(land) do
            if i~=cached.land[k] then same=false break end
        end
        if same then return cached.pins end
    end
    local pins={}
    for _,i in ipairs(land) do
        local site=C.sites[i]
        table.insert(pins,{id=i,x=site.x,y=site.y,dx=0,dy=0})
    end
    local spacing=if #pins>8 then 14 else 21
    for pass=1,16 do
        local moved=false
        for k,p in ipairs(pins) do
            for j=1,k-1 do
                local q=pins[j]
                local x=(p.x-q.x)*unit+p.dx-q.dx
                local y=(q.y-p.y)*unit+p.dy-q.dy
                local d=x*x+y*y
                if d>=spacing*spacing then continue end
                if d==0 then x=1 d=1 end
                d=math.sqrt(d)
                local push=(spacing+.1-d)*.5/d
                p.dx+=x*push p.dy+=y*push
                q.dx-=x*push q.dy-=y*push
                moved=true
            end
        end
        if not moved then break end
    end
    table.sort(pins,function(p,q)
        local a,b=p.y*unit-p.dy,q.y*unit-q.dy
        return if a==b then p.x<q.x else a>b
    end)
    cached={world=C,land=land,pins=pins}
    return pins
end
local function findPin(pins,id)
    for k,p in ipairs(pins) do if p.id==id then return k end end
end
function M.familyInput(ui,w,S,C,rt,dx,dy,enter,action,leave,visible)
    if dx==0 and dy==0 and not enter then return end
    ui.routeWarning=nil
    if dx<0 then
        if ui.treeFocus then ui.treeFocus=false else leave() end
        return
    end
    local id=S.teams[ui.fam]
    local land=visible or S.command(w,id)
    if #land==0 then return end
    if dx>0 then
        ui.treeFocus=true
    elseif ui.treeFocus then
        if enter then action(true)
        else ui.branch=land[math.clamp((table.find(land,ui.branch) or 1)+dy,1,#land)] end
    else
        local pins=M.pins(C,land)
        local k=findPin(pins,ui.familySite)
        if not k then return end -- never route a confirmation to a different site
        if enter then rt.gpsSite={id=ui.familySite,owner=id}
        else ui.familySite=pins[(k-1+dy)%#pins+1].id end
    end
end
function M.familySites(v,ui,w,S,C,rt,map,land,dist,timeLeft)
    local pins=M.pins(C,land)
    local k=findPin(pins,ui.familySite)
    if not k then
        ui.routeWarning=nil
        ui.familySite=pins[1] and pins[1].id
        k=1
    end
    v.tree.pins=pins
    if not ui.familySite then return end
    local info=M.operation(w,C,S,map,rt,ui.familySite,dist,timeLeft)
    v.tree.operation=info
    -- Highlight an already identified manager on site changes only. Browsing
    -- unknown sites never moves the chain, and Left retains the officer cursor.
    if not ui.treeFocus and ui.lastFamilySite~=info.id and S.located(w,info.id) then
        ui.branch=info.id
        v.tree.selected=table.find(land,ui.branch)
        v.tree.pinned=rt.pin==ui.branch
    end
    ui.lastFamilySite=info.id
    info.index=k
    local original=C.sites[info.id].owner
    if original~=info.owner then info.origin="Originally held by "..C.groups[original].label end
    info.warning=ui.routeWarning
    if not ui.treeFocus then
        v.nav="Site "..k.." / "..#pins
        v.primary="Set GPS"
    end
end
function M.requestedSite(request,ui,w,S,operations)
    if not request or not ui.open or ui.tab~=4 or ui.tabs then return end
    if type(request)=="number" then
        if not S.mapVisible(w,request) then return end
        local cam=ui.explore
        if cam and (cam.selected~=request
            or w.bases[request].owner~=cam.owner) then return end
        if not ui.fam and operations[ui.ops]==request then return request end
    elseif ui.fam and not ui.treeFocus and S.teams[ui.fam]==request.owner and ui.familySite==request.id then
        if S.mapVisible(w,request.id) and w.bases[request.id].owner==request.owner then return request.id end
    end
end

-- Count registered fighters currently standing at this site. A streamed-out
-- fighter is absent from this count but still occupies their arrival slot.
function M.raidCounts(war,s,actors)
    local attackers,defenders=0,0
    for _,p in ipairs(actors) do
        if p.down or p.unknown or p.prone or p.killed then continue end
        if p.role=="raider" then
            if p.owner==war.attacker then attackers+=1 end
        elseif p.owner==s.owner then defenders+=1 end
    end
    return attackers,defenders
end

-- Once a claim exists only its frozen list can affect the takeover roll.
function M.card(w,rt,C,S,cfg,d,timeLeft)
    local s=rt.scene
    local i=s.i
    local b=w.bases[i]
    local claim=w.claim and w.claim.site==i and w.claim
    local war=w.war and w.war.site==i and s.battle==w.war.attacker and w.war
    if b.vacantUntil and s.handoff and timeLeft and d<=cfg.radius then
        return {title=s.center.label,id=C.player,owner=C.groups[C.player].label,action="Secured",
            status="Crew arrival",timing=timeLeft(b.vacantUntil)}
    end
    if b.owner~=s.owner or b.vacantUntil or b.owner=="Vacant" or s.handoff then return end
    if s.owner==C.player and not war then return end
    local range=if claim then cfg.exitRange elseif war then cfg.spawnRange else cfg.radius
    if d>range+(if s.hudInside and not claim then 18 else 0) then s.hudInside=nil return end
    s.hudInside=true
    local info={title=s.center.label,id=s.owner,owner=C.groups[s.owner].label}
    if claim then
        local odds,n,total=S.odds(claim,w)
        info.remaining=total-n
        info.action=if claim.tasks and not claim.vacant then "Objectives "..claim.tasks else "Takeover "..odds.."%"
        info.status=if claim.tasks then "Finish objectives" else "Exit in "..math.max(1,math.ceil(cfg.exitRange-d)).." m"
        info.hint=if claim.vacant and odds<100 then "No leader. Lower takeover chance."
            elseif claim.tasks then "Complete GTA objectives before handoff"
            elseif info.remaining>0 and odds<100 then s.where or "Clear defenders to improve your odds"
            else "Leave the area to start the 24h handoff"
        if s.unconfirmed and s.unconfirmed==info.remaining then info.timing=s.unconfirmed.." out of sight" end
        return info
    elseif b.tasks then
        info.action="Objectives "..b.tasks
        info.status="Takeover won"
        info.hint=if rt.regroupAt==i then "GTA regrouping. Revisit when it reopens"
            else "Finish GTA objectives to start handoff"
        info.pending=true
        return info
    end

    local standing,guards,leader=0,{},nil
    for _,p in ipairs(rt.actors) do
        if p.owner~=s.owner or p.role=="raider" then continue end
        local uid=if p.role=="head" then s.uid elseif p.identity then p.identity.uid else nil
        if not uid or guards[uid] then continue end
        if p.role=="head" then leader=if p.killed then "down" elseif p.down or p.unknown then nil elseif p.prone then "wounded" else "active" end
        if p.down or p.unknown or p.killed or (p.prone and p.role~="head" and cfg.countIncapacitated) then continue end
        guards[uid]=true
        standing+=1
    end
    if war and war.leaderDown then leader="down" end
    if leader or standing>0 or b.head.due then info.remaining=standing end
    info.status=if leader=="down" then "Leader down" elseif b.head.due then "Leader post vacant"
        elseif leader=="wounded" then "Leader wounded" elseif leader then "Leader active" else "No leader in sight"
    if war then
        info.offense=war.attacker==C.player
        info.home=s.owner==C.player
        info.action=if info.offense then "You attack" elseif info.home then "You defend" else "Turf war"
        if info.home then
            info.id=war.attacker
            info.owner=C.groups[war.attacker].label
        end
        info.attackers,info.remaining=M.raidCounts(war,s,rt.actors)
        info.hint=if s.entryBlocked then "Approach blocked. Retrying deployment"
            elseif info.home and info.attackers>0 then "Repel the attackers"
            elseif not info.home and s.where and (info.remaining>0 or s.unseen) then s.where
            elseif s.resting and s.resting>0 and not cfg.countIncapacitated then s.resting.." wounded / still defending"
            elseif s.pendingPost then "Defender deploying"
            elseif info.offense and info.remaining>0 then "Clear the defenders"
            elseif s.unseen then "Defenders out of sight"
            elseif not war.wave then "Checking both sides"
            elseif info.offense and s.wave and s.wave:pending_count()>0 then "Your crew is deploying"
            elseif info.home then "Hold the site"
            else nil
    elseif S.away and S.away(w,i) then
        info.status="Leader in convoy"
        info.hint="Check back after the convoy arrives"
    elseif b.head.due and timeLeft then
        info.hint="New leader in "..timeLeft(b.head.due)
        if S.vacantPost and S.vacantPost(w,i) and S.enabled(w,"claims") and standing>0 then
            info.action="Clear defenders"
            if s.alert and s.where then info.timing="Leader in "..timeLeft(b.head.due) info.hint=s.where end
        end
    elseif S.enabled and not S.enabled(w,"claims") then info.hint="Site takeovers disabled"
    elseif not leader then
        local e=w.event
        local a=rt.officer
        if e and e.field and e.person==b.head.uid and a and a.uid==e.person and a.i==i and a.wx and a.wy
                and (a.wx-s.center.x)^2+(a.wy-s.center.y)^2>cfg.radius^2 then
            info.status="Leader off site"
            info.hint="Return after the encounter"
        elseif s.leadLoading then
            info.status="Leader loading"
            info.hint="Wait for the leader to arrive"
        elseif rt.failed or s.loadFailed or s.noSpace then
            info.status=if rt.failed then "Lost contact" elseif s.noSpace then "No clear post" else "Load failed"
            info.hint="Leave the area and return to retry"
        elseif s.since and w.t-s.since<4 then
            info.status="Checking posts"
            info.hint="Give residents time to arrive"
        else
            info.hint="No claim yet. Revisit this site later"
        end
    elseif leader=="wounded" then info.hint="The leader is still alive"
    elseif s.alert then info.action="Alerted" info.hint=s.where
    elseif S.onWatch and S.onWatch(w,i) then info.hint="Another site warned this crew" end
    return info
end

function M.draw(info,face,width,rect,dot,line,label,emblems,colors,night,white,body,mint,red,gold)
    local tone=colors[info.id] or body
    local small=face(18)
    local height=if info.attackers then 145 else 119
    if info.hint then label(info.hint,17,height-6,344,gold,face(16)) end
    emblems.draw(info.id,28,24,11,tone,rect,dot,line)
    label(info.owner,47,12,175,tone,face(20,true))
    label(info.action,223,13,139,if info.action=="Alerted" then red else gold,face(18,true),1)
    label(info.title,17,41,344,white,if width(info.title,face(24,true))>344 then face(20,true) else face(24,true))
    if info.attackers then
        local left=if info.offense then "Your crew  "..info.attackers elseif info.home then "Your crew  "..info.remaining else "Attackers  "..info.attackers
        local right=if info.home then "Attackers  "..info.attackers else "Defenders  "..info.remaining
        label(left,17,86,160,if info.home or info.offense then mint else white,small)
        label(right,180,86,181,if info.home or info.offense then tone else white,small,1)
        local status=info.status
        if info.home or info.offense then
            status=if status=="Leader down" then "leader down" elseif status=="Leader active" then "leader active"
                elseif status=="Leader wounded" then "leader wounded" elseif status=="Leader post vacant" then "post vacant" else "leader unseen"
            status=(if info.home then "Your " else "Their ")..status
        end
        label(status,17,114,344,body,small)
        return
    end
    label(info.status,17,88,184,body,small)
    local n=info.remaining
    local count=info.timing or (if n then n..(if n==1 then " defender left" else " defenders left") elseif info.pending then "Handoff pending" else "")
    label(count,199,87,162,if n==0 then mint else white,face(18,true),1)
end
return M
