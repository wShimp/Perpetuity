-- Each control pane owns its lettering. Browsing the inbox never reveals
-- the selected letter or moves its reading position.
local newsInk,seal={.105,.087,.082},{.59,.13,.073}
local chalk={1,.947,.805}
local ochre={1,.725,.21}
return function(v,portrait,rect,dot,line,label,paragraph,face,width,rail,listRow,
    white,body,muted,ink,panel,tile,rule,blue,accent,mint,gold,red,scale,drawContact,translate,language,image)
    local baseFace=face
    local function face(n) return baseFace(n,4) or baseFace(n,2) end
    local sub,em=face(20),face(26)
    local small,hand,large=face(24),face(31),face(44)
    local function tag(s,x,y,w,c,f,align)
        if not s then return end
        if width(s,f)>w then f=face(31) end
        if width(s,f)>w then f=em end
        label(s,x,y,w,c,f,align)
    end
    local function stroke(x,y,w,c)
        if image then image("swipe",x-3,y,w,9,.88,c) end
        dot(x-8,y+8,3,c)
        dot(x-16,y+12,1.7,c)
    end
    local pane=v.pane
    if not v.row and not v.opening then
        tag(v.nextJob or "Inbox",526,267,840,ochre,large)
        paragraph(v.empty or v.jobHint,526,361,801,chalk,face(26),33,4)
        label(v.record,526,574,823,muted,em)
        return
    end
    local j,row=v.contract,v.row
    local time=v.wallTime or 0
    local t=if v.flipAt then math.clamp((time-v.flipAt)/.28,0,1) else 1
    local tilt=(1-t)^2*(v.flipDir or 1)
    local fold=math.abs(math.cos(math.pi*t))
    local w=960*(.05+.95*fold)
    local x=948-w/2
    if image then
        image("paper",454,67,981,745,.85,{.67,.51,.35})
        if t<.82 then
            image("paper",x,52+tilt*47,w,754-tilt*32,1,{.86,.75,.62})
            local hinge=if tilt>0 then x else x+w
            line(hinge,79,hinge-tilt*14,781,{.95,.83,.58},5)
            return
        end
    end
    local posted=image and image("paper",460,54,980,752,1)
    local chalk,ochre=chalk,ochre
    if posted then
        chalk=newsInk ochre=seal
        white=chalk body={.21,.17,.14} muted={.28,.24,.22} mint={.026,.292,.21}
        gold=ochre red=ochre
    end
    tag(v.subject or "Contracts",526,104,618,ochre,face(31))
    if pane~="text" and v.total then label((v.first+v.selected-1).." / "..v.total,1155,104,207,muted,face(28),1) end
    line(526,150,1363,150,chalk,2)
    if pane~="text" then
        local live=pane=="actions" and j
        local name=if live then j.name else row and row.name
        tag(if live then "WANTED" else row and row.status or "Archive",522,169,473,ochre,face(54))
        tag(if live then j.total else v.amount and "$"..v.amount or v.credit,993,169,368,mint,face(43),1)
        tag(name,524,239,842,chalk,face(41))
        label(if live then j.site else row and row.place,526,304,616,body,face(26))
        label(if live then j.distance else v.record,1135,304,231,body,em,1)
        if live then
            label(j.group,526,348,490,body,face(26))
            label("Base fee   "..j.base,1016,348,347,body,em,1)
            if j.tier then
                label("Target intel",526,388,155,ochre,em)
                label((j.tier+1).."x health, improved aim, protection and stamina",694,389,675,body,sub)
            end
            for i,s in ipairs(j.extras) do
                label(s,526,433+(i-1)*33,830,if s:sub(1,4)=="Lost" then red else mint,face(23))
            end
            if v.answer then
                label(v.answer.title,526,519,831,ochre,em)
                paragraph(v.answer.body,526,560,818,body,sub,29,4)
            else
                local y=521
                if j.memory then y=paragraph(j.memory,526,y,823,muted,sub,28,2)+8 end
                if v.jobHint then paragraph(v.jobHint,526,y,814,chalk,face(23),32,3) end
            end
        else
            if v.opening then paragraph(v.opening[1],526,377,825,body,face(23),30,6) end
            tag(v.nextJob or v.ledger,526,594,817,muted,em)
        end
        local choices={}
        if live then
            table.insert(choices,v.primary)
            if v.retrySpawn then table.insert(choices,"Retry spawn") end
            table.insert(choices,v.secondary)
        end
        table.insert(choices,"Letter")
        local span=820/#choices
        line(526,677,1355,677,muted,2)
        for i,s in ipairs(choices) do
            local hot=i-1==v.choice
            local left=524+span*(i-1)
            if hot and image then image("news-mark",left,686,span,72,.96,ochre) end
            tag(s,left+6,704,span-12,if hot then ochre else body,face(30),.5)
        end
        return
    end
    if not v.opening then
        paragraph(v.empty or v.jobHint,526,265,823,body,face(23),32,4)
        return
    end
    -- Preserve the letter's wrap, spacing, signature and reading position.
    local q=v.scroll
    local pen,signature=chalk,ochre
    sub=face(29)
    local capacity,leading=9,35
    q.capacity=capacity
    if q.printed~=posted or q.language~=language or q.scale~=scale or q.font~=sub or q.text~=v.opening[1] or q.closed~=v.closing or q.aside~=v.aside or q.enclosure~=v.enclosure then
        q.language=language
        q.enclosure=v.enclosure
        q.aside=v.aside
        q.printed=posted q.scale=scale q.font=sub q.text=v.opening[1] q.closed=v.closing
        local rows={}
        local function push(s,c,align,space)
            table.insert(rows,{s,c,align,space=space})
        end
        local function passage(text,c,align,brief)
            local font=if c==signature then face(31) else sub
            if translate then text=translate(text) end
            local part=""
            for gap,word in text:gmatch("(%s*)(%S+)") do
                local t=if part=="" then word else part..gap..word
                -- Briefs separate the directions from the backstory with two spaces.
                -- Preserve John's deliberate spacing and the stacked outgoing sign-off.
                local split=gap:find("\n",1,true) or (brief and gap:find("  ",1,true))
                if part~="" and (split or width(t,font,true)>818) then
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
            push("Completion",signature,nil,true)
            letter(v.closing)
        end
        -- Fit even the densest nine-line window. Keep the same rhythm as it scrolls.
        local breaks,peak=0,1
        for i=1,#rows-1 do
            if rows[i].space then breaks+=1 end
            if i>=capacity and rows[i-capacity+1].space then breaks-=1 end
            peak=math.max(peak,breaks)
        end
        q.gap=math.min(10,math.floor((334-leading*capacity)/peak))
        q.rows=rows q.last=math.max(0,#rows-capacity)
        q.at=math.clamp(q.at,0,q.last)
    end
    local y=176
    for i=q.at+1,math.min(#q.rows,q.at+capacity) do
        local row=q.rows[i]
        if row[2]==rule then dot(542,y+12,3,signature) dot(560,y+10,2,signature)
        else label(row[1],526+(if row[2]==signature then 11 else 0),y,823,row[2],if row[2]==signature then face(31) else sub,if row[3] then 1 else nil,true) end
        y+=leading+(if row.space then q.gap else 0)
    end
    if q.last>0 then
        label((q.at+1).." - "..math.min(#q.rows,q.at+capacity).." of "..#q.rows,1157,104,206,signature,face(18),1)
    end
    -- Finished threads have no actions pane. Keep their receipts together
    -- with the last page of the reply, away from the reading area.
    if v.primary or q.at<q.last then return end
    if j and v.closing then
        tag(j.name,526,553,564,white,hand)
        label("Earned    "..j.total,1096,558,275,mint,em,1)
        label(j.site,526,601,539,body,sub)
        label("Base fee   "..j.base,1096,601,275,muted,sub,1)
        for i,s in ipairs(j.extras) do
            label(s,526,637+(i-1)*28,845,if s:sub(1,4)=="Lost" then red elseif s:sub(1,7)=="Pending" then gold else mint,sub)
        end
    elseif v.place then
        tag(v.row.name,526,551,856,white,hand)
        label(v.place,526,597,856,body,face(23))
        if v.amount then
            label((if v.row.hunt then "Paid" elseif v.street then "Street" else "Base").."   /   $"..v.amount.." earned   /   "..v.count.." of 2 bonuses",526,642,855,mint,face(23))
        end
    end
    local note=v.assessment or (not j and v.pending) or v.nextJob
    if note then paragraph(note,526,704,846,if v.pending then gold else muted,sub,24,3) end
end
