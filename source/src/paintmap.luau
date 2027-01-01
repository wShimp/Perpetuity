-- Territory mural. The translucent stencil contains no campaign data.
-- The focus ring and every marker center retain their real coordinates.
local M={}
-- North-up 76 x 95 lattice. Query the base map's reveal state, never reveal it.
-- Tables live only for the current runner load. No campaign data is written.
local cols,rows=76,95
function M.survey(f,call,geo,player,open,adaptive)
    f=f or {cells={},at=0,dirty=true,lines={},changes={}}
    local cells=f.cells
    local x,y=geo.project(player)
    local cx,cy=math.floor(x/4),math.floor(y/4)
    local moved=f.cx~=cx or f.cy~=cy
    -- A stationary player in a firefight should not resurvey the entire
    -- fog grid at the rendering rate after the first pass. Wake on travel,
    -- opening the map, time reversal, or a changed local reveal.
    local now=player.hudTime
    local quiet=not open and now and f.scanned and f.active==0 and not moved
    if quiet and f.checked and now>=f.checked and now-f.checked<200 then f.slept=true return f end
    f.checked=if quiet then now else nil
    local function sample(i,j)
        if i<0 or j<0 or i>=cols or j>=rows then return end
        local k=j*cols+i
        local visible
        if not f.unsupported then
            visible=call("MAP::_IS_LOCATION_REVEALED_IN_FOW_AREA","v3,u32->b",
                (4*i+2-152)/geo.unit-2722,1084-(4*j+2-190)/geo.unit,player.z or 0,0)
            if type(visible)~="boolean" then f.unsupported=true end
        end
        if f.unsupported then visible=cells[k] or ((i-cx)^2+(j-cy)^2<=2) end
        if (cells[k]==true)~=visible then
            cells[k]=visible f.dirty=true
            if f.lines then f.changes[j]=true end
            f.active=30
        end
    end
    if moved or (open and f.slept) then
        f.slept=nil
        f.cx,f.cy=cx,cy
        if moved then f.active=30 end
        for i=cx-1,cx+1 do for j=cy-1,cy+1 do sample(i,j) end end
    end
    if not f.unsupported then
        -- Keep full speed through the first pass and during exploration.
        -- An idle Experimental menu only needs a background sweep plus a
        -- rotating local probe. A new reveal wakes the fast sweep immediately.
        local idle=adaptive and open and f.scanned and f.active==0
        if idle or quiet then
            local n=f.near or 0
            sample(cx+n%3-1,cy+math.floor(n/3)-1)
            f.near=(n+1)%9
        end
        if (f.active or 0)>0 then f.active-=1 end
        for _=1,if open and not idle then 36 elseif quiet then 4 else 5 do
            local k=f.at
            sample(k%cols,math.floor(k/cols))
            f.at=(k+1)%(cols*rows)
            if f.at==0 then f.scanned=true end
        end
    end
    return f
end
-- A survey usually touches just one or two of the 95 rows. Re-encode
-- only changed rows, then join equal spans vertically for one terrain
-- draw per rectangle. Each row stores [start, end) in one numeric key.
function M.runs(f)
    if not f.dirty then return f.runs end
    local lines=f.lines
    if not lines then lines={} f.lines=lines f.changes={} end
    local changes=f.changes
    if not next(changes) then
        -- Also support callers supplying a complete cell array.
        if not f.runs and not next(f.cells) then
            f.runs={} f.dirty=false return f.runs
        end
        for j=0,rows-1 do changes[j]=true end
    end
    local cells=f.cells
    for j in pairs(changes) do
        local line=lines[j] or {}
        table.clear(line)
        local offset=j*cols
        local i=0
        while i<cols do
            if not cells[offset+i] then i+=1 continue end
            local start=i
            repeat i+=1 until i>=cols or not cells[offset+i]
            table.insert(line,start*128+i)
        end
        lines[j]=line
    end
    table.clear(changes)
    local runs,prior={},{}
    for j=0,rows-1 do
        local line=lines[j]
        if not line then continue end
        local y=j*4
        for _,key in ipairs(line) do
            local r=prior[key]
            if r and r[2]+r[4]==y then r[4]+=4 else
                local start=math.floor(key/128)
                r={start*4,y,(key%128-start)*4,4}
                table.insert(runs,r)
                prior[key]=r
            end
        end
    end
    f.runs=runs f.dirty=false
    return runs
end
local ink={.045,.065,.075}
local cream={1,.95,.83}
local jade={.27,.88,.81}
local mist={.70,.79,.79}
local rose={1,.31,.46}
local lime={.83,.98,.28}
local gold={1,.775,.16}
local top=108
local scale=1.70
local function project(u,z)
    return 193+scale*u,top+16+scale*z
end
function M.point(s,geo)
    return project(geo.project(s))
end
-- A hollow flare is visible around an operation without hiding its owner.
-- Painted last on all maps. Never add an entity, GPS target or persisted location.
local ice={.33,.94,1}
local white={1,1,1}
function M.player(x,y,t,line,dot,compact)
    local r=if compact then 10 else 13
    local reach=r+(if compact then 3 else 5)+1.5*math.sin((t or 0)*3.7)
    for s=-1,1,2 do
        for d=-1,1,2 do
            line(x+s*r,y,x,y+d*r,ink,6)
        end
    end
    for s=-1,1,2 do
        for d=-1,1,2 do
            line(x+s*r,y,x,y+d*r,white,2.7)
        end
        line(x+reach*s,y,x+(reach+3)*s,y,ice,3)
        line(x,y+reach*s,x,y+(reach+3)*s,ice,3)
    end
    dot(x,y,4.7,ink)
    dot(x,y,2.9,ice)
end
local function fallback(line,contours)
    for _,coast in ipairs(contours) do
        local x,y=project(coast[1],coast[2])
        for n=3,#coast,2 do
            local u,z=project(coast[n],coast[n+1])
            line(x,y,u,z,jade,2)
            x,y=u,z
        end
    end
end
local function transferSummary(a,v)
    local n=a.transfers
    local summary=if n>0 then (if a.partial then "At least " else "")..n..
        (if n==1 then " takeover" else " takeovers").." across "..a.touched..
        (if a.touched==1 then " site" else " sites")
        elseif a.partial then "No takeovers on record" else "No sites have changed hands"
    local detail
    if a.peak>=2 then
        detail=(if a.ties>1 then a.ties.." sites tied" else v.sites[a.hot].label)..
            "   /   "..a.peak.." takeovers"..(if a.ties>1 then " each" else "")
    elseif a.counts.Vacant>0 then
        detail="Awaiting a new owner   /   "..a.counts.Vacant
    else
        detail="Site ownership at the start of the campaign and today"
    end
    return summary,detail
end
function M.draw(v,rect,dot,line,label,face,paragraph,width,image,colors,badge,emblems,geo)
    local a=v.atlas
    if not a then return false end
    if not image or not image("terrain",193,top+16,304*scale,380*scale,1) then fallback(line,geo.coastline) end
    if image then image("map",0,top,1440,679,1) end
    local small,bold,body=face(20),face(24,3),face(23)
    local function tone(id) return if id=="Vacant" then mist else (colors and colors[id]) or mist end
    local marker,pen=face(44,3),face(31,3)
    local function span(s,f) return if width then width(s,f) else #s*14 end
    local function fitted(s,x,y,w,c,f,outline)
        if span(s,f)>w then f=face(29,2) end
        if span(s,f)>w then f=face(23,2) end
        label(s,x,y,w,c,f)
        return math.min(w,span(s,f))
    end
    local function crest(id,x,y,r)
        if emblems and emblems.draw then emblems.draw(id,x,y,r,tone(id),rect,dot,line)
        else dot(x,y,r-2,tone(id)) end
    end
    local function pin(x,y,r,color,changed)
        if changed then dot(x,y,r+4.5,cream) end
        dot(x,y,r+2.6,ink)
        dot(x,y,r,color)
        if r>=7 then dot(x,y,2,ink) end
    end
    fitted(a.sites.." operations",42,top+55,273,cream,pen,true)
    label("N",712,top+29,50,cream,face(22,true),.5)
    line(737,top+60,737,top+90,cream,2)
    line(727,top+76,737,top+59,cream,3)
    line(747,top+76,737,top+59,cream,3)
    label("2 km",699,top+104,76,mist,small,.5)
    local half=1000*geo.unit*scale
    line(737-half,top+139,737+half,top+139,mist,2)
    for _,u in ipairs({737-half,737+half}) do line(u,top+132,u,top+139,mist,2) end
    pin(592,top+583,7,tone("Crew"),false)
    pin(592,top+625,7,tone("Crew"),true)
    label("Current owner",615,top+569,205,cream,body)
    label("Changed hands",615,top+611,205,cream,body)
    local raid=v.conflict
    local focus=a.selectedSite
    for i,s in ipairs(v.sites) do
        if s.retired or (v.known and not v.known[i]) or i==focus then continue end
        local x,y=M.point(s,geo)
        local owner=a.owners[i]
        local hit=not a.selectedOwner or owner==a.selectedOwner
        local c=tone(owner)
        pin(x,y,if hit then 5.4 else 3.25,c,a.moves[i]>0)
        if a.selectedOwner and hit then
            line(x-4,y-13,x+4,y-13,cream,2)
        end
    end
    if raid and v.sites[raid.site] and not v.sites[raid.site].retired then
        local x,y=M.point(v.sites[raid.site],geo)
        local warning=if raid.kind=="War" then rose else gold
        dot(x,y,14,warning)
        dot(x,y,12,ink)
        if badge then badge(raid.kind,x,y,11,tone(a.owners[raid.site])) end
        local title=if raid.kind=="War" then "Turf war" else "Raid tip"
        fitted(title,27,top+316,184,warning,pen,true)
        label(raid.time,213,top+318,74,ink,face(28,true),1)
        label(raid.time,211,top+316,74,cream,face(28,true),1)
        line(26,top+356,272,top+351,warning,3)
        line(38,top+359,116,top+354,warning,1.5)
        paragraph(raid.place,33,top+364,241,ink,small,21,2)
        paragraph(raid.place,30,top+361,241,ink,small,21,2)
        paragraph(raid.place,31,top+362,241,cream,small,21,2)
    end
    if focus then
        local x,y=M.point(v.sites[focus],geo)
        local c=tone(a.owners[focus])
        if not raid or focus~=raid.site then pin(x,y,10,c,a.moves[focus]>0) end
        for _,dx in ipairs({-1,1}) do
            for _,dy in ipairs({-1,1}) do
                line(x+dx*17,y+dy*10,x+dx*17,y+dy*17,cream,3)
                line(x+dx*17,y+dy*17,x+dx*10,y+dy*17,cream,3)
            end
        end
    end
    if v.mapPlayer then
        local x,y=M.point(v.mapPlayer,geo)
        -- Give the label its own short leader on the least crowded side.
        local best,bx,by,sign
        for _,d in ipairs({1,-1}) do
            for _,h in ipairs({-1,1}) do
                local tx,ty=x+87*d,y+56*h
                if tx>65 and tx<787 and ty>top+32 and ty<top+641 then
                    local cost=0
                    if (tx<310 and ty<top+193) or (tx>655 and ty<top+165) or
                        (tx>533 and ty>top+548) or (raid and tx<305 and math.abs(ty-top-367)<74) then cost+=50000 end
                    for k,site in ipairs(v.sites) do
                        if site.retired or (v.known and not v.known[k]) then continue end
                        local a,b=M.point(site,geo)
                        local gap=(a-tx)^2+2*(b-ty)^2
                        if gap<4500 then cost+=4500-gap end
                    end
                    if not best or cost<best then best,bx,by,sign=cost,tx,ty,d end
                end
            end
        end
        if bx then
            for pass=1,2 do
                local color=if pass==1 then ink else ice
                line(x+sign*9,y+(by-y)*.14,bx-sign*34,by+6,color,if pass==1 then 7 else 3)
                if pass==2 then label("You",bx-46,by-20,92,white,pen,.5) end
            end
        end
        M.player(x,y,v.wallTime,line,dot)
    end
    local owner=if focus then a.owners[focus] else a.selectedOwner or a.order[1]
    local summary,detail=transferSummary(a,v)
    -- Spray one crew's tally. The adjacent tags show the next move.
    local function net(diff,x,y)
        label(if diff==0 then "0" else string.format("%+d",diff),x,y,58,
            if diff>0 then lime elseif diff<0 then rose else mist,face(31,2))
    end
    if not focus then
        local i=table.find(a.order,owner) or 1
        local last=#a.order-(if a.counts.Vacant==0 then 1 else 0)
        for _,d in ipairs({-1,1}) do
            local id=a.order[i+d]
            if id and i+d<=last then
                local y=top+255+146*d
                crest(id,872,y+15,16)
                fitted(a.labels[id],903,y-4,257,tone(id),pen,true)
            end
        end
        if i<=last then label(i.." / "..last,845,top+28,232,mist,pen) end
    else
        fitted(v.sites[focus].label,832,top+40,553,cream,marker,true)
    end
    local first,now=a.starting[owner],a.counts[owner]
    local c=tone(owner)
    local name=a.labels[owner]
    local f=if span(name,marker)<=301 then marker else pen
    crest(owner,832,top+252,26)
    local run=fitted(name,874,top+225,305,c,f,true)
    line(866,top+290,875+run,top+282,c,6)
    line(882,top+293,875+run*.76,top+286,c,2)
    dot(859,top+292,3,c)
    dot(850,top+287,1.8,c)
    local y=top+552
    local function count(s,n,x)
        local w=fitted(s,x,y,93,mist,bold)
        label(tostring(n),x+w+12,y-9,58,cream,pen)
    end
    count("START",first,850)
    line(991,y+14,1026,y+11,c,3)
    line(1015,y+4,1026,y+11,c,3)
    line(1013,y+21,1026,y+11,c,3)
    count("NOW",now,1043)
    local nw=fitted("NET",1213,y,96,mist,bold)
    net(now-first,1213+nw+10,y)
    fitted(summary,851,top+600,559,cream,face(31,2))
    if a.partial then fitted("Earlier transfers are missing from this save.",851,top+642,564,mist,body)
    elseif a.peak>=2 or a.counts.Vacant>0 then fitted(detail,851,top+642,564,mist,body) end
    return true
end
-- The terrain, hit tests and cursor share one north-up transform. Only the
-- terrain layer is clipped. Everything else is painted onto the same wall.
local base=2
local left,top,right,bottom=452,61,1060,821
local edge=28
function M.settled(cam,p,t)
    if t-(cam.start or 0)<=.25 then return false end
    if cam.z==1 or p.x<left or p.x>right or p.y<top or p.y>bottom then return true end
    return p.x>=left+edge and p.x<=right-edge and p.y>=top+edge and p.y<=bottom-edge
end
local familyX,familyY,spacing=138,196,41
local function snapshot(cam,t)
    local p=math.clamp((t-cam.start)/.17,0,1)
    p=p*p*(3-2*p)
    return cam.fromX+(cam.left-cam.fromX)*p,cam.fromY+(cam.top-cam.fromY)*p,cam.fromZ+(cam.z-cam.fromZ)*p
end
function M.open(t,geo,player)
    local x,y=152,190
    if player and player.x and player.y then x,y=geo.project(player) end
    return {x=math.clamp(x,0,304),y=math.clamp(y,0,380),z=1,
        fromX=left,fromY=top,left=left,top=top,fromZ=1,start=t}
end
function M.navigate(cam,dx,dy,step,t)
    local z=math.clamp(cam.z*(if step>0 then 2 elseif step<0 then .5 else 1),1,8)
    if dx==0 and dy==0 and z==cam.z then return end
    cam.x=math.clamp(cam.x+dx/(base*cam.z),0,304)
    cam.y=math.clamp(cam.y+dy/(base*cam.z),0,380)
    local u,v=cam.left+cam.x*base*cam.z,cam.top+cam.y*base*cam.z
    if z~=cam.z then
        cam.fromX,cam.fromY,cam.fromZ=snapshot(cam,t)
        cam.start=t cam.z=z
    end
    cam.left=math.clamp(math.clamp(u,left+32,right-32)-cam.x*base*z,right-304*base*z,left)
    cam.top=math.clamp(math.clamp(v,top+32,bottom-32)-cam.y*base*z,bottom-380*base*z,top)
end
local function pickRadiusSquared(z)
    return (22/(z*base))^2
end
local function nearest(x,y,z,geo,sites,known)
    local best,dist=nil,pickRadiusSquared(z)
    for i,s in ipairs(sites) do
        if s.retired or (known and not known[i]) then continue end
        local u,v=geo.project(s)
        local d=(x-u)^2+(y-v)^2
        if d<dist then best=i dist=d end
    end
    return best
end
function M.target(cam,geo,sites,known)
    if cam.family or cam.away then return nil end
    return nearest(cam.x,cam.y,cam.z,geo,sites,known)
end
-- The pin, bridge and choices share one projection. Only an explicit
-- selection enters the action handler. Crossing to the label locks the
-- pin temporarily, even if the bridge passes over a nearby address.
local gap,row=26,39
function M.popup(v,cam,geo,canvas,pointer)
    local r=v.mapSite
    if not r or not v.mapCommands or cam.away and not cam.selected then return end
    if canvas and not (canvas.active and canvas.focus==4) then return end
    local a,b,z=snapshot(cam,v.wallTime or 0)
    local u,d=geo.project(v.sites[r.id])
    local px,py=a+u*base*z,b+d*base*z
    if px<left or px>right or py<top or py>bottom then return end
    local x1,y1,x2,y2=257,38,1069,820
    if canvas then
        local l,t=pointer.localPoint(canvas,4,39,26)
        local h,k=pointer.localPoint(canvas,4,1561,815)
        x1,y1,x2,y2=math.max(l,x1),math.max(t,y1),math.min(h,x2),math.min(k,y2)
        if px<l-25 or px>h+25 or py<t-25 or py>k+25 then return end
    end
    local sign=if x2-px>=px-x1 then 1 else -1
    local w=math.min(255,math.max(x2-px,px-x1)-gap)
    local header=38+(if v.timeline then #v.timeline*47 else 0)
    local h=header+row*#v.mapCommands
    if w<144 or y2-y1<h then return end
    local x=if sign>0 then px+gap else px-gap-w
    local y=math.clamp(py-h*.42,y1,y2-h)
    local q={id=r.id,owner=r.owner,px=px,py=py,x=x,y=y,w=w,h=h,sign=sign,head=header}
    v.popup=q cam.popup=q
    return q
end
function M.over(q,p)
    if not q or not p or not p.free then return false end
    local x,y=p.x-q.x,p.y-q.y
    if x>=0 and x<=q.w and y>=0 and y<q.h then
        return true,if y>=q.head then math.floor((y-q.head)/row)+1 else nil
    end
    local d=(p.x-q.px)*q.sign
    if d<3 or d>gap+4 then return false end
    local reach=math.min(1,(d+7)/gap)
    local bound=q.py-q.y
    return y>=bound*(1-reach)-12 and y<=bound+(q.h-bound)*reach+12
end
-- A nearby marker can lie in the short path to a site's commands. Keep
-- that path open in transit, but let the player settle on or click the
-- second pin. Only the marker the cursor can see should win a click.
function M.otherPin(q,p,dt)
    local id=p.free and p.hover and tonumber(p.hover:match("^pin:(%d+)$"))
    if not id or id==q.id or (p.moved and not p.click)
        or (p.x>=q.x and p.x<=q.x+q.w and p.y>=q.y and p.y<q.y+q.h) then
        p.neighbor=nil
        return false
    end
    local n=p.neighbor
    if not n or n.from~=q.id or n.to~=id then
        n={from=q.id,to=id,time=0}
        p.neighbor=n
    end
    n.time+=math.min(dt,.05)
    if not p.click and n.time<.12 then return false end
    p.neighbor=nil
    return true
end
local function flyout(v,image,line,label,face)
    local q=v.popup
    local x,y,w=q.x,q.y,q.w
    local near=q.px+q.sign*gap
    line(q.px+q.sign*9,q.py,near+q.sign*9,q.py,ink,6)
    line(q.px+q.sign*9,q.py,near+q.sign*9,q.py,gold,2)
    local function paint(l,t,h)
        if not image("swipe",l-14,t-11,w+28,h+22,.99,ink) then
            line(l,t+h*.5,l+w,t+h*.5,ink,h)
        end
    end
    paint(x,y,38)
    for n,e in ipairs(v.timeline or {}) do paint(x,y+38+(n-1)*47,47) end
    for n=1,#v.mapCommands do paint(x,y+q.head+(n-1)*row,row) end
    label(v.mapSite.site,x+9,y+2,w-18,gold,face(24,2))
    for n,e in ipairs(v.timeline or {}) do
        local t=y+38+(n-1)*47
        label(e.name or e.label,x+9,t,w-18,white,face(20,2))
        label(e.label,x+9,t+21,w*.61,cream,face(17))
        label(e.age,x+w*.62,t+21,w*.35,mist,face(17),1)
    end
    for n,title in ipairs(v.mapCommands) do
        local t=y+q.head+(n-1)*row
        local hot=n==v.siteAction
        if v.hit then v.hit("site:"..n,x,t,w,row) end
        if hot then line(x+8,t+row-3,x+w*.77,t+row-6,gold,3) end
        label(title,x+11,t+3,w-21,if hot then gold else white,face(24,2))
    end
end
local function rowY(k) return familyY+(k-1)*spacing end
function M.sync(cam,p,families)
    if not p then return end
    p.free=false p.focus=nil p.hover=nil
    if cam.family then
        p.x,p.y=familyX,rowY(table.find(families,cam.family) or 1)
    else
        p.x,p.y=cam.left+cam.x*base*cam.z,cam.top+cam.y*base*cam.z
    end
end
-- Aim at actual addresses only. Penalize distant sideways jumps, with the
-- family names to the west of the island as a separate vertical run.
local function stepPin(cam,dx,dy,geo,sites,known,owners,families)
    local id=cam.family
    if id and dx<=0 then
        local at=table.find(families,id) or 1
        cam.family=families[math.clamp(at+dy,1,#families)]
        return
    end
    local best,score
    local here=if not id then M.target(cam,geo,sites,known) else nil
    for i,s in ipairs(sites) do
        if not known[i] or i==here then continue end
        local u,v=geo.project(s)
        local x,y=u-cam.x,v-cam.y
        local along=dx*x+dy*y
        local across=math.abs(dx*y-dy*x)
        local cost
        if id then
            cost=if owners[i]==id then x*x+y*y else x*x+y*y+300000
        elseif along>.001 then
            cost=along+across*1.6+across*across/along
        else continue end
        if not score or cost<score then best,score=i,cost end
    end
    if not id and dx<0 and not best then
        cam.family=families[math.clamp(math.round((cam.top+base*cam.z*cam.y-familyY)/spacing)+1,1,#families)]
    elseif best then
        local u,v=geo.project(sites[best])
        cam.family=nil
        M.navigate(cam,(u-cam.x)*base*cam.z,(v-cam.y)*base*cam.z,0,cam.start)
    end
end
function M.move(cam,p,dx,dy,step,t,dt,geo,sites,known,owners,families)
    if p and p.free and p.drag and cam.z>1 then
        cam.family,cam.away=nil,true
        cam.left=math.clamp(cam.left+(p.dragX or 0),right-304*base*cam.z,left)
        cam.top=math.clamp(cam.top+(p.dragY or 0),bottom-380*base*cam.z,top)
        cam.start=t-.18
        return
    end
    if dx~=0 or dy~=0 then
        cam.away=nil
        stepPin(cam,dx,dy,geo,sites,known,owners,families)
        M.sync(cam,p,families)
    elseif p and p.free then
        local x,y=p.x,p.y
        local k=math.round((y-familyY)/spacing)+1
        cam.family=if x>=22 and x<=246 then families[k] else nil
        cam.away=x<left or x>right or y<top or y>bottom
        if not cam.away then
            -- The animated pose is also used for picking during a zoom.
            local l,b,z=snapshot(cam,t)
            cam.x=math.clamp((x-l)/(base*z),0,304)
            cam.y=math.clamp((y-b)/(base*z),0,380)
            if z==cam.z and z>1 and step==0 then
                local speed=math.min(dt,.05)*14
                local function pan(at,lo,hi)
                    return (math.max(0,lo+edge-at)-math.max(0,at-hi+edge))*speed
                end
                cam.left=math.clamp(l+pan(x,left,right),right-304*base*z,left)
                cam.top=math.clamp(b+pan(y,top,bottom),bottom-380*base*z,top)
                cam.x,cam.y=(x-cam.left)/(base*z),(y-cam.top)/(base*z)
            end
        end
    end
    if step~=0 then
        M.navigate(cam,0,0,step,t)
        if p and not p.free then M.sync(cam,p,families) end
    end
end
local function cursor(x,y,t,line,dot,active)
    local r=if active then 14+math.sin(t*5) else 11
    for _,d in ipairs({-1,1}) do
        for _,v in ipairs({-1,1}) do
            local tx,ty=x+d*r,y+v*r
            line(tx,ty+v*2,tx-d*9,ty+v*2,ink,6)
            line(tx,ty,tx,ty-v*8,ink,6)
            line(tx,ty,tx-d*9,ty+v,white,3)
            line(tx,ty,tx+d,ty-v*8,gold,3)
        end
    end
    dot(x,y,4,ink) dot(x,y,2.4,gold)
end
local function say(v,label,face,width,paragraph,colors,dot,line)
    local title,tag,text,copy=face(32,2),face(25,2),face(21),face(19)
    local a=v.atlas
    local function write(s,x,y,w,c,f,align)
        if s==nil or s=="" then return end
        label(s,x,y,w,c,f,align)
    end
    local function fit(s,x,y,w,c,f)
        if width and width(s,f)>w then f=face(23,2) end
        write(s,x,y,w,c,f)
    end
    local function body(s,y,c,n)
        if not s or s=="" then return end
        if paragraph then paragraph(s,1081,y,328,c or cream,text,26,n or 2)
        else write(s,1081,y,328,c or cream,text) end
    end
    local function link(id,s,y,active)
        if v.hit then v.hit(id,1076,y-5,338,39) end
        if active then dot(1084,y+15,5,gold) end
        fit(s,1101,y,308,if active then gold else white,tag)
    end
    local function field(s,value,y)
        write(s,1081,y,207,cream,face(23,2))
        write(tostring(value),1291,y+3,118,white,text,1)
    end
    -- All counts come from the filtered overview, including the tooltip.
    for k,id in ipairs(a.order) do
        if id=="Vacant" and a.counts[id]==0 then continue end
        local y=rowY(k)
        local selected=a.selectedOwner==id
        local color=colors[id] or mist
        dot(39,y,6,color)
        fit(a.labels[id],57,y-16,186,color,tag)
        if id~="Vacant" and v.hit and not (v.order or v.team) then v.hit("family:"..id,22,y-20,224,40) end
        if selected and v.familyTip then
            local g=v.familyTip
            line(245,y,261,y, color,3)
            for n,row in ipairs({{"Funds",g.fundsText},{"Sites",a.counts[id]},{"Members",g.members}}) do
                local ty=y-44+(n-1)*31
                write(row[1],272,ty,91,cream,face(23,2))
                write(tostring(row[2]),365,ty+2,76,white,copy,1)
            end
        end
    end
    write("Map Key",29,649,260,gold,tag)
    M.player(46,705,v.wallTime,line,dot,true)
    write("You",76,692,275,white,text)
    dot(46,749,10,white) dot(46,749,7,ink)
    write("Changed hands",76,737,238,cream,text)
    write("!",31,775,30,rose,title,.5)
    write("Turf war",76,782,238,cream,text)
    local r=v.mapSite
    if not r then return end
    if paragraph then paragraph(r.site,1081,111,328,white,title,36,2)
    else write(r.site,1081,111,328,white,title) end
    fit(r.label,1081,191,328,colors[r.owner] or mist,tag)
    write(r.distance,1081,228,328,white,text)
    local q=v.order
    if q then
        write("Order raid",1081,286,328,gold,title)
        field("Crew reserves","$"..q.funds,344)
        field("Deployment","-$"..q.price,389)
        field("After deployment","$"..(q.funds-q.price),434)
        if q.extra and q.extra>0 then field("Extra guard posts","+"..q.extra,470) end
        if q.message then body(q.message,507,rose,6)
        else
            body("Your crew attacks immediately. Join them within six minutes or let them fight on their own.",507,white,5)
            link("raid:send","Send raid",669,true)
        end
        link("raid:cancel","Cancel",720,false)
        return
    end
    local team=v.team
    if team then
        write("Assign Crew",1081,277,328,gold,title)
        if team.n==0 then
            write(team.title,1081,333,328,white,tag)
            body(team.hint,378,mist,5)
            return
        end
        for j,row in ipairs(team.rows) do
            link("post:"..(team.first+j-1),row.label,328+40*(j-1),row.active)
        end
        local c=team.compare
        if c then
            if c.from then fit(c.from,1081,609,328,mist,tag) end
            field("Income","$"..c.before.income.." > $"..c.after.income,642)
            field("Defense",c.before.defense.." > "..c.after.defense,680)
        end
        if team.msg then body(team.msg,724,if team.confirm then gold else cream,3) end
        if v.primary then link("post:apply",v.primary,810,true) end
        return
    end
    if v.timeline and not v.popup then
        write("Site history",1081,280,328,gold,title)
        for k,e in ipairs(v.timeline) do
            local y=338+(k-1)*72
            fit(e.name or e.label,1081,y,328,white,tag)
            write(e.label,1081,y+31,185,colors[e.owner] or mist,copy)
            write(e.age,1270,y+31,139,cream,copy,1)
        end
        link("site:1","GPS site",786,true)
        return
    end
    write("Site leader",1081,284,328,cream,tag)
    body(r.leader,319,white,3)
    field("Income","$"..r.rate,407)
    if v.progress then body(v.progress,455,gold,2) body(v.exit,507,cream,3)
    elseif r.status~="" then body(r.status.."  "..(r.timing or ""),455,gold,2) end
    if v.seeking==r.id and not v.progress then
        body("Listen at meetings or ask an ally from this gang.",511,cream,3)
    end
    if v.siteAction and not v.popup then
        for j,name in ipairs(v.mapCommands) do link("site:"..j,name,589+43*(j-1),v.siteAction==j) end
        if v.warning then body(v.warning,762,rose,3) end
    end
end
function M.explore(v,rect,line,dot,image,label,face,geo,colors,_,_,_,_,control,width,paragraph)
    local cam,t=v.explore,v.wallTime or 0
    local l,b,z=snapshot(cam,t)
    z*=base
    if not image("terrain",l,b,304*z,380*z,1,nil,left,top,right,bottom) and not v.fog then
        for _,p in ipairs(geo.coastline) do
            for j=3,#p,2 do
                local x1,y1,x2,y2=l+p[j-2]*z,b+p[j-1]*z,l+p[j]*z,b+p[j+1]*z
                if math.min(x1,x2)>=left and math.max(x1,x2)<=right and math.min(y1,y2)>=top and math.max(y1,y2)<=bottom then
                    line(x1,y1,x2,y2,gold,1.6)
                end
            end
        end
    end
    -- Reuse the pin projection for nearest-site highlighting. Keep the
    -- same strict radius and catalogue tie order as M.target, including
    -- during animated zoom, while avoiding a second pass over all sites.
    local focus=v.mapSite and v.mapSite.id
    local dist=not focus and not cam.family and not cam.away and pickRadiusSquared(cam.z)
    local fx,fy
    local r=math.min(11,3+z*.69)
    for i,s in ipairs(v.sites) do
        if s.retired or (v.known and not v.known[i]) then continue end
        local u,d=geo.project(s)
        if dist then
            local gap=(cam.x-u)^2+(cam.y-d)^2
            if gap<dist then focus,dist=i,gap end
        end
        local x,y=l+u*z,b+d*z
        if focus==i then fx,fy=x,y end
        if x<left or x>right or y<top or y>bottom then continue end
        local owner=v.atlas.owners[i]
        if v.atlas.moves[i]>0 then dot(x,y,r+3,white) end
        dot(x,y,r+1.9,ink) dot(x,y,r,colors[owner] or cream)
        if cam.family==owner then line(x-6,y-r-6,x+6,y-r-6,cream,3) end
        if v.hit and not (v.order or v.team) then v.hit("pin:"..i,x-11,y-11,22,22) end
        if v.conflict and v.conflict.site==i then
            label("!",x-13,y-41,26,rose,face(30,2),.5)
        elseif i==v.seeking then
            label("?",x-13,if y<top+42 then y+12 else y-41,26,gold,face(28,2),.5)
        end
    end
    if v.mapPlayer then
        local u,d=geo.project(v.mapPlayer)
        local x,y=l+u*z,b+d*z
        if x>=left and x<=right and y>=top and y<=bottom then M.player(x,y,t,line,dot) end
    end
    if fx and fx>=left and fx<=right and fy>=top and fy<=bottom then
        local ring=r+6
        for i=0,13 do
            local angle=i*math.pi/7
            dot(fx+ring*math.cos(angle),fy+ring*math.sin(angle),if i%3==0 then 2.7 else 1.9,gold)
        end
    end
    image("tag2",26,17,207,105,1)
    label(cam.z.."x",281,43,67,gold,face(29,2))
    local span=z*geo.unit*2000/cam.z
    line(339,72,339+span,72,gold,3)
    label(if cam.z==1 then "2 km" elseif cam.z==2 then "1 km" elseif cam.z==4 then "500 m" else "250 m",322,38,114,cream,face(21),.5)
    say(v,label,face,width,paragraph,colors,dot,line)
    if v.popup then flyout(v,image,line,label,face) end
    if not v.pointer and not cam.family then cursor(l+cam.x*z,b+cam.y*z,t,line,dot,focus) end
end
return M
