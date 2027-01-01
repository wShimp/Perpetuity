-- Classic uses the tabbed 0.5.16 renderer with the current campaign view model.
-- Only the menu is redrawn here. The HUD and game-facing actions stay shared.
return function(personnel,components,content,shared,Locale)
local Emblems,Team,Figure=content.emblems,content.team,components.figure
local translate=Locale and Locale.text or function(s) return s end

local brand=(function()
-- A compact pen drawing for the corner of the menu. All curves are sampled
-- once. The renderer only needs the same lines and fills as the rest of F3.
local paths={}
local function stroke(p)
    local x,y,w=p[1],p[2],p[3]
    for j=4,#p,5 do
        local cx,cy,u,z,k=p[j],p[j+1],p[j+2],p[j+3],p[j+4]
        local px,py=x,y
        -- Keep all four samples on tight curves. For gentler strokes the
        -- chord error is bounded by bend / (4 * count^2), here <= 0.4 px.
        local bend=math.sqrt((x-2*cx+u)^2+(y-2*cy+z)^2)
        local count=if bend<=6.4 then 2 elseif bend<=14.4 then 3 else 4
        for i=1,count do
            local t=i/count
            local s=1-t
            local a,b=s*s*x+2*t*s*cx+t*t*u,s*s*y+2*t*s*cy+t*t*z
            table.insert(paths,{px,py,a,b,w*s+k*t})
            px,py=a,b
        end
        x,y,w=u,z,k
    end
end
-- P and a single linked lowercase hand, rising slightly over the horizon.
stroke{16,51,2, 17,31,49,27,3, 71,25,61,43,5, 53,56,31,55,2}
stroke{46,33,4, 37,44,25,76,6, 22,82,20,80,1}
local function e(x,y)
    stroke{x-3,y-1,2, x+14,y-7,x+14,y-16,3, x+13,y-21,x+5,y-13,4, x-6,y+4,x+9,y,3, x+13,y-1,x+19,y-9,2}
end
e(44,68)
stroke{63,59,2, 71,45,66,47,3, 61,52,75,50,3, 63,72,79,57,3}
stroke{85,45,4, 75,65,70,81,5, 68,85,66,85,1}
stroke{78,58,2, 93,36,94,48,4, 94,58,82,63,4, 90,65,98,56,2}
e(98,62)
local function cross(x,y)
    stroke{x-2,y-7,2, x+11,y-30,x+12,y-29,4, x-13,y+18,x+8,y-1,4, x+11,y-4,x+13,y-7,2}
    stroke{x-4,y-18,2, x+2,y-19,x+19,y-21,2}
end
cross(117,60)
stroke{131,42,4, 116,73,137,49,4, 140,44,142,41,4, 130,69,149,48,3}
stroke{153,39,4, 139,68,161,46,3}
stroke{156,33,4, 157,32,158,30,4}
cross(162,55)
stroke{176,36,4, 162,68,184,43,4, 187,39,189,35,4, 174,70,165,72,5, 155,72,169,60,2, 187,48,200,38,2}
stroke{42,79,1, 89,63,161,62,4, 113,62,63,75,1}
local rust,amber,peach,shade={.83,.28,.14},{.99,.54,.18},{1,.78,.38},{.12,.083,.073}
local function palm(line,x,y,size,c)
    local function mark(a,b,u,v,w)
        line(x+a*size,y+b*size,x+u*size,y+v*size,c,size*w)
    end
    mark(0,0,-6,26,3) mark(-6,25,-9,56,4)
    for _,p in ipairs({{-12,-14,-25,-5},{-16,-5,-24,12},{-12,6,-12,19},{5,-17,18,-13},{12,-8,23,4},{10,4,14,18},{1,-10,-4,-20}}) do
        mark(0,0,p[1]*.7,p[2]*.75,4)
        mark(p[1]*.7,p[2]*.75,p[1],p[2],3)
        mark(p[1],p[2],p[3],p[4],1.6)
    end
end
return function(rect,dot,line,night,white)
    dot(100,54,47,rust)
    for i=0,5 do
        local y=48+i*8
        local dx=math.sqrt(47^2-(y-54)^2)
        rect(100-dx-1,y,2*dx+2,2+i*.6,night)
    end
    rect(45,89,110,16,night)
    rect(64,79,72,2,amber)
    rect(77,85,42,1.5,peach)
    palm(line,79,26,.92,night)
    palm(line,122,32,.57,night)
    for _,p in ipairs(paths) do line(p[1]+6,p[2]+2,p[3]+6,p[4]+2,shade,p[5]+2.5) end
    for _,p in ipairs(paths) do line(p[1]+5,p[2],p[3]+5,p[4],white,p[5]) end
end
end)()

local navigation=(function()
-- Seven outline symbols at the same optical size, with one moving selection.
return function(v,tabs,rect,dot,line,label,face,ink,muted,white,blue,accent,rail,order)
    local function symbol(i,x,y,c,bg)
        local function stroke(a,b,d,e) line(x+a,y+b,x+d,y+e,c,2.2) end
        local function box(a,b,w,h,r)
            rect(x+a,y+b,w,h,c,r)
            rect(x+a+2,y+b+2,w-4,h-4,bg,math.max(1,r-2))
        end
        local function person(a,b)
            dot(x+a,y+b-5,4.6,c)
            rect(x+a-8,y+b+1,16,9,c,5)
            rect(x+a-8,y+b+6,16,4,c,2)
        end
        if i==1 then
            box(-15,-10,30,21,4) stroke(-13,-7,0,2) stroke(0,2,13,-7)
        elseif i==3 then
            person(7,-1) dot(x-5,y-4,7,bg) rect(x-15,y,20,13,bg,6) person(-5,1)
        elseif i==4 then
            for k=-1,1 do
                local a,b=k*9-4.5,k==0 and -12 or -8
                stroke(a,b,a,b+20) stroke(a,b,a+9,-20-b) stroke(a,b+20,a+9,-b)
            end
            stroke(13.5,-12,13.5,8)
        elseif i==5 then
            box(-11,-13,22,27,5) dot(x,y-4,3.6,c) rect(x-6,y+1,12,7,c,3)
            for k=-1,1 do stroke(-14,k*7,-8,k*7) end
        elseif i==6 then
            box(-13,-11,26,23,3) rect(x-9,y-7,9,8,c,1)
            stroke(3,-6,9,-6) stroke(3,-1,9,-1) stroke(-9,6,9,6)
        else
            for k=-1,1 do
                local a=k*6
                stroke(-13,k*9,13,k*9)
                dot(x+a,y+k*9,4.5,c) dot(x+a,y+k*9,2,bg)
            end
        end
    end
    local x=266
    local widths={[1]=150,[3]=124,[4]=122,[5]=128,[6]=116,[7]=137}
    local function center(index)
        local at=266
        for _,i in ipairs(order) do
            if i==index then break end
            at+=widths[i]+4
        end
        return at+widths[index]*.5
    end
    local old=v.previous or v.tab
    local p=if v.previous then (1-(v.slide or 1))^3 else 0
    local w=widths[v.tab]+(widths[old]-widths[v.tab])*p
    local cx=center(v.tab)+(center(old)-center(v.tab))*p
    local fill=if v.tabs then blue else {.105,.195,.31}
    rect(cx-w/2,13,w,80,fill,20)
    for _,i in ipairs(order) do
        local title=tabs[i]
        local selected=i==v.tab
        local c=if selected then (if v.tabs then white else accent) else muted
        symbol(i,center(i),38,c,if selected then fill else ink)
        label(title,x,60,widths[i],c,face(20,true),.5)
        x+=widths[i]+4
    end
end
end)()

local inbox=(function()
-- The inbox and the open letter deliberately have separate focus.
-- Skim project names on the left without moving the reading position.
return function(v,portrait,rect,dot,line,label,paragraph,face,width,rail,listRow,
    white,body,muted,ink,panel,tile,rule,blue,accent,mint,gold,red,scale,drawContact)
    local sub,em=face(20),face(22,true)
    local pane=v.pane
    local function button(x,w,name,on,destructive)
        if not name then return end
        local cancel=destructive and name~="NO"
        rect(x,707,w,59,if on then (if cancel then {.74,.16,.16} else blue) else tile,20)
        label(name,x+7,724,w-14,if on then white elseif cancel then red elseif destructive then body else accent,face(24,true),.5)
    end
    label("Inbox",49,137,253,white,face(32,true))
    if v.row then label((v.first+v.selected-1).." of "..v.total,290,145,163,muted,sub,1) end
    local reader=face(21)
    local q=v.scroll
    if v.answer then
        label(v.answer.title,51,602,402,gold,em)
        paragraph(v.answer.body,51,637,412,body,sub,24,4)
    else
        label(v.nextJob or v.record,51,605,412,body,em)
        paragraph(v.jobHint or "Newest contracts first",51,645,410,muted,sub,24,3)
    end
    line(51,584,453,584,rule)
    drawContact()
    label(v.broker,606,129,302,white,face(28,true))
    label(v.subject or "No active contract",607,166,578,muted,sub)
    if v.opening then
        line(525,206,1390,206,rule)
        if pane=="text" then rect(505,222,4,289,accent,2) end
        local pen,signature=body,accent
        sub=reader
        local capacity,leading=10,25
        q.capacity=capacity
        local language=Locale and Locale.code
        if q.language~=language or q.scale~=scale or q.font~=sub or q.text~=v.opening[1] or q.closed~=v.closing or q.aside~=v.aside or q.enclosure~=v.enclosure then
            q.language=language
            q.enclosure=v.enclosure
            q.aside=v.aside
            q.scale=scale q.font=sub q.text=v.opening[1] q.closed=v.closing
            local rows={}
            local function push(s,c,align,space)
                table.insert(rows,{s,c,align,space=space})
            end
            local function passage(text,c,align,brief)
                local part=""
                for gap,word in translate(text):gmatch("(%s*)(%S+)") do
                    local t=if part=="" then word else part..gap..word
                    -- Briefs separate the directions from the backstory with two spaces.
                    -- Preserve John's deliberate spacing and the stacked outgoing sign-off.
                    local split=gap:find("\n",1,true) or (brief and gap:find("  ",1,true))
                    if part~="" and (split or width(t,sub,true)>827) then
                        push(part,c,align,split and not align)
                        part=word
                    else part=t end
                end
                if part~="" then push(part,c,align,true) end
            end
            local function letter(p)
                for i=1,3 do passage(p[i],pen) end
                if p==v.opening and v.aside then passage(v.aside,pen) end
                passage(p[4],signature,if p.outgoing then 1 else nil)
                if p==v.opening and v.enclosure then passage(v.enclosure,pen,nil,true) end
            end
            letter(v.opening)
            if v.closing then
                push("",rule)
                push(translate("Completion"),signature,nil,true)
                letter(v.closing)
            end
            -- Fit even the densest ten-line window. Keep the same rhythm as it scrolls.
            local breaks,peak=0,1
            for i=1,#rows-1 do
                if rows[i].space then breaks+=1 end
                if i>=capacity and rows[i-capacity+1].space then breaks-=1 end
                peak=math.max(peak,breaks)
            end
            q.gap=math.min(11,math.floor((290-leading*capacity)/peak))
            q.rows=rows q.last=math.max(0,#rows-capacity)
            q.at=math.clamp(q.at,0,q.last)
        end
        local y=221
        for i=q.at+1,math.min(#q.rows,q.at+capacity) do
            local row=q.rows[i]
            if row[2]==rule then line(526,y+12,1362,y+12,rule)
            else label(row[1],526,y,830,row[2],sub,if row[3] then 1 else nil,true) end
            y+=leading+(if row.space then q.gap else 0)
        end
        rail(1389,224,283,capacity,q.at+1,#q.rows)
        if q.last>0 then
            label((q.at+1).." - "..math.min(#q.rows,q.at+capacity).." of "..#q.rows,1204,166,183,if pane=="text" then accent else muted,face(18),1)
        end
        local j=v.contract
        if j then
            rect(515,525,882,167,panel,18)
            label(j.name,535,538,539,white,face(26,true))
            label("Base fee   "..j.base,1084,542,291,body,face(20),1)
            label(j.site,535,574,510,body,em)
            label(j.group.."     "..j.distance,1047,575,326,muted,face(20),1)
            line(535,609,1376,609,rule)
            for i,s in ipairs(j.extras) do
                local f=if width(s,face(20))>414 then face(18) else face(20)
                label(s,if i==1 then 535 else 959,620,418,if s:sub(1,4)=="Lost" then red elseif s:sub(1,7)=="Pending" then gold else mint,f)
            end
            if j.memory then paragraph(j.memory,50,716,404,body,face(18),21,3) end
            if j.tier then
                label("Target intel",535,655,137,gold,face(20,true))
                label((j.tier+1).."x health, improved aim, protection and stamina",677,655,699,body,face(20))
            end
            label(if v.primary then "Available" else "Earned",526,725,124,muted,em)
            label(j.total,655,718,221,mint,face(32,true))
        elseif v.place then
            line(526,526,1390,526,rule)
            label(v.row.name,526,551,856,white,face(28,true))
            label(v.place,526,594,856,body,face(23))
            if v.amount then
                label((if v.row.hunt then "Paid" elseif v.street then "Street" else "Base").."   /   $"..v.amount.." earned   /   "..v.count.." of 2 bonuses",526,638,855,mint,face(23))
            end
        end
        if v.primary then
            if v.retrySpawn then
                button(802,165,v.primary,pane=="actions" and v.choice==0)
                button(979,169,"Retry spawn",pane=="actions" and v.choice==1)
                button(1160,237,v.secondary,pane=="actions" and v.choice==2,true)
            else
                button(922,214,v.primary,pane=="actions" and v.choice==0)
                button(1150,247,v.secondary,pane=="actions" and v.choice==1,true)
            end
        elseif v.assessment or (v.pending and not j) then
            local x=if j then 855 else 526
            paragraph(v.assessment or v.pending,x,709,1392-x,if v.pending then gold else muted,face(20),23,3)
        end
    else
        paragraph(v.empty,528,237,823,body,face(23),32,4)
    end
    for i,r in ipairs(v.inbox) do
        local y=188+(i-1)*78
        listRow(i,v.selected,y,425,74,pane~="list")
        local live=r.status=="Offer" or r.status=="Active"
        if live then dot(57,y+22,5,if i==v.selected and pane=="list" then white elseif r.status=="Offer" then accent else mint) end
        label(r.name,73,y+9,if live then 272 else 364,white,em)
        if live then label(r.status,351,y+10,94,if r.status=="Offer" then accent else mint,face(20,true),1) end
        label(r.num,73,y+41,39,muted,face(18,true))
        label(r.place or r.status,115,y+39,334,if live then body else muted,face(20))
    end
    rail(476,192,378,#v.inbox,v.first,v.total)
end
end)()

local familyview=(function()
-- Families. One spread keeps the finances and the selected officer in view.
return function(v,rect,line,dot,label,paragraph,headingFit,face,width,badge,colors,ink,panel,rule,white,body,muted,focusBlue,mint,red,gold,pink,lilac,officerPerk,management,locator)
    local t=v.tree
    local posts=t.posts
    local n=#posts
    local accent=colors[t.id] or mint
    local small,normal,bold=face(20),face(23),face(22,true)
    local function dollars(value)
        local digits=tostring(math.abs(value))
        local first=digits:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
        return (if value<0 then "-$" else "$")..first
    end

    rect(1,108,451,681,panel,0,.66)
    line(452,108,452,789,rule)
    headingFit(v.title,36,129,380,accent,37)
    paragraph((t.profile or ""):gsub("%s+/%s+"," / "),37,182,380,body,small,24,2)
    line(36,249,416,249,rule)
    local function stat(x,title,value)
        label(title,x,270,132,muted,small)
        label(tostring(value),x,297,127,white,face(32,true))
    end
    stat(36,"Sites",t.siteCount or n)
    stat(168,"Members",t.members)
    stat(306,"Supplies",t.supply)
    local function pair(y,title,value,c)
        label(title,36,y,158,muted,small)
        label(value,196,y,220,c,bold,1)
    end
    if t.crew then
        label(t.crewNote,36,357,380,body,small)
    else
        pair(357,"Standing",t.stance or "Independent",body)
    end
    pair(394,"Turf wars",t.results,body)
    local heat=math.clamp(t.pressure or 0,0,10)
    label("Pressure",36,433,131,muted,small)
    for i=1,10 do
        rect(150+21*(i-1),443,17,7,if i>heat then rule elseif heat>=8 then red else gold,3)
    end
    label(heat.."/10",360,430,56,white,small,1)
    line(36,484,416,484,rule)
    label("Reserves",36,506,156,muted,normal)
    headingFit(t.fundsText or dollars(t.reserve),176,494,240,white,37,1)
    local rate=t.rate or 0
    pair(552,"Net per cycle",(if rate>0 then "+" else "")..dollars(rate),if rate<0 then red elseif rate>0 then mint else body)
    pair(589,"Upkeep",dollars(t.upkeep or 0),body)
    line(36,646,416,646,rule)
    label("Last transaction",36,668,380,muted,small)
    if t.cashLabel and t.cashChange then
        local span=math.min(155,width(t.cashChange,bold)+3)
        paragraph(t.cashLabel,36,704,364-span,body,small,25,2)
        label(t.cashChange,416-span,702,span,if t.cashGain then mint else red,bold,1)
    else
        label("No transactions yet",36,704,380,body,small)
    end

    if t.record then
        local d=t.record
        headingFit(if d.cars then "Fleet history" else "Organization history",486,130,690,accent,34)
        label(d.range,1178,142,216,muted,normal,1)
        label(d.summary,487,196,906,body,normal)
        for i,r in ipairs(d.rows) do
            local y=254+(i-1)*127
            line(486,y,1394,y,rule)
            label(r.age,487,y+18,161,muted,small)
            label(r.kind,659,y+16,509,accent,bold)
            if r.count then label(r.count.." held",1178,y+16,216,body,normal,1) end
            paragraph(r.text,487,y+55,905,white,normal,26,2)
        end
        return
    end
    if t.canRecord then
        label((if v.buttons then "X" else "Space").."   /   Family history",37,754,379,mint,small)
    end
    local op=t.operation
    local mapFocus=t.focus==false
    local x,w=478,452
    local left,right=978,1409
    local span=right-left
    line(954,130,954,764,rule)
    local function title(x,text,active)
        label(text,x,129,322,if active then white else body,face(26,true))
        if active then rect(x,165,48,4,accent,2) end
    end
    title(x,"Territory",mapFocus and n>0)
    title(left,if t.crew then "Crew assignments" else "Chain of command",not mapFocus and n>0)
    if locator then
        local project=locator(x,182,w,407,1)
        if op then
            label(op.index.." / "..n,x+w-100,133,100,muted,small,1)
            local dense=n>8
            local u,z
            for _,pin in ipairs(t.pins) do
                local px,py=project(pin)
                px+=pin.dx py+=pin.dy
                if pin.id==op.id then u,z=px,py
                else
                    dot(px,py,if dense then 5.8 else 8,ink)
                    dot(px,py,if dense then 4.3 else 6,accent)
                end
            end
            if u then
                local radius=if dense then 11 else 15
                dot(u,z,radius,ink)
                dot(u,z,radius-1.5,if mapFocus then white else muted)
                dot(u,z,radius-4,ink)
                dot(u,z,radius-6,accent)
                if mapFocus and not dense then
                    for _,s in ipairs({-1,1}) do
                        line(u+s*16,z,u+s*20,z,white,2)
                        line(u,z+s*16,u,z+s*20,white,2)
                    end
                end
            end
            local danger=op.kind=="War" or op.kind=="Planned"
            local status=if op.status~="" then op.status else "Operating"
            if op.timing then status..="   /   "..op.timing end
            local state=if danger then red elseif op.kind=="Takeover" or op.kind=="Objectives" then gold else accent
            dot(x+7,620,5,state)
            label(status,x+22,607,302,state,face(20,true))
            label(op.distance,x+w-125,607,125,body,small,1)
            headingFit(op.site,x,if op.store or op.origin or op.warning then 636 else 646,w,white,30)
            if op.warning then
                paragraph(op.warning,x,686,w,red,small,24,3)
            else
                local note=op.store or op.origin
                if note then label(note,x,676,w,muted,small) end
                line(x,710,x+w,710,rule)
                label(op.leader,x,720,w,body,small)
                label("Income per cycle",x,752,250,muted,face(18))
                label(dollars(op.rate),x+w-185,748,185,mint,bold,1)
            end
        end
    end
    if n==0 then
        headingFit(if t.crew then "No assignments" else "No sites held",left,228,span,white,28)
        paragraph(if t.crew then "Take a site to put a crew member in charge." else "Officers appear here when this family holds a site.",
            left,274,span,muted,small,25,3)
        return
    end
    local selected=math.clamp(t.selected or 1,1,n)
    local chosen=posts[selected]
    label(selected.." / "..n,right-100,133,100,muted,small,1)
    local function status(p)
        if p.unknown then return nil end
        if p.down then return "Down","Down" end
        if p.war then return "War","Turf war" end
        if p.planned then return "Planned","Raid tip" end
        if p.job then return "Contract","Contract" end
        return nil
    end
    -- A short rank tree with a single scroll position. Fixed officers and the
    -- crew leader stay visible as their subordinates pass underneath.
    local rows=6
    local fixed=if t.crew then 0 else math.min(2,n)
    local room=rows-(if t.crew then 1 else fixed)
    local offset=math.clamp(selected-fixed-math.ceil(room/2),0,math.max(0,n-fixed-room))
    local bottom=right-(if n>fixed+room then 12 else 0)
    local function node(i,y,level)
        local p=posts[i]
        local active=i==selected
        local focus=active and not mapFocus
        local role=if p then p.role else "Crew leader"
        local name=if not p then "You" elseif p.due then "Vacant" else p.name
        local mark=if p then status(p) else nil
        local a=left+level*14
        if level>0 then
            line(a-7,y-24,a-7,y+21,rule,2)
            line(a-7,y+21,a+4,y+21,rule,2)
        end
        if active then
            rect(a,y,bottom-a,43,if focus then focusBlue else panel,10)
            if not focus then rect(a,y+10,3,23,accent,2) end
        end
        label(role,a+12,y+11,115,if focus then white elseif level<2 then accent else muted,face(18))
        local edge=bottom-(if mark then 32 else 10)
        headingFit(name,a+126,y+9,edge-a-126,if p and p.due and not focus then muted else white,21,1)
        if mark then badge(mark,bottom-16,y+21,10) end
    end
    local y=183
    if t.crew then node(0,y,0) y+=47 end
    for i=1,fixed do node(i,y,i-1) y+=47 end
    if n>fixed+room then
        local h=room*47-5
        rect(right-4,y,4,h,rule,2)
        rect(right-4,y+h*offset/(n-fixed),4,h*room/(n-fixed),muted,2)
    end
    for i=fixed+1+offset,math.min(n,fixed+room+offset) do
        node(i,y,if t.crew then 1 elseif posts[i].role=="Enforcer" then 3 else 2)
        y+=47
    end
    line(left,475,right,475,rule)
    local m=v.memory
    local kind,activity=status(chosen)
    label(chosen.role,left,490,232,accent,face(20,true))
    if activity then
        label(activity,right-180,490,180,if kind=="War" or kind=="Planned" then red else gold,small,1)
    elseif t.pinned and not chosen.unknown then
        label("Pinned",right-180,490,180,pink,small,1)
    elseif not t.crew and chosen.role=="Enforcer" and (t.lieutenants or 0)>1 and selected>2+t.lieutenants then
        local lead=posts[3+(selected-3)%t.lieutenants]
        if lead and not lead.due and lead.role=="Lieutenant" then
            label("Under "..lead.name,left+114,492,span-114,muted,face(18),1)
        end
    end
    headingFit(if chosen.due then "Vacant" else chosen.name,left,517,span,white,28)
    if chosen.unknown then
        label(if chosen.sought then "Ask a family member for a lead." else "Location unknown. Seek a lead.",
            left,554,span,if chosen.sought then pink else muted,small)
    else
        label(chosen.site,left,554,span,body,small)
    end
    label(t.grudge,left,586,span,body,small)
    local level=tonumber((t.grudge or ""):match("(%d+) / 5$"))
    if level then
        for k=1,5 do rect(right-150+(k-1)*31,595,26,7,if k>level then rule elseif t.crew then mint else gold,3) end
    end
    label(t.trait,left,618,span-76,white,face(20,true))
    if m and m.rival then label("Rival",right-75,618,75,gold,face(20,true),1) end
    local perk=t.temper and (if t.crew then management else officerPerk)[t.temper]
    local detail=face(18)
    y=if perk then paragraph(perk,left,646,span,body,detail,21,2)+3 else 646
    y=paragraph(t.history or "",left,y,span,muted,detail,21,2)+3
    if m and not chosen.unknown and not chosen.due then
        local story=(m.arc~=m.trait and m.arc) or m.latest or m.change or m.turn or m.first
        local room=math.floor((778-y)/21)
        if story and room>1 then
            y=paragraph(story,left,y,span,body,detail,21,math.min(2,room-1))+2
        end
        if m.bond and y<=757 then
            paragraph(m.detail or m.bond,left,y,span,lilac,detail,21,math.floor((778-y)/21))
        end
    end
end
end)()

local atlas=(function()
-- Nudge neighboring pins apart on the same north-up schematic as Operations.
local shift={
    [1]={4,1},[2]={7,6},[3]={-6,-4},[4]={-10,-2},[5]={1,-6},[6]={5,-1},
    [8]={2,-4},[9]={-7,2},[10]={-1,4},[12]={6,-4},[13]={-1,6},
    [15]={-5,-3},[16]={0,-5},[17]={-8,2},[18]={-3,0},[19]={6,1},[29]={4,-2},[30]={-4,2}
}
local actions={"GPS site","Site history","Territory history","Assign Crew"}
local selection={.086,.427,.859}
local water={.078,.12,.134}
return function(v,rect,dot,line,label,face,heading,colors,landBands,coastline,shore,landColor,night,rule,white,muted,pink,badge,
    paragraph,width,rail,listRow,signalColor,mint,gold,text,locator,terrain)
    if v.ops then
        local function icon(p,x,y,r)
            if p.kind=="Operation" or p.kind=="Intel" then
                local id=if p.status=="Home" then "Home" else p.owner
                Emblems.draw(id,x,y,r,colors[p.owner] or muted,rect,dot,line,p.kind=="Intel")
            else badge(p.kind,x,y,r,colors[p.owner]) end
        end
        local row=v.ops[v.selected]
        local battle=if v.conflict and v.conflict.site==row.id then v.conflict else nil
        local kind=if battle then battle.kind else row.kind
        local tone=colors[row.owner] or text
        local signal=signalColor[kind] or tone
        local sub,small,caption=face(23),face(20),face(20,true)
        local title,strong=face(39,true),face(28,true)
        -- Keep the site and its current status in place when opening history.
        -- Give the time a full line, including tomorrow and the countdown.
        local price="$"..row.rate
        local right=1392
        local span=right-math.max(105,width(price,strong))-744
        label(row.site,718,137,span,white,if width(row.site,title)<=span then title else strong)
        label(price,1250,133,142,white,strong,1)
        label("per cycle",1250,165,142,muted,small,1)
        if battle then badge(kind,736,212,16,tone) else icon(row,736,212,16) end
        if battle then
            local when=if battle.overtime then "Turf war   /   Fighting continues"
                elseif battle.kind=="War" then "Turf war   /   "..battle.time.." remaining"
                elseif battle.wait and battle.wait~="" then "Raid at "..battle.time..", "..battle.wait else "Raid pending"
            label(when,768,197,624,signal,if width(when,face(24,true))<=624 then face(24,true) else small)
        else
            local status=if kind=="Takeover" then (if row.owner=="Vacant" then "Handoff pending" else "Claim on exit") else row.status
            local owner=face(24,true)
            local length=math.min(if status=="" then 624 else 392,math.ceil(width(row.label,owner))+1)
            label(row.label,768,197,length,tone,owner)
            if status~="" then
                dot(785+length,212,2.5,muted)
                label(status,802+length,198,590-length,if status=="Home" then text else signal,sub)
            end
        end
        line(718,248,right,248,rule)
        if v.timeline then
            label("Site history",718,267,430,white,strong)
            if (v.totalPosts or 0)>6 then
                label((v.firstPost+1).."–"..(v.firstPost+#v.timeline).." of "..v.totalPosts,1150,272,239,muted,small,1)
            end
            if v.lastHit then label(v.lastHit,718,304,674,muted,small) end
            local stride=if v.lastHit then 71 else 76
            for k,r in ipairs(v.timeline) do
                local y=(if v.lastHit then 342 else 315)+(k-1)*stride
                local c=colors[r.owner] or muted
                local current=k==1 and (v.firstPost or 0)==0
                if k<#v.timeline then line(735,y+18,735,y+18+stride,rule,2) end
                if current then dot(735,y+18,11,c) dot(735,y+18,8,night) end
                dot(735,y+18,5,c)
                local name=r.name or (if r.owner=="Vacant" then "Crew handoff" else "Leadership vacant")
                label(name,763,y,468,if current then white else text,if current then strong else sub)
                label(r.label,763,y+32,468,c,small)
                label(if current then "Current" else r.age,1244,y+6,148,if current then mint else muted,if current then caption else small,1)
            end
            if #v.timeline==1 then label("No changes recorded here yet.",763,418,624,muted,sub) end
        else
            -- Both sides remain visible while choosing an action. Counts refer
            -- to living participants at this location, not the whole faction.
            if battle then
                local function side(top,role,group,count)
                    label(role,718,top,175,muted,caption)
                    if count then label(count.." standing",895,top,154,text,caption,1) end
                    label(group,718,top+25,331,white,if width(group,strong)<=331 then strong else face(24,true))
                end
                side(266,"ATTACKING",battle.attacker,battle.attackers)
                if battle.reserve then label(battle.reserve,718,324,331,gold,small) end
                side(if battle.reserve then 359 else 345,"DEFENDING",battle.defender,battle.defenders)
                paragraph(row.leader,718,if battle.reserve then 419 else 405,331,text,small,23,2)
            else
                local pending=row.owner=="Vacant"
                local objective=kind=="Objectives"
                label(if objective then "SITE OBJECTIVES" elseif pending then "CREW ARRIVES" else "SITE LEADER",
                    718,276,331,if objective or pending then signal else muted,caption)
                if objective then
                    paragraph(row.leader,718,312,331,white,sub,31,4)
                else
                    local role,name=row.leader:match("^(.-)%s+/%s+(.+)$")
                    local vacant=role=="Vacant"
                    local primary=if vacant then role else name or row.leader
                    local y=paragraph(primary,718,309,331,white,strong,33,3)
                    if role then label(if vacant then name else role,718,y+5,331,muted,sub)
                    elseif primary=="Officer unidentified" and kind~="Takeover" then
                        paragraph("Question a member of this group for a lead.",718,y+11,331,muted,small,25,3)
                    end
                end
            end
            for index,name in ipairs(v.mapCommands or actions) do
                if index==4 and not row.owned then
                    if row.owner=="Vacant" then break end
                    name="Order raid"
                end
                local y=475+(index-1)*54
                local active=v.siteAction==index
                if active then rect(706,y,348,51,selection,11)
                elseif index>1 and v.siteAction~=index-1 then line(718,y-2,1043,y-2,rule) end
                local ink=if active then white elseif index==1 then pink else text
                label(name,718,y+12,210,ink,if active or index==1 then face(24,true) else sub)
                if index==1 then
                    label(row.distance,934,y+15,103,if active then white else muted,small,1)
                else
                    local arrow=if active then white else muted
                    line(1029,y+21,1035,y+27,arrow,2)
                    line(1035,y+27,1029,y+33,arrow,2)
                end
            end
            -- North up. Use the same coordinates and symbol as the overview.
            local project=locator(1072,270,320,411,1)
            local sx,sy,hx,hy
            for id,s in ipairs(v.sites) do
                if s.retired or (v.known and not v.known[id]) then continue end
                local x,y=project(s)
                if id==row.id then sx,sy=x,y
                elseif v.conflict and id==v.conflict.site then hx,hy=x,y
                else dot(x,y,4,night) dot(x,y,2.9,if v.owners then colors[v.owners[id]] or muted else muted) end
            end
            if hx and sx and (hx-sx)^2+(hy-sy)^2>35^2 then badge(v.conflict.kind,hx,hy,12) end
            if sx then
                if battle then dot(sx,sy,24,signal) end
                dot(sx,sy,21,night) dot(sx,sy,19,white)
                if battle then badge(kind,sx,sy,15,tone) else icon(row,sx,sy,15) end
            end
            line(718,701,right,701,rule)
            if v.warning then paragraph(v.warning,718,710,674,gold,sub,28,2)
            elseif v.siteAction then
                local hint=if v.hint and v.hint~="" then v.hint else "GPS destination   /   "..(row.store or row.site)
                paragraph(hint,718,715,674,text,sub,27,2)
            else
                badge("War",736,735,14)
                label("Turf war",760,722,164,text,small)
                badge("Planned",953,735,14)
                label("Raid tip",977,722,162,text,small)
                badge("Takeover",1170,735,14)
                label("Takeover",1194,722,195,text,small)
            end
        end
        -- Draw rows last. listRow sets the selected text treatment until the
        -- next row, which must not affect the map or timeline.
        label("Operations",54,137,360,white,strong)
        label(v.first.." - "..(v.first+#v.ops-1).." of "..v.total,418,144,226,muted,small,1)
        local offset=if v.progress then 71 else 0
        if v.progress then
            label(v.progress,54,192,602,mint,face(22,true))
            label(v.exit,54,222,602,text,if width(v.exit,small)>602 then face(18) else small)
            line(47,256,657,256,rule)
        end
        rail(678,198+offset,557-offset,#v.ops,v.first,v.total)
        for i,p in ipairs(v.ops) do
            local y=196+offset+(i-1)*71
            local selected=listRow(i,v.selected,y,617,65,v.siteAction)
            local focused=selected and not v.siteAction
            local color=colors[p.owner] or text
            icon(p,76,y+32,16)
            label(p.site,108,y+4,416,if selected then white else text,face(24,true))
            label(p.distance,530,y+7,110,if focused then white else muted,small,1)
            local state=p.status
            if p.timing and p.timing~="" then
                local event=if p.kind=="Takeover" then (if p.owner=="Vacant" then "Crew" else "Claim")
                    elseif p.kind=="Planned" then "Raid" else "Turf war"
                state=event.." "..p.timing
            end
            label(p.label,108,y+34,264,if focused then white else color,small)
            if state~="" then
                label(state,380,y+34,260,if focused then white else signalColor[p.kind] or muted,caption,1)
            end
        end
        return
    end
    local a=v.atlas
    local small,body,caption=face(20),face(22,true),face(20,true)
    local function x(u) return 70+1.65*u end
    local function y(u) return 137+1.65*u end
    rect(32,135,621,632,water,14,.95)
    local masked=terrain("terrain",x(0),y(0),304*1.65,380*1.65,1)
    if not masked then
        for _,b in ipairs(landBands) do rect(x(b[1]),y(b[2]),1.65*b[3],5.6,landColor) end
    end
    for i=0,8 do
        rect(48+i*72.6,147,1,606,shore,0,.10)
        rect(36,160+i*72.6,605,1,shore,0,.10)
    end
    if not masked then
        for _,p in ipairs(coastline) do
            for j=3,#p,2 do line(x(p[j-2]),y(p[j-1]),x(p[j]),y(p[j+1]),shore,1.6) end
        end
    end
    label("Leonida",54,154,200,white,face(28,true))
    label(a.sites..(if a.sites==1 then " known site" else " known sites"),54,192,209,muted,small)
    -- Place the key clear of the islands, including at smaller UI scales.
    dot(64,614,7,colors.Crew)
    label("Current owner",84,601,168,white,small)
    dot(64,650,10,white)
    dot(64,650,8,night)
    dot(64,650,6,colors.Crew)
    label("Changed hands",84,637,168,white,small)
    label("N",573,158,48,muted,body,.5)
    line(597,188,597,218,muted,2)
    line(589,201,597,188,muted,2)
    line(605,201,597,188,muted,2)
    label("2 km",528,700,82,muted,small,.5)
    local west=606-2000*components.siteView.unit*1.65
    line(west,733,606,733,muted,2)
    line(west,726,west,734,muted,2)
    line(606,726,606,734,muted,2)
    local raidX,raidY,siteX,siteY
    for i,s in ipairs(v.sites) do
        if s.retired or not a.owners[i] or (v.known and not v.known[i]) then continue end
        local d=shift[i]
        local px,py=components.siteView.project(s)
        local u=x(px)+(if d then d[1] else 0)
        local z=y(py)+(if d then d[2] else 0)
        if v.conflict and v.conflict.site==i then raidX,raidY=u,z end
        if i==a.selectedSite then siteX,siteY=u,z end
        local focus=not a.selectedSite and a.selectedOwner==a.owners[i]
        if (a.moves[i] or 0)>0 then dot(u,z,if focus then 11 else 10,white) end
        dot(u,z,if focus then 9 else 8,night)
        local tone=if a.selectedOwner and a.selectedOwner~=a.owners[i] then muted else colors[a.owners[i]]
        dot(u,z,if focus then 7.5 elseif a.selectedOwner then 5.5 else 6.5,tone)
    end
    if v.mapPlayer then
        local px,py=components.siteView.project(v.mapPlayer)
        local u,z=x(px),y(py)
        if u>40 and u<645 and z>143 and z<758 then
            dot(u,z,11,night) dot(u,z,8,white) dot(u,z,5,pink)
            dot(64,688,8,white) dot(64,688,5,pink)
            label("You",84,676,153,white,small)
        end
    end
    if raidX and badge then badge(v.conflict.kind,raidX,raidY,14) end
    if siteX then
        for _,dir in ipairs({-1,1}) do
            line(siteX+dir*14,siteY,siteX+dir*23,siteY,white,3)
            line(siteX,siteY+dir*14,siteX,siteY+dir*23,white,3)
        end
    end
    label("Territory history",716,137,488,white,face(39,true))
    label("CAMPAIGN",1206,151,180,muted,caption,1)
    local n=a.transfers
    local transfers=(if a.partial then "At least " else "")..n..(if n==1 then " takeover" else " takeovers")
    local across=" across "..a.touched..(if a.touched==1 then " site" else " sites")
    label(if a.sites==0 then "No sites discovered yet" elseif n>0 then transfers..across elseif a.partial then "No takeovers on record" else "No known sites have changed hands",718,203,668,white,face(24,true))
    local largest=1
    for _,id in ipairs(a.order) do largest=math.max(largest,a.counts[id]) end
    local note
    if a.sites==0 then
        note="Totals include discovered sites only."
    elseif a.peak>=2 then
        note=(if a.ties>1 then a.ties.." sites tied" else v.sites[a.hot].label).."   /   "..a.peak.." takeovers"..(if a.ties>1 then " each" else "")
    elseif (a.counts.Vacant or 0)>0 then
        note="Awaiting a new owner   /   "..a.counts.Vacant
    else
        note="Site ownership at the start of the campaign and today"
    end
    label(note,718,242,670,muted,small)
    line(718,288,1389,288,rule)
    label("OWNER",748,302,281,muted,caption)
    label("START",1036,302,84,muted,caption,1)
    label("NOW",1150,302,134,muted,caption,1)
    label("NET",1300,302,85,muted,caption,1)
    local loss=if signalColor then signalColor.War else pink
    for k,id in ipairs(a.order) do
        local first,now=a.starting[id],a.counts[id]
        local diff=now-first
        local z=341+(k-1)*34
        local c=colors[id]
        if a.selectedOwner==id then
            rect(706,z-3,693,34,c,7,.18)
            rect(699,z,4,28,c,2)
        elseif not a.selectedOwner and id=="Crew" then rect(706,z-3,693,34,c,7,.10) end
        if Emblems then Emblems.draw(id,728,z+13,12,c,rect,dot,line) else dot(729,z+14,6.5,c) end
        label(a.labels[id],748,z,281,c,if id=="Crew" then body else face(23))
        label(tostring(first),1036,z,84,muted,small,1)
        rect(1150,z+11,80,6,muted,3,.15)
        if now>0 then rect(1150,z+11,math.max(4,80*now/largest),6,c,3,.86) end
        label(tostring(now),1236,z,48,white,body,1)
        label(if diff==0 then "0" else string.format("%+d",diff),1300,z,85,
            if diff>0 then colors.Crew elseif diff<0 then loss else muted,if diff==0 then small else body,1)
    end
    line(718,722,1389,722,rule)
    if a.selectedSite then
        label(v.sites[a.selectedSite].label,718,736,440,white,body)
        label(a.labels[a.selectedOwner],1158,736,230,colors[a.selectedOwner],small,1)
    elseif a.sites==0 then
        label("Visit a gang site to reveal it on your map.",718,736,670,muted,small)
    else
        label(if a.partial then "Earlier transfers are missing from this save." else "A takeover counts once the new owner moves in.",718,736,670,muted,small)
    end
end
end)()

local function makeKeyboard()
local limit=22
local rows={"1234567890","QWERTYUIOP","ASDFGHJKL'","ZXCVBNM-.,","!@$&()_+?="}
local actions={"Case","Space","Backspace","Cancel","Save"}
local last=#rows+1
local function keyAt(s,row,col)
    if row==last then return actions[col] end
    local key=rows[row]:sub(col,col)
    return if s.upper then key else key:lower()
end
return function(s,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac)
    local x,w=120,1200
    label("Crew name",x,137,300,white,heading(31))
    label(s.warning or "Select letters below",x+310,152,w-310,
        if s.warning then pink else muted,face(20),1)
    rect(x,192,w,80,rule,17,.56)
    label(if s.text=="" then "Your crew" else s.text,x+24,209,w-200,
        if s.text=="" then muted else white,face(39,true))
    label(tostring(#s.text).." / "..limit,x+w-144,220,120,
        if #s.text==limit then pink else muted,face(20,true),1)
    local letters,commands=face(28,true),heading(29)
    for row=1,last do
        local command=row==last
        local count=if command then #actions else #rows[row]
        local step=(w+8)/count
        local y=296+(row-1)*74+(if command then 12 else 0)
        for col=1,count do
            local key=keyAt(s,row,col)
            local selected=row==s.row and col==s.col
            local left=x+(col-1)*step
            rect(left,y,step-8,64,if selected then {.086,.427,.859} else rule,13,if selected then 1 elseif command then .4 else .66)
            local color=if selected then white elseif key=="Save" then mint
                elseif command then lilac else white
            label(key,left+8,y+16,step-24,color,if command then commands else letters,.5)
        end
    end
end
end
local crewname=makeKeyboard()

local crewpanel=(function()
local function money(n)
    local digits=tostring(math.abs(n)):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    return (if n<0 then "-$" else "$")..digits
end
local blue,fill,amber={.086,.427,.859},{.105,.111,.14},{1,.77,.32}
local function drawFunds(a,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,atTabs)
    local c=a.cash
    local small,bold=face(20),face(22,true)
    local focused=not a.cursor and not atTabs
    label("Transfer",60,219,350,muted,small)
    label("Available",424,219,202,muted,small,1)
    local function action(y,add,title,detail,amount)
        local active=not c.setting and not c.rows and c.add==add
        local focus=active and focused and not c.picking
        local color=if focus then white elseif add then mint else pink
        if active then rect(40,y,610,88,if focus then blue else rule,15) end
        dot(82,y+44,20,color)
        local sign=if focus then blue else night
        line(73,y+44,91,y+44,sign,3)
        if add then line(82,y+35,82,y+53,sign,3) end
        label(title,122,y+13,346,white,face(24,true))
        label(detail,122,y+48,350,if focus then white else lilac,small)
        label(money(amount),472,y+30,154,color,bold,1)
    end
    action(259,true,"Add to reserves",if c.internal then "From held earnings" else "From pending BuckMe earnings",c.incoming)
    action(357,false,"Withdraw",if c.internal then "To held earnings" else "To your next BuckMe payout",c.outgoing)
    if c.picking then
        label(if c.confirm then "Selected amount" else "Amount",60,476,362,muted,small)
        label(c.index.." / "..#c.amounts,442,476,183,muted,small,1)
        local first=math.clamp(c.index-2,1,math.max(1,#c.amounts-4))
        for i=first,math.min(first+4,#c.amounts) do
            local y=514+(i-first)*49
            local selected=i==c.index
            if selected then rect(40,y,610,46,if c.confirm then rule else blue,12) end
            label(money(c.amounts[i]),64,y+10,352,if selected then white else lilac,bold)
            if c.amounts[i]==c.limit then label("Max",464,y+11,160,if selected then white else muted,small,1) end
        end
        rail(663,514,242,5,first,#c.amounts)
    else
        local focus=c.setting and focused
        if c.setting then rect(40,455,610,88,if focus then blue else rule,15) end
        label("Earnings",61,468,555,white,face(24,true))
        label(if c.internal then "Held in Perpetuity" else "Pay out through BuckMe",61,503,551,if focus then white else lilac,small)
        line(60,569,626,569,rule)
        if c.archived then
            if c.rows then rect(40,583,610,88,if focused then blue else rule,15) end
            label("Ledger",61,596,555,white,face(24,true))
            label("Reserve changes and personal earnings",61,631,551,lilac,small)
        else label("Last reserve transaction",60,597,557,muted,small) end
        if not c.archived and c.reason and c.change then
            label(c.reason,60,635,370,white,bold)
            label((if c.change>0 then "+" else "")..money(c.change),438,635,188,if c.change>0 then mint else lilac,bold,1)
        elseif not c.archived then
            label("No transactions yet",60,635,551,lilac,small)
        end
    end

    label(a.name,722,132,665,mint,bold)
    if c.rows then
        label(if c.personal then "Personal earnings" else "Reserve ledger",721,167,662,white,face(37,true))
        label(c.range,722,227,664,muted,small)
        label("Change",1048,227,155,muted,small,1)
        label("Balance",1214,227,171,muted,small,1)
        for n,r in ipairs(c.rows) do
            local y=271+(n-1)*92
            label(r.reason,722,y,324,white,bold)
            label(r.age,722,y+31,324,muted,small)
            label(r.amount,1048,y,155,if r.gain then mint else amber,bold,1)
            label(r.balance,1214,y,171,white,bold,1)
        end
        return
    end
    label(if c.confirm then "Review transfer" else "Crew funds",721,167,662,white,face(37,true))
    local projected=c.reserves+c.delta
    label("Reserves",723,239,320,muted,small)
    label("Limit "..money(c.cap),1043,239,350,muted,small,1)
    label(money(c.reserves),722,267,345,white,face(32,true))
    if c.delta~=0 then
        label((if c.delta>0 then "+" else "")..money(c.delta),1060,272,333,if c.add then mint else amber,face(28,true),1)
    end
    local filled=670*math.min(projected,c.reserves)/c.cap
    local change=670*math.abs(c.delta)/c.cap
    rect(723,321,670,11,rule,5)
    if filled>0 then rect(723,321,filled,11,mint,5) end
    if change>0 then rect(723+filled,321,change,11,if c.add then pink else amber,3) end
    rect(720,368,676,184,fill,18)
    local function row(y,key,now,after)
        label(key,743,y,248,lilac,small)
        if c.picking then label(money(now),1000,y,159,muted,small,1) end
        local value=money(after)
        label(value,1164,y-2,207,if after>now then mint else white,if width(value,bold)>207 then small else bold,1)
    end
    if c.picking then label("Now",1000,387,159,muted,small,1) end
    label(if c.picking then "After transfer" else "Balance",1164,387,207,muted,small,1)
    row(439,"Crew reserves",c.reserves,projected)
    line(743,481,1370,481,rule)
    row(502,if c.internal then "Held earnings" else "Pending BuckMe",c.pending,c.pending-c.delta)
    label("Next payout",723,584,234,muted,small)
    label(c.pay,962,582,429,white,bold,1)
    if c.message then
        paragraph(c.message,723,640,665,if c.success then mint else amber,bold,28,3)
    elseif c.setting then
        local note=if c.internal then "Resume BuckMe payouts for your earnings?" else "Keep earnings in Perpetuity and pause automatic BuckMe payouts?"
        paragraph(note,723,640,665,if c.review then amber else lilac,bold,28,3)
    elseif c.internal then
        local note=if c.confirm then (if c.add then "Move "..money(c.delta).." into reserves?" else "Move "..money(-c.delta).." into held earnings?")
            elseif c.add then "Set aside held earnings to support your crew." else "Withdrawals stay in Perpetuity until you resume BuckMe payouts."
        paragraph(note,723,640,665,lilac,bold,28,3)
    elseif c.confirm then
        paragraph((if c.add then "Move " else "Withdraw ")..money(math.abs(c.delta))..
            (if c.add then " from pending BuckMe earnings to crew reserves?" else " from crew reserves for your next BuckMe payout?"),
            723,640,665,white,bold,28,3)
    else
        paragraph(if c.add then "Set aside unpaid earnings for raids. Only money still waiting for a BuckMe payout can go into reserves."
            else "Withdrawals join your next BuckMe payout. Taking money out leaves less for raids.",
            723,640,665,lilac,face(22),29,4)
    end
end
-- Crew uses a segmented picker. Selecting a person or a site opens the
-- same staffing comparison, with the selected property kept by identity.
local tabs={"Recruit","Roster","Assign","Name","Funds","Style","Upgrades","Runs"}
local tabX={41,122,198,275,344,414,478,582,649}
local localizedTabs={
    fr={41,126,200,282,332,395,448,579,649},
    es={41,126,207,287,369,446,506,588,649},
}
local function signed(n,cash)
    return (if n<0 then "-" elseif n>0 then "+" else "")..(if cash then "$" else "")..math.abs(n)
end
local function dollars(n)
    return (if n<0 then "-$" else "$")..math.abs(n)
end
local red,amber,blue={1,.41,.38},{1,.77,.32},{.086,.427,.859}
local fill,track={.105,.111,.14},{.15,.16,.193}
local function friendly(s)
    if s and s:match("^%u+$") then return s:sub(1,1)..s:sub(2):lower() end
    return s
end
return function(a,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,atTabs,locator)
    local sm,base,bold=face(20),face(23),face(22,true)
    local function title(s,x,y,span)
        local f=face(39,true)
        if width(s,f)>span then f=face(32,true) end
        if width(s,f)>span then f=face(28,true) end
        label(s,x,y,span,white,f)
    end
    local function tone(s)
        if s=="Under raid" or s=="Raid due" then return red end
        if s=="Home" or s=="MANAGER" or s=="Manager" then return mint end
        if s=="Vacant" or s=="BUSY" then return amber end
        if s=="Foreman" then return lilac end
        if s=="BODYGUARD" or s=="RESERVE" then return pink end
        return muted
    end
    local function group(y,h)
        rect(720,y,676,h,fill,19)
    end
    local function ruleAt(y) line(741,y,1376,y,rule) end
    local function field(y,key,val,c,weight)
        local span=if key=="Guard perk" then 200 else 176
        label(key,741,y,span,muted,sm)
        local f=if weight then bold else base
        label(val,741+span,y-1,635-span,c or white,if width(val,f)>635-span then sm else f,1)
    end
    local function trust(y,n,info)
        label("Trust",741,y,111,muted,sm)
        for j=1,5 do rect(857+(j-1)*30,y+8,25,7,if j<=n then pink else rule,4) end
        label(n.." / 5",1012,y,65,white,bold)
        label(info,1077,y,299,lilac,sm,1)
    end
    if a.manage or a.posting then
        label(if a.operation then "Assign Crew" elseif a.manage then "Assignments" else "Roster",48,133,592,pink,sm)
        label(a.manage or a.title,48,160,595,white,face(28,true))
    else
        rect(40,132,610,59,track,17)
        local edges=localizedTabs[Locale and Locale.code] or tabX
        for k,s in ipairs(tabs) do
            local x=edges[k]
            local active=k==a.tab
            local w=edges[k+1]-x
            if active then rect(x+3,136,w-6,51,if a.cursor then blue else {.265,.277,.321},14)
            elseif k>1 and k-1~=a.tab then line(x,150,x,174,rule) end
            label(s,x,150,w,if active then white else lilac,face(18,true),.5)
        end
    end
    if a.runs then
        local q=a.runs
        for i,row in ipairs(q.rows) do
            local y=222+(i-1)*87
            if i==a.at then rect(40,y,610,76,if atTabs or a.cursor then rule else blue,14) end
            label(row.label,56,y+22,203,white,bold)
            label(row.value,262,y+23,370,if i==a.at then white else mint,sm,1)
        end
        title("Drug runs",722,151,659)
        paragraph(q.summary,722,226,660,mint,bold,30,2)
        paragraph(q.rows[a.at].hint,722,319,660,white,base,32,4)
        paragraph(q.note,722,505,660,lilac,sm,26,2)
        if a.msg then paragraph(a.msg,722,615,660,if a.good then mint else amber,sm,26,3) end
        return
    end
    if a.cash then return drawFunds(a,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,atTabs) end
    if a.style or a.upgrades then
        local function item(i,key,value)
            local y=231+(i-1)*85
            local chosen=a.at==i
            local focus=chosen and not atTabs and not a.cursor
            if chosen then rect(40,y,610,76,if focus then blue else rule,14)
            else line(61,y+80,628,y+80,rule) end
            label(key,61,y+23,248,white,face(24,true))
            label(value,314,y+25,314,if focus then white elseif chosen then mint else lilac,base,1)
        end
        local note,tone
        if a.upgrades then
            for i,q in ipairs(a.upgrades) do item(i,q.track.label,q.current) end
            local q=a.upgrades[a.at]
            local nextTier=q.item
            label(a.name,722,134,660,a.tint or mint,bold)
            title(q.track.label,722,171,669)
            for i=1,#q.track do
                local w=665/#q.track
                rect(723+(i-1)*w,245,w-8,9,if i<=q.level then mint elseif i==q.level+1 then pink else rule,5)
            end
            group(284,294)
            field(311,"Current",q.current)
            field(357,"Next",if nextTier then nextTier.name else "Fully upgraded",if nextTier then pink else mint,true)
            ruleAt(404)
            field(429,"Crew reserves",money(q.balance))
            if nextTier then
                local balance=q.balance-nextTier.price
                field(477,"Price",money(nextTier.price),if balance<0 then amber else white)
                field(525,if balance<0 then "Still needed" else "After purchase",money(math.abs(balance)),if balance<0 then amber else mint,true)
            end
            if a.hint then paragraph(a.hint,723,602,668,lilac,base,28,3) end
            if a.confirm and nextTier then note="Buy "..nextTier.name.." for "..money(nextTier.price).." from crew reserves?" end
        else
            local s=a.style
            for i,r in ipairs(a.rows) do item(i,r.label,r.choice) end
            local r=a.rows[a.at]
            label(a.name,722,134,665,s.tint,bold,.5)
            Emblems.preview(s.art,1056,292,94,s.tint,rect,dot,line)
            label(r.choice,740,420,635,white,face(32,true),.5)
            label(r.at.." / "..r.total,815,470,480,lilac,sm,.5)
            if s.quote then
                local q=s.quote
                field(524,"Purchases",q.buy.." new / "..q.count.." hires")
                field(571,"Cost",money(q.price),if q.price>s.balance then red else mint,true)
                field(618,"Reserves",money(s.balance))
                note=q.why or "Only missing weapons cost money. Stored kits stay available in Roster."
                if q.why then tone=amber end
            else
                local info=if a.at==1 then "Your crew labels use this color."
                    elseif a.at==2 then "Home and bodyguards keep their own symbols."
                    elseif a.at==3 then "New guards and reinforcements use this look. Existing members change on their next visit."
                    else "Personal choices in Roster take priority. A model change can also change a face."
                paragraph(info,730,549,651,lilac,base,28,4,.5)
                if r.changed then note="Preview only. Apply to save." end
            end
        end
        if a.msg or note then
            group(690,83)
            paragraph(a.msg or note,741,705,634,if a.msg then (if a.good then mint elseif a.confirm then white else amber) else tone or white,sm,24,2)
        end
        return
    end
    if a.tab==4 then
        label("Current name",52,230,558,muted,sm)
        title(a.name,52,266,583)
    elseif a.n==0 then
        label(if a.operation then "No available members" else "No entries",52,240,550,muted,base)
    else
        local sites=a.tab==3 or a.posting
        if a.orders then
            label("Orders",62,209,328,muted,sm)
            label("Current",408,209,129,muted,sm,1)
        elseif a.posting and not a.managing then
            label("Manage",62,209,328,muted,sm)
        elseif sites and not a.manage then
            label("Operation",62,209,255,muted,sm)
            label("In charge",349,209,185,muted,sm)
            label("Income",541,209,92,muted,sm,1)
        else
            label(if a.manage then "Available crew" elseif a.tab==1 then "Candidate" else "Name",62,209,340,muted,sm)
            label(if a.manage or a.tab==1 then "Trait" else "Role",418,209,119,muted,sm,1)
            if a.manage or a.tab==2 then label(if a.manage then "Income" else "Net",541,209,92,muted,sm,1) end
        end
    end
    local c=a.compare
    if not a.foreman then
        label(if c then "Staffing change" elseif a.localSite then "Site staff" elseif a.after then "Recruit" else a.name,722,132,430,mint,bold)
        label(a.count.." hired",1148,134,243,muted,sm,1)
        title(if c then c.site else a.title,721,165,670)
    end
    if c then
        local b,p=c.before,c.after
        local function side(x,caption,d,color)
            label(caption,x,224,292,color,face(20,true))
            paragraph(d.name,x,253,292,white,face(24,true),26,2)
        end
        side(724,"Current",b,muted)
        line(1025,261,1045,261,pink,2)
        line(1038,254,1045,261,pink,2) line(1038,268,1045,261,pink,2)
        side(1070,"Proposed",p,pink)
        group(320,215)
        local function metric(y,key,now,proposed,d,unit)
            label(key,741,y,148,muted,sm)
            label(now,891,y,151,lilac,sm,1)
            label(proposed,1049,y,168,white,bold,1)
            if d~=nil then
                label(if d==0 then "Even" else signed(d,unit),1225,y,151,
                    if d==0 then muted elseif d>0 then mint else red,bold,1)
            end
        end
        label("Current",891,332,151,muted,face(18,true),1)
        label("Proposed",1049,332,168,pink,face(18,true),1)
        label("Change",1225,332,151,muted,face(18,true),1)
        metric(364,"Trait",b.trait or "None",p.trait or "None")
        metric(399,"Trust",if b.trust then b.trust.." / 5" else "N/A",if p.trust then p.trust.." / 5" else "N/A")
        ruleAt(433)
        metric(446,"Per cycle","$"..b.income,"$"..p.income,p.income-b.income,true)
        if c.protected then metric(484,"Defense","Protected","Protected")
        else metric(484,"Defense",signed(b.defense),signed(p.defense),p.defense-b.defense) end
        paragraph(c.note,724,553,663,white,base,27,2)
        if c.from then
            label(c.from,724,618,669,lilac,bold)
            label(signed(c.money,true).." per cycle    "..(if c.points then signed(c.points).." defense" else "Protected"),724,650,668,muted,sm)
        else paragraph("Each level of Trust adds $1 per cycle and one defense point.",724,618,660,muted,sm,25,2) end
    elseif a.localSite then
        label("Foreman",724,220,310,lilac,bold)
        label("No wages or crew slot",1038,220,352,mint,sm,1)
        group(268,151)
        field(283,"Operation",a.localSite,white,true)
        ruleAt(318)
        field(331,"Trait",a.trait or "Unknown")
        field(376,"Defense",signed(a.defense).." points")
        label("Included with the site",724,452,668,white,face(26,true))
        paragraph("This foreman stays at the operation. Assign a hired manager to take over and earn Trust.",724,493,658,lilac,base,29,3)
        label("Bodyguard duty",724,604,661,pink,bold)
        paragraph("Choose a hired member in reserve to travel with you.",724,640,666,lilac,sm,25,2)
    elseif a.foreman then
        -- Every owned site belongs on the locator, even below the scroll fold.
        -- Draw the selected site last so nearby operations cannot obscure it.
        local project=locator(1054,132,342,304,.75)
        for _,id in ipairs(a.owned) do
            if id==a.site then continue end
            local x,y=project(a.sites[id])
            dot(x,y,4.2,night) dot(x,y,3.1,mint)
        end
        local x,y=project(a.sites[a.site])
        rect(x-16,y-16,32,32,pink,16,.24)
        dot(x,y,10,night) dot(x,y,8.5,white) dot(x,y,6,blue)
        local status=if a.status=="Operating" then mint else tone(a.status)
        dot(731,150,5,status)
        label(a.status,746,137,138,status,bold)
        label(a.count.." hired",884,138,150,muted,face(18),1)
        local f=if width(a.title,face(32,true))>525 then face(28,true) else face(32,true)
        local after=paragraph(a.title,722,176,317,white,f,35,2)
        label(a.distance and a.distance.." away",724,after+5,296,lilac,sm)
        local money=dollars(a.income)
        label(money,722,304,300,mint,face(37,true))
        label("per 10 min",733+width(money,face(37,true)),318,160,muted,sm)
        line(724,365,1024,365,rule)
        dot(732,401,8,white) dot(732,401,5.5,blue)
        label("Selected",750,389,117,white,sm)
        dot(878,401,4,mint)
        label("Other sites",891,389,150,lilac,sm)

        group(452,134)
        label(a.position,741,466,165,tone(a.position),bold)
        label(if a.position=="Vacant" then "No one assigned" else a.foreman,910,464,465,white,
            if width(a.foreman,face(24,true))>465 then sm else face(24,true),1)
        ruleAt(500)
        if a.managerTrust then trust(511,a.managerTrust,a.managerTrait or "")
        else field(511,"Trait",a.managerTrait or "Unassigned") end
        field(549,"Defense",if a.held then "Protected" else signed(a.defense).." points",if a.held then mint else white,true)
        local hint=if a.manage then "Moving Home shifts protection and locks it for 24 in-game hours."
            elseif a.position=="Foreman" then "Foremen cost no wages. A hired manager can build Trust."
            elseif a.position=="Manager" then "Recall this manager to return them to reserve."
            elseif a.inReserve>0 then "Assign someone from reserve to fill this post."
            else "Recruit someone or recall a manager to fill this post."
        if not a.msg then paragraph(hint,724,599,668,lilac,sm,24,2) end
        local home=if a.msg then 606 else 664
        line(723,home-15,1393,home-15,rule)
        label("Home",724,home,109,white,face(24,true))
        label(a.home or "Not set",835,home+1,558,if a.home then mint else muted,bold,1)
        local lock=if a.wait then "Can move in "..a.wait elseif a.held then "Choose another operation to move Home."
            elseif a.block then a.block elseif a.home then "Available to move here" else "Available to set here"
        label(lock,724,home+36,668,if a.wait or a.block and not a.held then amber else pink,bold)
        if not a.msg then label("Safe from raids. Managers build Trust twice as fast.",724,home+72,669,muted,sm) end
    elseif a.after then
        local b,f=a.budget,a.after
        label(a.source,724,220,333,muted,base)
        label(a.trait.."   /   Trust "..a.trust.." of 5",1060,220,333,pink,bold,1)
        group(263,104)
        field(277,"As manager",signed(a.income,true).." per cycle     "..signed(a.defense).." defense",mint,true)
        ruleAt(314)
        field(328,"As bodyguard",a.perk,white,true)
        label("Signing fee",725,390,220,muted,sm)
        label("$"..b.signing,725,417,260,white,face(32,true))
        line(1027,394,1027,448,rule)
        label("Wages per cycle",1060,390,300,muted,sm)
        label("$"..b.wage,1060,417,275,white,face(32,true))
        group(475,176)
        local function balance(y,text,now,after,total)
            local fnt=if total then bold else sm
            label(text,741,y,337,if total then white else muted,fnt)
            label(now,1063,y,118,muted,fnt,1)
            label(after,1187,y,187,if total then (if f.next<0 then red else mint) else white,fnt,1)
        end
        balance(487,"Operations","Now","With hire")
        balance(525,"Net per 10-minute cycle",dollars(b.net),dollars(f.net))
        balance(563,"Signing fees due",dollars(b.fees),dollars(f.fees))
        ruleAt(595)
        balance(610,"First cycle after fees",dollars(b.next),dollars(f.next),true)
    elseif a.trust then
        local role=if a.guardChoice or a.deployed then "Bodyguard" elseif a.managing then "Manager" else "Reserve"
        label(role,724,218,300,if a.managing then mint else pink,bold)
        label(a.trait,1030,218,361,lilac,bold,1)
        local last=paragraph(a.hint,724,256,666,lilac,sm,25,3)
        local progress=if a.trust==5 then "Maximum" elseif a.guardChoice or a.deployed then "+1 per job nearby"
            elseif not a.managing then "Duty or contracts" else "Next in "..a.cycles..(if a.cycles==1 then " cycle" else " cycles")
        local y=last+18
        group(y,if a.guardChoice then 182 else 143)
        trust(y+15,a.trust,progress)
        ruleAt(y+49)
        field(y+62,"Guard perk",a.perk,white,true)
        if a.guardChoice then
            field(y+101,"Health",if a.guardGod then "Invincible" else a.health.."x normal",mint,true)
            field(y+139,"Accuracy",(a.aim or 60).." / 100",pink,true)
            paragraph("Each Trust level adds 25% base health on the next call.",724,y+199,664,muted,sm,26,2)
        elseif a.budget then
            local b=a.budget
            local value=(if a.managing then a.income else 0)-b.wage
            field(y+103,"Net contribution",signed(value,true).." per cycle",if value>0 then mint elseif value<0 then red else white,true)
            y+=165
            label("Crew income",725,y,341,white,face(24,true))
            label("Per 10-minute cycle",1050,y+3,339,muted,sm,1)
            local n=math.min(a.guards or 0,b.reserves)
            local reserves=(b.reserves-n).." in reserve"..(if n==2 then " + 2 guards" elseif n==1 then " + 1 guard" else "")
            label("Operations",725,y+44,181,muted,sm)
            label(dollars(b.gross),1177,y+44,210,white,bold,1)
            label("Wages",725,y+80,110,muted,sm)
            label(reserves,850,y+80,365,lilac,sm)
            label(signed(-b.wages,true),1214,y+80,173,white,bold,1)
            line(724,y+115,1390,y+115,rule)
            label("Net",725,y+133,162,white,bold)
            label(dollars(b.net),1105,y+125,282,if b.net>0 then mint elseif b.net<0 then red else white,face(32,true),1)
            if not a.msg then
                label("Fees due    $"..b.fees,725,y+178,325,muted,sm)
                label("After fees    "..dollars(b.next),1050,y+178,337,white,sm,1)
            end
        else
            field(y+103,"Manager",signed(a.income,true).." per cycle    "..signed(a.defense).." defense")
        end
    else
        paragraph(a.hint,725,249,655,lilac,base,31,6)
        if a.budget then
            local b=a.budget
            group(488,162)
            field(507,"Income","$"..b.gross.." per cycle",mint,true)
            field(555,"Signing fee","$"..b.signing.." once")
            field(602,"Wages","$"..b.wage.." per cycle")
            if b.fees>0 then label("Outstanding signing fees    $"..b.fees,725,670,665,white,sm) end
        end
    end
    if a.msg then
        rect(720,706,676,68,if a.confirm then {.1,.18,.29} else fill,15)
        paragraph(a.msg,739,716,640,if a.good then mint elseif a.confirm then white else amber,sm,24,2)
    elseif a.after then
        paragraph(a.hint,725,672,664,muted,sm,24,2)
    end
    rail(665,245,513,#a.rows,a.first,a.n)
    for n,r in ipairs(a.rows) do
        local y=241+(n-1)*75
        local sites=a.tab==3 or a.posting
        local selected=listRow(n,a.at-a.first+1,y,611,72,a.cursor)
        local primary=if selected then white else lilac
        if r.position then
            local status=if r.tag~=r.position then r.tag else nil
            local big=face(24,true)
            local wraps=width(r.label,big)>265
            if wraps and not status then
                paragraph(r.label,62,y+9,265,white,if width(r.label,big)>425 then bold else big,26,2)
            else
                label(r.label,62,y+(if status then 6 else 21),265,white,if wraps then face(20,true) else big)
                if status then label(status,62,y+39,256,tone(status),face(18,true)) end
            end
            line(334,y+13,334,y+59,rule)
            if r.position=="Vacant" then
                label("Vacant",349,y+24,195,amber,sm)
            else
                label(r.note,349,y+10,202,lilac,if width(r.note,sm)>202 then face(18) else sm)
                label(r.position,349,y+39,202,tone(r.position),face(17,true))
            end
            label("$"..r.rate,553,y+23,80,mint,bold,1)
            continue
        end
        local right=if sites or a.tab==2 then 537 else 633
        local roleSpan=if r.tag=="BODYGUARD" then 172 else 129
        local titleSpan=if r.tag then right-68-roleSpan else 559
        local name=if r.mark then r.mark..".  "..r.label else r.label
        local f=if width(name,face(22,true))>titleSpan then face(20,true) else face(22,true)
        if not sites and not r.mark then name=content.team.rosterName(name,titleSpan,f,width) end
        label(name,62,y+9,titleSpan,if r.mark then mint else white,f)
        label(friendly(r.tag),right-roleSpan,y+10,roleSpan,tone(r.tag),sm,1)
        label(r.detail or r.note,62,y+39,if r.flow then 391 else 541,if selected then primary else muted,sm)
        if r.rate then label("$"..r.rate,544,y+9,89,mint,bold,1)
        elseif r.flow then label(signed(r.flow,true),542,y+9,91,if r.flow>0 then mint else primary,bold,1)
        elseif r.tag=="Foreman" then label("$0",542,y+9,91,muted,sm,1) end
    end
end
end)()

-- All open screens share a 1440 x 900 design area centered in the live viewport.
-- Rendering is read-only. Only the game tick talks to native game functions.
local Display={}
local white,body,muted={.985,.987,1},{.862,.878,.91},{.659,.685,.737}
local ink,panel,tile,rule={.058,.063,.08},{.105,.111,.139},{.166,.179,.216},{.216,.23,.26}
local mint,gold,red={.30,.87,.70},{1,.76,.285},{1,.409,.383}
local focusBlue={.086,.427,.859}
local pink,lilac={.34,.692,1},{.763,.79,.864}
local night=ink
local signalColor={War=red,Planned=red,Takeover=mint,Down=gold,Objectives={1,.57,.24},Contract=gold,Pinned={.32,.87,1},Intel={.91,.89,.79}}
local officerPerk={Cautious="Spots threats from farther away",Hotheaded="Spots threats sooner",
    Loyal="Stronger on defense",Bold="Stronger in turf wars",Resourceful="Brings in extra family funds"}
local questioning={Cautious="More open to a way out",Hotheaded="Resists demands from you",
    Loyal="Less likely to give up a tip",Bold="Harder to intimidate",Resourceful="Often spots a bluff"}
local scarlet={.84,.15,.23}
local symbolPrefix={Cross="",Circle="",["A/Cross"]="A/",["B/Circle"]="B/"}
local colors={Crew=mint,S4S={1,.46,.73},M7={.99,.62,.26},Kingfishers={.27,.77,1},
    FinalChapter={.74,.60,1},Kolt={.93,.87,.37},Polilla={.26,.85,.86},PTT={.64,.86,.33},
    Guardia={.54,.62,1},Independent={.87,.86,.84},Vacant={.45,.52,.59}}
-- Preserve family colors in mixed sentences, including both sides of disputes.
-- Reuse measured strings and affiliation spans during steady frames.
-- Bound the caches as names and the campaign clock advance.
local names,spans={}, {}
local parsed=0
function Display.useGroups(groups)
    table.clear(spans) parsed=0
    if groups.Crew and groups.Crew.tint then colors.Crew=groups.Crew.tint end
    table.clear(names) names.s4s=colors.S4S
    for id,g in pairs(groups) do
        if id~="Vacant" and colors[id] and g.label~="" then names[g.label:lower()]=colors[id] end
    end
end
local function mentions(s)
    if spans[s]~=nil then return spans[s] end
    local lower=s:lower()
    local hits
    for name,color in pairs(names) do
        local at=1
        while true do
            local a,b=lower:find(name,at,true)
            if not a then break end
            at=b+1
            if (a==1 or not lower:sub(a-1,a-1):match("%w")) and not lower:sub(at,at):match("%w") then
                hits=hits or {}
                table.insert(hits,{a,b,color})
            end
        end
    end
    if hits and #hits>1 then table.sort(hits,function(a,b) return a[1]<b[1] end) end
    if parsed>=512 then table.clear(spans) parsed=0 end
    spans[s]=hits or false parsed+=1
    return hits
end
local tabs={[1]="Contracts",[3]="Crew",[4]="Map",[5]="People",[6]="News",[7]="Options"}
local categories={"All","Gang members","Civilians","Animals","Dead","Rivals"}
local categoryWidths={65,161,109,107,81,122}
Display.order={1,3,4,5,6,7}
-- Same setting IDs as the wall. Put the layout switch next to Gameplay.
Display.optionOrder={1,23,29,2,30,31,3,4,5,6,7,8,13,21,9,25,10,11,12,24,26,27,20,14,15,16,17,28,22,18,19}
Display.tabCount=#Display.order
Display.noticeCount=4
local portrait,font=shared.classicPortrait,shared.classicFont
local avatar,avatarScale,sprite={},nil,nil
-- classicbrand.cjs replays the original pen paths at 2x. Each printable
-- byte expands to a short run of RGBA pixels. Keep only the canvas after
-- upload, and use the original paths on hosts without a working canvas.
local logo
local function uploadLogo(ui)
    local data="__CLASSIC_SPANS__"
    local count=data:byte(1)-33
    local runs={}
    for n=0,count-1 do
        local i=2+n*10
        local function read(j) return tonumber(data:sub(i+j,i+j+1),16) end
        runs[string.char(33+n)]=string.rep(string.char(read(0),read(2),read(4),read(6)),read(8))
    end
    local pixels=data:sub(count*10+2):gsub(".",runs)
    if #pixels~=420*212*4 then return false end
    logo=ui.canvas_create(420,212)
    return type(logo)=="number" and logo>0 and ui.canvas_update(logo,buffer.fromstring(pixels))
end
local function signature(ui,left,top,scale)
    if logo==false or not (ui.canvas_create and ui.canvas_update and ui.canvas_draw and ui.canvas_destroy) then return false end
    if logo==nil then
        local ok,ready=pcall(uploadLogo,ui)
        if not ok or not ready then
            if type(logo)=="number" and logo>0 then pcall(ui.canvas_destroy,logo) end
            logo=false
            return false
        end
    end
    local ok,shown=pcall(ui.canvas_draw,logo,left,top,210*scale,106*scale)
    -- A missing draw can be temporary while the overlay switches. A
    -- rejected handle must not throw again every frame of the session.
    if not ok then
        pcall(ui.canvas_destroy,logo)
        logo=false
    end
    return ok and shown
end
-- A single RGBA canvas for the original contact silhouette. Reuse it
-- across tabs and resizes. Older hosts use the same source spans below.
function Display.release(ui)
    if sprite then pcall(ui.canvas_destroy,sprite) end
    if logo then pcall(ui.canvas_destroy,logo) end
    sprite,logo=nil,nil
end
local function contactImage(ui,x,y,size)
    if sprite==nil then
        local id=ui.canvas_create(80,80)
        if type(id)~="number" or id<=0 then return false end
        sprite=id
        local pixels=buffer.create(80*80*4)
        for _,s in ipairs(portrait) do
            local dx=math.sqrt(1600-(s[2]-39.5)^2)
            local left=math.max(s[1],math.round(40-dx))
            local n=math.min(s[3],math.round(40+dx))-left
            if n>0 then
                local color=string.char(math.round(s[4]*255),math.round(s[5]*255),math.round(s[6]*255),255)
                buffer.writestring(pixels,4*(s[2]*80+left),string.rep(color,n))
            end
        end
        if not ui.canvas_update(id,pixels) then return false end
    end
    return ui.canvas_draw(sprite,x,y,size,size)
end
local sites=components.siteView
local shore,landColor,coastline,landBands=sites.shore,sites.land,sites.coastline,sites.bands

function Display.draw(ui,v,angle)
    if not v.open then return end
    shared.beginText(ui)
    local sw,sh=ui.viewport_size()
    if sw<320 or sh<200 then return end
    local scale=math.min(sw*.90/1440,sh*.845/900)
    local left,top=(sw-1440*scale)/2,(sh-900*scale)/2
    local alpha=1
    local function rect(x,y,w,h,c,r,a)
        ui.draw_rect(left+x*scale,top+y*scale,w*scale,h*scale,c[1],c[2],c[3],(a or 1)*alpha,(r or 0)*scale)
    end
    local function dot(x,y,r,c) rect(x-r,y-r,r*2,r*2,c,r) end
    local function line(x,y,u,z,c,thick)
        ui.draw_line(left+x*scale,top+y*scale,left+u*scale,top+z*scale,c[1],c[2],c[3],alpha,math.max(1,(thick or 1)*scale))
    end
    -- Limit near-identical sizes across tabs. VISE has 32 custom font slots.
    local faces={}
    local function face(n,bold)
        if bold then
            n=if n<=19 then 18 elseif n<=21 then 20 elseif n<=23 then 22 elseif n<=26 then 24 elseif n<=30 then 28 elseif n<=35 then 32 else 37
        else
            n=if n<=19 then 18 elseif n<=21 then 20 elseif n<=24 then 23 else 26
        end
        local key=if bold then -n else n
        if not faces[key] then faces[key]=font(ui,math.clamp(math.floor(n*scale+.5),10,128),bold and true) end
        return faces[key]
    end
    local small,normal,strong,big=face(23),face(26),face(28,true),face(39,true)
    local function heading(n) return face(n,true) end
    local function width(s,f,literal)
        if not literal then s=translate(s or "") end
        return shared.surfaceWidth(ui,s,f)/scale
    end
    local function fit(s,span,f)
        if width(s,f,true)<=span then return s end
        local function shorten(n)
            while n>0 and n<#s and math.floor(string.byte(s,n+1)/64)==2 do n-=1 end
            return s:sub(1,n).."..."
        end
        local lo,hi=0,#s
        while lo<hi do
            local n=math.ceil((lo+hi)/2)
            if width(shorten(n),f,true)<=span then lo=n else hi=n-1 end
        end
        return shorten(lo)
    end
    -- Small, texture-free silhouettes sized for the radar key, headers and alerts.
    local function badge(kind,x,y,r,owner)
        local c=signalColor[kind] or owner or white
        local u=r/16
        dot(x,y,r+2,night)
        dot(x,y,r,if kind=="War" or kind=="Planned" then scarlet else c)
        if kind=="War" then
            for sign=-1,1,2 do
                local d=sign*u
                line(x-6*d,y+9*u,x+5*d,y-9*u,white,2.6*u)
                line(x+4*d,y-7*u,x+10*d,y-3*u,white,4*u)
                line(x+2*d,y-4*u,x+8*d,y,white,3*u)
            end
        elseif kind=="Planned" then
            rect(x-2*u,y-10*u,4*u,12*u,white,u)
            dot(x,y+7*u,2.4*u,white)
        elseif kind=="Intel" then
            dot(x,y-5*u,4.5*u,night)
            rect(x-8*u,y+u,16*u,7*u,night,3*u)
        elseif kind=="Takeover" then
            dot(x,y,13*u,night)
            line(x,y+u,x,y-6*u,c,2.5*u)
            line(x-u,y-u,x+5*u,y+3*u,c,2.5*u)
        elseif kind=="Objectives" then
            line(x,y-9*u,x,y+2*u,night,3*u)
            dot(x,y+8*u,2*u,night)
        elseif kind=="Down" then
            rect(x-6*u,y-10*u,2.6*u,20*u,night)
            rect(x-4*u,y-9*u,12*u,9*u,night)
        elseif kind=="Pinned" then
            dot(x,y-3*u,8*u,night)
            line(x-4*u,y+2*u,x+u,y+10*u,night,3*u)
            line(x+4*u,y+2*u,x-u,y+10*u,night,3*u)
            dot(x,y-3*u,3*u,c)
        elseif kind=="Contract" then
            rect(x-10*u,y-7*u,20*u,14*u,night,1)
            line(x-10*u,y-6*u,x,y+u,c,2*u) line(x,y+u,x+10*u,y-6*u,c,2*u)
        else
            rect(x-8*u,y-4*u,16*u,12*u,night)
            line(x-9*u,y-3*u,x+u,y-9*u,night,3*u) line(x-u,y-9*u,x+9*u,y-3*u,night,3*u)
            rect(x-5*u,y,10*u,8*u,c)
            rect(x-5*u,y+3*u,10*u,1.6*u,night)
        end
    end
    local onBlue=false
    local function label(s,x,y,w,c,f,align,literal)
        if not s or s=="" then return end
        s=tostring(s)
        if not literal then s=translate(s) end
        -- Keep family-colored names legible on white selections in both palettes.
        local hits=if c==ink or c==night then nil else mentions(s)
        s=fit(s,w,f)
        if align then x+=(w-width(s,f,true))*align end
        local function draw(a,b,tone)
            if b<a then return end
            local px=x+(if a==1 then 0 else width(s:sub(1,a-1),f,true))
            local r,g,bv=tone[1],tone[2],tone[3]
            if onBlue then
                if tone==white or tone==ink or tone==night then r,g,bv=1,1,1
                elseif tone==muted or tone==body or tone==lilac then r,g,bv=.87,.93,1
                else r,g,bv=.68+.32*r,.68+.32*g,.68+.32*bv end

            end
            ui.draw_text(math.floor(left+px*scale),math.floor(top+y*scale),s:sub(a,b),r,g,bv,alpha,f)
        end
        local start=1
        if hits then
            for _,h in ipairs(hits) do
                if h[1]>#s then break end
                -- Affiliation lines already use the family's exact tint.
                -- Keep them in a single draw, splitting only at other colors.
                if h[3]==c or h[1]<start then continue end
                draw(start,h[1]-1,c)
                draw(h[1],math.min(#s,h[2]),h[3])
                start=h[2]+1
            end
        end
        draw(start,#s,c)
    end
    local function paragraph(s,x,y,w,c,f,row,limit,align)
        if not s or s=="" then return y end
        s=translate(s)
        local n,part=1,""
        local hits=mentions(s)
        if hits then
            for _,h in ipairs(hits) do
                s=s:sub(1,h[1]-1)..s:sub(h[1],h[2]):gsub(" ","\1")..s:sub(h[2]+1)
            end
        end
        for gap,word in s:gmatch("(%s*)(%S+)") do
            if hits then word=word:gsub("\1"," ") end
            local t=if part=="" then word else part..gap..word
            if n<limit and part~="" and width(t,f,true)>w then
                label(part,x,y,w,c,f,align,true)
                y+=row n+=1 part=word
            else part=t end
        end
        label(part,x,y,w,c,f,align,true)
        return y+row
    end
    -- The overlay font may lack PlayStation glyphs. Reserve the same space for either shape.
    local function keyWidth(key,f)
        local prefix=symbolPrefix[key]
        if prefix then return if prefix=="" then 24 else width(prefix,f)+27 end
        return width(key,f)
    end
    local function keyText(key,x,y,w,c,f,bg)
        local prefix=symbolPrefix[key]
        if not prefix then label(key,x,y,w,c,f,.5) return end
        local span=keyWidth(key,f)
        x+=(w-span)/2
        if prefix~="" then label(prefix,x,y,span-24,c,f) end
        x+=span-12 y+=12
        if key=="Cross" or key=="A/Cross" then
            line(x-8,y-8,x+8,y+8,c,3.5)
            line(x-8,y+8,x+8,y-8,c,3.5)
        else
            dot(x,y,11,c)
            dot(x,y,7.5,bg)
        end
    end
    if v.live and v.live.show then
        personnel.yard.live(v.live,sw,sh,scale,left,top,line,label,face)
        return
    end
    ui.draw_rect(0,0,sw,sh,.008,.012,.028,.52,0)
    local section=heading(29)
    local function headingFit(text,x,y,span,fg,size,align)
        local f=heading(size)
        if width(text,f)>span then f=heading(math.max(17,math.floor(size*span/width(text,f)))) end
        label(text,x,y,span,fg,f,align)
    end
    rect(-1,-1,1442,892,rule,32,.78)
    rect(0,0,1440,890,night,31)
    if not signature(ui,left,top,scale) then brand(rect,dot,line,night,white) end
    local split=if v.naming or v.atlas then nil elseif v.inbox then 490 elseif v.settings then 812 elseif v.inspect then 848
        elseif v.tree then nil else 682
    if split then
        rect(1,108,split-1,681,panel,0,.66)
        line(split,108,split,789,rule)
    end
    line(34,106,1406,106,rule)
    line(34,790,1406,790,rule)
    local prev,nextTab=(if v.buttons then v.buttons.tabs else "Q / E"):match("(%w+)%s*/%s*(%w+)")
    local function shoulder(x,s)
        if not s then return end
        rect(x,35,37,35,tile,10)
        label(s,x,42,37,body,face(18,true),.5)
    end
    shoulder(216,prev) shoulder(1144,nextTab)
    navigation(v,tabs,rect,dot,line,label,face,night,muted,white,focusBlue,pink,rule,Display.order)
    if v.switchKey and not (v.naming or v.binding) then
        rect(1191,13,240,80,panel,16)
        local key=v.switchKey
        local kw=math.clamp(width(key,face(18,true))+18,54,126)
        rect(1207,21,kw,31,mint,8)
        label(key,1207,26,kw,night,face(18,true),.5)
        label("Classic",1212+kw,26,204-kw,white,face(18,true),.5)
        label("Switch to Experimental",1194,60,234,pink,face(18,true),.5)
        local notice=v.alert or v.switchError
        if notice or v.conflict then
            rect(39,893,1362,38,panel,11)
            if notice then label(notice,56,901,1328,if v.alert then red else gold,face(19,true),.5)
            else
                local e=v.conflict
                badge(e.kind,69,912,13)
                label((if e.kind=="War" then "Turf war" else "Raid tip").."   /   "..e.place.."   "..e.time,96,900,1257,white,face(20,true),.5)
            end
        end
    elseif v.alert then
        paragraph(v.alert,1200,14,230,red,face(20),23,3)
    elseif v.conflict then
        local e=v.conflict
        local c=signalColor[e.kind]
        local hot=e.kind=="War"
        line(1194,20,1194,86,rule)
        badge(e.kind,1222,27,16)
        headingFit(if hot then "Turf war" else "Raid tip",1245,15,96,c,22)
        if hot then label(e.time,1359,17,67,white,face(22,true),1) end
        local lines=width(e.place,face(20,true))>218
        if hot then paragraph(e.place,1212,if lines then 49 else 56,218,white,face(20,true),23,2)
        else
            label(e.short,1337,18,96,white,face(18),1)
            paragraph(e.place,1212,if lines then 40 else 46,218,white,if lines then face(18,true) else face(20,true),20,2)
            label(e.time,1212,if lines then 81 else 72,218,body,face(19))
        end
    elseif v.crewLabel then
        label(v.crewLabel,1194,22,210,mint,face(24,true),1)
        label(v.held..(if v.held==1 then " operation" else " operations"),1194,57,210,muted,face(19),1)
    end
    local pad=v.buttons
    local find=v.people and v.find
    local confirm=if pad then pad.accept else "Enter"
    local back=if pad then pad.back else "Backspace"
    local function keycap(x,key,verb,w,primary)
        local button=pad and (key==confirm or key==back)
        local f=face(20,true)
        local dpad=pad and (key=="Up" or key=="Down" or key=="Left" or key=="Right" or key=="Left / Right" or key=="Up / Down" or key=="D-pad")
        local kw=if dpad then 38 else math.max(38,keyWidth(key,f)+(if button then 15 else 18))
        local span=w-kw-15
        local vf=face(if primary then 22 else 21,true)
        if width(verb,vf)>span then vf=face(18,true) end
        if primary then
            x+=math.max(0,span-width(verb,vf))
            rect(x-10,815,kw+math.min(span,width(verb,vf))+39,57,focusBlue,19)
        end
        rect(x,825,kw,37,if primary then white else body,if button then 19 else 9)
        if dpad then
            local function arm(name,a,b,w,h)
                rect(x+a,825+b,w,h,if key=="D-pad" or key:find(name,1,true) then night else {.71,.72,.77},1)
            end
            arm("Up",14,4,10,10) arm("Down",14,23,10,10)
            arm("Left",5,14,10,9) arm("Right",23,14,10,9)
            rect(x+14,839,10,9,if key=="D-pad" then night else {.71,.72,.77})
        else keyText(key,x,832,kw,night,f,white) end
        label(verb,x+kw+12,832,span,if primary then white else body,vf)
    end
    if v.inbox then
        keycap(40,back,v.back,227)
        if v.tabs then
            keycap(285,"Down","Inbox",255)
            keycap(570,confirm,"Open Contracts",321,true)
        else
            if v.pane~="text" and v.pane~="tools" then keycap(285,confirm,"Select",195) end
            if v.pane=="text" then
                keycap(285,"Left","List",182)
                keycap(490,"Up / Down",if v.scroll.last>0 then "Scroll" else "Move",274)
                if v.primary then keycap(770,confirm,"Actions",212) end
            elseif v.pane=="actions" then
                keycap(490,"Left","List",168)
                keycap(678,"Up",if v.scroll.last>0 then "Letter" else "Tabs",254)
            elseif v.pane=="list" then keycap(490,"Right","Open contract",358)
            else keycap(490,"Up","List",271) end
        end
        label(v.ledger,950,if v.credit then 817 else 832,447,body,face(20),1)
        label(v.credit,997,847,400,muted,face(19),1)
    else
        keycap(40,back,v.back,258)
        if v.atlas then
            if v.tabs then keycap(316,"Down","Owners",260)
            elseif v.atlas.selectedSite then
                keycap(316,"Up / Down","Site",305)
                keycap(668,"Right","Owners",315)
            else
                keycap(316,"Up / Down","Owner",305)
                keycap(668,"Left","Sites",315)
            end
        elseif v.tree then
            if v.tree.record then
                keycap(316,"Up / Down","History",340)
                if v.tree.record.vehicles then keycap(682,"Left / Right",if v.tree.record.cars then "Sites" else "Vehicles",392) end
            elseif v.tree.focus then
                keycap(316,"Up / Down",v.nav,352)
                keycap(705,"Left","Sites",302)
            elseif v.tree.operation then
                keycap(311,"Up / Down",v.nav,310)
                if not v.tree.crew then keycap(646,"Left","Raid",200) end
                keycap(868,"Right","Officers",225)
            end
        elseif v.tabs then keycap(316,if pad then "D-pad" else "<  >","Change tab",410)
        elseif v.naming then
            keycap(316,if pad then "D-pad" else "Arrows","Move",330)
        elseif v.team then
            local a=v.team
            if a.cash and a.cash.selected then
                keycap(313,"Up / Down","Scroll",295)
                keycap(626,"Left / Right","Account",389)
            elseif a.cash and a.cash.picking then
                if not a.cash.confirm then keycap(313,"Up / Down","Amount",316) end
            elseif a.cursor then
                keycap(313,"Down","Open",295)
                keycap(626,"Left / Right","Section",389)
            elseif a.tab==3 and not a.manage and a.n>0 then
                keycap(310,"Up / Down","Move",238)
                keycap(570,if pad then "X" else "Space","GPS",230)
            elseif a.pick and not a.posting and not a.manage and (a.tab==1 or a.tab==2) then
                keycap(310,"Up / Down","Move",238)
                if not a.deployed then keycap(570,if pad then "X" else "Space",if #a.pick>0 then "Mark ("..#a.pick..")" else "Mark",265) end
            else
                keycap(313,"Up / Down","Move",295)
                if a.style or a.adjustable then keycap(626,"Left / Right","Change",340)
                elseif not a.posting and not a.manage and not (a.cash and a.cash.review) then keycap(626,"Left / Right","Section",389) end
            end
        elseif v.inspect then
            if v.selectHit then keycap(316,"Up / Down","Choose hit",420)
            else
                keycap(316,"Left / Right","Rotate",364)
                keycap(713,"Up / Down","Zoom",334)
            end
        elseif v.memoryAt then
            keycap(316,"Up / Down","History",370)
            if v.hasCars and v.hasNotes then keycap(682,"Left / Right",if v.motorLog then "Contacts" else "Vehicles",392) end
        elseif (v.contactCount or 0)>0 and not v.filterCursor and not (find and find.col) then
            keycap(316,"Up / Down","Person",300)
            keycap(637,if pad then "X" else "Space","History",355)
        elseif v.news and v.linkedStory and v.earlier then
            keycap(316,"Up / Down","Story",292)
            keycap(620,"Left / Right",if v.newsAction then "Earlier report" else "View person",416)
        elseif v.news then keycap(316,"Up / Down","Story",320)
        elseif v.nav then
            local across=v.editing or v.filterCursor or (find and find.col and find.enabled and not find.choices)
            keycap(316,if across then "Left / Right" elseif find and find.choices then "Up / Down" elseif pad then "D-pad" else "Up / Down",v.nav,478)
            if find and not v.filterCursor and not find.col and v.first==1 and v.selected==1 then
                keycap(792,"Up","Sort & filter",287)
            end
        elseif v.secondary then keycap(316,"<  >","Choose",390) end
        if v.tabs then
            keycap(1055,confirm,if v.atlas then "Choose owner" else "Open "..tabs[v.tab],345,true)
        elseif v.memoryAt then keycap(1095,confirm,"Details",305,true)
        elseif v.primary and v.secondary then
            keycap(856,if v.secondarySelected then "<" else confirm,v.primary,245,not v.secondarySelected)
            keycap(1123,if v.secondarySelected then confirm else ">",v.secondary,277,v.secondarySelected)
        elseif v.primary then
            keycap(1095,confirm,v.primary,305,true)
        elseif v.foot then label(v.foot,if v.earlier then 1000 else 866,831,if v.earlier then 400 else 534,muted,small,1) end
    end

    local function rail(x,y,h,n,start,total)
        if not total or total<=n then return end
        local thumb=math.max(28,h*n/total)
        rect(x-1,y+(h-thumb)*(start-1)/(total-n),5,thumb,muted,3,.65)
    end
    local function listRow(i,selected,y,w,h,inactive)
        local active=selected==i
        onBlue=active and not v.tabs and not inactive
        if active then
            rect(40,y,w,h,if onBlue then focusBlue else tile,13)
        elseif i+1~=selected then rect(59,y+h+2,w-33,1,muted,0,.22) end
        return active
    end
    local function pages(x,w,n)
        local unit=if v.ops then "sites" elseif v.people then (if n==1 then "person" else "people") else (if n==1 then "story" else "stories")
        label(if n==v.total then n.." "..unit else v.first.." - "..(v.first+n-1).." of "..v.total,x,147,w,muted,small,1)
    end
    -- Keep the classic map proportions. Clip shared terrain to the same
    -- revealed runs as Experimental, including the smaller site locator.
    local function terrain(_,x,y,w,h,opacity)
        if not ui.draw_image then return v.fog~=nil end
        local runs=v.fog and personnel.paintMap.runs(v.fog)
        local ox,oy=left+x*scale,top+y*scale
        local sx,sy=w*scale/304,h*scale/380
        local file="InPerpetuityWalls/terrain.png"
        if not runs or (#runs==1 and runs[1][3]==304 and runs[1][4]==380) then
            ui.draw_image(file,ox,oy,w*scale,h*scale,1,1,1,opacity)
        elseif ui.push_clip_rect and ui.pop_clip_rect then
            for _,r in ipairs(runs) do
                ui.push_clip_rect(ox+r[1]*sx,oy+r[2]*sy,r[3]*sx,r[4]*sy)
                ui.draw_image(file,ox,oy,w*scale,h*scale,1,1,1,opacity)
                ui.pop_clip_rect()
            end
        end
        return true
    end
    local function locator(x,y,w,h,z)
        return sites.locator(rect,line,label,face,muted,x,y,w,h,z,terrain)
    end
    if v.order then return components.orders.draw(v.order,rect,line,dot,label,paragraph,face,headingFit,colors,locator,ink,white,muted,body,rule,mint,gold,red) end
    if v.legend then return content.mapKey(v.legend,rect,dot,line,label,face,colors,night,white,body,muted,rule,badge) end
    if v.atlas or v.ops then return atlas(v,rect,dot,line,label,face,heading,colors,landBands,coastline,shore,landColor,night,rule,white,muted,pink,badge,paragraph,width,rail,listRow,signalColor,mint,gold,body,locator,terrain) end
    if v.naming then return crewname(v.naming,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac) end
    if v.team then return crewpanel(v.team,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,v.tabs,locator) end
    if v.inbox then
        local function drawContact()
            local px,py,step=math.round(left+523*scale),math.round(top+128*scale),64*scale/80
            if sprite~=false and ui.canvas_draw and ui.canvas_update and ui.canvas_destroy and ui.canvas_create then
                local ok,shown=pcall(contactImage,ui,px,py,64*scale)
                if ok and shown then return end
                Display.release(ui)
                sprite=false
            end
            if avatarScale~=step then
                table.clear(avatar)
                for _,s in ipairs(portrait) do
                    local dx=math.sqrt(1600-(s[2]+.5-40)^2)
                    local x,y=math.round(math.max(40-dx,s[1])*step),math.round(s[2]*step)
                    local w,h=math.round(math.min(40+dx,s[3])*step)-x,math.round((s[2]+1)*step)-y
                    if w>0 and h>0 then table.insert(avatar,{x,y,w,h,s[4],s[5],s[6]}) end
                end
                avatarScale=step
            end
            for _,s in ipairs(avatar) do ui.draw_rect(px+s[1],py+s[2],s[3],s[4],s[5],s[6],s[7],1,0) end
        end
        return inbox(v,portrait,rect,dot,line,label,paragraph,face,width,rail,listRow,
            white,body,muted,ink,panel,tile,rule,focusBlue,pink,mint,gold,red,scale,drawContact)
    end
    local function affiliation(p)
        return if p.role=="Police officer" then p.role else p.group.."    /    "..p.role
    end
    local function condition(t)
        return if t=="Dead" or t=="Dying" then red elseif t=="Wounded" or t=="Incapacitated" then gold else mint
    end
    local function health(p)
        return if p.status=="Dead" then "Dead" else (p.report and p.report.outcome) or p.status
    end
    local function hitCaption(item)
        if item.caption then return (if item.equipped then "Equipped   /   " else "Weapon   /   ")..item.caption end
        return nil
    end
    local function lastSeen(p,x,y,w)
        local state=health(p)
        headingFit(state,x,y,w*.48,condition(state),31)
        local age="Last seen  /  "..p.age
        label(if width(age,face(20))>w*.52 then p.age else age,x+w*.48,y+7,w*.52,muted,face(20),1)
        label(p.where,x,y+37,w,body,small)
    end
    local function contact(p,x,y)
        if v.studio and v.likeness and v.likeness.uid==p.uid and
            v.studio.draw(v.likeness,left+(x-32)*scale,top+(y-42)*scale,64*scale,84*scale) then return end
        dot(x,y,35,tile)
        local c=colors[p.owner] or muted
        rect(x-35,y-35,70,70,c,35,.23)
        if p.owner=="Animal" then
            for _,a in ipairs({-1.1,-.36,.36,1.1}) do dot(x+20*math.sin(a),y-17*math.cos(a),5,white) end
            rect(x-13,y+2,26,18,white,9)
        else
            -- Keep UTF-8 continuation bytes with accented initials.
            local first=p.name:match("^.[\128-\191]*") or ""
            local last=p.name:match("%s(.[\128-\191]*)%S*$") or ""
            label((first..last):upper(),x-33,y-16,66,white,strong,.5)
        end
    end
    if v.inspect then
        local p=v.inspect
        local r=p.report or {}
        local state=health(p)
        local tint=condition(state)
        local frames=r.frames
        local multi=frames and #frames>1
        local hit=if frames then frames[v.frame] or r else r
        local total=r.hitCount or (frames and #frames) or 0
        local topHit=total-(r.offset or 0)
        local offset=if multi then 278 else 0
        if multi then
            label("Hit history",45,143,175,white,face(26,true))
            label((topHit+1-v.frame).." / "..total,219,146,73,body,small,1)
            local slot=260/#frames
            for i=1,#frames do rect(40+(i-1)*slot,186,slot-4,4,if i==v.frame then pink else rule) end
            for i,item in ipairs(frames) do
                local top=207+(i-1)*96
                local on=i==v.frame
                local active=on and v.selectHit
                if on then rect(40,top,260,88,if active then focusBlue else tile,12) else line(99,top+91,299,top+91,rule) end
                label(tostring(topHit+1-i),55,top+27,32,if active then white elseif on then pink else muted,strong,.5)
                label(item.part or "Unknown",99,top+15,194,if on then white else body,face(21,true))
                label(if i==1 then (if topHit==total then "Latest" else "Earlier hit") elseif frames[1].t==item.t then "Same second" else (frames[1].t-item.t).."s earlier",99,top+48,191,if active then white else muted,face(20))
            end
        end
        local mode,direction,located,estimated=Figure.draw(line,dot,rect,41+offset,139,782-offset,575,hit,Figure.subject(p),state=="Dead",angle or .38,v.zoom)
        label(mode or "Pose unavailable",45+offset,730,356,muted,small)
        label(string.format("%.2fx",v.zoom),692,729,130,white,face(22,true),1)
        label("Encounter journal",873,141,359,muted,face(22,true))
        label("#"..p.uid,1234,145,154,muted,small,1)
        headingFit(p.name,873,176,515,white,43)
        label(affiliation(p),873,227,515,colors[p.owner] or body,small)
        line(873,267,1388,267,rule)
        lastSeen(p,873,277,515)
        line(873,357,1388,357,rule)
        local which=if multi then "Hit "..(topHit+1-v.frame).." of "..total else "Hit"
        label(if hit.region then which.."    /    "..(hit.part or hit.region) elseif r.outcome then "Impact location unknown" else "No injury recorded",873,373,515,if hit.region then white else muted,if hit.region then strong else small)
        local caption=hitCaption(hit)
        if caption then label(caption,873,411,515,body,face(21)) end
        if hit.injury then
            label(if hit.path then "Simulated path" else "Estimated injury",873,457,280,muted,face(22,true))
            if hit.severity then
                label(({"Minor","Moderate","Severe","Critical"})[hit.severity],1176,456,210,if hit.severity==4 then red elseif hit.severity==3 then gold else body,face(22,true),1)
            end
            paragraph(hit.path or hit.injury,873,488,515,white,face(24,true),26,2)
        end
        if direction then
            for i=0,4 do line(873+i*10,562,879+i*10,562,tint,2.5) end
            label(if estimated then "Estimated point and direction" else "Estimated direction",940,549,433,muted,face(21))
        elseif hit.region then
            label(if located then "Direction unavailable" else "Region only   /   No exact impact point",873,549,515,muted,face(21))
        end
        local y=if hit.region then 608 elseif caption then 478 else 447
        local lines=math.floor((758-y-36)/24)
        line(873,y-16,1388,y-16,rule)
        if r.answer and r.answer~="Refused to talk" then
            label("Questioning",873,y,512,muted,face(22,true))
            y+=35
            for tip in r.answer:gmatch("[^\n]+") do
                y=paragraph(tip,873,y,515,body,face(18),19,2)+2
            end
        elseif p.life then
            label("John Dog's file",873,y,512,white,face(24,true))
            paragraph(p.life..(if p.sighting then "  "..p.sighting.text else ""),873,y+34,512,body,face(21),24,lines)
        elseif p.sighting then
            label("Visual identification",873,y,512,white,face(24,true))
            paragraph(p.sighting.where..". "..p.sighting.text,873,y+34,512,body,small,27,3)
        else
            if v.selectHit then
                label("Select a hit to rotate and zoom.",873,661,515,body,normal)
            elseif multi then
                label("Back returns to hit history.",873,661,515,body,normal)
            end
        end
        return
    end
    if v.news then
        local stories=v.news
        label("Leonida News",50,137,299,white,heading(32))
        local p=stories[v.history]
        if not p then label("No activity yet",711,410,675,white,big,.5) return end
        pages(337,293,#stories)
        rail(657,194,569,#stories,v.first,v.total)
        for i,r in ipairs(stories) do
            local y=193+(i-1)*96
            listRow(i,v.history,y,594,91)
            local title=r.headline or r.place or r.who
            local span=width(title,face(24,true))
            local single=span<=552
            local top=y+(if single then 14 else 6)
            label(r.topic or r.who,61,top,411,signalColor[r.signal] or muted,face(20,true))
            label(r.age,479,top,134,muted,face(20),1)
            paragraph(title,61,top+(if single then 30 else 26),552,white,face(if span>925 then 20 elseif single then 24 else 22,true),25,2)
        end
        onBlue=false
        local title=p.headline or p.place or p.who
        local x=717
        if p.signal then badge(p.signal,733,155,16) x=760 end
        label(p.topic or p.who,x,140,476,signalColor[p.signal] or pink,face(24,true))
        label(p.age,1243,141,143,muted,small,1)
        local long=width(title,heading(42))>1200
        local y=paragraph(title,715,178,672,white,if long then big else heading(42),if long then 43 else 49,3)+14
        if p.place and not title:find(p.place,1,true) then
            label(p.place,717,y,669,lilac,face(22,true))
            y+=35
        end
        line(717,y,1386,y,rule)
        y+=18
        local bottom=if v.earlier then 660 else 765
        -- The shared story selection consumes scroll offsets first. Cache
        -- line breaks per story so a long article never hides its last lines.
        local q=v.newsScroll or {}
        local code=Locale and Locale.code
        if not q.lines or q.copy~=p.body or q.context~=p.context or q.scale~=scale or q.size~=small or q.code~=code then
            local lines={}
            local function wrap(copy,context)
                if not copy or copy=="" then return end
                local part=""
                for gap,word in translate(copy):gmatch("(%s*)(%S+)") do
                    local t=if part=="" then word else part.." "..word
                    if part~="" and (gap:find("\n",1,true) or width(t,small,true)>648) then
                        table.insert(lines,{part,context})
                        part=word
                    else part=t end
                end
                if part~="" then table.insert(lines,{part,context}) end
            end
            wrap(p.body,false)
            wrap(p.context,true)
            q.lines=lines q.copy=p.body q.context=p.context q.scale=scale q.size=small q.code=code
        end
        local count=math.max(1,math.floor((bottom-y)/29))
        q.max=math.max(0,#q.lines-count)
        q.line=math.clamp(q.line or 0,0,q.max)
        rail(1387,y,bottom-y,count,q.line+1,#q.lines)
        for i=q.line+1,math.min(q.line+count,#q.lines) do
            local entry=q.lines[i]
            label(entry[1],717,y,648,if entry[2] then muted else white,small,0,true)
            y+=29
        end
        if v.earlier then
            local topY=math.min(y+23,664)
            rect(708,topY,684,108,panel,15)
            label("Earlier report",730,topY+12,599,pink,face(20,true))
            paragraph(v.earlier,730,topY+41,608,white,face(22,true),25,2)
            line(1356,topY+46,1364,topY+54,pink,2) line(1364,topY+54,1356,topY+62,pink,2)
        end
        return
    end
    if v.people then
        local items,sel=v.people,v.selected
        label("People",50,140,299,white,section)
        if v.linkedHeadline then
            label("From News",710,141,654,pink,face(23,true))
            local by=paragraph(v.linkedHeadline,57,316,557,white,strong,33,3)
            paragraph(v.linkedBody,57,by+20,557,body,small,28,math.max(1,math.floor((749-by)/28)))
        else
            local x,from,to=707,707,707
            local previous=v.filterFrom or v.filter or 1
            local cursor=v.filterCursor or v.filter or 1
            rect(707,130,681,51,panel,12)
            for i,name in ipairs(categories) do
                local w=categoryWidths[i]
                local selected=i==v.filter
                local focused=i==v.filterCursor
                if i==previous then from=x end
                if i==cursor then to=x end
                if focused then rect(x,131,w,49,focusBlue,11)
                elseif selected then rect(x+2,132,w-4,47,tile,10) end
                label(name,x,142,w,if focused or selected then white else body,face(20,true),.5)
                x+=w+7
            end
            local p=1-(1-(v.filterSlide or 1))^3
            local oldSpan=categoryWidths[previous]
            rect(from+(to-from)*p+12,178,oldSpan+(categoryWidths[cursor]-oldSpan)*p-24,3,pink,1)
            if v.tabs then
                -- Directional controls still belong to the main tabs.
            elseif v.filterCursor then
                label("Up    Tabs        Down    Results",984,729,401,body,small,1)
            elseif not (find and find.col) then
                label("Left / Right    Categories",984,729,401,body,small,1)
            elseif not find.choices then
                label("Up    Categories        Down    Results",984,729,401,body,small,1)
            end
        end
        local choices=find and find.choices
        if find then
            local x=40
            for i,w in ipairs({158,242,178}) do
                local focused=find.col==i
                local enabled=i==1 or find.enabled
                local tone=if focused then white elseif not enabled then muted elseif i==2 then colors[find.color] or pink else pink
                if focused then rect(x,187,w,45,focusBlue,10) else line(x,232,x+w,232,rule) end
                label(find.labels[i],x+14,198,w-49,tone,face(20,true))
                if enabled then
                    local d=if focused and choices then -3 else 3
                    local cx=x+w-21
                    line(cx-7,210-d,cx,210+d,tone,2.5)
                    line(cx,210+d,cx+7,210-d,tone,2.5)
                end
                x+=w+8
            end
            -- The menu replaces the result rows while open. Keep the count and preview in place.
            if choices then
                rect(40,241,594,#choices*47+8,panel)
                for i,s in ipairs(choices) do
                    local y=245+(i-1)*47
                    local on=i==find.choice
                    if on then
                        rect(44,y,586,46,focusBlue,9)
                    end
                    label(s,66,y+10,502,if on then white else body,face(22,true))
                    if i==find.committed then
                        local c=if on then white else pink
                        line(590,y+22,597,y+29,c,3) line(597,y+29,612,y+14,c,3)
                    end
                end
            end
        end
        if find and (#items==0 or find.loading) then
            if not find.loading then label("0 results",337,147,293,muted,small,1) end
            label(if find.loading then "Sorting..." elseif find.active then "No matches" elseif v.filter==6 then "No active rivals" else "No encounters here yet",710,405,672,white,big,.5)
            if v.filter==6 and not find.active and not find.loading then
                label("A rival must beat you once or survive two fights with you.",708,465,678,muted,small,.5)
            elseif find.active and not find.loading then
                label("Try a different family or rank.",710,466,672,muted,normal,.5)
            end
            return
        elseif #items==0 then
            label("No encounters here yet",150,410,1140,white,big,.5)
            return
        end
        pages(if v.live then 426 else 337,if v.live then 204 else 293,#items)
        if v.live then label("Hold "..confirm.." for live view",175,147,244,gold,face(18,true)) end
        if not choices then rail(657,if find then 244 else 200,if find then 516 else 551,#items,v.first,v.total) end
        for i,r in ipairs(items) do
            if choices then break end
            local y=if find then 244+(i-1)*87 else 198+(i-1)*94
            local active=listRow(i,sel,y,594,if find then 81 else 86,v.filterCursor or (find and find.col))
            if find then y-=4 end
            label(r.name,66,y+10,if find then 383 else 448,if active then white else body,if width(r.name,strong)>383 then face(20,true) else strong)
            label(r.age,if find then 455 else 518,y+14,if find then 154 else 91,muted,face(20),1)
            local police=r.role=="Police officer"
            local who=if police then r.role elseif colors[r.owner] then r.group.."  /  "..r.role else r.group
            label(who,66,y+49,350,if police then {.53,.78,1} else colors[r.owner] or muted,if width(who,small)>350 then face(20) else small)
            local state=health(r)
            label(state,427,y+49,181,condition(state),face(20,true),1)
        end
        onBlue=false
        local p=items[sel]
        do
            local tone=colors[p.owner] or body
            local m=v.memory
            if v.formerGang or v.vehicle or v.circumstances or (v.contactCount or 0)>0 then m=m or {} end
            contact(p,743,233)
            headingFit(p.name,795,195,592,white,43)
            label(affiliation(p),796,246,387,tone,small)
            label("Journal ID   #"..p.uid,1189,248,199,muted,face(20),1)
            -- Keep the person's name and last encounter anchored when
            -- moving between short records and long-running rivalries.
            local notes,rows={},0
            if v.memoryAt then
                for i,item in ipairs(v.memories) do
                    table.insert(notes,{v.eventAges[i],item.text,2})
                    rows+=2
                end
            elseif m then
                local function note(title,text)
                    if not text then return end
                    local lines=if width(text,face(20))>513 then 2 else 1
                    rows+=lines
                    table.insert(notes,{title,text,lines})
                end
                note("Lead",m.lead)
                note("Finances",v.circumstances)
                if v.vehicle then note("Vehicle",v.vehicle.kind.." · "..v.vehicle.label) end
                if v.memories and v.memories[1] and (v.contactCount>3 or not m.first) then
                    note(v.contactCount.." events",v.memories[1].text)
                end
                note("First meeting",m.first)
                note("Former gang",v.formerGang)
                note("Turning point",m.change or m.turn)
                if m.read then note(m.read.tag,m.read.cue)
                elseif m.arc and m.arc~=m.trait then note("Personality",m.arc) else note("Latest",m.latest) end
                local hint=if p.owner=="Crew" then Team.management[m.trait] else questioning[m.trait]
                if hint then note("Trait",m.trait.."   /   "..hint) end
                note(if m.rival then "Rival" else "Relationship",m.detail or m.bond)
                if p.owner=="Crew" and m.trust then note("Trust",m.trust.." / 5") end
                note("Nickname",m.earned)
            end
            for k=#notes,1,-1 do
                if rows<=9 then break end
                if notes[k][3]==2 then rows-=1 notes[k][3]=1 end
            end
            local r=p.report or {}
            local beside=not v.memoryAt and rows>0 and #notes<=3 and not (p.life or p.sighting or r.outcome or r.region or r.answer or r.joined or r.personal)
            local step=math.min(32,math.floor(200/math.max(1,rows)))
            local bottom=if rows==0 or beside then 710 else 702-rows*step
            local y=bottom+13
            if rows>0 and not beside then
                line(707,bottom,1388,bottom,rule)
                for _,note in ipairs(notes) do
                    label(note[1],710,y,155,muted,face(18,true))
                    paragraph(note[2],872,y,515,body,face(20),step,note[3])
                    y+=step*note[3]
                end
            end
            local state=health(p)
            line(707,284,1387,284,rule)
            local mode=Figure.draw(line,dot,rect,707,301,244,bottom-316,r,Figure.subject(p),state=="Dead",angle or .38,1)
            local x=975
            lastSeen(p,x,301,412)
            line(x,379,1387,379,rule)
            y=393
            local spacing=math.min(30,math.floor((bottom-y-5)/5))
            local function detail(t,c)
                if t then label(t,x,y,412,c or body,face(20)) y+=spacing end
            end
            if r.region then
                local hits=if r.frames and #r.frames>1 then #r.frames.." hits" else "Hit"
                detail(hits.."    /    "..(r.part or r.region),if state=="Dead" then red else gold)
            elseif r.outcome then detail("Impact location unknown",muted)
            elseif not p.life and not p.sighting then detail("No injury recorded",muted) end
            detail(hitCaption(r),white)
            if r.personal and p.status~="Dead" then detail(if p.waiting then "Outcome pending" else "Remembers you",gold) end
            if r.joined then detail("Recruited by "..r.joined,tone) end
            if r.answer then
                local tips=string.split(r.answer,"\n")
                detail(if #tips>1 then #tips.." answers   /   Inspect for details" else tips[1],body)
            end
            if beside then
                for _,note in ipairs(notes) do
                    line(x,y+7,1387,y+7,rule)
                    label(note[1],x,y+17,412,muted,face(20))
                    y=paragraph(note[2],x,y+44,412,white,small,25,2)+3
                end
            elseif (p.life or p.sighting) and y+80<=bottom then
                label(if p.life then "John Dog's file" else "Visual identification",x,y,412,white,face(24,true))
                paragraph(p.life or p.sighting.text,x,y+32,412,body,face(21),24,math.floor((bottom-y-32)/24))
            end
            label(mode or "Pose unavailable",710,729,273,muted,small)
            if v.memoryAt then label((if v.motorLog then "Vehicles  " else "History  ")..(v.memoryAt+1).."–"..(v.memoryAt+#notes).." of "..v.contactCount,982,729,405,mint,small,1) end
        end
        return
    end

    if v.settings then
        local s,k=v.settings,v.selected
        local groups=v.featureGroups or {[1]="Gameplay and display",[9]="Alerts and contracts",[14]="System",[18]="Campaign"}
        local order=not v.featureGroups and Display.optionOrder
        local cursor=if order then table.find(order,k) else k
        local switches=Display.switches or {}
        Display.switches=switches
        local y=115
        local group,selectedGroup
        local limit=15
        local first=math.clamp(cursor-7,1,math.max(1,#s-limit+1))
        local last=math.min(#s,first+limit-1)
        rail(792,133,620,limit,first,#s)
        for row=1,last do
            local i=if order then order[row] else row
            local opt=s[i]
            group=groups[i] or group
            if row<first or not opt then continue end
            if row==first or groups[i] then
                label(group,57,y+4,370,muted,face(20,true))
                if not v.featureGroups and row==first then
                    label(v.slot,461,y+4,194,muted,face(19),1)
                    label("v"..v.installed,662,y+4,98,muted,face(19),1)
                end
                y+=30
            end
            local danger=not v.featureGroups and i==22
            if i==k then selectedGroup=group listRow(i,k,y,738,34)
            elseif not groups[i] and row~=cursor+1 then line(58,y-2,760,y-2,rule) end
            label(opt[1],58,y+5,363,if danger then red elseif v.featureGroups and opt[4] then muted else white,face(24,i==k))
            local value=opt[2]
            if (v.featureGroups or i>=9) and (value=="On" or value=="Off") then
                local target=if value=="On" then 1 else 0
                local channel=if v.sandbox then -100-i elseif v.featureGroups then -i else i
                local p=if onBlue then target+((switches[channel] or target)-target)*.68 else target
                switches[channel]=p
                rect(708,y+4,52,26,{.29-.1*p,.3+.49*p,.33+.05*p},13)
                dot(721+26*p,y+17,10,white)
            elseif i==1 or i==15 or i==29 then
                local ink=if i==k then white else muted
                line(748,y+12,754,y+18,ink,2)
                line(754,y+18,748,y+24,ink,2)
            else
                local editing=i==k and v.editing
                label(if editing then "<   "..value.."   >" else value,420,y+6,340,if danger then red else body,small,1)
            end
            onBlue=false
            y+=36
        end
        local opt=s[k]
        label(selectedGroup,853,140,530,pink,face(20,true))
        label(opt[1],852,175,536,white,if width(opt[1],big)>536 then strong else big)
        if v.optionError or v.radioError then
            paragraph("Could not save. Try again.",853,231,534,red,small,29,2)
            return
        end
        local nextY=paragraph(opt[3],853,231,534,if v.update and v.update.state=="Update available" then gold else body,small,29,7)
        if v.update then
            local u=v.update
            line(853,nextY+16,1387,nextY+16,rule)
            label("Installed",853,nextY+36,196,muted,small)
            label(v.installed.." Alpha",1050,nextY+36,337,white,small,1)
            label("Latest release",853,nextY+75,196,muted,small)
            label(u.latest or "Unknown",1050,nextY+75,337,if u.latest then mint else muted,small,1)
            if u.notes then
                label("Release notes",853,nextY+141,534,pink,face(24,true))
                paragraph(u.notes,853,nextY+185,534,body,small,29,math.max(1,math.floor((765-nextY-185)/29)))
            end
            return
        end
        if v.featureGroups then
            line(853,nextY+16,1387,nextY+16,rule)
            label(opt[2],853,nextY+38,530,if opt[2]=="On" then mint else muted,face(28,true))
            paragraph(v.featureNote or "Saved separately for each Story Mode slot.",853,nextY+92,531,if v.featureNote then gold else muted,small,29,4)
            return
        end
        if k==1 then
            line(853,nextY+16,1387,nextY+16,rule)
            label("Contracts only",853,nextY+41,530,mint,face(25,true))
            paragraph("Play John Dog's jobs without running territory, gang wars or street encounters. Switch back to restore your choices.",853,nextY+86,531,body,small,29,5)
            return
        end
        if k>=18 then
            line(853,nextY+16,1387,nextY+16,rule)
            if v.choices and v.index then
                local start=math.clamp(v.index-2,1,math.max(1,#v.choices-4))
                for i=start,math.min(start+4,#v.choices) do
                    local y=nextY+34+50*(i-start)
                    if v.index==i then rect(846,y,547,46,if v.editing then focusBlue else panel,12) end
                    label(v.choices[i],868,y+9,498,if v.index==i then white else body,face(22,i==v.index),0,k==18)
                end
                rail(1401,nextY+34,246,5,start,#v.choices)
                if v.problem then paragraph(v.problem,853,nextY+297,534,red,face(20),24,2) end
            elseif k==22 then
                label("Campaign",853,nextY+33,230,muted,small)
                label(v.slot,1089,nextY+33,297,white,small,1)
            else
                label(opt[2],853,nextY+37,534,if opt[2]=="Off" then muted else mint,face(27,true))
            end
            return
        end
        if k==15 or k==17 then return end
        if k==16 then
            line(853,nextY+16,1387,nextY+16,rule)
            if v.binding then
                label("Press a key",853,nextY+41,531,gold,strong)
                label("Esc to cancel",853,nextY+94,531,body,small)
            elseif v.bindError then label("Could not save. Try again.",853,nextY+41,531,red,small)
            else
                label("Current key",853,nextY+41,230,muted,small)
                label(v.activeKey,1089,nextY+41,297,white,small,1)
            end
            return
        end
        -- Preview follows the description, even for the one-line settings.
        top+=math.min(0,nextY+33-461)*scale
        label("Preview",853,461,228,white,face(22,true))
        local valueColor=if opt[2]=="On" then mint elseif opt[2]=="Off" then muted else pink
        label(opt[2],1077,458,310,valueColor,face(24,true),1)
        line(853,498,1387,498,rule)
        local x=1120
        if k>=3 and k<=8 then
            rect(853,520,534,165,panel,17)
            if s[3][2]=="Off" and k<=6 then
                label("Floating names are off",854,603,532,muted,small,.5)
            else
                local who=s[4][2]
                local all=who=="Everyone nearby"
                local target=who=="Contract targets"
                if k==8 then
                    for _,d in ipairs({-1,1}) do line(x+188*d,650,x+235*d,650,muted,2) end
                end
                alpha=v.opacity or 1
                local size=(v.nameSize or 100)/100
                local py=594-(v.nameHeight or 0)
                local tint=if all then white else colors.S4S
                label(if all then "Maya Cruz" else "Noel Pierre",856,py,528,tint,face(23*size,true),.5)
                label(if all then "Civilian / Met" elseif target then "Under escort" else "San4San / Captain",
                    856,py+29*size,528,body,face(20*size),.5)
                label(if all then "Likes you" else "Hates you",856,py+53*size,528,if all then mint else red,face(19*size),.5)
                alpha=1
            end
            if k>=5 then
                local n=if v.range and v.index then (v.index-1)/math.max(1,#v.range-1) else 0
                rect(874,707,492,7,rule,4)
                rect(874,707,492*n,7,pink,4)
                dot(874+492*n,711,12,white)
                local unit=if k==6 then " m" elseif k==8 then "" else "%"
                if v.range then
                    label(v.range[1]..unit,865,734,115,muted,face(18))
                    label(v.range[#v.range]..unit,1262,734,115,muted,face(18),1)
                end
            end
        elseif k==2 or k==12 or opt[1]=="Contract sites" then
            rect(853,522,534,211,panel,17)
            for _,d in ipairs({-174,-75,35,151}) do line(x+d,526,x+d+44,729,rule,8) end
            line(857,652,1383,573,rule,11)
            line(857,725,1383,646,rule,7)
            if k~=12 then
                content.emblems.mask(955,660,19,{.32,.87,1},night,rect,dot,line)
                if k==2 then badge("Planned",x,610,20) end
                if opt[2]:find("^All") then
                    content.emblems.draw("M7",1034,569,19,colors.M7,rect,dot,line)
                    content.emblems.draw("Crew",1280,650,19,mint,rect,dot,line)
                end
            elseif opt[2]=="On" then
                content.emblems.target(x,628,27,white,rect,dot,line)
            else
                rect(x-83,545,166,166,gold,83,.34)
                dot(x,628,19,gold)
                label("?",x-18,613,36,night,face(28,true),.5)
            end
        else
            local sample=({
                [10]={"BuckMe","Last credit   +$120"},[11]={"Search area","Look for the person in the letter."},
                [14]={"Menu open","New message from John Dog","Promotion, loss or revenge"},
                [13]={"Nova Auto Junkyard","GTA tasks 3   /   Regroup no","Defenders 8   /   Reassigned 0   /   Raiders 0"}})[k]
            if opt[2]=="Off" then label("Hidden during play",854,556,532,muted,small,.5)
            elseif k==9 then
                left+=925*scale top+=522*scale
                sites.draw({id="M7",owner="M7",title="Nova Auto Junkyard",action="Alerted",status="Leader active",remaining=8},
                    face,width,rect,dot,line,label,content.emblems,colors,night,white,body,mint,red,gold)
            else
                rect(853,522,534,40+32*#sample,panel,18)
                for i,text in ipairs(sample) do
                    label(text,875,540+32*(i-1),490,if i==1 then white else body,face(if i==1 then 23 else 20,i==1))
                end
            end
        end
        return
    end
    if v.tree then
        return familyview(v,rect,line,dot,label,paragraph,headingFit,face,width,badge,colors,ink,panel,rule,white,body,muted,
            focusBlue,mint,red,gold,pink,lilac,officerPerk,Team.management,locator)
    end
    label(v.kicker,55,162,1300,mint,normal)
    label(v.title,55,216,1312,white,big)
    local y=304
    for i,s in ipairs(v.lines or {}) do
            local active=not v.tabs and i==v.history
            rect(50,y,1338,72,if active then tile elseif i%2==1 then panel else ink,0)
            paragraph(s,71,y+12,1290,body,normal,28,2)
            y+=78
    end
end

return Display
end
