-- Yard 06. Screen coordinates and input sectors use the same six landmarks.
local Yard={}
local cream={1,.944,.814}
local black={.023,.033,.063}
local tints={[1]={1,.39,.285},[3]={1,.24,.59},[4]={1,.76,.09},[5]={.77,1,.12},[6]={1,.916,.76},[7]={.11,1,.71}}
local tags={[1]="tag0",[3]="tag1",[4]="tag2",[5]="tag3",[6]="tag4",[7]="tag5"}
-- Left / right / up / down. A single tap always reaches a neighbour in that direction.
local route={
    [0]={3,6,1,7},[1]={1,5,1,3},[3]={3,6,1,4},[4]={4,7,3,4},
    [5]={1,5,5,6},[6]={3,6,5,7},[7]={4,7,6,7},
}
function Yard.move(id,dx,dy)
    if dx~=0 and dy<0 then return if dx<0 then 1 else 5 end
    if dx~=0 and dy>0 then return if dx<0 then 4 else 7 end
    if dx==0 and dy==0 then return id end
    return (route[id] or route[0])[if dy<0 then 3 elseif dy>0 then 4 elseif dx<0 then 1 else 2]
end
local ratio={[1]=.479,[3]=.480,[4]=.452,[5]=.427,[6]=.399,[7]=.416}
local places={[1]={302,157,465},[3]={302,426,459},[4]={302,684,443},
    [5]={1298,157,455},[6]={1298,426,434},[7]={1298,684,455}}
-- The coordinates used for pointing are the ones used to paint each word.
-- First press aims from the stencil, then follow neighbors on the same wall.
local spots={
    [1]={{720,165}},
    [2]={{244,420},{1196,420}},
    [3]={{720,150},{1186,447},{254,447}},
    [4]={{720,150},{1186,431},{720,707},{254,431}},
    [6]={{277,177},{228,428},{277,681},{1163,177},{1212,428},{1163,681}},
    [8]={{720,136},{1155,189},{1221,425},{1155,668},{720,732},{285,668},{219,425},{285,189}},
    [11]={{720,131},{1083,149},{1220,296},{1218,477},{1149,651},{858,746},{440,737},{223,585},{208,426},{227,277},{337,145}},
}
function Yard.spots(n)
    if not spots[n] then
        local nodes={}
        for i=1,n do
            local a=(i-1)*2*math.pi/n
            nodes[i]={720+501*math.sin(a),426-294*math.cos(a)}
        end
        spots[n]=nodes
    end
    return spots[n]
end
function Yard.aim(n,index,dx,dy,stick)
    local nodes=Yard.spots(n)
    local center=stick or not index or dx*dy~=0
    local x,y=720,426
    if not center then x,y=nodes[index][1],nodes[index][2] end
    local best,selected=-math.huge,index or 1
    for i,p in ipairs(nodes) do
        local a,b=(p[1]-x)/510,(p[2]-y)/300
        local d=math.sqrt(a*a+b*b)
        local forward=a*dx+b*dy
        if d==0 or forward<.025 then continue end
        local score=forward/d-(if center then 0 else d*.31)
        if stick and i==index then score+=.012 end
        if score>best+.0000001 then best=score selected=i end
    end
    return selected
end
function Yard.color(id) return tints[id] or cream end
local function mark(image,label,face,id,name,cx,cy,w,col,opacity)
    local h=w*ratio[id]
    if not image(tags[id],cx-w/2,cy-h/2,w,h,.89*(opacity or 1)) then
        label(name,cx-w/2,cy-26,w,col,face(43,2),.5)
    end
end
-- Stick directions aim from the skunk. Individual taps move between nearby tags.
function Yard.home(v,tabs,order,rect,dot,line,label,face,image,left,top,W,H,crewTint,control)
    local id=v.aimed and v.tab
    local col=tints[id] or cream
    local t=v.wallTime or 0
    local phase=.5+.5*math.sin(t*4.25)
    rect(left,top,W,H,black)
    image("yard",left,top,W,H,1)
    rect(left,top,W,H,black,0,.23)
    image("king",540,130,520,520,.98)
    image("shrimp",left+W-64,top+H-54,54,46,.9)
    if v.hit then
        for _,i in ipairs(order) do
            local p=places[i]
            v.hit("hub:"..i,p[1]-275,p[2]-122,550,244)
        end
    end
    if id then
        local p=places[id]
        image("news-mark",p[1]-p[3]*.642,p[2]-p[3]*.31,p[3]*1.28,p[3]*.61,.66+.17*phase,col)
    end
    for _,n in ipairs(order) do
        if n~=id then
            local p=places[n]
            mark(image,label,face,n,tabs[n],p[1],p[2],p[3],cream)
        end
    end
    if id then
        local p=places[id]
        local w=p[3]
        mark(image,label,face,id,tabs[id],p[1],p[2],w,col)
        -- The paint streak originates between the skunk's eyes.
        local x,y=p[1]-800,p[2]-437
        local len=math.sqrt(x*x+y*y)
        x/=len y/=len
        local u,z=800+x*(149+phase*9),437+y*(149+phase*9)
        for j=0,1 do
            local c=if j==0 then black else cream
            local a=if j==0 then 14 else 6
            line(u-38*x,z-38*y,u,z,c,a)
            line(u-x*15+y*13,z-y*15-x*13,u,z,c,a)
            line(u-x*15-y*13,z-y*15+x*13,u,z,c,a)
        end
        for k=1,6 do dot(u-x*(40+k*7),z-y*(40+k*7),4-k*.48,cream) end
    end
    label("Perpetuity",568,53,464,cream,face(44,3),.5)
    local event=v.conflict
    if v.alert then label(v.alert,556,686,488,tints[1],face(24,3),.5)
    elseif event then
        label(event.attacker,565,658,320,tints[1],face(26,3))
        label(event.time or "Live",890,658,138,cream,face(26,3),1)
        label(event.place,562,699,476,cream,face(24,3),.5)
    elseif v.crewLabel and v.crewLabel~="" and v.crewLabel~="Your crew" then
        label(v.crewLabel,570,680,460,crewTint or tints[4],face(31,3),.5,true)
    end
    control(57,837,490,if v.pad then "Stick / D-pad" else "W A S D","Move",tints[4],.5,true)
    control(555,837,490,if v.buttons then v.buttons.accept else "Enter","Open",tints[7],.5,true)
    control(1053,837,490,if v.buttons then v.buttons.back else "Backspace","Close",tints[1],.5,true)
end
local function check(v)
    if v.people then return if v.linkedHeadline then "News" else nil end
    if v.news then return nil end
    if v.inspect then return if v.selectHit then "Hit history" else "Inspect" end
    if v.linkedHeadline then return "People" end
    if v.team then return if v.team.cursor then nil else ({"Recruit","Roster","Assignments","Name","Funds","Style"})[v.team.tab] end
    if v.naming then return "Crew name" end
    if v.legend then return "Map Key" end
    if v.featureGroups then return "Gameplay" end
    if v.tree then return "Family" end
    if v.ops then return "Sites" end
    if v.order then return "Orders" end
    if v.inbox then return v.broker or "John Dog" end
    if v.settings then return "System" end
    if v.atlas then return if v.atlas.selectedSite then "Sites" else "Owners" end
    return nil
end
-- Hand-lettered katakana on a ten-unit grid. Draw strokes directly so the
-- same rain works even when the runner's Latin fonts lack Japanese glyphs.
local kana={
    {{1,2,9,2,6,5},{5,4,4,7,2,9}}, -- ア
    {{9,1,5,4,1,6},{6,4,6,10}}, -- イ
    {{2,2,8,2},{5,2,5,8},{1,8,9,8}}, -- エ
    {{1,3,10,3},{7,0,7,9,5,9},{6,4,1,8}}, -- オ
    {{1,3,9,3,8,9,6,9},{5,0,4,6,1,9}}, -- カ
    {{1,3,9,2},{1,7,10,5},{4,0,6,10}}, -- キ
    {{4,1,1,5},{4,2,9,2,7,7,3,10}}, -- ク
    {{1,2,9,2,9,8,1,8}}, -- コ
    {{1,3,10,3},{3,1,3,6},{7,0,7,6,4,9}}, -- サ
    {{2,1,5,2},{1,4,4,5},{2,9,6,8,10,3}}, -- シ
    {{1,2,8,2,5,6,1,9},{6,5,10,9}}, -- ス
    {{4,1,1,5},{4,2,9,2,7,6,3,10},{3,4,6,6}}, -- タ
    {{2,1,8,1},{0,4,10,4},{6,4,5,8,3,10}}, -- テ
    {{3,0,3,10},{3,4,9,6}}, -- ト
    {{2,2,8,2},{1,8,9,8}}, -- ニ
    {{8,1,6,6,2,9}}, -- ノ
    {{4,2,3,6,0,9},{7,2,10,9}}, -- ハ
    {{2,1,8,2},{2,4,7,5},{1,8,9,10}}, -- ミ
    {{5,1,1,9,9,8},{7,5,10,10}}, -- ム
    {{8,1,6,6,1,10},{2,3,9,8}}, -- メ
    {{2,1,8,1},{0,5,10,5},{4,1,4,9,9,9}}, -- モ
    {{1,1,9,1,9,9,1,9},{2,5,9,5}}, -- ヨ
    {{2,1,2,6},{8,0,8,6,5,10}}, -- リ
    {{2,1,2,9,7,7,10,4}}, -- レ
    {{1,1,9,1,9,9,1,9,1,1}}, -- ロ
    {{1,2,4,4},{1,9,6,7,10,2}}, -- ン
}
local head,mid,tail={.57,1,.81},{.125,.97,.58},{.08,.85,.56}
-- The same three sizes recur in every stream. Resolve each pen stroke
-- once in pixels and reuse the offsets as the letters fall. Keep only
-- the current scale, never a history of window sizes or animation frames.
local rain,weights
local function strikes(scale)
    local sets={scale=scale}
    for n=0,2 do
        local size=(1.58+n*.21)*scale
        local glyphs={}
        for i,glyph in ipairs(kana) do
            local p=table.create(16)
            for _,path in ipairs(glyph) do
                for k=3,#path,2 do
                    local j=#p
                    p[j+1],p[j+2]=size*path[k-2],size*path[k-1]
                    p[j+3],p[j+4]=size*path[k],size*path[k+1]
                end
            end
            glyphs[i]=p
        end
        sets[n]=glyphs
    end
    return sets
end
local function drizzle(t,left,top,W,H,line,image,ui,ox,oy,scale)
    local draw=ui and ui.draw_line
    if not draw then ox,oy,scale=0,0,1 end
    if not rain or rain.scale~=scale then rain=strikes(scale) end
    if not weights then
        weights={}
        for n=4,9 do
            local values={}
            for j=0,n-1 do values[j]=(1-j/n)^1.35 end
            weights[n]=values
        end
    end
    local thickness=math.max(1,2.15*scale)
    local spark,trail=math.floor(t*4),math.floor(t*1.3)
    local n=math.clamp(math.floor(W/81)+1,18,33)
    local period=H+248
    for i=1,n do
        local x=left+W*((i-.64+((i*23)%27)/89)/n)
        local speed=85+i*37%75
        local travel=t*speed+(i*.618034%1)*period
        local y=top+travel%period
        local start=math.floor(travel/period)*11+i*13
        local set=rain[i%3]
        local count=4+(i*7)%6
        local fadeByRow=weights[count]
        local behindText=x>12 and x<548 or x>822 and x<1435
        local px=ox+x*scale
        for j=0,count-1 do
            local b=y-j*27
            if b<top+2 then break end
            if b>top+H-25 then continue end
            local quiet=(b>77 and b<786 and behindText)
                or (b>790 and b<889) or (b<84 and x<720)
            local strength=if quiet then .31 else .89
            local fade=strength*fadeByRow[j]
            if j==0 then image("code",x-23,b-23,66,66,.77*strength) end
            local seed=start+j*(7+i)+(if j==0 then spark else trail)
            local p=set[seed%#kana+1]
            local color=if j==0 then head elseif j<3 then mid else tail
            local py=oy+b*scale
            if draw then
                local r,g,blue=color[1],color[2],color[3]
                for k=1,#p,4 do
                    draw(px+p[k],py+p[k+1],px+p[k+2],py+p[k+3],r,g,blue,fade,thickness)
                end
            else
                for k=1,#p,4 do
                    line(px+p[k],py+p[k+1],px+p[k+2],py+p[k+3],color,2.15,fade)
                end
            end
        end
    end
end
-- Spray edges and arrows keep their exact shape as long as the viewport
-- is unchanged. Store only pixel geometry. Never retain a UI callback,
-- focus state, or player data in a paint list.
local function pen(ox,oy,scale,count)
    local p=table.create(count*7)
    p.ox,p.oy,p.scale=ox,oy,scale
    return p,function(x,y,u,v,c,width,fade)
        local i=#p
        p[i+1],p[i+2],p[i+3],p[i+4]=ox+x*scale,oy+y*scale,ox+u*scale,oy+v*scale
        p[i+5],p[i+6],p[i+7]=c,width*scale,fade
    end
end
local function strokes(p,line,draw,highlight,opacity)
    if draw then
        for i=1,#p,7 do
            local c=p[i+4] or highlight
            draw(p[i],p[i+1],p[i+2],p[i+3],c[1],c[2],c[3],p[i+6] or opacity,math.max(1,p[i+5]))
        end
    else
        for i=1,#p,7 do
            line(p[i],p[i+1],p[i+2],p[i+3],p[i+4] or highlight,p[i+5],p[i+6] or opacity)
        end
    end
end
-- A single rough pass. The unfilled stroke runs beyond its starting
-- point. Leave gaps in the second, dry edge of the spray.
local function outline(x,y,w,h,c,ox,oy,scale)
    local p,line=pen(ox,oy,scale,34)
    local path={-.026,.012,.24,-.006,.76,.004,1.014,-.01,
        .996,.24,1.005,.61,.998,1.008,.74,.996,.32,1.003,
        -.008,1.004,.004,.64,-.004,.26,.009,-.018,.156,-.006}
    for i=3,#path,2 do
        local a,b=x+w*path[i-2],y+h*path[i-1]
        local u,v=x+w*path[i],y+h*path[i+1]
        line(a,b,u,v,c,8+i%4,.11)
        line(a,b,u,v,c,2.6+i%3,.68)
        if i%3~=0 then line(a+3,b-4,a+(u-a)*.68+4,b+(v-b)*.68-3,c,1,.36) end
    end
    return p
end
local edges={}
local function trace(image,line,id,x,y,w,h,ui,ox,oy,scale)
    local draw=ui and ui.draw_line
    if not draw then ox,oy,scale=0,0,1 end
    local c=tints[id]
    -- Five fixed rectangles, each with a distinct left edge.
    local p=edges[x]
    if not p or p.ox~=ox or p.oy~=oy or p.scale~=scale then
        p=outline(x,y,w,h,c,ox,oy,scale)
        edges[x]=p
    end
    strokes(p,line,draw)
    image("swipe",x-10,y-10,w*.63,18,.38,c)
    image("swipe",x+w*.48,y+h-10,w*.56,17,.41,c)
    image("burst",x-62,y-39,151,99,.74,c)
    image("burst",x+w-92,y+h-58,143,108,.58,c)
    line(x+4,y+h,x+4,y+h+25,c,2,.46)
    line(x+w-23,y+h-2,x+w-24,y+h+11,c,3,.58)
end
function Yard.ink(v,id,line,image,ui,left,top,scale)
    if id==7 then drizzle(v.wallTime or 0,0,0,1440,860,line,image,ui,left,top,scale) end
    if id==3 and v.teamWall then
        local roster=v.teamWall.t
        if not roster or not roster.name then image("tag1",68,3,170,81,1) end
        if roster and roster.rosterVisible and not roster.name then trace(image,line,id,316,114,804,438,ui,left,top,scale) end
    end
    if id==4 and v.explore then trace(image,line,id,446,39,622,793,ui,left,top,scale) end
    if v.people and (id==5 or v.linkedHeadline) then
        trace(image,line,5,17,124,431,717,ui,left,top,scale)
        if v.people[v.selected] then
            trace(image,line,5,473,124,415,717,ui,left,top,scale)
            trace(image,line,5,912,124,510,717,ui,left,top,scale)
        end
    end
end
-- The four false paint values take the live hover color and opacity.
local function arrowShape(s,j,y,rise,c,ox,oy,scale)
    local p,stroke=pen(ox,oy,scale,9)
    local tip=y+rise
    stroke(s*463,y+14,s*611,tip-7,c,29,.27)
    stroke(s*476,y+12,s*551,y+rise*.4,false,10,false)
    stroke(s*544,y+rise*.4,s*628,tip,false,15,false)
    stroke(s*503,y+23,s*589,y+rise*.65,c,4,.8)
    for i=-1,1,2 do
        local u=569+i*j*35
        local d=tip-rise*.34-i*44
        stroke(s*u,d,s*629,tip,false,13,false)
        stroke(s*(u-15),d+5,s*(u+25),d+(tip-d)*.54,c,5,.88)
    end
    stroke(s*614,tip+4,s*643,tip+rise*.11,c,5,.62)
    return p
end
-- A full-resolution surface in each room. Only the selected area draws.
local arrows={}
function Yard.canvas(ui,v,angle,draw,regions,hub,tabs,order,rect,dot,line,label,face,image,control,k,sw,sh)
    if not sw then sw,sh=ui.viewport_size() end
    local cam=v.canvas
    local w,h=sw/k,sh/k
    local l,t=800-w/2,450-h/2
    local focus=cam.focus
    local clip=ui.push_clip_rect and ui.pop_clip_rect
    local id=if cam.active then focus else nil
    local tint=Yard.color(id)
    local bw=math.max(w,h*16/9)
    local bh=bw*9/16
    -- The full-bleed brick is opaque RGB. Painting black under it wastes
    -- one full viewport of fill, especially at 4K and on integrated GPUs.
    if not image("brick",800-bw/2,450-bh/2,bw,bh,1) then
        rect(l,t,w,h,black)
        image("yard",l,t,w,h,.39)
    end
    if id then
        local child=cam.views[id]
        if not child then return end
        local side=if id==3 or id==5 or id==1 then -1 else 1
        local gutter=if side<0 then l else l+w
        image("tape",gutter-(if side<0 then 240 else 290),-128,548,420,.53,tint)
        image("burst",1600-gutter-277,673,574,356,.41,tint)
        if id==3 then image("gang",l-48,430,326,342,.16)
        elseif id==5 then image("people",l+w-293,-16,274,289,.26) end
        rect(l,t,w,h,black,0,.22)
        child.wallTime=v.wallTime
        child.hit=function(name,u,d,width,height)
            if v.hit then v.hit(name,80+u,d,width,height,id) end
        end
        if clip then ui.push_clip_rect(sw/2-720*k,sh/2-450*k,1440*k,900*k) end
        draw(ui,child,angle,{x=0,y=0,z=1,id=id,active=true,title=1})
        if clip then ui.pop_clip_rect() end
        local c=if cam.back then cream else tint
        image("burst",-33,394,138,122,if cam.back then .96 else .46,tint)
        line(59,448,14,453,c,7)
        line(12,453,38,430,c,6)
        line(10,452,39,471,c,7)
        line(18,460,49,477,c,2)
        return
    end
    image("tape",l-350,-244,860,752,.49,tints[1])
    image("burst",l+w-296,508,577,515,.75,tints[7])
    local z=cam.z
    local function X(x) return 800+x*z end
    local function Y(y) return 450+y*z end
    local function visible(x,y,rx,ry)
        return X(x+rx)>l and X(x-rx)<l+w and Y(y+ry)>t and Y(y-ry)<450+h/2
    end
    local function paint(name,x,y,u,d,a,c)
        if visible(x,y,u*.5,d*.5) then image(name,X(x-u*.5),Y(y-d*.5),u*z,d*z,a,c) end
    end
    paint("king",0,-7,437,437,1)
    paint("shrimp",101,223,98,83,.96)
    local event=v.conflict
    if v.alert then label(v.alert,X(-416),Y(320),832*z,tints[1],face(35*z,3),.5)
    elseif event then
        label(event.attacker.."   /   "..(event.time or "Live"),X(-420),Y(296),840*z,tints[1],face(32*z,3),.5)
        label(event.place,X(-420),Y(340),840*z,cream,face(31*z,3),.5)
    end
    label("Perpetuity",X(-425),Y(-386),850*z,cream,face(85*z,3),.5)
    if v.switchKey then
        local over=cam.pointer.hover=="layout"
        local tone=if over then cream else tints[4]
        label("Experimental",570,144,192,cream,face(25,true),1)
        line(784,145,774,170,cream,3,.8)
        label(v.switchKey.."   Use Classic",796,144,232,tone,face(24,true))
        line(796,176,if over then 1016 else 979,173,tone,if over then 4 else 2,.94)
        if v.switchError then label(v.switchError,430,829,740,tints[4],face(24,true),.5) end
    end
    local native=ui.draw_line
    local ox,oy,scale=sw/2,sh/2,k*z
    if not native then ox,oy,scale=800,450,z end
    for _,id in ipairs(order) do
        local r=regions[id]
        if not r then continue end
        local side=if r.x<0 then -1 else 1
        local tag=hub[id]
        local cx,cy=X(tag.x),Y(tag.y)
        local span=262*z
        local c=Yard.color(id)
        local sign=math.sign(r.y)
        local y=sign*236
        local rise=if sign==0 then -12*side else sign*137
        local a=if focus==id then .95 else .74
        paint("burst",side*567,y+rise*.57,254,186,a,c)
        local p=arrows[id]
        if not p or p.ox~=ox or p.oy~=oy or p.scale~=scale then
            p=arrowShape(side,sign,y,rise,c,ox,oy,scale)
            arrows[id]=p
        end
        strokes(p,line,native,if focus==id then cream else c,a)
        if focus==id then image("news-mark",cx-span*.61,cy-span*.3,span*1.22,span*.6,.8,c) end
        mark(image,label,face,id,tabs[id],cx,cy,span,c,1)
    end
end
local undertone={[1]={.245,.047,.02},[3]={.229,.012,.11},[4]={.185,.122,.008},
    [5]={.088,.135,.01},[6]={.185,.14,.1},[7]={0,.068,.047}}
function Yard.section(v,tabs,rect,dot,line,label,face,image,left,top,W,H)
    local id=if v.team or v.naming then 3 elseif v.people or v.inspect then 5 elseif v.legend then 4 else v.tab
    local c=Yard.color(id)
    local t=v.wallTime or 0
    rect(left,top,W,H,black)
    local shade=undertone[id] or black
    image("yard",left,top,W,H,1)
    rect(left,top,W,H,shade,0,if id==7 then .54 else .135)
    if v.explore or v.teamWall or v.news or v.inbox or v.people or v.settings then
        rect(left,top,W,H,black,0,.31)
        if id==7 then drizzle(t,left,top,W,H,line,image) end
        image("shrimp",left+W-64,top+H-54,54,46,.91)
        return
    end
    -- Pigment lives under the stencil. It never multiplies live faction colors.
    if id~=7 then
        image("tape",left-W*.115,top-H*.24,W*.60,H*.68,if id==6 then .36 else .79,c)
        image("tape",left+W*.76,top+H*.55,W*.45,H*.69,if id==6 then .24 else .65,c)
    end
    image("shrimp",left+W-84,top+H-74,67,47,.87,c)
    if id==7 then
        drizzle(t,left,top,W,H,line,image)
    elseif id==1 or id==3 or (id==5 and v.linkedHeadline) then
        local asset=if id==1 then "john" elseif id==3 then "gang" else "people"
        local w=if id==1 then 452 else math.clamp(-left+45,273,636)
        local x=if id==1 then -40 else math.max(left+1,23-w)
        local y=if id==1 then 158+math.sin(t*1.8)*3 else math.min(787-w,if id==3 then 276 else 250)
        image("burst",x-w*.16,y-w*.11,w*1.3,w*1.35,.74,c)
        image(asset,x,y,w,w*(if id==1 then 1.25 else 1.05),.978)
        if id==1 then image("burst",x+255,y+176,175,163,.32+.24*math.sin(t*2.65),c) end
    end
    local detail=check(v)
    if id==1 then
        mark(image,label,face,1,tabs[1],145,35,353,c)
        label("John Dog",345,8,403,c,face(44,3))
    elseif id==5 and not v.linkedHeadline then
        mark(image,label,face,5,tabs[5],142,30,345,c)
    elseif id==3 or id==5 then
        local w=math.clamp(-left+19,219,391)
        mark(image,label,face,id,tabs[id],math.max(left+w*.5+10,24-w*.5),68,w,c)
        if detail then label(detail,55,-1,909,c,face(44,3)) end
    else
        mark(image,label,face,id,tabs[id],145,28,if id==4 then 248 else 343,c)
        if detail and not v.news then label(detail,337,2,732,c,face(44,3)) end
    end
end
-- Each branch leaves the center in its own direction. Further choices have
-- distinct destinations. A new row or a different value is the same wall.
local heading={[1]={-1,-1},[3]={-1,0},[4]={-1,1},[5]={1,-1},[6]={1,0},[7]={1,1}}
function Yard.place(v)
    if v.tabs then return 0,0,0,0 end
    local id=v.tab
    if id==1 then
        -- All bounty sheets occupy the same spot.
        if v.pane=="text" then return 12,2,0,-1 end
    elseif id==3 then
        if v.naming then return 31,3,-1,0 end
        local team=v.team
        if team then
            if team.cash and (team.cash.picking or team.cash.review) then
                if team.cash.confirm then return 32,4,-1,0 end
                return 33,3,-1,0
            end
            if team.posting or team.manage then return 34,3,-1,0 end
            -- Cash and style controls are inline.
            return 3,1,-1,0
        end
    elseif id==4 then
        if v.legend then return 47,2,0,1 end
        if v.explore then return 41,2,1,0 end
        if v.atlas and v.atlas.selectedSite then return 42,2,-1,0 end
        if v.tree then return 43,2,0,1 end
        if v.timeline then return 44,5,0,1 end
        if v.raidOrder or v.team then return 45,5,-1,0 end
        if v.siteAction then return 46,4,-1,0 end
        if v.ops then return 47,3,0,1 end
    elseif id==5 then
        if v.inspect then return 51,3,1,0 end
        if v.record then return 52,2,1,-1 end
        if v.find then return 5,1,1,-1 end
    elseif id==6 then
        if v.inspect then return 61,3,1,0 end
        if v.linkedHeadline then return 62,2,1,0 end
    elseif id==7 then
        if v.featureGroups then return 71,2,0,1 end
    end
    local way=heading[id] or heading[1]
    return id,1,way[1],way[2]
end
function Yard.travel(a,b)
    local old,depth,bx,by=Yard.place(a)
    local new,level,dx,dy=Yard.place(b)
    if old==new then return 0,0 end
    if old==0 or new==0 then
        local way=heading[if old==0 then b.tab else a.tab] or heading[1]
        local sign=if old==0 then 1 else -1
        return way[1]*sign,way[2]*sign
    end
    if old>=301 and new>=301 then return if (new-old)%6==1 then 1 else -1,0 end
    if depth>level then return -bx,-by end
    return dx,dy
end

-- Offset every native drawing primitive together. The clip is only the cut
-- between adjacent pieces of the mural, and never paints a border.
local function tile(ui,v,angle,draw,x,y,w,h)
    local l,r=math.max(0,x),math.min(w,x+w)
    local a,b=math.max(0,y),math.min(h,y+h)
    if r<=l or b<=a then return end
    ui.push_clip_rect(l,a,r-l,b-a)
    local shift={
        viewport_size=ui.viewport_size,load_font=ui.load_font,measure_text=ui.measure_text,
        draw_rect=function(u,z,...) ui.draw_rect(u+x,z+y,...) end,
        draw_line=function(u,z,s,t,...) ui.draw_line(u+x,z+y,s+x,t+y,...) end,
        draw_text=function(u,z,...) ui.draw_text(u+x,z+y,...) end,
    }
    if ui.draw_image then
        shift.draw_image=function(name,u,z,...) return ui.draw_image(name,u+x,z+y,...) end
    end
    draw(shift,v,angle)
    ui.pop_clip_rect()
end
-- Both levels share a wall coordinate system. The camera moves toward
-- the selected piece while the lettering resolves into its working detail.
local overview,region,camera
local function zoom(ui,v,angle,draw)
    local w,h=ui.viewport_size()
    local t=v.wallTime or 0
    if v.tabs then overview=v else region=v end
    local target=if v.tabs then 0 else 1
    if not camera or t<camera.t then camera={level=target,t=t} end
    local step=math.clamp((t-camera.t)/.27,0,1)
    camera.t=t
    camera.level+=math.clamp(target-camera.level,-step,step)
    if not overview or not region or camera.level==target then
        v.inTransit=nil
        return draw(ui,v,angle)
    end
    local k=math.min(w/1600,h/900)
    local a=places[region.tab] or places[1]
    local q=camera.level
    q=q*q*(3-2*q)
    local function layer(view,z,mix,x,y)
        local function X(u) return (u-w/2)*z+w/2+x end
        local function Y(u) return (u-h/2)*z+h/2+y end
        local proxy={
            viewport_size=ui.viewport_size,load_font=ui.load_font,measure_text=ui.measure_text,
            draw_line=function(u,b,s,d,r,g,c,o,m) ui.draw_line(X(u),Y(b),X(s),Y(d),r,g,c,o*mix,m*z) end,
            draw_rect=function(u,b,s,d,r,g,c,o,m) ui.draw_rect(X(u),Y(b),s*z,d*z,r,g,c,o*mix,(m or 0)*z) end,
            draw_text=function(u,b,str,r,g,c,o,...) ui.draw_text(X(u),Y(b),str,r,g,c,o*mix,...) end,
        }
        if ui.draw_image then proxy.draw_image=function(name,u,b,s,d,r,g,c,o)
            return ui.draw_image(name,X(u),Y(b),s*z,d*z,r,g,c,o*mix)
        end end
        if ui.push_clip_rect then
            proxy.push_clip_rect=function(u,b,s,d) ui.push_clip_rect(X(u),Y(b),s*z,d*z) end
            proxy.pop_clip_rect=ui.pop_clip_rect
        end
        local copy=table.clone(view)
        copy.inTransit=true
        if view~=v then copy.hit=function() end end
        draw(proxy,copy,angle)
    end
    local dx,dy=(a[1]-800)*k,(a[2]-450)*k
    local z=1+2.4*q
    layer(overview,z,1,-dx*q*z,-dy*q*z)
    layer(region,z/3.4,q,dx*(1-q),dy*(1-q))
end
local last,slide
function Yard.transition(ui,v,angle,draw)
    if v.pointer and v.open and v.wall and not v.talk then
        if not ui.push_clip_rect or not ui.pop_clip_rect then return draw(ui,v,angle) end
        return zoom(ui,v,angle,draw)
    end
    camera=nil overview=nil region=nil
    if not v.open or not v.wall or v.talk or v.live and v.live.show or not ui.push_clip_rect or not ui.pop_clip_rect then
        last=nil slide=nil
        return draw(ui,v,angle)
    end
    local t=v.wallTime or 0
    if last and t>=(last.wallTime or 0) then
        local x,y=Yard.travel(last,v)
        if x~=0 or y~=0 then
            local duration=if last.tabs or v.tabs then .25 else .19
            local start=t
            if slide and Yard.place(slide.from)==Yard.place(v) then
                start=t-duration*math.clamp(1-(t-slide.start)/slide.duration,0,1)
            end
            slide={from=last,x=x,y=y,start=start,duration=duration}
        end
    else slide=nil end
    last=v
    if not slide or t-slide.start>=slide.duration then slide=nil return draw(ui,v,angle) end
    local w,h=ui.viewport_size()
    local p=math.clamp((t-slide.start)/slide.duration,0,1)
    p=p*p*(3-2*p)
    local dx,dy=slide.x*w,slide.y*h
    local x,y=math.round(-p*dx),math.round(-p*dy)
    if dx~=0 and dy~=0 then
        ui.draw_rect(0,0,w,h,.045,.065,.075,1,0)
        if ui.draw_image then
            ui.draw_image("InPerpetuityWalls/yard.png",x+dx,y,w,h,.83,.83,.83,1)
            ui.draw_image("InPerpetuityWalls/yard.png",x,y+dy,w,h,.83,.83,.83,1)
        end
    end
    tile(ui,slide.from,angle,draw,x,y,w,h)
    tile(ui,v,angle,draw,x+dx,y+dy,w,h)
end
-- Live view leaves the whole scene visible. Float a two-stroke mark above
-- the person, reversing it underneath if there is too little headroom.
function Yard.live(a,sw,sh,k,l,t,line,label,face)
    local cx=((a.x+a.w*.5)*sw-l)/k
    local y=(a.y*sh-t)/k
    local below=y<102
    local tip=if below then y+a.h*sh/k else y
    local dy=if below then 1 else -1
    local tx=math.clamp(cx,245,1195)
    local ty=if below then tip+22 else tip-94
    for _,side in ipairs({-1,1}) do
        local x=cx+side*11
        line(cx,tip,x,tip+dy*14,black,8)
        line(cx,tip,x,tip+dy*14,tints[5],4)
    end
    label(a.name,tx-242,ty,484,cream,face(32,3),.5,true)
    label(tostring(math.floor(a.distance+.5)).." m",tx-126,ty+43,252,tints[5],face(22,true),.5,true)
end
return Yard
