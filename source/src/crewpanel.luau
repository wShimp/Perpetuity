-- A section turn previews one tag. Once inside, only the two names on either
-- side of the current selection stay visible. Team owns all input and state.
local tabs={"Recruit","Roster","Assignments","Name","Funds","Style"}
local red,amber={1,.41,.38},{1,.77,.32}
local function signed(n,cash)
    return (if n<0 then "-" elseif n>0 then "+" else "")..(if cash then "$" else "")..math.abs(n)
end
local function dollars(n)
    return (if n<0 then "-$" else "$")..math.abs(n)
end
return function(a,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,atTabs,locator,funds,emblems,image)
    local sm,base,bold=face(23),face(26),face(31,2)
    local pen,brush,large=face(27,3),face(31,3),face(44,3)
    local function tag(s,x,y,w,c,f,align)
        if not s then return end
        if width(s,f)>w then f=brush end
        if width(s,f)>w then f=bold end
        if width(s,f)>w then f=face(26,2) end
        if width(s,f)>w then f=face(23,2) end
        label(s,x,y,w,c,f,align)
    end
    local function paint(x,y,w,c)
        if not image or not image("swipe",x,y,w,13,.96,c) then line(x,y+11,x+w,y+4,c,5) end
        dot(x-6,y+9,4,c)
        dot(x-13,y+5,2,c)
        line(x+w*.76,y+12,x+w+9,y+5,c,2)
        dot(x+w+15,y+4,2.8,c)
    end
    local function turn(x,y,d)
        line(x,y-13,x+17*d,y-2,pink,6)
        line(x+17*d,y-2,x-d*3,y+12,pink,4)
        dot(x-4*d,y+15,2.6,pink)
    end
    local function crest(art,x,y,r,tint)
        if not art or not tint or not emblems then return end
        if image then image("burst",x-r*1.88,y-r*1.58,r*3.76,r*3.16,.48,tint) end
        dot(x,y,r+6,night)
        emblems.preview(art,x,y,r,tint,rect,dot,line)
    end
    local function field(y,key,value,c)
        if not value or value=="" then return end
        label(key,740,y,219,lilac,if width(key,base)>219 then face(26,2) else base)
        label(value,966,y-4,423,c or white,if width(value,bold)>423 then face(23,2) else bold,1)
    end
    local function note(s,y,c)
        if s and s~="" then paragraph(s,740,y,650,c or lilac,if width(s,base)>1790 then sm else base,31,3) end
    end
    local function result()
        if a.msg then paragraph(a.msg,740,678,650,if a.good then mint elseif a.confirm then white else amber,base,31,3) end
    end
    local function balance(n)
        return if n<0 then red elseif n>0 then mint else white
    end

    if not a.manage and not a.posting and not (a.cash and a.cash.picking) then
        for i,name in ipairs(tabs) do
            local x=46+(i-1)*226
            local active=i==(a.cursor or a.tab)
            tag(name,x,84,218,if active then pink else lilac,face(29,2))
            if active then paint(x,123,math.min(198,width(name,face(29,2))+8),pink) end
        end
    end
    if a.cash then return funds.draw(a,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,rail,listRow,width,atTabs,image) end
    if a.tab==4 or a.n==0 then
        crest(a.crest,335,387,106,a.tint)
        tag(a.name,54,567,562,a.tint or mint,large,.5)
        if a.tab==4 then label("Current name",57,631,558,muted,pen,.5) end
        if a.operation then label(a.manage,740,161,650,lilac,bold) end
        tag(a.title,739,230,650,white,large)
        paint(740,283,math.clamp(width(a.title,large),145,590),pink)
        note(a.hint,328)
        if a.budget then
            local b=a.budget
            field(457,"Income",dollars(b.gross).." per cycle",mint)
            field(514,"Signing fee",dollars(b.signing))
            field(570,"Wages",dollars(b.wage).." per cycle")
            if b.fees>0 then field(626,"Signing fees due",dollars(b.fees),amber) end
        end
        result()
        return
    end

    local selected=a.at-(a.first or 1)+1
    local r=a.rows[selected]
    if a.manage or a.posting then tag(a.manage or a.title,62,112,586,white,face(31,2)) end
    for i,item in ipairs(a.rows) do
        local y=176+63*(i-1)
        if i==selected then
            line(37,y+4,51,y+16,pink,4) line(51,y+16,37,y+28,pink,4)
        end
        tag(item.label,68,y,if a.style then 263 else 585,if i==selected then pink else white,face(if i==selected then 32 else 27,2))
        if a.style then tag(item.choice,347,y,300,if i==selected then a.style.tint else muted,face(26,2),1) end
    end
    if a.n>1 then label(a.at.." / "..a.n,65,757,273,muted,face(23,2)) end

    if a.style then
        local s=a.style
        crest(s.art,1058,285,91,s.tint)
        turn(784,490,-1)
        turn(1327,490,1)
        tag(r.choice,820,459,474,s.tint,large,.5)
        label(r.at.." / "..r.total,876,519,362,lilac,pen,.5)
        if r.changed then label("Preview only. Apply to save.",60,556,581,white,base,.5) end
        if s.quote then
            local q=s.quote
            label(q.count.." hires    /    "..q.buy.." new purchases",740,563,650,white,base,.5)
            field(611,"Total cost",dollars(q.price).." / "..dollars(s.balance),if q.price>s.balance then red else mint)
            if not a.msg then note(q.why or "Only missing weapons cost money. Stored kits remain available in Roster.",677,if q.why then amber else lilac) end
        else
            local hint=if a.at==1 then "See your colors on crew labels."
                elseif a.at==2 then "Home and bodyguards keep their own symbols."
                elseif a.at==3 then "Changes the models used for new guards and reinforcements. Existing people change on their next visit."
                else "Personal choices in Roster take priority. A new model can change a face as well as clothing."
            if not a.msg then note(hint,589) end
        end
        result()
        return
    end

    if a.posting or a.manage then
        if r.position then
            label(r.tag,79,639,542,if r.tag=="Under raid" then red else lilac,base,.5)
        elseif not a.foreman then
            if r.note then
                local f=if r.note:find("Left / Right",1,true)==1 then pen else base
                label(r.note,58,639,586,white,f,.5)
            end
            if r.tag then label(r.tag,77,684,549,lilac,sm,.5) end
        end
    elseif a.after then
        label(a.source,57,639,586,lilac,base,.5)
    elseif not a.foreman then
        local role=if a.localSite then "Foreman" elseif a.deployed then "Bodyguard" elseif a.managing then "Manager" else "Reserve"
        label(role,63,639,577,white,bold,.5)
        if a.managing or a.deployed then label(r.note,62,684,576,lilac,sm,.5) end
    end

    local c=a.compare
    if c then
        local b,p=c.before,c.after
        local function post(y,caption,d,color)
            label(caption,740,y,159,muted,sm)
            tag(d.name,898,y-6,490,color,brush,1)
            if d.trait then
                label(d.trait..(if d.trust then "   /   Trust "..d.trust.." of 5" else ""),868,y+36,521,lilac,sm,1)
            end
        end
        post(173,"Current",b,lilac)
        post(271,"Proposed",p,white)
        local function delta(y,key,from,to,cash)
            local function format(n) return if cash then dollars(n) else signed(n) end
            label(key,740,y,191,lilac,base)
            label(format(from),926,y,116,muted,base,1)
            line(1069,y+8,1080,y+13,lilac,3)
            line(1080,y+13,1068,y+20,lilac,3)
            label(format(to),1062,y-4,155,white,bold,1)
            label(if from==to then "Even" else signed(to-from,cash),1223,y-4,165,balance(to-from),bold,1)
        end
        delta(402,"Per cycle",b.income,p.income,true)
        if c.protected then field(463,"Defense","Protected",mint)
        else delta(463,"Defense",b.defense,p.defense) end
        note(c.note,533,white)
        if c.from then
            label(c.from,740,601,647,lilac,bold)
            label(signed(c.money,true).." per cycle    "..(if c.points then signed(c.points).." defense" else "Protected"),740,640,649,muted,sm)
        end
    elseif a.localSite then
        tag(a.localSite,740,215,649,white,brush)
        field(306,"Trait",a.trait or "Unknown")
        field(370,"Defense",signed(a.defense).." points")
        label("No wages or crew slot",740,447,642,mint,bold)
        note("This foreman stays at the operation. Assign a hired manager to take over and earn Trust.",532)
    elseif a.foreman then
        local project=locator(1054,132,342,304,.75)
        for _,id in ipairs(a.owned) do
            if id==a.site then continue end
            local x,y=project(a.sites[id])
            dot(x,y,4.2,night) dot(x,y,3.1,mint)
        end
        local x,y=project(a.sites[a.site])
        dot(x,y,10,night) dot(x,y,8.5,white) dot(x,y,6,pink)
        tag(a.status,740,197,305,if a.status=="Under raid" then red else mint,brush)
        label(a.distance and a.distance.." away",740,253,300,lilac,base)
        label(dollars(a.income).." per 10 min",740,313,304,white,bold)
        field(448,a.position,if a.position=="Vacant" then "No one assigned" else a.foreman)
        local detail=(a.managerTrait or "")..(if a.managerTrust then "   /   Trust "..a.managerTrust.." of 5" else "")
        field(496,"Defense",if a.held then "Protected" else signed(a.defense).." points",mint)
        if detail~="" then label(detail,740,537,648,lilac,sm,1) end
        field(581,"Home",a.home or "Not set")
        local lock=if a.wait then "Can move in "..a.wait elseif a.held then "Safe from raids. Managers build Trust twice as fast."
            else a.block or (if a.manage then "Moving Home shifts protection and locks it for 24 in-game hours." else nil)
        if lock and not a.msg then note(lock,645,if a.wait or a.block then amber else lilac) end
    elseif a.after then
        local b,f=a.budget,a.after
        tag(a.trait,740,143,649,white,brush)
        label("Trust "..a.trust.." of 5",740,193,641,lilac,sm)
        field(259,"As manager",signed(a.income,true).." per cycle    "..signed(a.defense).." defense",mint)
        field(318,"As bodyguard",a.perk)
        field(415,"Signing fee",dollars(b.signing))
        field(472,"Wages",dollars(b.wage).." per cycle")
        field(531,"With hire",dollars(f.net).." per cycle")
        field(589,"First cycle after fees",dollars(f.next),balance(f.next))
        if not a.msg then note(a.hint,663) end
    elseif a.trust then
        tag(a.trait,740,156,644,white,brush)
        local progress=if a.trust==5 then "Maximum" elseif a.guardChoice or a.deployed then "+1 per job nearby"
            elseif not a.managing then "Duty or contracts" else "Next in "..a.cycles..(if a.cycles==1 then " cycle" else " cycles")
        label("Trust "..a.trust.." of 5    /    "..progress,740,212,644,lilac,sm)
        field(292,"Guard perk",a.perk)
        if a.guardChoice then
            field(354,"Health",a.health.."x normal",mint)
            field(416,"Accuracy",(a.aim or 60).." / 100")
        elseif a.budget then
            local b=a.budget
            local value=(if a.managing then a.income else 0)-b.wage
            field(354,"Net contribution",signed(value,true).." per cycle",balance(value))
            field(416,"Crew income",dollars(b.net).." per cycle",balance(b.net))
            field(471,"Wages",dollars(b.wages).." per cycle")
            if b.fees>0 then label("Fees due    "..dollars(b.fees),97,720,510,amber,sm,.5) end
        else
            field(354,"Manager",signed(a.income,true).." per cycle    "..signed(a.defense).." defense")
        end
        note(a.hint,537)
    end
    result()
end
