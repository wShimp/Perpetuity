-- The original censored presenter is a small stencil beside the front page.
-- His shoulder stays on the painted silhouette while the elbow follows the
-- selected story and the hand keeps its finger horizontal.
local white={.953,.917,.821}
local ink={.05,.043,.034}
local red={.74,.1,.035}
local elapsed,last,aim,held
local function point(y,dot,line,image)
    local x0,y0=167,372
    local wx,wy=266,y+7
    local x,z=232-(y-216)*.08,(y0+wy)*.5+23
    for i=1,2 do
        local c=if i==1 then white else ink
        local a,b=if i==1 then 23 else 20,if i==1 then 19 else 16
        line(x0,y0,x,z,c,2*a)
        dot(x,z,a,c)
        line(x,z,wx,wy,c,2*b)
        dot(wx,wy,b,c)
    end
    dot(x0,y0,21,ink)
    local function folds(ax,ay,bx,by,upper)
        local dx,dy=bx-ax,by-ay
        local length=math.sqrt(dx*dx+dy*dy)
        local u,v=-dy/length*.57,dx/length*.57
        local function brush(t,h,r,k,w)
            line(ax+t*dx+h*u,ay+t*dy+h*v,ax+r*dx+k*u,ay+r*dy+k*v,white,w*.57)
        end
        if upper then
            brush(.03,-29,.82,-31,5)
            brush(.21,-22,.78,-30,3)
            brush(.21,30,.67,14,7)
            brush(.35,26,.77,26,3)
            brush(.44,14,.92,30,3)
        else
            brush(.04,27,.91,23,4)
            brush(.11,-25,.65,-23,4)
            brush(.25,-22,.07,-3,5)
            brush(.32,-9,.08,-5,2)
            brush(.7,-25,.83,26,3)
            for j=1,3 do
                local t=.72-j*.1
                dot(ax+t*dx+15*u,ay+t*dy+15*v,1.6,white)
            end
        end
    end
    folds(x0,y0,x,z,true)
    folds(x,z,wx,wy,false)
    if not image("news-hand",255,y-18,73,50,1) then
        line(260,y+8,285,y+3,white,22)
        line(279,y+3,323,y,white,8)
    end
end

-- Keep articles in the same reading order at every scale. Wrapping is
-- measured on the sheet itself, before the wall camera projects the ink.
local left,right=351,1320
local top,bottom=155,752
local span=right-left
local function wrap(s,font,width)
    local lines={}
    local line=""
    local function append(word)
        local candidate=if line=="" then word else line.." "..word
        if width(candidate,font,true)<=span then line=candidate return end
        if line~="" then table.insert(lines,line) end
        line=word
        -- A translation with no word breaks must also remain readable.
        if width(word,font,true)>span then
            line=""
            for ch in word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
                if width(line..ch,font,true)>span then table.insert(lines,line) line="" end
                line..=ch
            end
        end
    end
    for word in s:gmatch("%S+") do append(word) end
    if line~="" then table.insert(lines,line) end
    return lines
end

-- A change of active story resets the scroll state, but five of its six
-- neighbors usually stayed on screen. Retain only their immutable, already
-- translated lines. No story links, focus, age, or scroll position survive.
local recent={}
local cursor=1
local function typeset(heading,text,headline,copy,width,headlineSize,copySize)
    for _,item in ipairs(recent) do
        if item.heading==heading and item.text==text
            and item.h==headlineSize and item.c==copySize then
            return item.headings,item.lines
        end
    end
    local headings,lines=wrap(heading,headline,width),wrap(text,copy,width)
    if #text+#heading<=2048 then
        recent[cursor]={heading=heading,text=text,headings=headings,lines=lines,h=headlineSize,c=copySize}
        cursor=cursor%12+1
    end
    return headings,lines
end

return function(v,rect,dot,line,label,face,paragraph,width,image,translate)
    translate=translate or function(s)return s end
    image("tag4",10,44,253,101,1)
    local body=image("news",-12,231,314,326,1)
    local shown=image("newsprint",271,6,1148,820,1)
    local black=if shown then ink else white
    local accent=if shown then red else white
    if not shown or not image("mast",left,56,615,63,1) then
        label("THE VICE DISPATCH",left,59,615,black,face(43,2),nil,true)
    end
    local fine,headline,copy,link=face(19,2),face(35,2),face(21),face(22,2)
    local first=v.first or 1
    local total=v.total or #v.news
    local active=if total==0 then 0 else first+v.history-1
    label("Recent activity",978,56,208,black,fine,1)
    label(active.." "..translate("of").." "..total,978,80,208,black,face(30,2),1,true)
    line(left,132,right,132,black,3.6)
    line(left,139,right,139,black,1.25)
    if not v.news[v.history] then
        last=nil
        label("No activity yet",left,205,span,black,face(37,2))
        return
    end
    local pointer=v.pointer
    local hot=if pointer and pointer.free then pointer.hover else nil
    local scroll=v.newsScroll or {}
    v.newsScroll=scroll
    -- Reuse line breaks on stationary frames. Keep the cache on this
    -- edition rather than in the world or the campaign's story records.
    local headlineSize,copySize=width("Dispatch",headline,true),width("Dispatch",copy,true)
    if scroll.headlineSize~=headlineSize or scroll.copySize~=copySize then
        scroll.headlineSize,scroll.copySize=headlineSize,copySize
        scroll.layout={}
    end
    local entries=scroll.layout
    local leading=27
    for i,story in ipairs(v.news) do
        local title=story.headline or story.place or story.who or ""
        local topic=story.topic or story.who or ""
        local place=story.place or story.who or ""
        local byline=string.upper(translate(topic))
        if place~="" and place~=topic and place~=title then byline..="    /    "..translate(place) end
        local text=translate(story.body or "")
        if story.context then text..="  "..translate(story.context) end
        local heading=translate(title)
        local row=entries[i]
        if not row or row.heading~=heading or row.text~=text then
            local headings,lines=typeset(heading,text,headline,copy,width,headlineSize,copySize)
            row={heading=heading,text=text,headings=headings,lines=lines}
            entries[i]=row
        end
        local actions=i==v.history and (v.earlier or v.linkedStory)
        local header=25+40*#row.headings
        local fixed=header+(if actions then 41 else 0)
        local offset=0
        if i==v.history then
            local capacity=math.max(1,math.floor((bottom-top-fixed)/leading))
            scroll.max=math.max(0,#row.lines-capacity)
            scroll.line=math.clamp(scroll.line or 0,0,scroll.max)
            offset=scroll.line
        end
        row.id,row.byline,row.age="news:"..(first+i-1),byline,story.age or ""
        row.header,row.offset,row.actions=header,offset,actions
        row.height=fixed+leading*(#row.lines-offset)
    end
    for i=#entries,#v.news+1,-1 do entries[i]=nil end
    local function arrow(id,x,dir,enabled)
        local c=if hot==id and enabled then accent else black
        local a=if enabled then 1 else .23
        line(x-14,91-6*dir,x,91+6*dir,c,4,a)
        line(x,91+6*dir,x+14,91-6*dir,c,4,a)
        if enabled and v.hit then v.hit(id,x-30,62,60,60) end
    end
    arrow("news:up",1242,-1,active>1 or scroll.line>0)
    arrow("news:down",1309,1,active<total or scroll.line<scroll.max)
    -- The red index in the page margin tracks the selected article. If
    -- there's just one long report, use its text lines as the range.
    local range=if total>1 then total-1 else scroll.max
    if range>0 then
        local pos=if total>1 then active-1 else scroll.line
        local x,h=1352,bottom-top
        local size=math.max(40,h/(range+1))
        local y=top+(h-size)*pos/range
        local focus=hot=="news:rail" or (pointer and pointer.newsGrab)
        scroll.rail={x=x,y=top,h=h,size=size,thumb=y,range=range}
        line(x,top,x,bottom,black,if focus then 3 else 2,.48)
        for _,endY in ipairs({top,bottom}) do line(x-6,endY,x+6,endY,black,2,.67) end
        local half=if focus then 10 else 7
        rect(x-half,y,half*2,size,accent,1)
        for d=-5,5,5 do line(x-half+3,y+size/2+d,x+half-3,y+size/2+d,if shown then white else ink,1.5) end
        if v.hit then v.hit("news:rail",x-22,top-6,44,h+12) end
    else scroll.rail=nil end
    local gap=25
    local start=v.history
    local used=entries[start].height
    -- Keep one preceding story in view where possible. At the end of
    -- the archive backfill with complete earlier stories.
    while start>1 do
        local room=bottom-top-used-gap
        if v.history<#entries and (start<v.history or room-entries[start-1].height<115) then break end
        if entries[start-1].height>room then break end
        start-=1
        used+=entries[start].height+gap
    end
    local y=top
    local selected,hovered
    for i=start,#entries do
        local row=entries[i]
        local actions=row.actions
        local available=bottom-y-row.header-(if actions then 41 else 0)
        local count=math.min(#row.lines-row.offset,math.floor(available/leading))
        if count<math.min(1,#row.lines) then break end
        if i>start then line(left,y-13,right,y-13,black,1.15) end
        local y0=y
        local mark=y+43
        if i==v.history then selected=mark end
        if hot==row.id then hovered=mark end
        -- Only the article counted at the masthead carries the red double
        -- stroke. After the feed moves a different row can sit under the hand.
        if i==v.history then
            line(left-17,mark-13,left-22,mark+13,accent,4)
            line(left-10,mark-11,left-15,mark+12,accent,2)
        elseif hot==row.id then
            line(left-12,mark-10,left-16,mark+10,black,3,.68)
        end
        label(row.byline,left,y,span-149,black,fine,nil,true)
        label(row.age,right-145,y,145,black,fine,1,true)
        y+=25
        for _,s in ipairs(row.headings) do
            label(s,left,y,span,black,headline,nil,true)
            y+=40
        end
        for j=row.offset+1,row.offset+count do
            label(row.lines[j],left,y,span,black,copy,nil,true)
            y+=leading
        end
        if v.hit then v.hit(row.id,left-25,y0-5,span+25,y-y0+5) end
        if actions then
            local function action(id,title,x,w,on)
                local focus=if hot=="news:earlier" or hot=="news:person" then hot==id else on
                label(title,x,y+6,w,black,link)
                if focus then image("swipe",x,y+31,math.min(w,width(title,link)),5,1,accent) end
                if v.hit then v.hit(id,x,y,w,40) end
            end
            local showPerson=v.linkedStory and (v.newsAction or not v.earlier)
            local personWidth=math.clamp(width("View person",link)+10,122,257)
            if v.earlier then
                local earlierWidth=math.clamp(width("Earlier report",link)+10,125,249)
                action("news:earlier","Earlier report",left,earlierWidth,not showPerson)
                label(v.earlier,left+earlierWidth+9,y+8,span-earlierWidth-32-(if v.linkedStory then personWidth else 0),black,fine)
            end
            if v.linkedStory then action("news:person","View person",if v.earlier then right-personWidth else left,personWidth,showPerson) end
            y+=41
        end
        y+=gap
    end
    local target=math.clamp(hovered or selected or 218,190,602)
    local t=v.wallTime or 0
    if not last or t<last or t-last>.25 then aim=target elapsed=nil
    elseif held~=active then elapsed=t end
    if elapsed then
        local s=math.clamp((t-elapsed)/.32,0,1)
        target+=45*math.sin(math.pi*s)
    end
    aim+=(target-aim)*(1-math.exp(-19*math.max(0,t-(last or t))))
    last=t held=active
    if body then point(aim,dot,line,image) end
end
