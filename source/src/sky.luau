-- The night sky is a navigation graph. Decoration is deterministic and never draws campaign RNG.
local Sky={}
Sky.branches={
    [1]={"Contracts","Inbox","Oldest letter"}, [3]={"Crew","Style","Funds"},
    [4]={"Owners","Sites","Locate"}, [5]={"People","Rivals","Dead"},
    [6]={"News","Oldest story"}, [7]={"Options","Language","Campaign saving"}
}
local ivory,ice,brass,fog,sea={1,.96,.86},{.48,.9,.93},{1,.69,.34},{.63,.71,.8},{.1,.25,.34}
local night={.018,.027,.064}
local tau=math.pi*2
local patterns={
    -- Paper plane, crown, lodestar, paired profiles, radio mast, sextant
    [1]={223,254,{-76,-13,75,-48,20,53,-12,21,-37,36,-31,7,-76,-13},{-31,7,75,-48,-12,21}},
    [3]={446,107,{-68,-29,-29,7,0,-50,32,3,68,-37,45,37,-43,40,-68,-29},{-46,25,4,21,48,23}},
    [4]={997,147,{-69,11,-18,-8,26,-63,19,-14,74,-14,22,9,-20,55,-14,16,-69,11},{-20,55,3,0,26,-63}},
    [5]={1219,404,{-72,43,-58,8,-27,-2,-44,-28,-36,-57,-3,-61,9,-23,-5,-7,28,21,38,53,-72,43},{19,-40,41,-52,60,-28,48,-8,76,16,79,38,37,41}},
    [6]={1095,646,{-68,42,-35,36,0,-32,38,46,69,48},{-23,13,29,24,-6,-12,0,-32},{-33,-51,-48,-28,-36,-7},{28,-58,44,-39,39,-14}},
    [7]={270,610,{-73,6,-25,-55,55,4,23,41,-22,45,-73,6},{-58,-14,-17,18,27,10,50,-16},{-34,27,27,-36}}
}
local function spoke(x,y,a,r) return x+math.cos(a)*r,y+math.sin(a)*r end
local function burst(line,dot,x,y,r,c)
    line(x-r,y,x+r,y,c,1.3) line(x,y-r*1.5,x,y+r*1.5,c,1.3)
    dot(x,y,r*.38,c) dot(x,y,r*.16,ivory)
end
function Sky.draw(v,tabs,order,rect,dot,line,label,face)
    local t=v.starlight or 0
    local active=v.tab
    local c=patterns[active]
    if not c then return end
    local function text(s,x,y,w,col,n,b) label(s,x-w/2,y,w,col,face(n,b or true),.5) end
    local function path(x,y,p,col,weight,k)
        k=k or 1
        for i=3,#p,2 do line(x+p[i-2]*k,y+p[i-1]*k,x+p[i]*k,y+p[i+1]*k,col,weight) end
    end
    local function orbit(x,y,rx,ry,angle,start,finish,steps,col,w)
        local u,z
        for i=0,steps do
            local a=start+(finish-start)*i/steps
            local px=x+math.cos(a)*rx
            local py=y+math.sin(a)*ry+(px-x)*angle
            if u then line(u,z,px,py,col,w) end
            u,z=px,py
        end
    end
    -- A luminous marine horizon. Repeat only the small stars, keeping the landmarks fixed.
    for i=1,26 do
        local h=i/26
        rect(-1800,315+i*23,5040,24,{.018+.109*h*h,.027+.068*h,.064+.151*h},0,.88)
    end
    for i=1,175 do
        local x,y=(i*79.11+i*i*3.1)%1670-115,(i*i*31.11+i*15.3)%809-49
        if i%17==0 then burst(line,dot,x,y,2.9+math.sin(t*1.5+i),fog)
        else dot(x,y,if i%6==0 then 1.85 else 1.12,if i%4==0 then fog else sea) end
    end
    orbit(717,400,535,292,.146,0,tau,75,sea,1.3)
    orbit(717,400,572,312,.146,-2.65,-.18,27,sea,1)
    orbit(717,400,572,312,.146,.52,2.92,29,sea,1)
    local a=t*.14
    local sx=717+535*math.cos(a)
    burst(line,dot,sx,400+292*math.sin(a)+(sx-717)*.146,5,ice)
    local mx,my=717,346
    for i=1,7 do rect(mx-172+i*9,my-172+i*9,344-i*18,344-i*18,ice,175-i*9,.022) end
    dot(mx,my,109,{.97,.64,.37}) dot(mx+9,my-8,106,{.066,.13,.188})
    orbit(mx,my,124,124,0,-1.86,2.4,42,brass,1.2)
    for i=0,44 do
        local b=i*tau/45
        local x,y=spoke(mx,my,b,137)
        local u,z=spoke(mx,my,b,if i%5==0 then 151 else 141)
        line(x,y,u,z,if i%5==0 then brass else sea,1.4)
    end
    -- Wings built feather by feather around the moon.
    local flap=math.sin(t*.91)*6
    for i=0,10 do
        local sx,sy=658+i*6,332+i*1.6
        local u,z=493+i*13,233+i*2+flap
        path(0,0,{sx,sy,u+27,z+38-i*2,u,z,sx+7,sy-7},if i%3==0 then ivory else ice,1.65)
        path(0,0,{706+i*2,323+i*2,773+i*11,195+i*4-flap,767+i*9,231+i*4,696+i*3,362},if i%3==0 then ivory else ice,1.5)
    end
    path(0,0,{482,403,637,346,678,332,715,344,785,310,814,272,843,268,921,293,839,284,817,319,738,369,673,364,507,427},ivory,3)
    path(0,0,{499,417,642,356,714,351,736,360,806,307,823,281,843,276,886,284},brass,2)
    path(0,0,{570,403,625,366,667,354,694,364,642,379,570,403},ice,2)
    for _,p in ipairs({{717,344},{637,346},{738,369},{835,277},{811,314},{673,364}}) do burst(line,dot,p[1],p[2],5,ivory) end
    -- The selected star extends its flight path to the central bird.
    local dx,dy=c[1]-mx,c[2]-my
    for i=1,13 do
        local k=.47+i*.024
        dot(mx+dx*k,my+dy*k,if (math.floor(t*12)%13)==i-1 then 3 else 1.4,brass)
    end
    for _,id in ipairs(order) do
        local g=patterns[id]
        local x,y=g[1],g[2]
        local on=id==active
        local k=if on then 1.05+.1*(v.slide or 1) else .87
        if on then
            for j=1,5 do rect(x-111+j*11,y-111+j*11,222-j*22,222-j*22,brass,112-j*11,.036) end
            orbit(x,y,108,93,-.2,t*.27,t*.27+4.55,37,brass,1.5)
            orbit(x,y,113,99,-.2,t*.27+4.7,t*.27+6.11,14,brass,1)
        end
        for n=3,#g do
            local p=g[n]
            path(x,y,p,if on then brass else {.33,.61,.71},if on then 2.8 else 1.7,k)
            for j=1,#p,2 do
                local u,z=x+p[j]*k,y+p[j+1]*k
                if j%6==3 then burst(line,dot,u,z,if on then 8 else 5,if on then brass else ice)
                else dot(u,z,if on then 4.1 else 2.8,ivory) end
            end
        end
        text(tabs[id],x,y+(if on then 99 else 64),302,if on then brass else ivory,if on then 33 else 26,2)
    end
    text("P E R P E T U I T Y",717,459,475,ivory,43,2)
    local routes=Sky.branches[active]
    local col=v.star or 1
    local spread=206
    for i,s in ipairs(routes) do
        local x=717+(i-(#routes+1)/2)*spread
        local y=548+math.abs(717-x)*.112
        local on=i==col
        line(717,518,x,y,if on then brass else sea,if on then 2.8 else 1.8)
        if on then burst(line,dot,x,y,9,brass) else dot(x,y,4,fog) end
        text(if active==4 and i==3 and v.starFocus then v.starFocus else s,x,y+14,201,if on then brass else fog,if on then 24 else 20)
    end
    local unit=({[1]="Letters",[3]="Roster",[4]="Sites held",[5]="People",[6]="News"})[active]
    local n=if active==5 then v.total else v.starCount and v.starCount[active]
    if v.alert then text(v.alert,717,658,540,brass,19)
    elseif v.conflict then
        local h=v.conflict
        text(h.time or "Live",717,637,210,{1,.55,.45},28)
        text(h.attacker.."   /   "..h.place,717,675,504,ivory,20)
    elseif n and unit then
        local detail=if active==1 then v.subject elseif active==3 then v.crewLabel elseif active==4 then v.starFocus
            elseif active==5 then v.people and v.people[v.selected] and v.people[v.selected].name
            elseif active==6 then v.news and v.news[v.history] and v.news[v.history].headline else nil
        if n==1 and active==1 then unit="Letter" end
        text(unit,717,642,330,fog,18)
        local pts=math.min(n,11)
        if pts>0 then
            if pts>1 then line(717-(pts-1)*15,681,717+(pts-1)*15,681,sea,1) end
            for i=1,pts do
                local x=717+(i-(pts+1)*.5)*30
                if i==1 then burst(line,dot,x,681,5,ice) else dot(x,681,3,ice) end
            end
        end
        if detail then text(detail,717,701,550,ivory,21)
        else text(tostring(n),717,698,182,ice,26,2) end
    elseif v.crewLabel then text(v.crewLabel,717,659,458,fog,20) end
    -- Coastal silhouette and pin lights.
    rect(-1800,841,5040,300,night)
    for i=-10,70 do
        local x=i*29-162
        local h=(i*17+i*i*17)%52+8
        rect(x,846-h,31,h,night)
        if h>32 then rect(x+5,840-h,20,6,night) end
        if i%4==0 then line(x+12,842-h,x+12,824-h,night,2) dot(x+12,824-h,1.8,brass) end
        if i%3==0 then rect(x+4,854-h,5,3,fog) rect(x+13,854-h,5,3,brass) end
    end
    local function key(x,k,s)
        label(k,x,861,130,brass,face(21,true),1)
        label(s,x+145,861,220,ivory,face(21,true))
    end
    key(0,if v.buttons then "D-pad" else "Q / E","Travel")
    key(315,if v.pad then "D-pad up" else "Up","Branch")
    key(651,if v.buttons then v.buttons.accept else "Enter","Open")
    key(998,if v.buttons then v.buttons.back or "B" else "Backspace","Close")
end
function Sky.live(a,sw,sh,k,l,t,rect,line,label,face)
    local x,y=(a.x*sw-l)/k,(a.y*sh-t)/k
    local w,h=a.w*sw/k,a.h*sh/k
    local left,top=-l/k,-t/k
    local right,bottom=(sw-l)/k,(sh-t)/k
    rect(left,top,right-left,y-top,night,0,.8)
    rect(left,y+h,right-left,bottom-y-h,night,0,.8)
    rect(left,y,x-left,h,night,0,.8)
    rect(x+w,y,right-x-w,h,night,0,.8)
    for _,i in ipairs({0,1}) do for _,j in ipairs({0,1}) do
        local u,z=x+w*i,y+h*j
        line(u,z,u+18*(1-2*i),z,brass,3)
        line(u,z,u,z+18*(1-2*j),brass,3)
    end end
    local tx=math.clamp(x+w/2,245,1195)
    local ty=if y+h>752 then math.max(-14,y-89) else y+h+14
    label(a.name,tx-242,ty,484,ivory,face(32,true),.5,true)
    label(tostring(math.floor(a.distance+.5)).." m",tx-126,ty+43,252,brass,face(22,true),.5,true)
end
-- The news archive is a short-wave receiver. Each item sits on a tuning mark.
function Sky.news(v,rect,dot,line,label,face,para,width)
    local function path(x,y,p,c,w)
        for i=3,#p,2 do line(x+p[i-2],y+p[i-1],x+p[i],y+p[i+1],c,w) end
    end
    local p=v.news[v.history]
    local coral={1,.53,.37}
    local on=if p and p.signal then coral else brass
    local t=face(43,2)
    label("Leonida News",60,118,427,ivory,t)
    line(58,182,1382,182,on,3)
    line(58,189,1382,189,on,1)
    if not p then label("No activity yet",360,423,720,fog,face(31,2),.5) return end
    local a=v.first or 1
    local k=a+v.history-1
    label(p.topic or p.who,506,134,454,on,face(22,true),.5)
    label(p.age,1094,134,288,ivory,face(22,true),1)
    local title=p.headline or p.place or p.who
    local endY=para(title,59,216,953,ivory,t,47,2)
    if p.place and not title:find(p.place,1,true) then
        label(p.place,61,endY+3,948,ice,face(20,true))
        endY+=32
    end
    local cap=if v.earlier then 509 else 599
    local reserve=if p.context then 75 else 0
    local compact=width(p.body,face(26))>900*math.floor((cap-reserve-endY-16)/33)
    local pitch=if compact then 25 else 33
    local rows=math.max(1,math.floor((cap-reserve-endY-16)/pitch))
    endY=para(p.body,62,endY+16,945,ivory,face(if compact then 20 else 26),pitch,rows)
    if p.context then para(p.context,62,endY+8,945,fog,face(20),24,math.max(1,math.floor((cap-endY-8)/24))) end
    if v.earlier then
        line(62,520,1006,520,sea)
        label("Earlier report",62,537,198,on,face(21,true))
        para(v.earlier,264,534,744,ivory,face(22,true),27,2)
    end
    -- Broadcast mast above a printed sunset.
    local x,y=1214,389
    for i=-12,12 do
        local d=math.sqrt(169-i*i)*11
        rect(x-d,y+i*11,2*d,10-math.max(0,i*.6),if i<0 then brass else coral)
    end
    for i=1,5 do
        local h=if i%2==0 then 28 else 45
        local b=x-115+37*i
        rect(b,524-h,34,h,sea)
    end
    for i=1,5 do
        local w=i*9
        local b=298+i*45
        path(0,0,{x-w,b,x+w-9,b-45,x-w+9,b-45,x+w,b,x-w,b},night,3)
    end
    for _,dir in ipairs({-1,1}) do
        line(x,298,x+dir*45,523,night,5)
        for i=1,3 do
            local r=i*16
            path(0,0,{x+r*dir*.65,311-r*.64,x+r*dir,311,x+r*dir*.65,311+r*.64},night,3)
        end
    end
    dot(x,311,7,night) dot(x,311,3,ivory)
    label(string.format("%02d   /   %02d",k,v.total or #v.news),1076,556,276,on,face(26,true),.5)
    line(60,627,1382,627,sea,2)
    for i=0,90 do
        local u=60+i*14.69
        line(u,628,u,if i%5==0 then 652 else 637,fog,1.5)
    end
    for i,r in ipairs(v.news) do
        local b=60+221*(i-1)
        local sel=i==v.history
        if sel then
            line(b,616,b,660,on,4)
            dot(b,615,6,on)
        end
        label(string.format("%02d",a+i-1).."    "..r.age,b,669,204,if sel then on else fog,face(18,true))
        para(r.headline or r.place or r.who,b,702,204,if sel then ivory else fog,face(19,true),23,3)
    end
end
return Sky
