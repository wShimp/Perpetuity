-- Contacts and their history share the same selection, including when filtering.
return function(v,image,dot,line,label,face,width,control,colors,acid,white,muted,rect,paragraph,angle,portrait,questioning,stroke,ox,oy,k)
    local p=v.people[v.selected]
    local q=v.find
    local col=q and q.col
    local function tap(id,x,y,w,h)
        if v.hit then v.hit(id,x,y,w,h) end
        return v.pointer and v.pointer.hover==id
    end
    local function head(s,x,y,w,c,n)
        local f=face(n,3)
        local span=width(s,f,true)
        if span>w then
            f=face(math.max(26,math.floor(n*w/span)),3)
            if width(s,f,true)>w then f=face(25,2) end
        end
        label(s,x,y,w,c,f,nil,p and s==p.name or false)
    end
    local function family(owner)
        local c=colors[owner]
        if not c then return white end
        -- Keep a custom dark Crew colour identifiable on the dark brick.
        local l=c[1]*.21+c[2]*.72+c[3]*.07
        if l>=.55 then return c end
        local lift=(.55-l)/(1-l)
        return {c[1]+(1-c[1])*lift,c[2]+(1-c[2])*lift,c[3]+(1-c[3])*lift}
    end
    if not image("tag3",19,8,249,106,1,acid) then head("People",31,39,249,acid,43) end
    if q then
        local hot=tap("filters",278,28,175,74)
        label("Filters",280,44,171,if hot or col or v.onFilter or q.active then acid else white,face(31,3),.5)
        if q.active or col then line(312,88,424,81,acid,4) end
    end
    if v.linkedHeadline then
        paragraph(v.linkedHeadline,54,196,363,white,face(27,true),35,5)
    else
        if col then
            -- The rules unfold from the tag. Contact names remain below.
            local names={"Category","Sort by","Family","Rank"}
            for i=0,if q.enabled then 3 else 1 do
                local y=147+i*42
                local tone=if col==i then acid else white
                label(names[i+1],41,y,110,tone,face(22,2))
                local s=if i==0 then ({"All","Gang members","Civilians","Animals","Dead","Rivals"})[v.filter] else q.labels[i]
                for k,side in ipairs({"-","+"}) do
                    local x=if k==1 then 144 else 392
                    local hot=tap("filter:"..i..":"..side,x,y-6,42,40)
                    label(if k==1 then "<" else ">",x,y-4,42,if hot then white else acid,face(24,3),.5)
                end
                local font=if width(s,face(19))<=207 then face(19) else face(19,2)
                label(s,186,y+1,206,if i==2 and q.color then family(q.color) else tone,font,.5)
            end
        end
        local list=v.list or {y=148,step=42}
        for i,row in ipairs(v.people) do
            local y=list.y+(i-1)*list.step
            local hot=tap("person:"..(v.first+i-1),34,y-5,357,list.step-1)
            local selected=i==v.selected
            local f=face(25,true)
            if width(row.name,f,true)>332 then f=face(24,2) end
            label(row.name,56,y,332,family(row.owner),f,0,true)
            if selected or hot then
                local c=if selected then acid else white
                line(35,y+9,45,y+15,c,3)
                line(45,y+15,33,y+20,c,3)
                if selected then image("swipe",54,y+27,math.min(339,width(row.name,f,true)+8),5,.95,c) end
            end
        end
        if list.thumb then
            local x,y,h=list.x,list.y,list.h
            local hot=tap("people:scroll",x-20,y,40,h)
            local c=if hot or list.drag then white else acid
            line(x,y,x-2,y+h,muted,2,.62)
            line(x+4,y+3,x+2,y+h*.61,muted,1,.36)
            local z=y+list.thumb
            line(x-2,z+3,x,z+list.size-3,c,9)
            line(x+5,z+5,x+4,z+list.size-5,c,2)
            for j=-1,1 do
                local m=z+list.size*.5+j*6
                line(x-10,m+2,x+9,m-2,c,3)
            end
        end
        if not p then label(v.foot or "No encounters",41,list.y+13,370,muted,face(25,true)) end
    end
    if p then
        local r,m=p.report or {},v.memory or {}
        local state=if p.status=="Dead" then "Dead" else r.outcome or p.status or ""
        head(p.name,478,32,536,family(p.owner),43)
        local role=p.role and p.role~="" and p.role~=p.group
        label(if role then p.group.."   /   "..p.role else p.group,1025,50,392,family(p.owner),face(26,2),1)
        local _,bearing,located,estimated,segment=Figure.draw(line,dot,rect,467,143,427,586,r,Figure.subject(p),state=="Dead",angle or .38,1,stroke,ox,oy,k)
        local caption=if bearing then (if estimated then "Estimated point and direction" elseif segment and not r.path then "Simulated path" else "Estimated direction")
            elseif r.region then (if located then "Direction unavailable" else "Region only   /   No exact impact point") else nil
        label(state,487,if caption then 732 else 749,387,if state=="Dead" then {1,.35,.27} elseif state=="Wounded" then {1,.84,.28} else acid,face(27,3),.5)
        label(r.part or r.region or (if p.waiting then "Outcome pending" elseif r.outcome then "Impact location unknown" else ""),
            487,if caption then 769 else 794,387,white,face(22),.5)
        if caption then label(caption,488,800,385,if bearing then {1,.83,.44} else muted,face(19),.5) end
        local y=145
        local shown=portrait(p)
        if (v.contactCount or 0)>0 and not col and not v.linkedHeadline then
            local both=v.hasCars and v.hasNotes
            local function history(key,title,x,active)
                local size=if both then 225 else 460
                local on=tap(key,x,87,size,43)
                label(if v.memoryAt and active then "Back to details" else title,x,92,size,
                    if on or v.memoryAt and active then white else acid,face(24,3),1)
            end
            if v.hasNotes then history("memories","History",940,not v.motorLog) end
            if v.hasCars then history("vehicles","Vehicles",if both then 1175 else 940,v.motorLog) end
        end
        local seen={}
        local key,body=face(21,2),face(19)
        local function note(title,s,headline)
            if not s or s=="" or seen[s] or y>790 then return end
            local narrow=shown and y<404
            local span=if narrow then 245 else 460
            local gutter=math.max(124,width(title,key)+14)
            local stacked=narrow or headline or gutter>174
            if stacked then gutter=0 end
            local first=if stacked then y+25 else y+1
            local rows=math.min(3,math.floor((824-first)/23))
            if rows<1 then return end
            seen[s]=true
            label(title,938,y,if stacked then span else gutter-9,acid,if headline then face(21,3) else key)
            y=paragraph(s,938+gutter,first,span-gutter,white,body,23,rows)+9
        end
        if v.memoryAt then
            local start=if shown then 409 else 155
            for i,item in ipairs(v.memories) do
                local top=start+(i-1)*84
                label(v.eventAges[i],938,top,460,acid,key)
                paragraph(item.text,938,top+27,460,white,body,23,2)
            end
            local function jump(id,text,x)
                local on=tap(id,x,757,123,53)
                label(text,x,765,123,if on then white else acid,face(23,3),.5)
            end
            if v.memoryAt>0 then jump("newer","Newer",925) end
            if v.memoryAt+#v.memories<v.contactCount then jump("older","Older",1274) end
            label((v.memoryAt+1).."–"..(v.memoryAt+#v.memories).." of "..v.contactCount,1054,768,207,white,key,.5)
        else
        note("Last seen",p.where.."   /   "..p.age)
        note("Lead",m.lead,true)
        note("Finances",v.circumstances)
        if v.vehicle then note("Vehicle",v.vehicle.kind.." · "..v.vehicle.label) end
        local bond=m.detail or m.bond
        local cue=state~="Dead" and m.read
        if cue and bond and bond:sub(1,#cue.tag+7)==cue.tag.."   /   " then
            bond=bond:sub(#cue.tag+8)
        end
        if not cue or cue.tag~=bond then note(if m.rival then "Rival" else "Relationship",bond) end
        if cue then note(cue.tag,cue.cue) end
        local recent=m.latest or (not m.turn and m.first)
        note("Latest",recent or (p.sighting and p.sighting.text),true)
        local hint
        if state~="Dead" and m.trait and (not m.arc or m.arc==m.trait) then
            if p.owner=="Crew" then
                hint=if p.role=="Bodyguard" then Team.perks[m.trait] else Team.management[m.trait]
            elseif questioning and colors[p.owner] and (m.rival or (m.trait~="Hotheaded" and m.trait~="Resourceful")) then
                hint=questioning[m.trait]
            end
        end
        note("Personality",if hint then m.trait.."  /  "..hint else m.arc or m.trait)
        if p.owner=="Crew" and m.trust and state~="Dead" then note("Trust",m.trust.."/5") end
        -- An answer can contain several tips. Give each a fresh baseline
        -- instead of passing embedded newlines to a single-line text draw.
        if r.answer then
            local printed=false
            for answer in r.answer:gmatch("[^\r\n]+") do
                if seen[answer] then continue end
                if not printed then
                    if y>767 then break end
                    label("Questioning",938,y,if shown and y<404 then 245 else 460,acid,face(21,3))
                    y+=26 printed=true
                end
                local rows=math.min(2,math.floor((824-y)/23))
                if rows<1 then break end
                seen[answer]=true
                dot(943,y+12,3,acid)
                y=paragraph(answer,957,y,if shown and y<404 then 226 else 442,white,body,23,rows)+4
            end
            if printed then y+=6 end
        end
        note(if r.equipped then "Equipped" else "Weapon",r.caption)
        note("Simulated path",r.path)
        if r.severity then note("Estimated injury",r.injury) end
        if r.frames and #r.frames>1 then
            local parts={}
            local last,n
            for _,f in ipairs(r.frames) do
                local part=f.part or f.region
                if not part then continue end
                if part==last then n+=1 parts[#parts]=part.." x"..n
                else last,n=part,1 table.insert(parts,part) end
            end
            note("Hit history",(r.hitCount or #r.frames).."   "..table.concat(parts," / "))
        end
        note("Turning point",m.change or m.turn)
        for k,e in ipairs(v.memories or {}) do
            note(if k==1 then (v.contactCount.." events") else "Earlier",e.text)
        end
        note("Former gang",v.formerGang)
        note("First meeting",m.first)
        note("Nickname",m.earned)
        note("John Dog's file",p.life)
        end
    end
    control(34,844,398,if v.buttons then v.buttons.back else "Backspace",if col then "Done" elseif v.linkedHeadline then "News" else "Wall",acid)
    if not v.linkedHeadline then
        control(495,844,394,"Up / Down",if col then "Move" elseif v.memoryAt then "History" else "Person",acid,.5)
        if col then control(955,844,418,"Left / Right","Change",acid,1)
        elseif v.onFilter then control(955,844,418,if v.buttons then v.buttons.accept else "Enter","Filters",acid,1)
        elseif (v.contactCount or 0)>0 then control(955,844,418,if v.buttons then v.buttons.accept else "Enter",if v.memoryAt then "Details" else "History",acid,1) end
    end
end
