-- Menu locations use the same metric frame as the painted map.
local actions={"GPS site","Site history","Territory history","Assign Crew"}
return function(v,rect,dot,line,label,face,heading,colors,landBands,coastline,shore,landColor,night,rule,white,muted,pink,badge,
    paragraph,width,rail,listRow,signalColor,mint,gold,text,locator)
    local function daub(x,y,c)
        dot(x,y,6,c)
        dot(x-7,y+4,2.7,c)
        dot(x+4,y-6,2,c)
        dot(x-6,y-6,1.4,c)
    end
    if v.ops then
        local function icon(p,x,y,r)
            if p.kind=="Operation" or p.kind=="Intel" then
                local id=if p.status=="Home" then "Home" else p.owner
                Emblems.draw(id,x,y,r,colors[p.owner] or muted,rect,dot,line,p.kind=="Intel")
            else badge(p.kind,x,y,r,colors[p.owner]) end
        end
        local row=v.ops[v.selected]
        local battle=v.conflict and v.conflict.site==row.id and v.conflict
        local kind=if battle then battle.kind else row.kind
        local tone=colors[row.owner] or text
        local signal=signalColor[kind] or tone
        local small,sub,strong=face(20),face(23),face(28,true)
        local hand,large=face(24,3),face(44,3)
        local act=v.siteAction
        local function tag(s,x,y,w,c,f)
            if not s then return end
            if width(s,f)>w then f=face(31,3) end
            if width(s,f)>w then f=face(29,2) end
            label(s,x,y,w,c,f)
        end
        local function action(i)
            if i==4 and not row.owned then
                return if row.owner~="Vacant" then "Order raid" else nil
            end
            return actions[i]
        end
        -- Same arc for sites and commands. A step shifts the previous and
        -- next labels around one painted focal point, never both lists at once.
        local function neighbor(dir,x,y)
            if act then
                tag(action(act+dir),x,y,451,muted,hand)
            else
                local p=v.ops[v.selected+dir]
                if not p then return end
                icon(p,x-29,y+14,11)
                tag(p.site,x,y,458,muted,hand)
            end
        end
        neighbor(-1,202,247)
        neighbor(1,181,565)
        if act then
            tag(row.site,60,125,586,white,face(31,3))
            daub(61,382,pink)
            tag(action(act),91,353,554,pink,large)
            local hint=if v.hint and v.hint~="" then v.hint else "GPS destination   /   "..(row.store or row.site)
            paragraph(hint,94,427,530,text,sub,29,3)
        else
            if v.progress then
                label(v.progress,57,126,611,mint,face(22,true))
                label(v.exit,57,161,609,text,if width(v.exit,small)>609 then face(18) else small)
            end
            icon(row,69,384,25)
            tag(row.site,115,353,552,pink,large)
            label(row.label,117,421,398,tone,face(26,2))
            label(row.distance,516,423,139,text,small,1)
            label((v.first+v.selected-1).." / "..v.total,119,680,355,muted,small)
        end

        if v.timeline then
            tag("Site history",721,136,668,white,face(31,3))
            if v.lastHit then label(v.lastHit,723,188,667,muted,small) end
            local first=if v.lastHit then 248 else 224
            for k,r in ipairs(v.timeline) do
                local y=first+(k-1)*79
                local c=colors[r.owner] or muted
                local current=k==1
                if current then daub(739,y+18,c) else dot(739,y+18,3,c) end
                local name=r.name or (if r.owner=="Vacant" then "Crew handoff" else "Leadership vacant")
                label(name,767,y,466,if current then white else text,if current then strong else sub)
                label(r.label,767,y+32,466,c,small)
                label(if current then "Current" else r.age,1244,y+6,148,if current then mint else muted,small,1)
            end
            if #v.timeline==1 then label("No changes recorded here yet.",767,339,618,muted,sub) end
            if v.warning then paragraph(v.warning,707,717,674,gold,sub,28,2) end
            return
        end

        -- Geography stays fixed while actions change. Suppress other pins on
        -- the action wall so the destination is unmistakable.
        local project=locator(1030,160,366,495,1.18)
        if not act then
            local hx,hy
            for id,s in ipairs(v.sites) do
                if s.retired or id==row.id or (v.known and not v.known[id]) then continue end
                local x,y=project(s)
                if v.conflict and id==v.conflict.site then hx,hy=x,y
                else
                    dot(x,y,4,night)
                    dot(x,y,2.9,if v.owners then colors[v.owners[id]] or muted else muted)
                end
            end
            if hx then
                local sx,sy=project(v.sites[row.id])
                if (hx-sx)^2+(hy-sy)^2>35^2 then badge(v.conflict.kind,hx,hy,12) end
            end
        end
        local sx,sy=project(v.sites[row.id])
        if battle then dot(sx,sy,24,signal) end
        dot(sx,sy,21,night) dot(sx,sy,19,white)
        if battle then badge(kind,sx,sy,15,tone) else icon(row,sx,sy,15) end

        if battle then
            local when=if battle.overtime then "Turf war   /   Fighting continues"
                elseif battle.kind=="War" then "Turf war   /   "..battle.time.." remaining"
                elseif battle.wait and battle.wait~="" then "Raid at "..battle.time..", "..battle.wait else "Raid pending"
            paragraph(when,695,158,327,signal,face(24,true),28,3)
            local function side(top,role,group,count)
                label(role,695,top,163,muted,small)
                if count then label(count.." standing",855,top,161,text,small,1) end
                tag(group,695,top+29,323,white,hand)
            end
            side(277,"ATTACKING",battle.attacker,battle.attackers)
            side(401,"DEFENDING",battle.defender,battle.defenders)
            paragraph(row.leader,695,495,325,text,small,24,3)
        else
            local pending=row.owner=="Vacant"
            local objective=kind=="Objectives"
            local status=if kind=="Takeover" then (if pending then "Handoff pending" else "Claim on exit") else row.status
            if row.timing and row.timing~="" then status..="   /   "..row.timing end
            if act then label(row.label,695,176,327,tone,face(26,2)) end
            if status~="" then paragraph(status,695,221,326,signal,sub,27,3) end
            label(if objective then "SITE OBJECTIVES" elseif pending then "CREW ARRIVES" else "SITE LEADER",
                695,321,326,muted,small)
            if objective then
                paragraph(row.leader,695,360,321,white,sub,29,5)
            else
                local role,name=row.leader:match("^(.-)%s+/%s+(.+)$")
                local vacant=role=="Vacant"
                local primary=if vacant then role else name or row.leader
                local y=paragraph(primary,695,355,321,white,strong,32,3)
                if role then label(if vacant then name else role,695,y+8,322,muted,sub)
                elseif primary=="Officer unidentified" and kind~="Takeover" then
                    paragraph("Question a member of this group for a lead.",695,y+8,322,muted,small,24,3)
                end
            end
        end
        label("$"..row.rate.." per cycle",695,605,325,mint,face(26,2))
        if act then label(row.distance,695,644,320,muted,small) end
        if v.warning then paragraph(v.warning,695,704,686,gold,sub,28,2)
        elseif act and v.progress and (kind=="Takeover" or kind=="Objectives") then
            label(v.progress,62,665,586,mint,face(22,true))
            label(v.exit,62,702,595,text,small)
        end
        return
    end
    local a=v.atlas
    local small,body,caption=face(20),face(22,true),face(20,true)
    local function x(u) return 70+1.65*u end
    local function y(u) return 137+1.65*u end
    for _,b in ipairs(landBands) do rect(x(b[1]),y(b[2]),1.65*b[3],5.6,landColor) end
    for _,p in ipairs(coastline) do
        for j=3,#p,2 do line(x(p[j-2]),y(p[j-1]),x(p[j]),y(p[j+1]),shore,1.6) end
    end
    label("Leonida",54,154,200,white,face(28,true))
    label(a.sites.." operations",54,192,209,muted,small)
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
    line(533,733,596.525,733,muted,2)
    line(533,726,533,734,muted,2)
    line(596.525,726,596.525,734,muted,2)
    local raidX,raidY,siteX,siteY
    for i,s in ipairs(v.sites) do
        if s.retired or (v.known and not v.known[i]) then continue end
        local u=x(152+(s.x+2722)*.01925)
        local z=y(190+(1084-s.y)*.01925)
        if v.conflict and v.conflict.site==i then raidX,raidY=u,z end
        if i==a.selectedSite then siteX,siteY=u,z end
        local focus=not a.selectedSite and a.selectedOwner==a.owners[i]
        if a.moves[i]>0 then dot(u,z,if focus then 11 else 10,white) end
        dot(u,z,if focus then 9 else 8,night)
        local tone=if a.selectedOwner and a.selectedOwner~=a.owners[i] then muted else colors[a.owners[i]]
        dot(u,z,if focus then 7.5 elseif a.selectedOwner then 5.5 else 6.5,tone)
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
    label(if n>0 then transfers..across elseif a.partial then "No takeovers on record" else "No sites have changed hands",718,203,668,white,face(24,true))
    local note
    if a.peak>=2 then
        note=(if a.ties>1 then a.ties.." sites tied" else v.sites[a.hot].label).."   /   "..a.peak.." takeovers"..(if a.ties>1 then " each" else "")
    elseif a.counts.Vacant>0 then
        note="Awaiting a new owner   /   "..a.counts.Vacant
    else
        note="Site ownership at the start of the campaign and today"
    end
    label(note,718,242,670,muted,small)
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
        if a.selectedOwner==id then daub(696,z+13,c) end
        if Emblems then Emblems.draw(id,728,z+13,12,c,rect,dot,line) else dot(729,z+14,6.5,c) end
        label(a.labels[id],748,z,281,c,if id=="Crew" then body else face(23))
        label(tostring(first),1036,z,84,muted,small,1)
        for j=0,now-1 do
            dot(1150+8*(j%10),z+4+7*math.floor(j/10)+j%2,2.5,c)
        end
        label(tostring(now),1236,z,48,white,body,1)
        label(if diff==0 then "0" else string.format("%+d",diff),1300,z,85,
            if diff>0 then colors.Crew elseif diff<0 then loss else muted,if diff==0 then small else body,1)
    end
    if a.selectedSite then
        label(v.sites[a.selectedSite].label,718,736,440,white,body)
        label(a.labels[a.selectedOwner],1158,736,230,colors[a.selectedOwner],small,1)
    else
        label(if a.partial then "Earlier transfers are missing from this save." else "A takeover counts once the new owner moves in.",718,736,670,muted,small)
    end
end
