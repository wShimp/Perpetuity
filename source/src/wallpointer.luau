-- All hit areas are measured in the mural's drawing coordinates.
local P={}
function P.new(hub)
    return {x=if hub then 800 else 720,y=450,free=false,hits={},zoom=0}
end
function P.register(v)
    local p=v.pointer
    if not p then return end
    table.clear(p.hits)
    if v.canvas then
        local c=v.canvas
        if not c.active then v.hit=nil return end
        local q=c.states[c.focus].pointer
        local hits=q.hits
        table.clear(hits)
        -- Only hits populated this pass are clickable. Keep a bounded pool
        -- of numeric rectangles for a busy map instead of allocating every
        -- tile, site action and roster rectangle again on every HUD call.
        local pool=q.hitPool or {}
        q.hitPool=pool
        v.hit=function(id,x,y,w,h,region)
            if region~=c.focus or w<=0 or h<=0 then return end
            local a,b=P.localPoint(c,region,x+w*.5,y+h*.5)
            local n=#hits+1
            local hit=pool[n]
            if not hit then
                hit={id=id,x=0,y=0,w=0,h=0}
                if n<=160 then pool[n]=hit end
            end
            hit.id,hit.x,hit.y,hit.w,hit.h=id,a,b,w/(2*c.z),h/(2*c.z)
            hits[n]=hit
        end
        return
    end
    v.hit=function(id,x,y,w,h)
        if w<=0 or h<=0 then return end
        table.insert(p.hits,{id=id,x=x+w/2,y=y+h/2,w=w/2,h=h/2})
        if id==p.focus and not p.free then
            p.x,p.y,p.hover=x+w/2,y+h/2,id
        end
    end
end
local function hit(p)
    local nextId,dist
    for _,a in ipairs(p.hits) do
        local x,y=math.abs(p.x-a.x),math.abs(p.y-a.y)
        if x<=a.w and y<=a.h then
            local score=x*x+y*y
            if not dist or score<=dist then nextId,dist=a.id,score end
        end
    end
    return nextId
end
function P.snap(p,dx,dy)
    local best,score
    for _,a in ipairs(p.hits) do
        local x,y=a.x-p.x,a.y-p.y
        local along,across=dx*x+dy*y,math.abs(dx*y-dy*x)
        if along<3 or a.id==p.hover then continue end
        local weight=along+across*1.7+across*across/along
        if not score or weight<score then best,score=a,weight end
    end
    if best then
        p.focus,p.hover,p.x,p.y=best.id,best.id,best.x,best.y
        return true
    end
    return false
end
-- One camera, one screen cursor. Regions only receive a projection into their
-- existing drawing units. A render or a hover never writes to the cursor.
P.regions={
    [1]={x=-1510,y=-1140},[3]={x=-1510,y=0},[4]={x=-1510,y=1140},
    [5]={x=1510,y=-1140},[6]={x=1510,y=0},[7]={x=1510,y=1140},
}
P.hub={}
for id,r in pairs(P.regions) do
    P.hub[id]={x=350*math.sign(r.x),y=236*math.sign(r.y)}
end
local home=1.055
function P.home(c) return not c.active end
function P.canvas()
    local p=P.new(true)
    p.free=true
    return {x=0,y=0,z=home,goal=home,pointer=p,states={},views={}}
end
function P.screen(c,id,x,y) return x+80,y end
function P.localPoint(c,id,x,y) return x-80,y end
function P.out(c) c.out=true end
local function target(p)
    local x,y=(p.x-800)/home,(p.y-450)/home
    for id,tag in pairs(P.hub) do
        if math.abs(x-tag.x)<=131 and math.abs(y-tag.y)<=64 then return id end
        local reach=x*math.sign(tag.x)
        if reach>465 and reach<=663 then
            local rise=if tag.y==0 then -12*math.sign(tag.x) else math.sign(tag.y)*137
            local path=tag.y+rise*math.clamp((reach-476)/150,0,1)
            if math.abs(y-path)<(if reach>=548 then 65 else 38) then return id end
        end
    end
    return nil
end
function P.select(c,id)
    local p=c.pointer
    local r=P.regions[id]
    local last=c.focus
    table.clear(c.views)
    c.out,c.dragOwner,c.peopleGrab,c.slider,c.mapStep,c.crewStep,c.scroll,c.back=nil,nil,nil,nil,nil,nil,nil,nil
    c.x,c.y=if r then r.x else 0,if r then r.y else 0
    c.z=if r then 1 else home
    c.goal=c.z
    c.active=r~=nil
    if r then
        c.focus=id
        local q=c.states[id].pointer
        q.x,q.y=P.localPoint(c,id,p.x,p.y)
        q.free,q.click,q.hover,q.request,q.drag,q.grip=p.free,false,nil,nil,false,false
        q.zoom,q.wheel,q.dragX,q.dragY=0,0,0,0
        q.newsGrab,q.newsWheel=nil,nil
        p.hover=nil
    else
        if not p.free and last then
            local tag=P.hub[last]
            p.x,p.y=800+tag.x*home,450+tag.y*home
        end
        c.focus=target(p)
        p.hover=if c.focus then "hub:"..c.focus else nil
    end
end
local function point(c,id,x,y)
    local p=c.pointer
    p.x,p.y=P.screen(c,id,x,y)
    p.x,p.y=math.clamp(p.x,1,1599),math.clamp(p.y,1,899)
    p.free=false
end
-- The track and pointer use the same unscaled design units. A drag
-- remembers the point grabbed inside the thumb, even beyond its edges.
function P.peopleList(find)
    local rules=if find.col then (if find.enabled then 4 else 2) else 0
    return {count=16-rules,step=42,x=416,y=148+42*rules,h=(16-rules)*42}
end
function P.peopleRange(list,first,total)
    local range=total-list.count
    if range<=0 then return end
    list.range=range
    list.size=math.max(39,list.h*list.count/total)
    list.thumb=(list.h-list.size)*(first-1)/range
end
function P.scrollPeople(list,y,grab)
    if not list or not list.thumb then return end
    local f=(y-list.y-(grab or list.size*.5))/(list.h-list.size)
    return math.round(math.clamp(f,0,1)*list.range)+1
end
function P.navigate(c,dt,dx,dy,move)
    local p=c.pointer
    local tap=dx~=0 or dy~=0
    if not c.active then
        local id=target(p)
        if tap then
            id=move(id or 0,dx,dy)
            local tag=P.hub[id]
            p.x,p.y,p.free=800+tag.x*home,450+tag.y*home,false
        end
        local changed=c.focus~=id
        c.focus=id
        local switch=p.free and p.x>=570 and p.x<=1030 and p.y>=131 and p.y<=191
        p.hover=if switch then "layout" elseif id then "hub:"..id else nil
        return 0,changed,0,0
    end
    local id=c.focus
    local step=0
    local cam=id==4 and c.states[4].explore
    if p.zoom~=0 and cam and not c.states[4].timeline and not c.states[4].team then
        local x,y=P.localPoint(c,4,p.x,p.y)
        if x>=446 and x<=1068 and y>=39 and y<=832 and ((p.zoom<0 and cam.z>1) or (p.zoom>0 and cam.z<8)) then
            if (c.mapStep or 0)*p.zoom<0 then c.mapStep=nil end
            c.mapStep=(c.mapStep or 0)+p.zoom
            if math.abs(c.mapStep)>=.95 then step=math.sign(c.mapStep) c.mapStep-=step end
            p.zoom=0
        end
    else c.mapStep=nil end
    local t=id==3 and c.states[3].crewWall
    local inside=false
    if t and (t.rosterVisible or t.chronicle) and not c.out then
        local x,y=P.localPoint(c,3,p.x,p.y)
        inside=x>=316 and x<=1120 and y>=114 and y<=552
    end
    local list=c.views[5] and c.views[5].list
    if id==7 and p.start then
        local u=c.states[7].pointer
        local x,y=P.localPoint(c,7,p.x,p.y)
        for _,h in ipairs(u.hits) do
            if math.abs(x-h.x)<=h.w and math.abs(y-h.y)<=h.h then
                c.slider=tonumber(h.id:match("^range:(%d+)$"))
                break
            end
        end
    end
    if c.slider then c.dragOwner=7 p.zoom=0
    elseif not p.drag then c.dragOwner=nil c.peopleGrab=nil
    elseif c.dragOwner==nil then
        local x,y=P.localPoint(c,3,p.x-(p.dragX or 0),p.y-(p.dragY or 0))
        c.dragOwner=if t and t.rosterVisible and (t.rosterZoom or 1)>1 and x>=316 and x<=1120 and y>=114 and y<=552 then 3 else 0
        if cam and cam.z>1 and not c.states[4].timeline and not c.states[4].team and not c.states[4].raidOrder
            and x>=452 and x<=1060 and y>=61 and y<=821 then c.dragOwner=4 end
        if c.active and c.focus==5 and list and list.thumb then
            local px,py=P.localPoint(c,5,p.x-(p.dragX or 0),p.y-(p.dragY or 0))
            if math.abs(px-list.x)<=20 and py>=list.y and py<=list.y+list.h then
                local offset=py-list.y-list.thumb
                c.peopleGrab=if offset>=0 and offset<=list.size then offset else list.size*.5
                c.dragOwner=5
            end
        end
    end
    local inner=c.dragOwner==3 or c.dragOwner==4 or c.dragOwner==5 or c.slider~=nil
    if inside and p.zoom~=0 and (t.chronicle or (p.zoom<0 and (t.rosterZoom or 1)>1) or
        (p.zoom>0 and (t.rosterZoom or 1)<(t.rosterMax or 1))) then
        if (c.crewStep or 0)*p.zoom<0 then c.crewStep=nil end
        c.crewStep=(c.crewStep or 0)+p.zoom
        if math.abs(c.crewStep)>=.95 then step=math.sign(c.crewStep) c.crewStep-=step end
        p.zoom=0
    elseif not inside then c.crewStep=nil end
    local changed=p.start or p.grip or p.drag or p.click or step~=0 or c.slider~=nil
    if (id==1 or id==5) and p.zoom~=0 and not tap then
        if (c.scroll or 0)*p.zoom<0 then c.scroll=nil end
        c.scroll=(c.scroll or 0)+p.zoom
        if math.abs(c.scroll)>=.95 then dy=-math.sign(c.scroll) c.scroll+=dy end
    end
    local q=c.states[id].pointer
    q.x,q.y=P.localPoint(c,id,p.x,p.y)
    q.click=p.click and not p.drag
    q.start,q.drag,q.wheel=p.start,p.drag,if id==6 then p.zoom else 0
    q.slider,q.grip=c.slider,p.grip
    if c.slider and not p.grip then c.slider=nil changed=true end
    q.moved=p.moved q.free=p.free
    q.zoom=if id==4 or id==3 then step else 0
    q.dragX=if inner then (p.dragX or 0)/c.z else 0
    q.dragY=if inner then (p.dragY or 0)/c.z else 0
    q.peopleFirst=if c.dragOwner==5 then P.scrollPeople(list,q.y,c.peopleGrab) else nil
    if id==5 and not tap and dy~=0 and list and list.range and not c.states[id].findCol and not c.states[id].memoryAt then
        q.peopleFirst=math.clamp((c.states[id].first or 1)+dy,1,1+list.range)
        dy=0
    end
    q.focus=nil q.request=tap
    local hot=if not p.drag and p.y<900 then hit(q) else nil
    -- When controls change below a snapped cursor, don't silently arm the
    -- new action. A deliberate direction or free movement can pick it up.
    local previous=q.hover
    q.hover=if p.free or tap or hot==q.hover then hot else nil
    if q.hover~=previous then changed=true end
    p.hover=q.hover
    c.back=p.x<=75 and math.abs(p.y-451)<=49
    return id,changed,dx,dy
end
function P.commit(c,id)
    local q=c.states[id].pointer
    if not q.request then return end
    q.request=nil
    if q.focus then
        for _,a in ipairs(q.hits) do
            if a.id==q.focus then q.x,q.y,q.hover=a.x,a.y,a.id break end
        end
    end
    point(c,id,q.x,q.y)
    c.pointer.hover=q.hover
end
function P.open(vise)
    local event,input=vise.events,vise.input
    local previous,latest,active
    local press,clock
    local wait,mx,my,wheel=0,0,0,0
    local t={}
    if event and event.on and event.emit then
        event.on("inperpetuity.wall.pointer",function(d)
            if not active or type(d)~="table" then return end
            for _,k in ipairs({"w","h","x","y","dx","dy","wheel"}) do
                if type(d[k])~="number" or d[k]~=d[k] then return end
            end
            if d.w<320 or d.h<200 then return end
            latest=d mx+=d.dx my+=d.dy wheel+=d.wheel
        end)
    end
    function t.close()
        if active and event and event.emit then pcall(event.emit,"inperpetuity.wall.watch",{active=false}) end
        active=nil previous=nil latest=nil wait=0 mx=0 my=0 wheel=0 press=nil clock=nil
    end
    function t.sample(ui,pad,dt,pressed)
        local p=ui.pointer
        local wasFree,wasPad=p.free,ui.gamepad
        if vise.perf and vise.perf.now_ms then
            local now=vise.perf.now_ms()
            if dt<=0 and clock then
                dt=math.clamp((now-clock)/1000,0,.05)
                -- Controller sampling already charged the game delta.
                -- Keep its native lease alive when the game clock stops.
                if dt>0 and pad.listen then pad.listen(true,dt) end
            end
            clock=now
        end
        p.elapsed=dt
        active=true wait-=dt
        if event and event.emit and wait<=0 then
            pcall(event.emit,"inperpetuity.wall.watch",{active=true})
            wait=.4
        end
        local x=if pressed("LEFT","DPAD_LEFT") then -1 elseif pressed("RIGHT","DPAD_RIGHT") then 1 else 0
        local y=if pressed("UP","DPAD_UP") then -1 elseif pressed("DOWN","DPAD_DOWN") then 1 else 0
        local canvas=ui.canvas~=nil and ui.canvas~=false
        local sx,sy=pad.pointer(canvas)
        local span=if canvas or ui.tabs then 1600 else 1440
        local speed=math.min(.05,dt)*1120
        local mouse=latest
        local changed=mouse and previous and (mouse.x~=previous.x or mouse.y~=previous.y)
        local click=input.just_pressed("LMB")
        local down=canvas and input.is_down and input.is_down("LMB")
        local axis=canvas and pad.zoomAxis and pad.zoomAxis() or 0
        p.stickZoom=axis~=0
        p.wheelMoved=wheel~=0
        p.zoom=if canvas and pad.zoomAxis then axis*6*math.min(dt,.08) else pad.mapZoom(dt,not ui.explore)
        if wheel~=0 then p.zoom=if canvas then wheel else math.sign(wheel) wheel=0
        elseif input.just_pressed("PLUS") or input.just_pressed("ADD") then p.zoom=1
        elseif input.just_pressed("MINUS") or input.just_pressed("SUBTRACT") then p.zoom=-1 end
        p.mouseMoved=false p.stickMoved=false p.drag=false p.dragX=0 p.dragY=0
        -- The system pointer is often locked to the center of the screen.
        -- Consume accumulated relative movement even on the first sample.
        -- Older bridges may provide only changing client coordinates.
        local dx,dy=0,0
        if mouse then
            local k=math.min(mouse.w/1600,mouse.h/900)
            if mx~=0 or my~=0 then dx,dy=mx/k,my/k
            elseif not mouse.relative and changed then
                if not canvas then
                    dx=span/2+(mouse.x-mouse.w/2)/k-p.x
                    dy=450+(mouse.y-mouse.h/2)/k-p.y
                elseif mouse.x~=math.floor(mouse.w/2) or mouse.y~=math.floor(mouse.h/2) then
                    dx,dy=(mouse.x-previous.x)/k,(mouse.y-previous.y)/k
                end
            end
            previous=mouse latest=nil
        elseif not previous and pad.virtualCursor then
            -- Prefer raw motion for the entire session once the optional
            -- bridge reports. VISE can echo it one tick later on RX/RY.
            local vx,vy=pad.virtualCursor()
            dx,dy=vx*speed,vy*speed
        end
        mx,my=0,0
        p.click=click
        p.grip=canvas and down
        p.start=p.grip and not press
        if canvas and (down or press) then
            press=press or {x=0,y=0}
            press.x+=dx press.y+=dy
            if press.x^2+press.y^2>=16 then press.drag=true end
            p.click=not down and not press.drag
            if press.drag then
                p.drag=down or dx~=0 or dy~=0
                p.dragX,p.dragY=dx,dy
            end
            if not down then press=nil end
        else press=nil end
        if x~=0 or y~=0 then
            p.free=false p.focus=nil
        elseif dx~=0 or dy~=0 then
            p.x+=dx p.y+=dy
            p.mouseMoved=true ui.gamepad=false
        elseif speed>0 and (sx~=0 or sy~=0) then
            p.x+=sx*speed p.y+=sy*speed
            p.stickMoved=true ui.gamepad=true
        end
        local moved=p.mouseMoved or p.stickMoved
        if moved or p.click then
            p.free=true p.focus=nil
            p.x=math.clamp(p.x,1,span-1) p.y=math.clamp(p.y,1,899)
        end
        if p.click or p.wheelMoved then ui.gamepad=false
        elseif p.stickZoom then ui.gamepad=true end
        p.moved=moved
        if p.free and not canvas then p.hover=hit(p) end
        -- Wall draws consume live pointer coordinates directly. Rebuild the
        -- model for a new target, input device, map pan, drag or action.
        -- Travelling over blank brick should never trigger a journal query.
        if p.click or p.zoom~=0 or moved and (not canvas or not wasFree or wasPad~=ui.gamepad or ui.explore) then ui.changed=true end
        return x,y,pressed("ENTER","A") or p.click,pressed("BACKSPACE","B") or pressed("RMB")
    end
    return t
end
-- The interview uses the same client-space pointer and input bridge as the
-- wall. Only the rows drawn in this mode can accept a click.
function P.interview(bridge,t,ui,pad,dt,pressed)
    if not t.pointer then
        t.pointer=P.new(false)
        t.pointer.y=608
    end
    local p=t.pointer
    t.changed=false t.gamepad=ui.gamepad
    local _,dy,enter,back=bridge.sample(t,pad,dt,pressed)
    if t.changed then ui.changed=true end
    ui.gamepad=t.gamepad
    if p.wheelMoved and dy==0 then dy=-math.sign(p.zoom) p.free=false end
    local row=p.free and p.hover and tonumber(p.hover:match(if t.sub then "^tactic:(%d+)$" else "^ask:(%d+)$"))
    local index=t.sub or t.row
    if row and (p.moved or enter) then
        if row~=index then t.confirmMercy=nil end
        if t.sub then t.sub=row else t.row=row end
    elseif p.click or (enter and p.free and t.gamepad) then enter=false end
    return dy,enter,back
end
local function strokes(ui,p,sw,sh,x,y,k)
    if p.drag then
        -- Curled fingertips, thumb across the palm, and a cuff at the wrist.
        local shape={-8,9,-12,3,-12,-5,-9,-7,-6,-6,-5,-10,-2,-11,1,-9,4,-10,7,-8,8,-6,11,-5,12,-2,11,4,8,9,8,12,-7,12,-8,9}
        for i=1,2 do
            local c=if i==1 then {.07,.04,.04} else {1,.93,.76}
            local function stroke(a,b,u,d)
                ui.draw_line(math.clamp(x+a*k,0,sw),math.clamp(y+b*k,0,sh),math.clamp(x+u*k,0,sw),math.clamp(y+d*k,0,sh),
                    c[1],c[2],c[3],1,k*(if i==1 then 5 else 2.5))
            end
            for j=3,#shape,2 do stroke(shape[j-2],shape[j-1],shape[j],shape[j+1]) end
            stroke(-6,-6,-6,-1) stroke(1,-9,1,-2) stroke(7,-7,7,-1)
            stroke(-11,1,-5,-1) stroke(-5,-1,-1,3) stroke(-1,3,-5,5)
        end
        return
    end
    local color=if p.hover then {1,.85,.34} else {1,.97,.91}
    for i=1,2 do
        local c=if i==1 then {.02,.022,.025} else color
        local weight=(if i==1 then 6 else 2.8)*k
        for j=0,3 do
            local a=j*math.pi/2+.16
            for q=1,4 do
                local b=a+.28
                local u,v=x+k*12*math.cos(a),y+k*12*math.sin(a)
                local q,r=x+k*12*math.cos(b),y+k*12*math.sin(b)
                if math.min(u,q)>=0 and math.max(u,q)<=sw and math.min(v,r)>=0 and math.max(v,r)<=sh then
                    ui.draw_line(u,v,q,r,c[1],c[2],c[3],1,weight)
                end
                a=b
            end
        end
        ui.draw_rect(math.clamp(x-weight/2,0,sw-weight),math.clamp(y-weight/2,0,sh-weight),weight,weight,c[1],c[2],c[3],1,weight/2)
    end
end

-- Render the same strokes once at twice the design resolution. Reuse one
-- small GPU canvas for both shapes, tinting on hover without a new upload.
local sprite,current,images=nil,nil,{}
function P.release(ui)
    if sprite then pcall(ui.canvas_destroy,sprite) end
    sprite,current=nil,nil
end
local function raster(drag)
    local pixels=buffer.create(64*64*4)
    local function segment(x,y,u,v,r,g,b,_,weight)
        local radius=weight*.5
        local dx,dy=u-x,v-y
        local len=dx*dx+dy*dy
        local dark=r<.5
        local color=math.round(r*255)+256*math.round(g*255)+65536*math.round(b*255)
        local top=math.max(0,math.floor(math.min(y,v)-radius))
        local bottom=math.min(63,math.ceil(math.max(y,v)+radius))
        local left=math.max(0,math.floor(math.min(x,u)-radius))
        local right=math.min(63,math.ceil(math.max(x,u)+radius))
        for j=top,bottom do
            local py=j+.5-y
            for i=left,right do
                local px=i+.5-x
                local t=if len==0 then 0 else math.clamp((px*dx+py*dy)/len,0,1)
                local d=radius+.5-math.sqrt((px-t*dx)^2+(py-t*dy)^2)
                if d>0 then
                    local offset=4*(j*64+i)
                    local a=math.min(255,math.round(d*255))
                    if dark then
                        if a>buffer.readu8(pixels,offset+3) then buffer.writeu32(pixels,offset,color+16777216*a) end
                    elseif a>buffer.readu8(pixels,offset) then
                        -- Light strokes and the centre dot sit entirely on the opaque outline.
                        buffer.writeu32(pixels,offset,4278190080+a*65793)
                    end
                end
            end
        end
    end
    strokes({draw_line=segment,draw_rect=function(x,y,w,h,r,g,b)
        segment(x+w/2,y+h/2,x+w/2,y+h/2,r,g,b,1,w)
    end},{drag=drag},64,64,32,32,2)
    return pixels
end
local function drawSprite(ui,p,x,y,k)
    if not sprite then
        local handle=ui.canvas_create(64,64)
        if type(handle)~="number" or handle<=0 then return false end
        sprite=handle
    end
    local drag=not not p.drag
    if current~=drag then
        if not images[drag] then images[drag]=raster(drag) end
        if not ui.canvas_update(sprite,images[drag]) then return false end
        current=drag
    end
    local g=if drag then .93 elseif p.hover then .85 else .97
    local b=if drag then .76 elseif p.hover then .34 else .91
    return ui.canvas_draw(sprite,x-16*k,y-16*k,32*k,32*k,1,g,b,1)
end
function P.draw(ui,v)
    local p=v.pointer
    if not p or (not v.open and not (v.talk and p.free)) or v.live and v.live.show then return end
    if not v.canvas and not p.free and not v.explore and (#p.hits==0 or (v.tabs and not v.aimed)) then return end
    local sw,sh=ui.viewport_size()
    local k=math.min(sw/1600,sh/900)
    local x=sw/2+(p.x-(if v.canvas or v.tabs then 800 else 720))*k
    local y=sh/2+(p.y-450)*k
    -- Leave every available handle for the two four-part contract sheets.
    if v.inbox or (v.canvas and v.canvas.active and v.canvas.focus==1) then
        if sprite then P.release(ui) end
        return strokes(ui,p,sw,sh,x,y,k)
    end
    if sprite~=false and ui.canvas_create and ui.canvas_update and ui.canvas_draw and ui.canvas_destroy
        and x>=16*k and y>=16*k and x<=sw-16*k and y<=sh-16*k then
        local ok,shown=pcall(drawSprite,ui,p,x,y,k)
        if ok and shown then return end
        P.release(ui)
        sprite=false
    end
    strokes(ui,p,sw,sh,x,y,k)
end
return P
