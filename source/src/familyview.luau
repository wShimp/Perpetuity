-- Family finances stay in the same place while the player moves between
-- the calibrated territory map and one officer's record.
return function(v,rect,line,dot,label,paragraph,headingFit,face,width,badge,colors,ink,panel,rule,white,body,muted,focusBlue,mint,red,gold,pink,lilac,officerPerk,management,locator)
    local t=v.tree
    local posts=t.posts
    local n=#posts
    local accent=colors[t.id] or mint
    local small,normal,bold=face(20),face(23),face(31,2)
    local hand,brush,large=face(27,3),face(31,3),face(44,3)
    local function tag(s,x,y,w,c,f,align)
        if width(s,f)>w then f=brush end
        if width(s,f)>w then f=face(37,2) end
        if width(s,f)>w then f=face(29,2) end
        if width(s,f)>w then f=face(23,2) end
        label(s,x,y,w,c,f,align)
        return math.min(width(s,f),w)
    end
    local function stroke(x,y,w)
        line(x-2,y,x+w+4,y-5,accent,5)
        line(x+w*.4,y+3,x+w+14,y-6,accent,2)
        dot(x-12,y+2,3,accent)
        dot(x-20,y-2,1.8,accent)
    end
    local function dollars(value)
        local digits=tostring(math.abs(value))
        local first=digits:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
        return (if value<0 then "-$" else "$")..first
    end
    local function pair(y,title,value,c)
        label(title,47,y,169,muted,if width(title,normal)<=169 then normal else face(26,2))
        label(value,218,y-5,242,c,if width(value,bold)<=242 then bold else face(26,2),1)
    end
    stroke(47,193,tag(v.title,45,131,420,accent,large))
    if t.crew then label(t.crewNote,47,212,415,body,small)
    else label(t.stance or "Independent",47,212,416,body,normal) end
    if not t.focus or n==0 then
        paragraph((t.profile or ""):gsub("%s+/%s+"," / "),47,267,423,body,small,25,2)
        label((t.siteCount or n).." sites    /    "..t.members.." members    /    "..t.supply.." supplies",47,343,417,body,small)
        pair(389,"Turf wars",t.results,body)
        local heat=math.clamp(t.pressure or 0,0,10)
        pair(432,"Pressure",heat.."/10",if heat>=8 then red else gold)
    end
    local y=if t.focus and n>0 then 326 else 503
    label("Reserves",47,y,159,muted,normal)
    tag(t.fundsText or dollars(t.reserve),201,y-11,259,white,brush,1)
    local rate=t.rate or 0
    pair(y+51,"Net per cycle",(if rate>0 then "+" else "")..dollars(rate),if rate<0 then red elseif rate>0 then mint else body)
    pair(y+96,"Upkeep",dollars(t.upkeep or 0),body)
    label("Last transaction",47,y+160,411,muted,small)
    if t.cashLabel and t.cashChange then
        local w=math.min(157,width(t.cashChange,bold)+4)
        paragraph(t.cashLabel,47,y+196,400-w,body,small,24,2)
        label(t.cashChange,460-w,y+192,w,if t.cashGain then mint else red,bold,1)
    else label("No transactions yet",47,y+196,405,body,small) end

    if n==0 then
        tag(if t.crew then "No assignments" else "No sites held",615,313,744,white,large)
        paragraph(if t.crew then "Take a site to put a crew member in charge." else "Officers appear here when this family holds a site.",
            616,398,670,muted,normal,30,3)
        return
    end
    if not t.focus then
        local op=t.operation
        if not op then return end
        if locator then
            local zoom=1.38
            local project=locator(964,153,446,556,zoom)
            local dense=n>8
            local u,z
            for _,pin in ipairs(t.pins) do
                local px,py=project(pin)
                if pin.id==op.id then u,z=px,py
                else
                    local dx,dy=pin.dx*zoom,pin.dy*zoom
                    if dx^2+dy^2>25 then
                        line(px,py,px+dx,py+dy,accent,1.4)
                        dot(px,py,2,white)
                    end
                    dot(px+dx,py+dy,if dense then 5.8 else 8,ink)
                    dot(px+dx,py+dy,if dense then 4.3 else 6,accent)
                end
            end
            if u then
                local radius=if dense then 11 else 15
                dot(u,z,radius,ink)
                dot(u,z,radius-1.5,white)
                dot(u,z,radius-4,ink)
                dot(u,z,radius-6,accent)
                if not dense then
                    for _,s in ipairs({-1,1}) do
                        line(u+s*16,z,u+s*20,z,white,2)
                        line(u,z+s*16,u,z+s*20,white,2)
                    end
                end
            end
        end
        local danger=op.kind=="War" or op.kind=="Planned"
        local state=if danger then red elseif op.kind=="Takeover" or op.kind=="Objectives" then gold else accent
        local status=if op.status~="" then op.status else "Operating"
        if op.timing then status..="   /   "..op.timing end
        label(op.index.." / "..n,547,191,144,muted,hand)
        label(op.distance,758,193,181,body,normal,1)
        stroke(546,311,tag(op.site,546,250,398,white,large))
        local note=op.store or op.origin
        if note then label(note,547,327,394,muted,small) end
        paragraph(status,547,379,391,state,if width(status,hand)<=391 then hand else face(26,2),31,2)
        paragraph(op.leader,547,456,395,body,face(26),31,3)
        label("Income per cycle",547,562,213,muted,small)
        label(dollars(op.rate),761,558,182,mint,bold,1)
        if op.warning then paragraph(op.warning,547,638,396,red,small,24,4) end
        return
    end

    local selected=math.clamp(t.selected or 1,1,n)
    local chosen=posts[selected]
    local function candidate(i,x,y,active)
        local p=posts[i]
        if not p then return end
        local name=if p.due then "Vacant" else p.name
        if active then
            dot(x-19,y+28,6,accent)
            dot(x-26,y+32,2.8,accent)
            dot(x-14,y+21,2,accent)
        end
        local run=tag(name,x,y,if active then 439 else 354,if active then white else muted,if active then large else brush)
        if active then stroke(x,y+60,run) end
    end
    candidate(selected-1,646,232,false)
    candidate(selected,548,371,true)
    candidate(selected+1,631,565,false)
    label(selected.." / "..n,555,454,155,muted,hand)
    local kind,activity
    if not chosen.unknown then
        if chosen.down then kind,activity="Down","Down"
        elseif chosen.war then kind,activity="War","Turf war"
        elseif chosen.planned then kind,activity="Planned","Raid tip"
        elseif chosen.job then kind,activity="Contract","Contract" end
    end
    tag(chosen.role,1026,158,373,accent,large)
    if chosen.unknown then
        paragraph(if chosen.sought then "Ask a family member for a lead." else "Location unknown. Seek a lead.",
            1026,227,378,if chosen.sought then pink else muted,normal,28,3)
    else
        label(chosen.site,1026,228,377,body,normal)
        if activity then
            badge(kind,1039,293,11)
            label(activity,1065,280,223,if kind=="War" or kind=="Planned" then red else gold,small)
        elseif not t.crew and chosen.role=="Enforcer" and (t.lieutenants or 0)>1 and selected>2+t.lieutenants then
            local lead=posts[3+(selected-3)%t.lieutenants]
            if lead and not lead.due and lead.role=="Lieutenant" then
                label("Under "..lead.name,1026,280,269,muted,small)
            end
        end
        if t.pinned then label("Pinned",1296,280,109,pink,small,1) end
    end
    local m=v.memory
    label(t.trait,1026,355,379,white,bold)
    label(t.grudge,1026,401,270,body,small)
    if m and m.rival then label("Rival",1315,401,89,gold,small,1) end
    local perk=t.temper and (if t.crew then management else officerPerk)[t.temper]
    local top=if perk then paragraph(perk,1026,451,378,body,small,24,2)+12 else 451
    top=paragraph(t.history or "",1026,top,378,muted,small,24,3)+13
    if m and not chosen.unknown and not chosen.due then
        local story=(m.arc~=m.trait and m.arc) or m.latest or m.change or m.turn or m.first
        if story then top=paragraph(story,1026,top,378,body,small,24,3)+10 end
        if m.bond then paragraph(m.detail or m.bond,1026,top,378,lilac,small,24,math.floor((778-top)/24)) end
    end
end
