-- The contract search, property emblems and streamed leader have separate lifetimes.
-- Older runners retain every distinct text_key for the session. The allowances
-- for that fallback survive in-game restarts and campaign switches. Newer cores
-- can instead serve a changing caption at one fixed hash per marker.
local function allowance(limit)
    local used={}
    return function(title,plain)
        if used[title] then return title end
        if limit==0 then return plain end
        limit-=1 used[title]=true
        return title
    end
end
local ownerLabel=allowance(96)
local personLabel=allowance(68)
-- Keep room for first aid even after a long run of different site leaders.
local guardLabel=allowance(12)
local intelLabel=allowance(48)
local searchLabel=allowance(48)
local loadLabel=allowance(20)
local function mapMarkers(vise,Nav,C,log,S,cfg)
    local m={}
    local known=S and (S.mapKnown or S.discovered)
    local tracker=Nav.BlipTracker.new()
    local bridge=vise.gameui or {}
    local objective=0x1857A152 -- BLIP_STYLE_OBJECTIVE, drawn on the 1.0.2.1 radar
    local property=0xFA79D23F -- BLIP_STYLE_SAFEHOUSE, local radar and full pause map
    local warehouse=0xD6D67A87 -- blip_location_big_house_storage
    local npcTarget=0xBC57CCC5 -- blip_npc_target, reticle on the red plate
    local clock=0xFCB21626 -- blip_clock, distinct from blip_modifier_clock
    local scarlet=0xD52D41
    local colors={S4S=0xFF75BA,M7=0xFF9E42,Kingfishers=0x45C4FF,FinalChapter=0xBD99FF,
        Kolt=0xEDDE5E,Polilla=0x42D9DB,PTT=0xA3DB54,Guardia=0x8A9EFF,Independent=0xDEDBD6,
        Crew=0x5EF5C4,Vacant=0x738596,Contract=0x15242E,Target=0xFFFFFF}
    -- Stock symbols and plates. Keep the red reticle exclusive to a live contract.
    local hideout,unknown=0x944E8C34,0x84BA40CC
    local looks={
        Delivery={warehouse,0x15242E,colors.Crew,1.13},
        Contract={warehouse,0x15242E,0xFFC94A,1.18},
        Search={unknown,0x15242E,0xFFC94A,1.18},
        Offer={unknown,0x15242E,0xFFFFFF,1.18},
        Target={npcTarget,0xFFFFFF,0xD3303E,1.32},
        War={unknown,0xFFFFFF,scarlet,1.25},
        Planned={unknown,0xFFFFFF,scarlet,1.18},
        Pinned={hideout,0x101526,0x52DEFF,1.03},
        Crew={hideout,colors.Crew,0x15242E,1.0},
        Home={hideout,colors.Crew,0x15242E,1.1},
        -- A handoff goes to the player crew. The site still lists its old owner or Vacant.
        Takeover={clock,colors[C.player],0x15242E,1.04},
        Objectives={unknown,0x191928,0xFF913D,1.04},
        Bodyguard={hideout,colors.Crew,0x15242E,1.0},
        Aid={hideout,0xFFC94A,0x15242E,1.12},
        Encounter={unknown,0x101926,0xFFFFFF,1.12}
    }
    local styles,sites,warnings={},{},{}
    local cursor,live,tracked=0,nil,nil
    local contract,searchArea,legacy,following,conflict,claim,zone
    local function warn(key,why)
        if not warnings[key] then log(why) warnings[key]=true end
    end
    local api=bridge.map or {}
    local rows,sprites={},{}
    local groups={Contract="Contracts",Search="Contracts",Offer="Contracts",Target="Contracts",Objectives="Contracts",Encounter="People",
        Bodyguard="People",Aid="People",Delivery="Crew",
        Takeover="Crew",Crew="Crew",Home="Crew",War="Disputes",Planned="Disputes",Pinned="Tracked"}
    local function acquire(f,name,opts)
        local ok,id=pcall(f,name,opts)
        if ok and type(id)=="number" and id>0 then return id end
        return false
    end
    -- Only one of the seven top-level filter slots. Child rows are made lazily
    -- and a full subtree falls back to its parent, then to normal map visibility.
    local function category(id)
        if not api.style_remove or not api.row_add or not api.row_remove then return nil end
        if rows.root==nil then
            rows.root=acquire(api.row_add,"territory",{label="Perpetuity"})
            if not rows.root then warn("row","Perpetuity filter unavailable. Keeping normal map icons.") end
        end
        if not rows.root then return nil end
        local name=groups[id] or (if id:sub(1,7)=="Leader_" then "People" else "Territory")
        if rows[name]==nil then
            rows[name]=acquire(api.row_add,"territory_"..name,{parent=rows.root,label=name})
        end
        return rows[name] or rows.root
    end
    local artworkSet=Emblems or require("./emblems")
    local crests=table.clone(artworkSet.art)
    -- Reserve one officer pin variant per enemy family, independent of how
    -- many sources, sites or successors the player discovers.
    local intel={}
    local ivory=0xFFF6CE
    for owner,tint in pairs(colors) do
        if crests[owner] and owner~=C.player and owner~="Vacant" then
            local role="Intel_"..owner
            intel[owner]=role
            crests[role]=crests[owner]
            looks[role]={hideout,tint,ivory,1.21}
            groups[role]="Intel"
        end
    end
    local function rgba(c)
        return string.char(bit32.rshift(c,16),bit32.extract(c,8,8),bit32.band(c,255),255)
    end
    -- All property markers, including the incoming crew clock, inherit
    -- the same radar range. Keep the blip alive for the full map and GPS.
    local function stockParent(id)
        if id=="Bodyguard" then return 0xFAAB68A9 end -- BLIP_STYLE_FRIENDLY
        if id=="Aid" or id=="Encounter" then return objective end
        return if crests[id] and id~="Planned" and id~="War" then property else objective
    end
    local function artwork(id)
        -- Reuse the existing 80px contact portrait verbatim. Bessv2 RC20
        -- distinguishes offers from accepted searches by their rim.
        if (id=="Offer" or id=="Search") and m.portrait and api.sprite_add and api.sprite_remove and api.style_remove then
            if sprites[id]~=nil then return sprites[id] or nil end
            local rows={}
            for i,s in ipairs(m.portrait) do
                rows[i]=string.rep(string.char(math.round(s[4]*255),math.round(s[5]*255),math.round(s[6]*255),255),s[3]-s[1])
            end
            sprites[id]=acquire(api.sprite_add,"operation_"..id,{shape="circle",fit="cover",width=80,height=80,
                rgba=table.concat(rows),rim=9,rim_color=looks[id][3],ground=0x15242E})
            return sprites[id] or nil
        end
        local art=crests[id]
        if not art or not api.style_remove or not api.sprite_add or not api.sprite_remove then return nil end
        if sprites[id]~=nil then return sprites[id] or nil end
        local pin=id:sub(1,6)=="Intel_"
        local tint=if pin then looks[id][2] else colors[id] or colors.Crew
        if id=="Aid" then tint=looks.Aid[2] end
        if id=="Encounter" then tint=looks.Encounter[3] end
        local ground,mark=tint,0x101926
        if id=="Takeover" then ground,mark=0x15242E,tint end
        if id=="Planned" or id=="War" then tint,ground,mark=scarlet,scarlet,0xFFFFFF end
        local bg,fg=rgba(ground),rgba(mark)
        local pixels=table.create(8)
        if id=="War" then
            pixels[1]=artworkSet.flags(bg,fg)
        else
        for y=1,8 do
            local line=""
            for x=7,0,-1 do
                line..=string.rep(if bit32.extract(art[y+1],x)==1 then fg else bg,3)
            end
            pixels[y]=string.rep(line,3)
        end
        end
        sprites[id]=acquire(api.sprite_add,"operation_"..id,{shape=if pin then "pin" else art[1],fit="inside",width=24,height=24,
            rgba=table.concat(pixels),rim=if pin then 11 elseif id=="Takeover" then 10 else 4,
            rim_color=if pin then ivory else tint,ground=ground})
        if not sprites[id] then warn("glyph","Custom map icons unavailable. Using tinted stock symbols.") end
        return sprites[id] or nil
    end
    local function style(id)
        if styles[id]~=nil then return styles[id] end
        if type(api.style_add)~="function" then return nil end
        -- One leased style per faction, never a style per officer or per frame.
        local spec=looks[id]
        local name,group,icon="operation_"..id,category(id),artwork(id)
        local stock=if spec then spec[1] else warehouse
        local tint=if spec then spec[2] else colors[id]
        -- VISE limits a categorized style with no explicit parent to its
        -- custom row. Give ordinary holdings their old stock visibility too.
        local parent=stockParent(id)
        local opts={category=group,parent=parent,sprite=icon or stock,
            sprite_color=if icon then 0xFFFFFF else tint,frame_color=if spec then spec[3] else 0x15242E}
        local function publish()
            opts.category=group
            local h=acquire(api.style_add,name,opts)
            if not h and group then
                opts.category=nil
                h=acquire(api.style_add,name,opts)
            end
            return h
        end
        local h=publish()
        if not h and icon then
            opts.sprite,opts.sprite_color=stock,tint
            h=publish()
        end
        if not h then
            opts.category,opts.parent=nil,if parent==property then objective else property
            h=acquire(api.style_add,name,opts)
        end
        if h then styles[id]=h return h end
        warn("style","Custom plates unavailable. Using stock symbols for tracked sites.")
        return nil
    end
    local function badge(id)
        local h,s=style(id),looks[id]
        if h then return {style=h,scale=s[4]} end
        if id=="Bodyguard" or id=="Aid" then
            return {style=0x19365607,color=if id=="Aid" then Nav.COLORS.YELLOW else 0xE5F3941E,scale=s[4]}
        end
        local color=if id=="Encounter" then (Nav.COLORS and Nav.COLORS.WHITE) or 0x41DD2EAF
            elseif id:sub(1,6)=="Intel_" then Nav.COLORS.WHITE or Nav.COLORS.YELLOW
            elseif id=="Planned" or id=="War" or id=="Target" then Nav.COLORS.RED
            elseif crests[id] then 0xE5F3941E else Nav.COLORS.YELLOW -- COLOR_TEAL for property markers
        return {style=stockParent(id),sprite=s[1],color=color,scale=s[4]}
    end
    function m.contact() return badge("Encounter") end
    -- Pre-hunt saves could contain a live job naming an officer at a base.
    -- A hunt never falls back to that base, including during streaming.
    local function legacySite(w)
        local j=w.job
        if j and j.active and not j.hunt and w.bases[j.site] and not w.bases[j.site].vacantUntil then return j.site end
    end
    function m.kind(w,i,pin)
        if legacySite(w)==i then return "Contract" end
        if w.war and w.war.site==i then return "War" end
        if w.plan and w.plan.site==i then return "Planned" end
        local cl=w.claim and w.claim.site==i and w.claim
        if w.bases[i].tasks or (cl and cl.tasks) then return "Objectives" end
        if w.bases[i].vacantUntil or cl then return "Takeover" end
        local b=w.bases[i]
        if intel[b.owner] and b.head and not b.head.due and S and S.informed and S.informed(w,i) then return "Intel" end
        return if pin==i then "Pinned" else "Operation"
    end
    local function query(native,sig,...)
        local ok,result=pcall(vise.native.call,native,sig,...)
        if ok then return result end
        warn(native,native.." unavailable: "..tostring(result))
        return nil
    end
    local function present(row)
        if not row or not row.id then return false end
        -- VISE may tick on a different game script than the one that created the marker.
        local ok,x,y=pcall(vise.native.call,"MAP::GET_BLIP_COORDS","i32->v3",row.id)
        if ok and type(x)=="number" and type(y)=="number" then
            return (x-row.x)^2+(y-row.y)^2<16
        end
        return query("MAP::DOES_BLIP_EXIST","i32->b",row.id)==true
    end
    local function player()
        local id=query("PLAYER::GET_PLAYER_INDEX","->i32")
        return if type(id)=="number" and id>=0 then id else 0
    end
    local function stored(row,index)
        return query("MAP::_IS_STORED_ROUTE_TO_BLIP","i32,i32,b,b->b",index or player(),row.id,true,true)==true
    end
    local function selected(row)
        return present(row) and stored(row)
    end
    -- The blip native returns void. Allow the game time to calculate a path,
    -- then try VISE's mission-style route once if it has no GPS line.
    local watch
    local slot=2
    local function releaseRoute()
        if watch and watch.owned then tracker:stop_gps_route(slot) end
        watch=nil
    end
    local function checkRoute(now,x,y)
        if not watch or now<watch.at then return end
        local row=watch.row
        if not present(row) or (x and y and (x-row.x)^2+(y-row.y)^2<=35^2) then
            releaseRoute()
            return
        end
        local active=query("MAP::IS_WAYPOINT_ACTIVE","->b")
        local same,original=false,false
        if active then
            local ok,a,b=pcall(vise.native.call,"MAP::_GET_WAYPOINT_COORDS","->v3")
            same=ok and type(a)=="number" and type(b)=="number" and (a-row.x)^2+(b-row.y)^2<60^2
            if watch.previous and ok and type(a)=="number" and type(b)=="number" then
                original=(a-watch.previous[1])^2+(b-watch.previous[2])^2<4
            end
        end
        if watch.owned then
            if active and (if watch.previous then not original else not same) then releaseRoute()
            elseif watch.blip then watch.at=now+.5
            elseif watch.actor~=row.handle or (not row.handle and (row.x-watch.x)^2+(row.y-watch.y)^2>4) then
                -- A VISE route binds to a particular entity or coordinate.
                -- Drop a streamed-out handle before trying the last fix.
                local stored=watch.stored
                releaseRoute()
                if active==false then watch={row=row,at=now+.5,stored=stored} end
            else watch.at=now+.5 end
            return
        end
        local found=query("PATH::GET_GPS_BLIP_ROUTE_FOUND","->b")
        local onRoute=stored(row)
        log("GPS check / "..row.title.." / stored="..tostring(onRoute).." / line="..tostring(found).." / waypoint="..tostring(active).." / matches="..tostring(same))
        if found==false and (active==false or same) and (not watch.stored or onRoute)
            and query("PATH::_HAS_ROUTE_IN_GPS_SLOT","i32->b",slot)==false
            and query("PATH::_IS_PENDING_ROUTE_IN_GPS_SLOT","i32->b",slot)==false
            and tracker:start_gps_route(slot,row.x,row.y,row.z,{entity=row.handle}) then
            watch.owned=true watch.at=now+.5
            watch.actor,watch.x,watch.y=row.handle,row.x,row.y
            log("Requested VISE route / "..row.title)
        else watch=nil end
    end
    local fixed=if bridge.text_set and bridge.text_clear and vise.joaat then {} else nil
    local function releaseCaption(row)
        if row.key then
            pcall(if row.fixed then bridge.text_clear else bridge.text_key_release,row.key)
            row.fixed,row.key=nil,nil
        end
    end
    local function remove(row)
        if not row then return end
        if following and following.row==row then
            -- Carry a requested route across recognition only while the
            -- player has our icon selected or our fallback route is active.
            if selected(row) or (watch and watch.row==row and watch.owned) then following.row=nil else following=nil end
        end
        if watch and watch.row==row then releaseRoute() end
        if row.id then tracker:remove_blip(row.id) end
        releaseCaption(row)
    end
    -- One reusable hash per site, leader, contract and bodyguard. text_set
    -- refuses stock words, unlike text_override. Older hosts still get the
    -- bounded vocabulary, even if text_set exists but its backing hook fails.
    local function caption(row,title,fallback,detail)
        local function text(s) return if Locale then Locale.text(s) else s end
        if fixed then
            local n=row.index
            if fixed[n]==nil then
                local ok,key=pcall(vise.joaat,"perpetuity_map_site_"..n)
                fixed[n]=ok and type(key)=="number" and key>0 and key or false
            end
            local key=fixed[n]
            if key then
                local ok,set=pcall(bridge.text_set,key,text(detail or title))
                if ok and set==true then
                    if pcall(vise.native.call,"MAP::_BLIP_SET_TEXT_BY_HASH","i32,u32->",row.id,key) then
                        row.key,row.fixed,row.title,row.detail=key,true,title,detail
                        return true
                    end
                    pcall(bridge.text_clear,key)
                    if row.fixed then row.fixed,row.key=nil,nil end
                end
                fixed[n]=false
                warn("text","Live map captions unavailable. Using shared labels and rounded timers.")
            end
        end
        -- Swap the text lease in place. Recreating a blip loses map focus and GPS.
        if type(bridge.text_key)=="function" and type(bridge.text_key_release)=="function" then
            local ok,key,reason=pcall(bridge.text_key,text(title))
            if ok and reason=="out_of_memory" then
                warn("slots","VISE map text slots full. Check Operations for live timers until GTA restarts.")
                -- A previously registered operation title can still resolve in a full session.
                if fallback then ok,key=pcall(bridge.text_key,text(fallback)) end
            end
            if ok and type(key)=="number" and key~=0 then
                local done=pcall(vise.native.call,"MAP::_BLIP_SET_TEXT_BY_HASH","i32,u32->",row.id,key)
                if done then
                    releaseCaption(row)
                    row.key=key row.title=title row.detail=detail
                    return true
                end
                pcall(bridge.text_key_release,key)
            end
        end
        warn("label","Map text unavailable. Check the VISE text bridge.")
        return false
    end
    local function create(x,y,z,title,opts,fallback,index,detail)
        local id=tracker:add_coord_blip(x,y,z,opts)
        if not id then warn("marker","Map declined a marker: "..title) return nil end
        local row={id=id,x=x,y=y,z=z,title=title,index=index}
        caption(row,title,fallback,detail)
        return row
    end
    function m.timing(w,i,kind)
        if kind=="Takeover" then
            local at=w.bases[i].vacantUntil
            if not at then return "on exit" end
            local minutes=math.ceil((at-w.world)/60)
            if minutes<=0 then return "now" end
            if minutes<60 then return "in "..minutes.."m" end
            return string.format("in %dh %02dm",math.floor(minutes/60),minutes%60)
        elseif kind=="Planned" then
            return S.raidWait(w,true):lower()
        elseif kind=="War" then
            if w.war.arrival and w.war.arrival>w.t then return "incoming "..math.ceil(w.war.arrival-w.t).."s" end
            local seconds=math.ceil(w.war.ends-w.t)
            if seconds<=0 then return "Live" end
            return string.format("%d:%02d",math.floor(seconds/60),seconds%60)
        end
        return nil
    end
    -- One shared vocabulary across all sites and factions. The exact clock
    -- and participants in Operations are drawn directly and need no keys.
    local function clockTitle(w,i,kind)
        if kind=="War" then
            -- Legacy hosts keep every caption forever. Limit the additional
            -- travel window to four minute buckets. Fixed keys still tick in seconds.
            local left=w.war.ends-w.t
            if left>180 then
                return if w.bases[i].owner==C.player and left<=420 then "Turf war - within "..math.ceil(left/60).."m" else "Turf war"
            end
            return "Turf war - "..m.timing(w,i,kind)
        end
        if kind=="Planned" then return "Raid at "..S.raidTime(w) end
        local at=w.bases[i].vacantUntil
        if not at then return "Claim resolves on exit" end
        if at-w.world<=3600 then return "Crew arrives "..m.timing(w,i,kind) end
        local m15=math.ceil((at-w.world)/900)*15
        if m15>1440 then return "Crew arrival pending" end
        return string.format("Crew arrives within %dh %02dm",math.floor(m15/60),m15%60)
    end
    local arrivals={}
    local focusX,focusY,focusPlayer,focusRoute
    local hidden={}
    local function site(w,i,highlight,refresh,gps)
        local p,b=C.sites[i],w.bases[i]
        if p.retired then return end
        -- An explicit F3 route may target an unvisited site. Never expand the
        -- passive GTA blip set just because the F3 map is showing all sites.
        if known and not known(w,i) and not ((gps or highlight) and w.options.showAllSites) then
            remove(sites[i]) sites[i]=nil arrivals[i]=nil hidden[i]=nil
            return
        end
        local kind=m.kind(w,i,highlight and i)
        local job=kind=="Contract"
        local war,planned=kind=="War",kind=="Planned"
        local officer=if kind=="Intel" then b.head.uid else nil
        local show=w.options.sites or highlight or job or war or planned or officer~=nil or kind=="Objectives" or (w.claim~=nil and w.claim.site==i)
        if S and S.enabled and not S.enabled(w,"sites") and not (job or highlight or gps) then
            remove(sites[i])
            sites[i]=nil arrivals[i]=nil hidden[i]=nil
            return
        end
        local old=sites[i]
        -- The expanded HUD ignores the stock safehouse range. Only cull our
        -- untracked property icons. An actual GPS route owns its blip handle.
        if focusX and show and not highlight and not gps and not (w.claim and w.claim.site==i)
            and (kind=="Operation" or kind=="Intel" or kind=="Takeover")
            and (p.x-focusX)^2+(p.y-focusY)^2>1609.344^2 then
            -- The expanded radar can touch the entire city in one tick.
            -- Resolve the player once and verify coordinates only for a
            -- matching GPS handle. Never drop a user-selected destination.
            if old and old.id then
                if focusRoute==old or (watch and watch.row==old) then return end
                focusPlayer=focusPlayer or player()
                if stored(old,focusPlayer) and present(old) then focusRoute=old return end
            end
            remove(old)
            sites[i]=nil
            hidden[i]=true
            return
        end
        hidden[i]=nil
        local timed=war or planned or kind=="Takeover"
        -- Reuse one mutable text hash. A raid counts calendar minutes (including
        -- sleep), while the ensuing battle counts playable seconds. Older hosts
        -- retain each distinct caption until exit, so keep those on map-open refresh.
        local deadline=if planned then w.plan.at elseif war then w.war.ends else nil
        local tick
        if deadline and fixed and fixed[i]~=false then
            tick=if planned then math.ceil((deadline-(w.lastCalendar or w.world))/60)
                else math.max(0,math.ceil(deadline-w.t))
        end
        if timed and not refresh and old and old.id and old.kind==kind and old.show==show
            and old.due==b.vacantUntil and old.owner==b.owner and old.deadline==deadline and old.tick==tick then return end
        local home=kind=="Operation" and w.hq==i and b.owner==C.player
        -- Most refreshes are unchanged properties. Check every caption
        -- input before allocating or spending a legacy text key.
        local family=kind=="Operation" and show and C.groups[b.owner].label
        if kind=="Operation" and old and old.kind==kind and old.show==show and old.owner==b.owner
            and old.home==home and old.place==p.label and old.family==family
            and (old.id or w.t<(old.retry or 0)) then return end
        local plain="Operation - "..p.label
        local title=if timed then clockTitle(w,i,kind) elseif kind=="Objectives" then "Finish site objectives" else kind.." - "..p.label
        local detail
        if officer then
            local name=if S.displayName then S.displayName(b.head) else b.head.name
            detail=(if highlight then "Pinned lead" else "Intel").." - "..name.." / "..p.label.." / "..C.groups[b.owner].label
            title=intelLabel(detail,plain)
        elseif kind=="Operation" and show then
            detail=(if home then "Home base - "..p.label else plain).." / "..family
            title=ownerLabel(detail,plain)
        elseif timed and show and fixed and fixed[i]~=false then
            if planned then
                local left=m.timing(w,i,kind):gsub("^in ","")
                detail=title..(if left~="" then " ("..left..")" else "").." / "..p.label
            elseif war then
                detail="Turf war - "..m.timing(w,i,kind).." / "..p.label.." / "..C.groups[b.owner].label
            else
                detail=(if b.vacantUntil then "Crew arrives "..m.timing(w,i,kind) else title).." / "..p.label
            end
        elseif show and fixed then
            detail=title.." / "..C.groups[b.owner].label
        end
        arrivals[i]=if show then b.vacantUntil else nil
        if timed and old and old.id and old.kind==kind and old.show==show then
            old.due=b.vacantUntil old.owner=b.owner
            old.deadline,old.tick=deadline,tick
            if old.title~=title or (old.fixed and old.detail~=detail) then caption(old,title,old.fallback or plain,detail) end
            return
        end
        if old and old.owner==b.owner and old.kind==kind and old.officer==officer and old.show==show and old.home==home and w.t<(old.retry or math.huge) then
            local changed=old.id and (old.title~=title or (old.fixed and old.detail~=detail))
            if not changed or caption(old,title,plain,detail) then old.place,old.family=p.label,family end
            if not job or not old.id or w.t<(old.check or 0) then return end
            old.check=w.t+2
            if present(old) then return end
        end
        remove(old)
        local opts
        if officer then
            opts=badge(intel[b.owner])
        elseif show and home then
            opts=badge("Home")
        elseif show and looks[kind] then
            opts=badge(kind)
        elseif show then
            if b.owner==C.player then opts=badge("Crew")
            else
                local h=style(b.owner)
                opts=if h then {style=h,scale=1} else {style=property,sprite=warehouse,scale=1}
            end
        end
        local fallback=if old and old.kind=="Operation" and old.owner==b.owner then old.title else plain
        local row=if opts then create(p.x,p.y,p.z,title,opts,fallback,i,detail) else nil
        if not row then
            row={title=title,retry=w.t+(if job then 2 else 15)}
            if w.options.sites and not opts then row.retry=w.t+30 end
        elseif highlight or job or planned or war or officer then
            log("Map icon: "..title.." | labelled="..tostring(row.key~=nil))
        end
        row.officer=officer
        row.place,row.family=p.label,family
        row.deadline,row.tick=deadline,tick
        row.show=show row.kind=kind row.due=b.vacantUntil row.owner=b.owner row.fallback=fallback row.home=home
        sites[i]=row
    end
    local function showZone(w)
        local battle=w and w.war and w.war.site
        if battle and known and not known(w,battle) then battle=nil end
        -- The red radius belongs only to the active battle. The alert is the site
        -- marker itself, so tracking it never adds a second point marker.
        if zone and zone.site~=battle then
            if zone.id then tracker:remove_blip(zone.id) end
            zone=nil
        end
        if battle and not zone then
            local p=C.sites[battle]
            zone={site=battle,id=tracker:add_radius_blip(p.x,p.y,p.z,cfg.radius,{style=0x4A60B7C0,color=Nav.COLORS.RED})}
            if not zone.id then warn("area","Map declined the turf war radius. Keeping the site icon.") end
        end
    end
    -- Update moving pins in place. A failed move can still have taken
    -- effect on another game script, so verify before replacing the pin.
    local function reposition(row,now,x,y,z)
        if not row.id then return now<row.check end
        if now>=(row.verify or 0) then
            row.verify=now+2
            if not present(row) then return false end
        end
        if (x-row.x)^2+(y-row.y)^2+(z-row.z)^2<=.16 then return true end
        if not tracker:set_blip_coords(row.id,x,y,z) then
            if now<row.check then return true end
            local ok,bx,by=pcall(vise.native.call,"MAP::GET_BLIP_COORDS","i32->v3",row.id)
            if not ok or type(bx)~="number" or type(by)~="number" or (x-bx)^2+(y-by)^2>=1 then return false end
            row.check=now+1
        end
        row.x,row.y,row.z=x,y,z
        return true
    end
    local function coords(x,y,z)
        return type(x)=="number" and type(y)=="number" and type(z)=="number"
            and math.abs(x)+math.abs(y)+math.abs(z)<math.huge
    end
    -- Preserve the approaching party and its announced destination without
    -- naming a hidden staging site. A new tip can update this same handle.
    local advance
    local function origin(w,a)
        if not known or known(w,a.origin) then return C.sites[a.origin].label end
    end
    local function approachLabel(a,place)
        return C.groups[a.attacker].label..(if place then " from "..place else "").." to "..C.sites[a.site].label
    end
    local function refreshAdvance(w)
        local a=w.war
        if advance.attack~=a then remove(advance) advance=nil return end
        if not advance.fixed then return end
        local from=origin(w,a)
        if advance.from~=from and caption(advance,"Advance party","Turf war",approachLabel(a,from)) then
            advance.from=from
        end
    end
    function m.approach(w,x,y,z)
        local a=w and w.war
        if advance and advance.attack~=a then remove(advance) advance=nil end
        if not a or not coords(x,y,z) or not tracker.add_coord_blip or not tracker.set_blip_coords then return end
        if advance and w.t<advance.next then return end
        if advance and not reposition(advance,w.t,x,y,z) then remove(advance) advance=nil end
        if not advance then
            local from=origin(w,a)
            advance=create(x,y,z,"Advance party",badge("War"),"Turf war",#C.sites+32,approachLabel(a,from))
            if not advance then return end
            advance.attack=a advance.from=from advance.check=w.t+1
        else refreshAdvance(w) end
        advance.next=w.t+.75
    end
    -- All street events share one anonymous point. Its lifetime is controlled
    -- by the encounter, independently of sites, route selection and contracts.
    local mystery
    function m.encounter(w,handle,x,y,z)
        if mystery and mystery.handle~=handle then remove(mystery) mystery=nil end
        if not handle or handle==0 or not coords(x,y,z) then return end
        if not tracker.remove_blip or not (tracker.add_coord_blip or tracker.add_entity_blip) then return end
        local now=w.t
        if mystery and now<mystery.checkAt then return end
        local native=vise.native and vise.native.call
        local moving=native and tracker.set_blip_coords
        if mystery and mystery.id then
            if mystery.attached then
                mystery.checkAt=now+2
                if not native or query("MAP::DOES_BLIP_EXIST","i32->b",mystery.id)~=false then return end
                mystery.x,mystery.y=x,y
                if present(mystery) then return end
            elseif moving then
                mystery.checkAt=now+.2
                if reposition(mystery,now,x,y,z) then return end
            else
                -- On a static-only tracker, replace a moved point at most once a second.
                mystery.checkAt=now+1
                if (x-mystery.x)^2+(y-mystery.y)^2+(z-mystery.z)^2<=.16 then return end
            end
            remove(mystery)
        end
        local opts=m.contact()
        local id,attached
        if moving and tracker.add_coord_blip then id=tracker:add_coord_blip(x,y,z,opts) end
        if not id and tracker.add_entity_blip then
            id=tracker:add_entity_blip(handle,opts)
            attached=id and true
        end
        if not id and not moving and tracker.add_coord_blip then id=tracker:add_coord_blip(x,y,z,opts) end
        local delay=if not id then 1 elseif attached then 2 elseif moving then .2 else 1
        mystery={id=id,handle=handle,x=x,y=y,z=z,attached=attached,index=#C.sites+3,
            check=now+1,verify=now+2,checkAt=now+delay}
        if id and native then caption(mystery,"Nearby encounter") end
    end
    -- Stable caption slots prevent successive tips for different families
    -- from erasing one another. Only revealed services use a map blip.
    local funerals={}
    function m.memorial(w,loss,spot,index)
        index=index or 1
        local funeral=funerals[index]
        local family=loss and C.groups[loss.owner]
        if not family or not spot or not coords(spot.x,spot.y,spot.z)
            or not tracker.add_coord_blip or not tracker.remove_blip then
            if funeral then remove(funeral) funerals[index]=nil end
            return
        end
        local x,y,z=spot.x,spot.y,spot.z
        if funeral then
            if funeral.uid==loss.uid and funeral.x==x and funeral.y==y and funeral.z==z then
                if w.t<funeral.checkAt then return end
                funeral.checkAt=w.t+2
                if present(funeral) then return end
            end
            remove(funeral)
        end
        local detail="Funeral / "..spot.label.." / "..family.label
        if loss.name and #detail+#loss.name<=72 then detail..=" / "..loss.name end
        funeral=create(x,y,z,intelLabel(detail,"Funeral"),m.contact(),"Funeral",#C.sites+3+index,detail) or {x=x,y=y,z=z}
        funeral.uid,funeral.checkAt=loss.uid,w.t+2
        funerals[index]=funeral
    end
    -- Only a revealed loss can put a service on the map. Reuse the family
    -- slots and let the simulation check the host, time and feature gates.
    local tipped={}
    function m.memorials(w)
        local losses=w.losses
        if not (losses and losses[1]) and not next(funerals) then return end
        table.clear(tipped)
        if losses then
            for _,loss in ipairs(losses) do
                if loss.revealed and loss.owner then tipped[loss.owner]=true end
            end
        end
        if not next(tipped) and not next(funerals) then return end
        for index,owner in ipairs(C.rivals) do
            if tipped[owner] then
                local loss,place=S.memorial(w,owner,nil,nil,true)
                m.memorial(w,loss,place,index)
            elseif funerals[index] then m.memorial(w,nil,nil,index) end
        end
    end
    -- Unlike a site's temporary fighters this marker lives across changes
    -- of territory. Only the actual companion owns it, never a reserve.
    local escorts={}
    local function clearEscort(slot)
        if escorts[slot] then remove(escorts[slot]) escorts[slot]=nil end
    end
    function m.bodyguard(w,a,pos,slot)
        slot=slot or 1
        local escort=escorts[slot]
        if not a or not a.h or a.missing or not a.identity then clearEscort(slot) return end
        local uid,h=a.identity.uid,a.h
        -- The survivor moves to the first slot after a dismissal or death.
        local other=3-slot
        if escorts[other] and escorts[other].handle==h then clearEscort(other) end
        local role=if a.needsAid or a.aidCheck then "Aid" else "Bodyguard"
        if escort and (escort.handle~=h or escort.uid~=uid or escort.role~=role) then clearEscort(slot) escort=nil end
        if escort and w.t<escort.checkAt then return end
        if escort and escort.attached then
            if w.t>=escort.verify then
                escort.verify=w.t+2
                if query("MAP::DOES_BLIP_EXIST","i32->b",escort.id)==false then
                    -- Cross-script existence checks can be false negatives.
                    local x,y,z=pos(h)
                    if not coords(x,y,z) then return end
                    escort.x,escort.y=x,y
                    if not present(escort) then clearEscort(slot) escort=nil end
                end
            end
        elseif escort then
            local x,y,z=pos(h)
            if not coords(x,y,z) then return end
            if not reposition(escort,w.t,x,y,z) then clearEscort(slot) escort=nil end
        end
        local name=if S and S.displayName then S.displayName(a.identity) else a.identity.name
        local fallback=if role=="Bodyguard" then "Bodyguard" elseif a.aidCheck then "Checking recovery"
            elseif a.usedAid then "Down, aid used" else "Bodyguard down"
        local detail=fallback.." - "..name
        if role=="Aid" and not a.usedAid then detail..=" / Crew > Roster > First aid" end
        local title=guardLabel(detail,fallback)
        if not escort then
            local opts=badge(role)
            local index=#C.sites+(if slot==1 then 2 else 42)
            local id=tracker.add_entity_blip and tracker:add_entity_blip(h,opts)
            if id then
                escort={id=id,attached=true,index=index,title=title}
                caption(escort,title,fallback,detail)
            else
                -- Some hosts accept coordinate blips only.
                local x,y,z=pos(h)
                if coords(x,y,z) then escort=create(x,y,z,title,opts,fallback,index,detail) end
                escort=escort or {}
            end
            escort.uid,escort.handle,escort.role=uid,h,role
            escort.check=w.t+1 escort.verify=w.t+2
        elseif escort.id and (escort.title~=title or (escort.fixed and escort.detail~=detail)) then
            caption(escort,title,fallback,detail)
        end
        escorts[slot]=escort
        escort.checkAt=w.t+(if escort.id then .2 else 1)
    end
    local function activeHunt(w)
        local j=w.job
        if j and j.active and type(j.hunt)=="table" then return j,j.hunt end
    end
    -- Navigation assistance never changes recognition, study, or a saved fix.
    local function huntKind(w,h)
        return if h and (h.found or (w.options and w.options.easy==true)) then "Target" else "Search"
    end
    -- The area is independent from the named GPS pin. One can still be
    -- useful if GTA declines the other, and neither displaces a raid.
    local function radius(now,x,y,z,r)
        local a=searchArea
        if a and (not r or r~=a.radius or x~=a.x or y~=a.y or z~=a.z) then
            remove(a) searchArea=nil a=nil
        end
        if not r or (a and now<a.verify) then return end
        if a and a.id then
            if present(a) or query("MAP::DOES_BLIP_EXIST","i32->b",a.id)==true then a.verify=now+2 return end
            remove(a)
        end
        local id=tracker:add_radius_blip(x,y,z,r,{style=0x4A60B7C0,color=Nav.COLORS.YELLOW})
        searchArea={id=id,x=x,y=y,z=z,radius=r,verify=now+2}
        if not id then warn("search","Map declined the search radius. Keeping the search pin.") end
    end
    local function hunt(w,actor,x,y,z,paused)
        local j,h=activeHunt(w)
        local kind=huntKind(w,h)
        local target=kind=="Target"
        if following and (following.job~=w.job or not w.job.active) then following=nil end
        if contract and (contract.job~=j or contract.uid~=j.uid or contract.kind~=kind) then
            remove(contract) contract=nil
        end
        if not j then radius(w.t) return end
        if live and (live.uid==j.uid or (actor and actor==live.handle)) then m.clearLeader() end
        if paused and contract and contract.handle then actor,x,y,z=contract.handle,contract.x,contract.y,contract.z end
        if not target or not actor or not coords(x,y,z) then
            actor=nil
            if h.found and coords(h.lastX,h.lastY,h.lastZ) then x,y,z=h.lastX,h.lastY,h.lastZ
            else x,y,z=h.x,h.y,h.z end
        end
        if not coords(x,y,z) then
            remove(contract) contract=nil radius(w.t) return
        end
        local r
        if not target then
            r=if type(h.radius)=="number" and h.radius>0 and h.radius<math.huge then h.radius else 200
        end
        radius(w.t,x,y,z,r)
        if contract and not reposition(contract,w.t,x,y,z) then remove(contract) contract=nil end
        -- Before the party streams in, its physical position is not determined.
        -- Label the district anchor as an area, never a confirmed sighting.
        local approximate=target and not actor and not h.found
        local source=if target and not approximate then (if S and S.displayName then S.displayName(j) else j.name)
            else h.label
        if contract and contract.source==source and contract.radius==r and contract.handle==actor and contract.approximate==approximate then return end
        local plain=if approximate then "Target area" elseif target then "Contract target" else "Search area"
        local detail=if approximate then plain.." - "..(source or "Contract")
            elseif target then (if actor then "Target - " else "Last known - ")..(source or plain)
            else plain.." - "..(source or "Contract").." / "..math.ceil(r).." m"
        local title=if target and not approximate then personLabel(detail,plain) else searchLabel(detail,plain)
        if not contract then
            local opts=badge(kind)
            contract=create(x,y,z,title,opts,plain,#C.sites+1,detail) or {title=title}
            contract.job,contract.uid,contract.kind=j,j.uid,kind
            contract.check,contract.verify=w.t+1,w.t+2
        elseif contract.id and (contract.title~=title or (contract.fixed and contract.detail~=detail)) then
            caption(contract,title,plain,detail)
        end
        contract.source,contract.radius,contract.handle,contract.approximate=source,r,actor,approximate
    end
    local function restore(w,pin,full)
        focusX,focusY,focusRoute=nil,nil,nil
        -- Only properties beyond a mile are deferred. Release in small
        -- batches during play, but always fill the entire pause map now.
        if not next(hidden) then return end
        local restored=0
        for i in pairs(hidden) do
            site(w,i,i==pin)
            restored+=1
            if not full and restored>=8 then break end
        end
    end
    function m.refreshTimers(w,pin)
        restore(w,pin,true)
        if advance then refreshAdvance(w) end
        -- The player can pause immediately after questioning a source, before
        -- the normal three-site refresh reaches the new or expired lead.
        showZone(w)
        hunt(w,nil,nil,nil,nil,true)
        for i,p in ipairs(C.sites) do
            if p.retired or not w.bases[i] then continue end
            local row=sites[i]
            local kind=m.kind(w,i,pin)
            if kind=="Intel" or kind=="War" or kind=="Planned" or
                (row and (row.kind=="Intel" or row.kind=="War" or row.kind=="Planned" or
                    (row.id and row.kind==kind and kind=="Takeover"))) then
                site(w,i,i==pin,true)
            end
        end
    end
    -- A waiting letter has a single district pin. It never creates a party,
    -- confirms the target, exposes a hidden operation or accepts the job.
    local waiting,offerAt
    function m.offer(w,enabled,x,y,quiet)
        local j=w.job
        local h=enabled and j and not j.active and j.hunt
        if waiting and (not h or waiting.job~=j or (w.t>=waiting.verify and not present(waiting))) then
            remove(waiting) waiting=nil offerAt=nil
        end
        if not h or not coords(h.x,h.y,h.z) or (offerAt and w.t<offerAt) then return end
        if not waiting then
            local detail="Job offer - "..j.name.." / $"..j.fee
            waiting=create(h.x,h.y,h.z,searchLabel(detail,"Job offer"),badge("Offer"),"Job offer",#C.sites+41,detail)
            if not waiting then offerAt=w.t+2 return end
            waiting.job,waiting.verify,waiting.look=j,w.t+2,0
        end
        local verified=w.t>=waiting.verify
        if verified then waiting.verify=w.t+2 end
        if w.t<waiting.look then return end
        waiting.look=w.t+.25
        if not stored(waiting) or (not verified and not present(waiting)) then
            waiting.pickX=nil waiting.opened=nil return
        end
        if quiet then waiting.opened=true return end
        if waiting.opened or not x or not y then return end
        if not waiting.pickX then waiting.pickX,waiting.pickY=x,y return end
        if (x-waiting.pickX)^2+(y-waiting.pickY)^2>=36 then
            waiting.opened=true
            return true
        end
    end
    function m.update(w,pin,x,y,actor,tx,ty,tz,focus)
        focusPlayer,focusRoute=nil,nil
        if focus and x and y then
            local started=not focusX
            focusX,focusY=x,y
            if started then
                for i in pairs(sites) do site(w,i,i==pin) end
            end
        else restore(w,pin) end
        hunt(w,actor,tx,ty,tz)
        local active=legacySite(w)
        if active and legacy~=active then style("Target") end
        local battle=w.war and w.war.site
        local hot=battle or (w.plan and w.plan.site)
        local pending=w.claim and w.claim.site
        showZone(w)
        if legacy and legacy~=active then site(w,legacy,legacy==pin) end
        if tracked and tracked~=pin then site(w,tracked,false) end
        if conflict and conflict~=hot then site(w,conflict,conflict==pin) end
        if claim and claim~=pending then site(w,claim,claim==pin) end
        legacy,tracked,conflict,claim=active,pin,hot,pending
        if active then site(w,active,active==pin) end
        if pin and pin~=active then site(w,pin,true) end
        if hot and hot~=pin then site(w,hot,false) end
        if pending and pending~=pin then site(w,pending,false) end
        -- Sleeping can complete several takeovers in one frame.
        for i,due in pairs(arrivals) do
            if i~=pin and w.bases[i].vacantUntil~=due then site(w,i,false) end
        end
        -- Spread the initial work over frames and keep a stable reference to each icon.
        for _=1,3 do
            cursor=cursor%#C.sites+1
            if cursor~=pin and cursor~=active and cursor~=hot and cursor~=pending
                and (focusX or not hidden[cursor]) then site(w,cursor,false) end
        end
        tracker:tick()
        checkRoute(w.t,x,y)
    end
    function m.resetSites(keep)
        focusX,focusY,focusRoute=nil,nil,nil
        table.clear(hidden)
        for i,row in pairs(sites) do
            if i~=keep then remove(row) sites[i]=nil arrivals[i]=nil end
        end
        cursor=0
        tracked=nil
    end
    function m.clearLeader()
        if live then remove(live) live=nil end
    end
    function m.hasActor(h)
        return (live and live.id and live.handle==h) or (contract and contract.id and contract.handle==h)
    end
    function m.leader(w,handle,i,x,y,z)
        if not handle or not z then m.clearLeader() return end
        local b=w.bases[i]
        local job=legacySite(w)==i and w.job.uid==b.head.uid
        if (activeHunt(w) and w.job.uid==b.head.uid) or (contract and contract.handle==handle) then
            m.clearLeader() return
        end
        -- Streaming a distant hideout by itself never identifies its officer.
        if not job and b.owner~=C.player and S and S.located and not S.located(w,i) then
            m.clearLeader()
            return
        end
        local plain=if job then "Contract target" else "Leader"
        local name=if S and S.displayName then S.displayName(b.head) else b.head.name
        local detail=(if job then "Target" else "Leader").." - "..name.." / "..C.groups[b.owner].label
        local title=personLabel(detail,plain)
        if live and (live.handle~=handle or live.job~=job or live.uid~=b.head.uid or live.owner~=b.owner
            or not reposition(live,w.t,x,y,z)) then m.clearLeader() end
        if live and live.id and (live.title~=title or (live.fixed and live.detail~=detail)) then
            caption(live,title,plain,detail)
        end
        if not live then
            local role=if job then "Target" else "Leader_"..b.owner
            if not looks[role] then looks[role]={hideout,colors[b.owner],0x15242E,.91} end
            local opts=badge(role)
            live=create(x,y,z,title,opts,plain,0,detail) or {title=title}
            live.job=job
            live.owner=b.owner
            live.uid=b.head.uid live.handle=handle live.check=w.t+1
            log("Nearby "..title.." | marker="..tostring(live.id).." | labelled="..tostring(live.key~=nil))
        end
    end
    -- Only a click on an accepted job can begin following its map icon.
    function m.destination(w)
        local i=legacySite(w)
        if i then
            if w.claim and w.claim.site==i then return end
            local e=w.event
            if e and e.field and e.person==w.job.uid and live and live.uid==w.job.uid then return live,"Target" end
            return sites[i],"Base"
        end
        local j,h=activeHunt(w)
        if not j then return end
        local kind=huntKind(w,h)
        if contract and contract.job==j and contract.uid==j.uid and contract.kind==kind and contract.id then
            return contract,kind
        end
        return nil,kind
    end
    local function route(row,kind,manual,now)
        if not present(row) then return false,"Waiting for this icon. Try GPS again shortly." end
        local active=query("MAP::IS_WAYPOINT_ACTIVE","->b")
        -- A new player waypoint can supersede a stored blip. Never erase it on
        -- a streaming transition. Only the user's explicit GPS action replaces it.
        if active~=false and not manual then return false end
        if active~=true and active~=false then return false,"Could not verify the current waypoint." end
        if active~=true and stored(row) and query("PATH::GET_GPS_BLIP_ROUTE_FOUND","->b")~=false then
            if watch and watch.row~=row then releaseRoute() end
            return true
        end
        local previous
        if active then
            local read,x,y,z=pcall(vise.native.call,"MAP::_GET_WAYPOINT_COORDS","->v3")
            if read and type(x)=="number" and type(y)=="number" and type(z)=="number" and
                math.abs(x)+math.abs(y)>0 and math.abs(x)+math.abs(y)+math.abs(z)<math.huge then
                previous={x,y,z}
            end
        end
        -- Keep an existing waypoint in slot 0. Slot 1 is reserved for game
        -- missions. The new blip route tracks a moving target in slot 2.
        if active and vise.native.resolve and tracker.stop_gps_route then
            local probe,hash=pcall(vise.native.resolve,"VISE::_START_GPS_ROUTE_TO_BLIP")
            if probe and type(hash)=="string" and hash~="" then
                if not previous then return false,"Could not verify your waypoint." end
                releaseRoute()
                if query("PATH::_HAS_ROUTE_IN_GPS_SLOT","i32->b",slot)==false
                    and query("PATH::_IS_PENDING_ROUTE_IN_GPS_SLOT","i32->b",slot)==false
                    and query("VISE::_START_GPS_ROUTE_TO_BLIP","i32,u32,u32,i32->i32",slot,0x0490DEB3,0,row.id)==1 then
                    watch={row=row,at=now+.5,owned=true,blip=true,previous=previous}
                    return true
                end
                return false,"GPS busy. Your current waypoint is unchanged."
            end
        end
        if active and not tracker:clear_waypoint() then
            log("Could not clear the current GPS destination.")
            return false,"Could not replace the current route. Clear it on the map and try again."
        end
        releaseRoute()
        local id=player()
        local ok,result=pcall(vise.native.call,"MAP::_PLAYER_ADD_ROUTE_TO_BLIP","i32,i32->",id,row.id)
        if not ok or result==false then
            -- Only restore a displaced player waypoint when the route request
            -- itself failed and the waypoint slot is still vacant. Do not give
            -- the mod's tracker ownership of the player's destination.
            if previous and query("MAP::IS_WAYPOINT_ACTIVE","->b")==false then
                pcall(vise.native.call,"HUD::_SET_NEW_WAYPOINT_AT_COORD","f32,f32,f32,i32->",previous[1],previous[2],previous[3],0)
            end
            log("GPS icon request failed: "..tostring(result))
            return false,"GPS unavailable. Select the named icon on the map."
        end
        watch={row=row,at=now+1.5,stored=selected(row)}
        log("GPS requested for player "..id.." / "..kind.." icon "..row.id.." / "..row.title.." ("..row.x..", "..row.y..")")
        return true
    end
    -- A load has a dedicated marker, even when the same operation already
    -- has a crest. An offered shipment never grabs the player's GPS.
    local delivery,retryLoad
    function m.shipment(w,requested,rt)
        local p,stage
        if S and S.runs then p,stage=S.runs.destination(w,rt) end
        if delivery and (delivery.place~=p or delivery.stage~=stage or
            w.t>=delivery.check and not present(delivery)) then
            remove(delivery) delivery=nil retryLoad=nil
        end
        if not p then retryLoad=nil return end
        if not delivery and (not retryLoad or w.t>=retryLoad or requested) then
            local label=stage.." / "..p.label
            delivery=create(p.x,p.y,p.z,loadLabel(label,"Drug run"),badge("Delivery"),"Drug run",#C.sites+40,label)
            retryLoad=w.t+3
            if delivery then delivery.place,delivery.stage=p,stage end
        end
        if delivery and (not delivery.check or w.t>=delivery.check) then delivery.check=w.t+2 end
        if requested and delivery and not following and not (watch and watch.row~=delivery)
            and (query("PATH::GET_GPS_BLIP_ROUTE_FOUND","->b")==false or selected(delivery)) then
            route(delivery,"Drug run",false,w.t)
        end
    end
    function m.siteGPS(w,i)
        if not C.sites[i] or C.sites[i].retired then return false,"Operation unavailable." end
        site(w,i,not w.options.sites or tracked==i or (known and not known(w,i)),nil,true)
        local ok,why=route(sites[i],"Operation",true,w.t)
        if ok then following=nil end
        return ok,why
    end
    function m.automatic(w,job)
        if not job or w.job~=job or not job.active or watch or following then return false end
        local row,kind=m.destination(w)
        if not row or not present(row) then return nil end
        if query("PATH::GET_GPS_BLIP_ROUTE_FOUND","->b")~=false then return false end
        if not route(row,kind,false,w.t) then return false end
        following={job=job,row=row}
        return true
    end
    function m.navigate(w,request)
        if not request and not following then return end
        local j=w.job
        local i=legacySite(w)
        if not activeHunt(w) and (not i or (w.claim and w.claim.site==i) or w.bases[i].head.uid~=j.uid) then
            following=nil
            return false,if w.job and w.job.active then "Waiting for a search area." else "Contract no longer active."
        end
        if request and j~=request then return false,"The contract changed." end
        if following and following.job~=j then following=nil end
        local row,kind=m.destination(w)
        if not request then
            if not following or following.row==row or not row or not row.id then return end
            if following.row and not selected(following.row) then following=nil return end
        end
        local ok,why=route(row,kind,request,w.t)
        following=nil
        if not ok then return false,why end
        following={job=j,row=row}
        return true
    end
    local function drop(held,key,removeFn)
        local id=held[key]
        if id and removeFn then
            local ok,done,why=pcall(removeFn,id)
            if ok and (done or why=="not_found" or why=="game ui bridge changed") then held[key]=nil end
        elseif not id then held[key]=nil end
    end
    -- Refresh the affected symbols only. A style change must not tear
    -- down contracts, filters, pinned leads, or the player's route.
    function m.crewStyle()
        local g=C.groups[C.player]
        if not g or not g.hex or not g.crest then return end
        local color=g.hex~=colors.Crew
        if not color and crests.Crew==g.crest then return end
        for i,row in pairs(sites) do
            if (row.owner==C.player and row.kind=="Operation" and (color or not row.home))
                or (color and row.kind=="Takeover") then
                remove(row) sites[i]=nil
            end
        end
        if color then
            for i=1,2 do if escorts[i] and escorts[i].role=="Bodyguard" then clearEscort(i) end end
        end
        if color and live and live.owner==C.player and not live.job then m.clearLeader() end
        colors.Crew,crests.Crew=g.hex,g.crest
        for _,id in ipairs({"Crew","Home","Bodyguard","Takeover","Leader_Crew"}) do
            if not color and id~="Crew" then continue end
            if looks[id] then looks[id][2]=g.hex end
            drop(styles,id,api.style_remove)
            if not styles[id] then drop(sprites,id,api.sprite_remove) end
        end
    end
    function m.relabel()
        local function update(row)
            if row and row.id and row.title then caption(row,row.title,nil,row.detail) end
        end
        for _,row in pairs(sites) do update(row) end
        for _,row in pairs(funerals) do update(row) end
        update(escorts[1]) update(escorts[2]) update(contract) update(mystery) update(advance) update(live)
        update(waiting) update(delivery)
    end
    function m.stop()
        remove(waiting) waiting=nil offerAt=nil
        remove(delivery) delivery=nil retryLoad=nil
        m.approach()
        m.encounter(nil,nil)
        for _,row in pairs(funerals) do remove(row) end
        table.clear(funerals)
        clearEscort(1) clearEscort(2)
        releaseRoute()
        following=nil legacy=nil conflict=nil claim=nil
        remove(contract) contract=nil
        radius(0)
        showZone(nil)
        m.clearLeader()
        m.resetSites()
        tracker:cleanup()
        -- Blips first, then styles, child filters, the root, and artwork.
        -- The plugin also releases any failed removals at script unload.
        for key in pairs(styles) do drop(styles,key,api.style_remove) end
        if next(styles)==nil then
            local children=false
            for key in pairs(rows) do
                if key~="root" then
                    drop(rows,key,api.row_remove)
                    if rows[key] then children=true end
                end
            end
            if not children then drop(rows,"root",api.row_remove) end
            for key in pairs(sprites) do drop(sprites,key,api.sprite_remove) end
        end
        if fixed then table.clear(fixed) end
    end
    return m
end
return mapMarkers
