-- Contracts and News are physical paper on the same wall. Only the game tick
-- may acknowledge a stamped receipt. Drawing updates transient motion only.
local P={}
local black={.035,.03,.02}
local graphite={.34,.30,.26}
local preprint={.085,.073,.062}
local white={.96,.938,.912}
local scarlet={.78,.104,.036}
local bright={1,.347,.204}
local duration=.49
local function settle(stack,t)
    if stack.flip and t-stack.flip>=duration then stack.previous=nil stack.flip=nil end
end

local function choices(v)
    local list={}
    if v.primary then
        table.insert(list,v.primary)
        if v.retrySpawn then table.insert(list,"Retry spawn") end
        table.insert(list,v.secondary)
    end
    return list
end
local function occurrence(w,index)
    return math.floor((w.dogSent-2*index)/100)
end
local function acknowledge(w,rt)
    local m=rt.dogMotion
    if m and m.impact and not m.recorded then
        local state=w.dogStamps
        if state and m.serial==occurrence(w,m.index) and state:sub(m.index,m.index)=="x" then
            state=state:sub(1,m.index-1).."."..state:sub(m.index+1)
            w.dogStamps=if state:find("x",1,true) then state else nil
            rt.dirtyAt=w.t
        end
        m.recorded=true
    end
end
function P.preview(v,ui,w)
    local i=v.closing and v.row and tonumber(v.row.num)
    v.awaitStamp=i and w and w.dogStamps and w.dogStamps:sub(i,i)=="x"
    v.answers=choices(v)
    v.answerIndex=math.clamp((ui.choice or 0)+1,1,math.max(1,#v.answers))
    v.stack={index=ui.mail}
end
function P.view(v,ui,w,rt)
    if not w then return end
    acknowledge(w,rt)
    local p=ui.pointer
    if v.open and not v.tabs and v.news then
        if p and not p.free then
            p.focus=if v.newsAction then "news:person" elseif v.earlier then "news:earlier" else "news:"..ui.feed
        end
    end
    if not v.open or v.tabs or not v.inbox then
        rt.dogMotion=nil rt.paperStack=nil
        return
    end
    -- A gesture changes whole letters. Remember the outgoing sheet without
    -- keeping a reference to the previous frame or to the saved campaign.
    local t=v.wallTime or 0
    local stack=rt.paperStack
    if not stack or stack.index~=ui.mail then
        local old=stack and stack.sheet
        stack={index=ui.mail}
        if old and ui.flipAt and t-ui.flipAt<duration then
            stack.previous=old stack.flip=t stack.direction=ui.flipDir or 1
        end
        rt.paperStack=stack
    end
    settle(stack,t)
    v.stack=stack
    local index=v.closing and v.row and tonumber(v.row.num)
    local m=rt.dogMotion
    if m and (m.index~=index or m.serial~=occurrence(w,index)) then m=nil rt.dogMotion=nil end
    if index and not m and w.dogStamps and w.dogStamps:sub(index,index)=="x" then
        m={index=index,serial=occurrence(w,index),elapsed=0}
        rt.dogMotion=m
    end
    v.stamp=m
    v.answers=choices(v)
    v.answerIndex=math.clamp((ui.choice or 0)+1,1,math.max(1,#v.answers))
    if p and not p.free then
        p.focus=if #v.answers>0 then "paper:action"..(v.answerIndex-1)
            elseif ui.mail<v.total then "paper:next" elseif ui.mail>1 then "paper:prev" else nil
    end
end

function P.input(ui,w,rt,dx,dy,enter)
    local v=rt.view
    if not v or ui.tabs or ui.newsLink or ui.inspect then return dx,dy,enter end
    local p=ui.pointer
    local free=p and p.free
    local hot=if free then p.hover or "" else ""
    local pressed=free and (p.click or enter) and dx==0 and dy==0
    if ui.tab==6 and v.news then
        local scroll=v.newsScroll
        local rail=scroll and scroll.rail
        if p and (p.start or not free or not rail) then p.newsGrab=nil end
        local start=free and rail and p.start and math.abs(p.x-rail.x)<=22 and p.y>=rail.y-6 and p.y<=rail.y+rail.h+6
        if free and rail and (p.newsGrab or start or (hot=="news:rail" and pressed)) then
            local offset=p.y-rail.thumb
            local grab=p.newsGrab or (if offset>=0 and offset<=rail.size then offset else rail.size/2)
            p.newsGrab=if p.grip then grab else nil
            local pos=math.clamp((p.y-rail.y-grab)/(rail.h-rail.size),0,1)
            local index=math.round(pos*rail.range)
            if v.total==1 then scroll.line=index
            elseif ui.feed~=index+1 then
                ui.feed=index+1
                ui.newsFromEnd=nil ui.newsAction=nil ui.returnStory=nil
            end
            ui.changed=true
            return 0,0,false
        end
        if p and dy==0 and not enter and p.wheel and p.wheel~=0 then
            local n=p.newsWheel or 0
            if n*p.wheel<0 then n=0 end
            n+=p.wheel
            if math.abs(n)>=.99 then
                dy=-math.sign(n)
                n-=math.sign(n)
                ui.changed=true
            end
            p.newsWheel=math.clamp(n,-1,1)
        elseif p then p.newsWheel=nil end
        if pressed then
            if hot=="news:earlier" and v.earlier then ui.newsAction=false return 0,0,true end
            if hot=="news:person" and v.linkedStory then ui.newsAction=true return 0,0,true end
            local target=tonumber(hot:match("^news:(%d+)$"))
            if target and target>=1 and target<=v.total then return 0,target-ui.feed,false end
            if hot=="news:up" then dy=-1
            elseif hot=="news:down" then dy=1
            else return 0,0,false end
            enter=false
        end
        -- A long article keeps its headline and links in sight. Read
        -- through its last line before advancing to the next story.
        if scroll and dy~=0 and (scroll.max or 0)>0 then
            local nextLine=math.clamp(scroll.line+dy*3,0,scroll.max)
            if nextLine~=scroll.line then
                scroll.line=nextLine
                return 0,0,false
            end
        end
        return dx,dy,enter
    end
    if ui.tab~=1 or not v.inbox then return dx,dy,enter end
    acknowledge(w,rt)
    local pick=tonumber(hot:match("^paper:action(%d+)$"))
    if pressed and (hot=="paper:prev" or hot=="paper:next") then
        return 0,if hot=="paper:prev" then -1 else 1,false
    end
    if dy~=0 then return 0,dy,false end
    local items=v.answers or choices(v)
    if #items==0 then return 0,0,false end
    if pressed then
        if not pick or pick>=#items then return 0,0,false end
        if ui.choice~=pick then ui.cancel=nil end
        ui.choice=pick enter=true
    elseif dx~=0 then
        ui.choice=math.clamp(ui.choice+dx,0,#items-1) ui.cancel=nil
        return 0,0,false
    end
    if enter then
        if v.stack and v.stack.previous then return 0,0,false end
        if not v.primary or ui.choice>=#items then return 0,0,false end
    end
    return 0,0,enter
end

-- Clip the approved transparent stencil into a static seated figure, a
-- lifting hand with the stamp, and the wet print revealed at contact.
local function john(v,rect,dot,line,image)
    local ox,oy,u=6,257,295/1254
    local function part(x,a,b,c,dy)
        return image("john",ox,oy+dy*u,295,295,1,nil,
            ox+x*u,oy+(a+dy)*u,ox+b*u,oy+(c+dy)*u)
    end
    if not part(0,0,1254,510,0) then return end
    local m=v.stamp
    local t=v.wallTime or 0
    if m and not v.inTransit and not (v.stack and v.stack.previous) then
        -- Count only time actually spent drawing this specific letter.
        local dt=if m.last then t-m.last else 0
        m.last=t
        if dt>=0 and dt<.18 then m.elapsed+=math.min(dt,.065) end
    end
    local s=if m then m.elapsed else 0
    local y=-119
    if s<.21 then y-=57*math.sin(s/.21*math.pi*.5)
    elseif s<.355 then y=-176+176*((s-.21)/.145)^2
    elseif s<.49 then y=0
    elseif s<.86 then y=-119*math.sin((s-.49)/.37*math.pi*.5) end
    part(0,510,190,1254,0)
    part(470,510,1254,763,0)
    part(581,763,1254,1254,0)
    -- Complete the jacket and white envelope beneath the raised stamp.
    rect(ox+182*u,oy+758*u,402*u,165*u,{.02,.02,.02})
    rect(ox+183*u,oy+923*u,402*u,178*u,white)
    line(ox+186*u,oy+956*u,ox+445*u,oy+1075*u,black,1.7)
    line(ox+445*u,oy+1075*u,ox+587*u,oy+993*u,black,1.7)
    if s>=.355 then
        part(196,961,584,math.min(1254,975+(s-.355)*731),0)
        m.impact=true
    end
    part(174,510,470,763,y)
    part(184,763,580,990,y)
end

-- Keep the authored sequence. Paragraphs, valediction and enclosure have
-- different spacing, even when two pieces of correspondence share one sheet.
local function copy(v,translate)
    local paragraphs={}
    local function add(s,space,kind,right)
        if s and s~="" then
            table.insert(paragraphs,{text=s,before=space or 1,kind=kind,align=if right then 1 else nil})
        end
    end
    local function letter(body,aside)
        if not body then return end
        for i=1,3 do
            if body[i] then add(translate(body[i]),if i==1 then 1.65 else 1) end
        end
        if aside then add(translate(aside)) end
        if not body[4] then return end
        local endText=translate(body[4])
        -- Translate before separating the signature. Preserve irregular
        -- spacing, bespoke endings and the final outgoing line breaks.
        local closing,signature
        if not body.outgoing and not body[4]:find("\n",1,true) and body[4]:match(",%s+[^,%.]+$") then
            closing,signature=endText:match("^(.*,)%s+([^,]+)$")
        end
        if closing then
            add(closing,1.18)
            add(signature,0,"signature")
        else
            add(endText,1.18,nil,body.outgoing)
        end
    end
    letter(v.opening,v.aside)
    local function note(text,space)
        if text then add(translate(text),space or .42,"note") end
    end
    local j=v.contract
    if v.enclosure then note(v.enclosure,1.85)
    elseif j then note(j.name..". "..j.site..". "..j.group..".",1.85)
    elseif v.place and v.row then note(v.row.name..". "..v.place..".",1.85) end
    if j and not v.closing then
        local term=translate("Base fee").."  "..j.base
        for _,extra in ipairs(j.extras or {}) do term..="    "..translate(extra) end
        add(term,.69,"note")
        if j.tier then add(translate("Target intel").."    "..(j.tier+1)..translate("x health, improved aim, protection and stamina"),.42,"note") end
        note(j.memory)
    end
    if v.closing then
        letter(v.closing)
        if v.amount then add("$"..v.amount.." "..translate("earned").."    "..(v.count or 0).." "..translate("of 2 bonuses"),1.35,"note") end
    end
    if not v.opening then note(v.nextJob or "Inbox") note(v.empty or v.jobHint) note(v.record) end
    return paragraphs
end
local function arrange(paragraphs,width,face,maxY,baked)
    -- Try each size against the same tokens. The fixed handwriting atlas
    -- has integer advances at 60 units per em. The compatibility path
    -- measures its own actual font, which need not scale linearly.
    for _,p in ipairs(paragraphs) do
        local units=baked and face(60,if p.kind=="note" then 5 else 4)
        local words={}
        local offset=0
        for spaces,word in p.text:gmatch("(%s*)(%S+)") do
            local i=#words
            offset+=#spaces
            words[i+1],words[i+2]=offset+1,offset+#word
            words[i+3]=if spaces:find("\n",1,true) then false elseif units then width(spaces,units,true) else spaces
            words[i+4]=if units then width(word,units,true) else word
            offset+=#word
        end
        p.words=words
    end
    -- Protect the foot of the page for the reply and game prompts. Give
    -- normal letters a narrower measure before trying the full paper width.
    for _,size in ipairs({28,24,21,18}) do
        local cap=if size>=24 then 882 elseif size==21 then 922 else 960
        local rows={}
        local units,breaks=0,0
        for _,p in ipairs(paragraphs) do
            local px=if p.kind=="note" then (if size==28 then 24 elseif size==24 then 21 else size)
                elseif p.kind=="signature" then math.min(28,size+3) else size
            local f=face(px,if p.kind=="note" then 5 else 4)
            local start,stop,advance=nil,nil,0
            local gap=if #rows==0 then 0 else p.before
            local function emit()
                if not start then return end
                table.insert(rows,{p.text:sub(start,stop),0,p.align,gap,font=f,px=px})
                breaks+=gap
                units+=px
                gap=0
            end
            local words=p.words
            for i=1,#words,4 do
                local space,word=words[i+2],words[i+3]
                local w=if baked then word*px/60 else width(word,f,true)
                local gapWidth=if not start or not space then 0 elseif baked then space*px/60 else width(space,f,true)
                if start and (not space or advance+gapWidth+w>cap-4) then
                    emit() start=nil
                end
                if not start then start=words[i] advance=w
                else advance+=gapWidth+w end
                stop=words[i+1]
            end
            emit()
        end
        -- Use the space between paragraphs before reducing leading. Never
        -- squeeze a long letter just to keep the larger handwriting.
        local step=math.min(1.37,(maxY-breaks*size*.68)/math.max(1,units))
        if step>=1.23 or size==18 then
            local gap=math.min(size*1.05,(maxY-units*step)/math.max(1,breaks))
            local y=0
            for _,row in ipairs(rows) do
                y+=row[4]*gap
                row.y=y
                y+=row.px*step
            end
            return {rows=rows,cap=cap,leading=step*size,gap=gap,used=y,font=face(size,4)}
        end
    end
end

local function prompt(v)
    if v.answer then return v.answer.title,v.answer.body end
    if not v.opening then return v.ledger end
    if v.closing then return v.pending or v.assessment,v.nextJob end
    return v.jobHint,v.nextJob
end
local function getSheet(v,face,width,translate,scale,baked)
    local paragraphs=copy(v,translate)
    local memo={}
    for i,p in ipairs(paragraphs) do memo[i]=(p.kind or "")..p.text end
    local cache=table.concat(memo,"\n")
    local q=v.scroll or {}
    local t=q.layout
    local status=v.row and v.row.status
    local live=status=="Active" or v.primary and v.primary~="Accept"
    local first,second=prompt(v)
    local height=(if v.opening then 683 else 742)-80-(if first or second then 69 else 0)
    local measure=width("Mission",face(24,5),true)
    if not t or t.measure~=measure or t.cache~=cache or t.height~=height or t.fontKey~=face(24,4) or t.scale~=scale then
        t=arrange(paragraphs,width,face,height,baked)
        t.measure=measure t.fontKey=face(24,4) t.cache=cache t.scale=scale t.height=height
        q.layout=t
    end
    local sheet={layout=t,note=first,detail=second,answers=v.answers or choices(v),selected=v.answerIndex or 1,
        fields=v.opening~=nil,live=live,accepted=live or v.closing~=nil or status=="Abandoned",
        declined=status=="Passed",closed=v.closing~=nil,stamp=v.stamp,pendingInk=v.awaitStamp}
    return sheet
end
P.typeset=getSheet
local function drawing(v,rect,dot,line,label,face,paragraph,width,image,translate,scale,left,top,zoom)
    image("tag0",11,27,274,132,1)
    local stack=v.stack or {}
    local time=v.wallTime or 0
    settle(stack,time)
    john(v,rect,dot,line,image)
    local hover=v.pointer and v.pointer.free and v.pointer.hover
    local function chevron(y,d,id)
        local c=if hover==id then white else bright
        for _,i in ipairs({0,8}) do
            line(245,y-d*i,262,y+d*(13-i),c,4)
            line(262,y+d*(13-i),279,y-d*i,c,4)
        end
        if v.hit then v.hit(id,229,y-27,69,54) end
    end
    if (stack.index or 1)>1 then chevron(202,-1,"paper:prev") end
    if (stack.index or 1)<(v.total or 0) then chevron(651,1,"paper:next") end
    local sheet=v.typeset or getSheet(v,face,width,translate,scale)
    stack.sheet=sheet
    local ink=zoom and P.ink
    if ink then ink.request(sheet.layout) end
    local function printPage(page,dx,dy,interactive)
        local paper=image("paper",310+dx,19+dy,1120,784,1)
        local pen=if paper then black else white
        local t=page.layout
        local x=870-t.cap/2+dx
        local y=80+dy
        if x>=0 then
            if not (paper and ink and ink.show(t,left+(870+dx)*zoom,top+y*zoom,zoom)) then
                for _,r in ipairs(t.rows) do
                    label(r[1],x,y+r.y,t.cap,pen,r.font,r[3],true)
                end
            end
            local lower=if page.fields then 683 else 742
            y+=t.used+math.clamp((lower-80-t.used-52)*.55,12,45)
            if page.note then y=paragraph(page.note,x,y,t.cap,pen,face(21,5),26,if page.detail then 1 else 2) end
            if page.detail then paragraph(page.detail,x,y+3,t.cap,pen,face(21,5),26,1) end
        end
        if not page.fields then return end
        local f=face(28,4)
        local by=727+dy
        for i,key in ipairs({"Accept","Decline","Complete"}) do
            local title=translate(key)
            local start=402+dx+(i-1)*313
            local right=start+286
            local colon=start+width(title,f,true)+6
            if start<0 then continue end
            local id="paper:action"..(i-1)
            local offer=interactive and not page.live and page.answers[i]==key
            local chosen=offer and (if v.pointer and v.pointer.free then hover==id else page.selected==i)
            if offer and v.hit then v.hit(id,start-5,by-43,300,65) end
            -- The dog stamps the last line. Keep its preprinted ink lighter
            -- than the two reply fields, even before the job has been taken.
            local field=if i==3 and paper then graphite else pen
            label(title,start,by-25,206,if i==3 and paper then preprint else pen,f,0,true)
            dot(colon,by-13,1.7,field) dot(colon,by-4,1.7,field)
            line(colon+11,by,right,by-1,if chosen then scarlet else field,if chosen then 4.5 else 1.65)
            local x=(colon+11+right)*.5
            local y=by-12
            if (i==1 and page.accepted) or (i==2 and page.declined) then
                line(x-15,y-16,x+13,y+10,scarlet,5.1)
                line(x+13,y+10,x+18,y+13,scarlet,2)
                line(x+18,y-20,x-13,y+14,scarlet,5.5)
                line(x-13,y+14,x-17,y+17,scarlet,2)
            elseif i==3 and page.closed and not page.pendingInk and (not page.stamp or page.stamp.impact) then
                -- Only the ink phase touches the completion line. No action or credit lives here.
                if not (ink and ink.seal and ink.seal(left+x*zoom,top+y*zoom,zoom)) then
                    for _,r in ipairs({22,27}) do
                        for j=1,36 do
                            if j==9 or (j==23 and r==27) then continue end
                            local a,b=(j-1)*math.pi/18,j*math.pi/18
                            line(x+r*math.cos(a),y+r*math.sin(a),x+r*math.cos(b),y+r*math.sin(b),
                                scarlet,if r==27 then 3 else 1.5,.65+.09*(j%4))
                        end
                    end
                end
                line(x-12,y-1,x-3,y+9,scarlet,5)
                line(x-3,y+9,x+14,y-13,scarlet,5)
            end
        end
        if interactive and page.live then
            for i,title in ipairs(page.answers) do
                local id="paper:action"..(i-1)
                local y=577+(i-1)*60
                if v.hit then v.hit(id,9,y-7,211,50) end
                local active=if hover then hover==id else i==page.selected
                label(title,9,y,211,if active then bright else white,face(23,3),.5)
            end
        end
    end
    -- Two fixed sheets sit behind the full back page even during a
    -- shuffle. Draw their exposed edges only, retaining a generous bleed
    -- for the torn paper. Hosts without clips use the original layers.
    local bottomTint,topTint={.52,.46,.37},{.75,.68,.57}
    if image("paper",294,27,1124,791,.88,bottomTint,294,27,332,771) then
        image("paper",294,27,1124,791,.88,bottomTint,294,771,1418,818)
    else image("paper",294,27,1124,791,.88,bottomTint) end
    if image("paper",320,6,1112,803,.98,topTint,320,6,1432,51) then
        image("paper",320,6,1112,803,.98,topTint,1386,51,1432,779)
        image("paper",320,6,1112,803,.98,topTint,320,779,1432,809)
    else image("paper",320,6,1112,803,.98,topTint) end
    -- One page is always stationary at (310,19), even during a flip.
    -- Its almost opaque interior hides the third backing sheet as well.
    -- Keep all four torn edges plus a bleed wider than the transparency.
    local backTint={.88,.83,.74}
    if image("paper",298,16,1122,793,1,backTint,298,16,1420,54) then
        image("paper",298,16,1122,793,1,backTint,298,54,345,768)
        image("paper",298,16,1122,793,1,backTint,1395,54,1420,768)
        image("paper",298,16,1122,793,1,backTint,298,768,1420,809)
    else image("paper",298,16,1122,793,1,backTint) end
    if stack.previous and stack.flip and time-stack.flip<duration then
        local down=stack.direction>0
        local u=math.clamp((time-stack.flip)/duration,0,1)
        local p=if down then u else 1-u
        local away=math.sin(math.pi*p)^2
        local dx=-1107*away
        local dy=47*math.sin(2*math.pi*p)-30*away
        local moving=if down then stack.previous else sheet
        local rest=if down then sheet else stack.previous
        -- Only the face on top needs live fallback lettering. Cached paper
        -- underneath can slide back into view without another typesetting pass.
        if p<.5 then
            image("paper",310,19,1120,784,1)
            if ink then ink.show(rest.layout,left+870*zoom,top+80*zoom,zoom) end
            printPage(moving,dx,dy,false)
        else
            image("paper",310+dx,19+dy,1120,784,1)
            if ink then ink.show(moving.layout,left+(870+dx)*zoom,top+(80+dy)*zoom,zoom) end
            printPage(rest,0,0,false)
        end
    else printPage(sheet,0,0,true) end
end

function P.draw(v,rect,dot,line,label,face,paragraph,width,image,colors,control,translate,scale,broadcast,left,top,zoom)
    if not v.open or v.tabs or not (v.inbox or v.news) then return false end
    local pad=v.buttons
    local back=if pad then pad.back else "Backspace"
    local confirm=if pad then pad.accept else "Enter"
    control(76,850,249,back,v.back or "Wall",bright,0)
    if (v.total or 0)>1 then
        control(344,850,366,"Up / Down",if v.inbox then "Contracts" else "Story",bright,0)
    end
    local buttons=v.answers or {}
    if #buttons>1 or (v.earlier and v.linkedStory) then
        control(715,850,359,"Left / Right","Choose",bright,0)
    end
    if #buttons>0 or (v.news and v.primary) then
        control(1076,850,286,confirm,if v.news then v.primary else "Select",bright,1)
    end
    if v.news then
        broadcast(v,rect,dot,line,label,face,paragraph,width,image,translate)
    else
        drawing(v,rect,dot,line,label,face,paragraph,width,image,translate or function(s)return s end,scale,left,top,zoom)
    end
    return true
end
return P
