-- The ticker owns only presentation. A loaded slot's news and grudges are
-- the baseline, and none of this queue, audio state or timing is persisted.
local N={}
local sounds={menu=.3,contract=.68,promotion=.82,death=.15,betrayal=.65,revenge=.68,event=.5}
local priority={contract=7,betrayal=6,revenge=5,death=4,promotion=3,event=2}
local function play(vise,w,s,key)
    if not vise.audio or not vise.audio.play or w.options.sounds==false then return end
    -- VISE replaces the current voice. Never truncate a previous cue.
    if w.t<(s.free or 0) then return end
    local ok,started=pcall(vise.audio.play,"InPerpetuityAudio/"..key..".wav")
    if ok and started then s.free=w.t+sounds[key] end
end
local function relationships(w,s,post)
    s.nextLinks=w.t+.5
    s.front=w.links and w.links[1]
    for _,r in ipairs(w.links or {}) do
        local prev=s.known[r]
        if not prev then
            prev={}
            s.known[r]=prev
        end
        if post and not r.dead and r.name then
            if r.crossed and not prev.crossed then
                post("betrayal","Betrayal",r.name.." remembers the broken truce.")
            elseif r.blames and r.loss and r.lossAt and prev.loss~=r.lossAt then
                post("revenge","Revenge",r.name.." blames you for the death of "..r.loss..".")
            end
        end
        prev.crossed,prev.loss=r.crossed,r.lossAt
    end
end
function N.reset(w,rt)
    local s={stories=w.news,head=w.news and w.news[1],known=setmetatable({},{__mode="k"}),pool={}}
    rt.bulletins=s
    relationships(w,s)
end
function N.menu(vise,w,rt)
    if not rt.bulletins then N.reset(w,rt) end
    play(vise,w,rt.bulletins,"menu")
end

local multiple={promotion="promotions",death="deaths",betrayal="betrayals",revenge="grudges"}
local deathRanks={Boss=true,Captain=true,Lieutenant=true,Enforcer=true,Manager=true,Foreman=true,Bodyguard=true,Reserve=true}
local function collect(w,rt,s,notify)
    local function post(key,title,text,important)
        local list=rt.notices
        local slot=s.pool[key]
        local active=slot and list and not slot.card.slide and w.t-slot.at<6 and table.find(list,slot.card)
        local existing
        -- The regular feed already announces some major events. Reuse
        -- its exact card, including the special bodyguard death notice.
        for _,n in ipairs(list or {}) do
            if n.body==text or (key=="death" and n.title=="Bodyguard" and n.body:sub(-6)==" died."
                and text:sub(1,#n.body-6)==n.body:sub(1,-7)) then
                existing=n
                break
            end
        end
        if existing and existing.title=="Bodyguard" then existing.motif=key return end
        if active and multiple[key] and slot.card~=existing then
            if existing then
                if existing.offer or existing.signal or existing.shortcut or existing.pay then return end
                table.remove(list,table.find(list,existing))
            end
            slot.count+=1
            slot.card.title=slot.count.." "..multiple[key]
            if important and not slot.important then
                slot.card.body=text
                slot.important=true
            end
            slot.card.remaining=math.max(slot.card.remaining or 0,3)
            return
        end
        if not existing then
            notify(title,text,2.5)
            list=rt.notices
            existing=list and list[#list]
        end
        if not existing then return end
        existing.motif=key
        if existing.title=="Crew" or existing.title=="Grudge" or existing.title=="Rival" then existing.title=title end
        if multiple[key] then
            s.pool[key]={card=existing,at=w.t,count=1,important=important}
        end
    end
    local news=w.news or {}
    local stop=if s.head then table.find(news,s.head) else #news+1
    s.head=news[1]
    -- A replaced or truncated history is not a batch of new alerts.
    if stop then
        for i=stop-1,1,-1 do
            local e=news[i]
            local k,text=e.who,e.text
            if not text or text=="" or text:find(" was spotted ",1,true) then continue end
            if k=="Death" then
                -- A previous escape can make an ordinary member newsworthy.
                -- The journal records their actual post before succession.
                local role=e.actor and rt.deathRole and rt.deathRole(e.actor)
                if (role and not deathRanks[role]) or (not role and e.brief) then continue end
                local summary=text:match("^(.- died%.) The last known posting was ") or text
                post("death","Death",summary,not e.brief)
            elseif k=="Promotion" or (k=="Succession" and (text:find(" now leads ",1,true) or text:find(" took over at ",1,true))) then
                if e.mine then post("promotion","Promotion",text) end
            elseif k=="Betrayal" or (k=="Crew" and text:find(" defected to ",1,true)) then
                post("betrayal","Betrayal",text)
            elseif k=="Revenge" or k=="Reprisal" or (k=="Rival" and text:find(" has come looking for you.",1,true))
                or (k=="Grudge" and text:find(" remembers you.",1,true)) then
                post("revenge","Revenge",text)
            elseif k=="DriveBy" then post("event","Drive-by",text)
            elseif k=="Informant" then
                -- The result replaces its own instruction as soon as
                -- the rendezvous is complete.
                for index,n in ipairs(rt.notices or {}) do
                    if n.title=="Informant" and n.body:find("Meet them on foot",1,true) and n.body~=text then
                        table.remove(rt.notices,index)
                        break
                    end
                end
            end
        end
    end
    return post
end

local important={Rescue="event",Alliance="event",Truce="event",Respect="event",["Extortion stopped"]="event",
    Ambush="event",Informant="event",["Turf war"]="event",["Defend your turf"]="event",
    ["Raid underway"]="event",["Takeover failed"]="event",["Leader down"]="death",
    ["Rival reunion"]="event",Betrayal="betrayal",Revenge="revenge",Promotion="promotion",Death="death"}
function N.tick(vise,w,rt,ui,notify)
    local s=rt.bulletins
    if not s or s.stories~=w.news then
        N.reset(w,rt)
        s=rt.bulletins
    end
    local changed=w.news and w.news[1]~=s.head
    local links=w.links and (changed or s.front~=w.links[1] or w.t>=s.nextLinks)
    local enabled=w.options.alerts
    if enabled and (changed or links) then
        local post=collect(w,rt,s,notify)
        if links then relationships(w,s,post) end
    elseif not enabled then
        s.head=w.news and w.news[1]
        if links then relationships(w,s) end
    end
    local list=rt.notices
    if not list or ui.open or ui.talk or rt.noSave then return end
    -- Only the strongest newly visible event sounds in a burst. The first
    -- four cards are the same ones aged and drawn by the HUD.
    local cue
    for i=1,math.min(#list,4) do
        local n=list[i]
        if n.heard or n.slide then continue end
        local key=n.motif or (if n.offer then "contract" elseif n.signal then "event"
            elseif n.title:sub(1,13)=="In memory of " then "death" else important[n.title])
        if not key then continue end
        n.motif=key
        if not enabled or w.options.sounds==false then
            n.heard=true
            continue
        end
        if w.t<(s.free or 0) then continue end
        n.heard=true
        if not cue or priority[key]>priority[cue] then cue=key end
    end
    if cue and (cue=="contract" or w.t>=(s.nextSound or 0)) then
        play(vise,w,s,cue)
        s.nextSound=w.t+2.4
    end
end

-- Small hand-drawn marks keep the event legible without relying on
-- platform-specific font glyphs or new textures.
local ink={.063,.071,.096}
local text={.98,.985,1}
local detail={.84,.858,.904}
local mint={.42,.9,.73}
local accent={promotion=mint,death={.79,.81,.92},betrayal={1,.69,.35},
    revenge={1,.46,.46},event={.48,.75,1},contract={1,.82,.48}}
local function symbol(k,rect,line)
    local color=accent[k] or accent.event
    rect(14,13,32,32,color,10,.15)
    local function stroke(x,y,a,b) line(30+x,29+y,30+a,29+b,color,2.2) end
    if k=="promotion" then
        for _,y in ipairs({-2,4}) do
            stroke(-7,y,0,y-4)
            stroke(0,y-4,7,y)
        end
    elseif k=="death" then
        stroke(-6,8,4,-4)
        stroke(4,-4,2,-8)
        stroke(2,-8,-2,-8)
        stroke(-2,-8,-4,-4)
        stroke(-4,-4,6,8)
    elseif k=="betrayal" then
        stroke(-7,4,-7,-6)
        stroke(-7,-6,-1,-6)
        stroke(1,6,7,6)
        stroke(7,6,7,-4)
        stroke(4,-8,-4,8)
    elseif k=="revenge" then
        stroke(-7,-3,3,-3)
        stroke(-7,-3,-2,-8)
        stroke(-7,-3,-2,2)
        stroke(3,-3,7,1)
        stroke(7,1,7,6)
        stroke(7,6,1,6)
    else
        for _,d in ipairs({-1,1}) do
            stroke(0,-8,3*d,-2)
            stroke(3*d,-2,8*d,0)
            stroke(8*d,0,3*d,2)
            stroke(3*d,2,0,8)
        end
    end
end

function N.draw(notices,count,bottom,face,width:(string,any)->number,rect,line,label,paragraph,badge,anchor)
    local title,font,hint=face(20,true),face(18),face(18,true)
    for i=1,math.min(count,#notices) do
        local t=notices[i]
        local badgeName=t.signal or (if t.shortcut then "Contract" else nil)
        local x=if t.motif or badgeName then 58 else 16
        local summary=t.body
        if t.motif=="death" and t.title~="Bodyguard" and summary:find(" of ",1,true) then
            summary=summary:gsub(" died%.$","")
        end
        local n=width(summary,font)
        local span=math.clamp(math.max(n,width(t.title,title),if t.pay then width(t.pay,font) else 0,
            if t.shortcut then width(t.shortcut,hint) else 0),239,if t.motif and not badgeName then 372 else 456)
        local h=68+(if n>span then 22 else 0)+(if t.pay then 22 else 0)+(if t.shortcut then 23 else 0)
        local w=x+span+16
        local a=1-(1-(t.arrival or 1))^3
        local exit=t.slide or 0
        local collapse=math.max(0,exit*2-1)
        local visible=1-collapse*collapse*(3-2*collapse)
        local opacity=(.2+.8*a)*math.max(0,1-2*exit)
        if opacity==0 then
            bottom+=(h+8)*visible
            continue
        end
        anchor(w,bottom+h,h,opacity,15*(1-a)+13*exit)
        rect(-1,3,w+2,h+1,ink,18,.19)
        rect(0,0,w,h,detail,17,.19)
        rect(1,1,w-2,h-2,ink,16,.92)
        if badgeName then badge(badgeName,30,29,14)
        elseif t.motif then symbol(t.motif,rect,line) end
        label(t.title,x,10,span,text,title)
        local y=paragraph(summary,x,35,span,detail,font,22,2)
        if t.pay then
            label(t.pay,x,y,span,mint,font)
            y+=22
        end
        if t.shortcut then label(t.shortcut,x,y+1,span,accent.event,hint) end
        bottom+=(h+8)*visible
    end
end
return N
