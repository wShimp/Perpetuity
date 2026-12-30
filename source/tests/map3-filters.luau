-- Run with Luau CLI. Model VISE 0.9.1's held rows, styles, sprites and mutable captions.
local mapMarkers=require("../src/markers")
local owners={S4S=0xFF75BA,M7=0xFF9E42,Kingfishers=0x45C4FF,FinalChapter=0xBD99FF,Kolt=0xEDDE5E,
    Polilla=0x42D9DB,PTT=0xA3DB54,Guardia=0x8A9EFF,Independent=0xDEDBD6,Crew=0x5EF5C4,Vacant=0x738596}
local property,objective=0xFA79D23F,0x1857A152
local function count(t)
    local n=0
    for _ in pairs(t) do n+=1 end
    return n
end
local function run(mode)
    local names,rows,sprites,styles,words,blips,errors={},{},{},{},{},{},{}
    local nextId,added,labels,legacy,draws,cleared,restored=100,0,0,0,0,0,0
    local function id()
        nextId+=1
        return nextId
    end
    local function check(ok,why)
        if not ok then table.insert(errors,why) end
        return ok
    end
    local function add(t,name,opts)
        added+=1
        if not names[name] then names[name]=id() end
        local hash=names[name]
        check(not t[hash],"duplicate hold "..name)
        t[hash]=table.clone(opts)
        return hash
    end
    local function release(t,value)
        check(t[value],"unexpected release")
        t[value]=nil
        return true
    end
    local api={}
    function api.row_add(name,opts)
        if mode=="full" or mode=="root" and opts.parent then return false,"out_of_memory" end
        if opts.parent then
            check(rows[opts.parent] and not rows[opts.parent].parent,"invalid nesting")
        else
            check(opts.label=="Perpetuity" and not next(rows),"unexpected root")
        end
        return add(rows,name,opts)
    end
    function api.row_remove(hash)
        check(not next(styles),"styles need their filter row")
        for _,r in pairs(rows) do check(r.parent~=hash,"child row still active") end
        return release(rows,hash)
    end
    function api.sprite_add(name,o)
        if mode=="full" then return false,"unavailable" end
        check(o.width==24 and o.height==24 and #o.rgba==o.width*o.height*4,"invalid RGBA")
        local role=name:sub(11)
        local intel=role:match("^Intel_(%w+)$")
        local tint=if role=="Planned" then 0xD52D41 elseif role=="Aid" then 0xFFC94A
            elseif role=="Encounter" then 0xFFFFFF else owners[intel or role] or owners.Crew
        local rim=if intel then 0xFFF6CE else tint
        check(o.rim_color==rim and o.ground==(if role=="Takeover" then 0x15242E else tint),"wrong badge color "..name)
        if intel then check(o.shape=="pin" and o.rim>=10,"intel needs a pin and light rim") end
        if role~="Takeover" then
            local pixels=0
            for p=1,#o.rgba,4 do
                local r,g,b,a=o.rgba:byte(p,p+3)
                local c=r*65536+g*256+b
                check(a==255 and (c==tint or c==(if role=="Planned" then 0xFFFFFF else 0x101926)),"bad crest pixels")
                if c==tint then pixels+=1 end
            end
            check(pixels>=100 and pixels<=470,"empty or undifferentiated crest "..name)
        end
        return add(sprites,name.."_art",o)
    end
    local repaint=false
    function api.sprite_remove(hash)
        if repaint then
            for _,s in pairs(styles) do check(s.sprite~=hash,"sprite still in use") end
        else check(not next(styles),"styles need their sprites") end
        return release(sprites,hash)
    end
    if mode=="noSprites" then api.sprite_add,api.sprite_remove=nil,nil end
    function api.style_add(name,opts)
        if mode=="degraded" and (opts.category or sprites[opts.sprite]) then return false,"not_supported" end
        if mode=="customOnly" and opts.category then return false,"not_supported" end
        if mode=="noProperty" and opts.parent==property then return false,"not_found" end
        -- 0.9.1 does not include a category-only plate in stock visibility.
        local friendly=name=="operation_Bodyguard" and opts.parent==0xFAAB68A9
        check((not opts.category or rows[opts.category]) and (opts.parent==property or opts.parent==objective or friendly),
            "filtered out of the default map: "..name)
        if sprites[opts.sprite] then check(opts.sprite_color==0xFFFFFF,"tinted map glyph") end
        return add(styles,name,opts)
    end
    function api.style_remove(hash)
        if repaint then
            for _,b in pairs(blips) do check(b.style~=hash,"style still in use") end
        else check(not next(blips),"blips still on map") end
        return release(styles,hash)
    end
    local selected,waypoint,refuse,gpsCalls=nil,nil,false,0
    local function call(native,sig,h,a,b)
        if native=="MAP::_BLIP_SET_TEXT_BY_HASH" then
            check(words[a] and blips[h],"unknown text or blip")
            blips[h].key=a
        elseif native=="MAP::GET_BLIP_COORDS" then
            local p=blips[h]
            if p then return p.x,p.y,p.z end
        elseif native=="MAP::DOES_BLIP_EXIST" then return blips[h]~=nil
        elseif native=="MAP::IS_WAYPOINT_ACTIVE" then return waypoint~=nil
        elseif native=="MAP::_GET_WAYPOINT_COORDS" and waypoint then return table.unpack(waypoint)
        elseif native=="HUD::_SET_NEW_WAYPOINT_AT_COORD" then
            restored+=1
            waypoint={h,a,b}
        elseif native=="PLAYER::GET_PLAYER_INDEX" then return 1
        elseif native=="MAP::_IS_STORED_ROUTE_TO_BLIP" then return selected==a and h==1
        elseif native=="MAP::_PLAYER_ADD_ROUTE_TO_BLIP" then
            check(not waypoint and h==1 and blips[a],"unsolicited route or wrong player")
            if refuse then error("declined") end
            selected=a
            gpsCalls+=1
        elseif native=="PATH::GET_GPS_BLIP_ROUTE_FOUND" then return true
        else check(false,"unexpected "..native) end
    end
    local tracker={}
    local moves=0
    function tracker:add_coord_blip(x,y,z,opts)
        check(not opts.gps_slot,"unsolicited GPS route")
        draws+=1
        local h=id()
        blips[h]={x=x,y=y,z=z,style=opts.style}
        return h
    end
    local attached=true
    function tracker:add_entity_blip(entity,opts)
        if not attached then return nil end
        draws+=1
        local h=id()
        blips[h]={entity=entity,style=opts.style}
        return h
    end
    function tracker:set_blip_coords(h,x,y,z)
        moves+=1
        local p=assert(blips[h])
        assert(not p.entity)
        p.x,p.y,p.z=x,y,z
        return true
    end
    function tracker:remove_blip(h)
        blips[h]=nil
        if h==selected then selected=nil end
    end
    function tracker:tick() end
    function tracker:cleanup() check(not next(blips),"leaked blip") end
    function tracker:clear_waypoint()
        cleared+=1
        waypoint=nil
        return true
    end
    local nav={BlipTracker={new=function()return tracker end},COLORS={RED=1,YELLOW=2}}
    local game={map=api}
    function game.text_set(hash,text)
        if mode=="full" then return false,"out_of_memory" end
        labels+=1
        words[hash]=text
        return true
    end
    function game.text_clear(hash) return release(words,hash) end
    function game.text_key(text)
        local hash=id()
        words[hash]=text legacy+=1
        return hash
    end
    function game.text_key_release(hash) return release(words,hash) end
    local hashes={}
    local vise={gameui=game,native={call=call},joaat=function(name)
        if not hashes[name] then hashes[name]=id() end
        return hashes[name]
    end}
    local C={player="Crew",sites={},groups={Crew={label="Our people"},M7={label="M7"},S4S={label="S4S"}}}
    for owner in pairs(owners) do if not C.groups[owner] then C.groups[owner]={label=owner} end end
    local S={raidTime=function()return "7 PM" end,raidWait=function(w)return "In "..math.ceil((w.plan.at-w.world)/60).."m" end}
    local w={bases={},world=0,t=0,options={sites=true},hq=2}
    for i=1,9 do
        C.sites[i]={x=100*i,y=90,z=3,label="Site "..i}
        w.bases[i]={owner=if i<3 then "Crew" elseif i==5 then "S4S" else "M7",head={name="Person "..i,uid=i}}
    end
    C.sites[9].retired=true
    w.bases[3].vacantUntil=16740
    w.job={site=4,uid=4,active=true}
    w.plan={site=8,at=120}
    local map=mapMarkers(vise,nav,C,function()end,S,{radius=180})
    local function spin(n)
        for _=1,n do w.t+=.02 map.update(w,7) end
    end
    local function findSite(i)
        for key,v in pairs(blips) do if v.x==100*i then return key,v end end
        error("missing site "..i)
    end
    local function textAt(i)
        local _,b=findSite(i)
        return words[b.key]
    end
    spin(10)
    map.contact()
    local lead={}
    map.leader(w,lead,4,403,91,3)
    assert(count(blips)==9,"retired site or missing leader")
    if mode=="modern" then
        local expected={Crew="Crew",Takeover="Crew",Home="Crew",M7="Territory",S4S="Territory",
            Encounter="People",Contract="Contracts",Target="Contracts",Pinned="Tracked",Planned="Disputes"}
        for style,group in pairs(expected) do
            local plate=assert(styles[names["operation_"..style]],style)
            assert(rows[plate.category].label==group,style)
        end
        assert(count(rows)==7 and count(sprites)==7)
        assert(styles[names.operation_Planned].parent==objective)
        assert(sprites[names.operation_Planned_art].shape=="circle")
        assert(sprites[names.operation_Planned_art].rgba~=sprites[names.operation_Takeover_art].rgba)
        assert(styles[names.operation_Target].parent==objective and styles[names.operation_Home].parent==property)
        assert(styles[names.operation_Contract].parent==objective)
        assert(styles[names.operation_Crew].parent==property)
        assert(styles[names.operation_S4S].parent==property)
        assert(sprites[names.operation_Takeover_art].shape=="circle")
        assert(sprites[names.operation_Crew_art].shape=="hexagon")
        assert(sprites[names.operation_Home_art].shape=="shield")
    elseif mode=="full" then
        assert(not next(rows) and not next(sprites) and legacy==9)
        assert(styles[names.operation_Takeover].sprite==0xFCB21626)
    elseif mode=="root" then
        assert(count(rows)==1)
        for _,v in pairs(styles) do assert(v.category==names.territory) end
    elseif mode=="degraded" then
        assert(styles[names.operation_Takeover].sprite==0xFCB21626)
        for _,v in pairs(styles) do assert(v.parent and not v.category) end
    elseif mode=="customOnly" then
        assert(styles[names.operation_S4S].sprite==names.operation_S4S_art)
        assert(not styles[names.operation_S4S].category)
    elseif mode=="noProperty" then
        assert(styles[names.operation_M7].parent==objective)
    end
    assert(textAt(2)=="Home base - Site 2 / Our people")
    if mode=="modern" then
        local contract,rival,home=findSite(4),findSite(6),findSite(2)
        local M=require("../src/crew")(C,S)
        repaint=true
        for n,mark in ipairs(M.marks) do
            w.crewMark=n
            M.identity(w)
            map.crewStyle() spin(6)
            assert(findSite(2)==home and findSite(4)==contract and findSite(6)==rival)
            assert(sprites[names.operation_Crew_art].shape==mark[2][1])
        end
        local old=owners.Crew
        w.crewColor=2
        M.identity(w) owners.Crew=C.groups.Crew.hex
        map.crewStyle() spin(6)
        assert(findSite(2)~=home and findSite(4)==contract and findSite(6)==rival)
        assert(sprites[names.operation_Crew_art].ground==owners.Crew and sprites[names.operation_Home_art].ground==owners.Crew)
        w.crewColor,w.crewMark=nil,nil
        M.identity(w) owners.Crew=old
        map.crewStyle() spin(6)
        repaint=false
        assert(count(sprites)==7 and count(blips)==9 and count(rows)==7 and #errors==0,table.concat(errors,", "))
    end
    local last,regs,allocs,caps=draws,added,legacy,labels
    spin(500)
    assert(last==draws and added==regs and legacy==allocs and caps==labels,"idle map churn")
    local handle,marker=findSite(3)
    local clockStyle=styles[marker.style]
    assert(clockStyle.parent==styles[names.operation_Crew].parent)
    assert(clockStyle.parent==(if mode=="noProperty" then objective else property))
    -- The marker itself must stay on the full map. Let the engine decide
    -- its radar visibility without losing the handle when the player drives.
    for _,x in ipairs({300,750,7000,20000,300}) do
        w.t+=0.02
        map.update(w,7,x,90)
        assert(findSite(3)==handle and count(blips)==9,"clock removed at distance")
    end
    local hash=marker.key
    w.world=60
    map.refreshTimers(w,7)
    if mode~="full" then
        assert(textAt(3)=="Crew arrives in 4h 38m / Site 3")
        assert(marker.key==hash and legacy==0 and count(hashes)==9)
    else
        assert(textAt(3)=="Crew arrives within 4h 45m")
    end
    assert(findSite(3)==handle)
    -- D-pad Down expands the HUD. The native route may have been set on
    -- the pause map itself, with no matching mod pin or route request.
    do
        local function focus(x,y)
            w.t+=.02
            map.update(w,7,x,y,nil,nil,nil,nil,true)
        end
        local near,job,route,pin,raid=findSite(1),findSite(4),findSite(6),findSite(7),findSite(8)
        selected=route
        focus(-1509.343,90)
        assert(count(blips)==6 and blips[near] and not blips[handle] and blips[job] and blips[pin] and blips[raid])
        assert(selected==route and blips[route],"focus removed the selected GPS destination")
        local made=draws
        for _=1,20 do focus(-1509.345,90) end
        assert(not blips[near] and draws==made and count(blips)==5,"one-mile boundary or hidden icon churn")
        map.refreshTimers(w,7)
        assert(count(blips)==9 and findSite(6)==route,"pause during focus lost markers")
        selected=nil
        focus(100,2000)
        assert(count(blips)==4 and blips[job] and blips[pin] and blips[raid])
        spin(1)
        assert(count(blips)==9 and count(words)==9 and count(hashes)==9,"release failed to restore captions")
    end
    w.hq=1
    spin(5)
    assert(textAt(1)=="Home base - Site 1 / Our people" and textAt(2)=="Operation - Site 2 / Our people")
    local ok=map.navigate(w,w.job)
    assert(ok and selected==findSite(4) and gpsCalls==1)
    w.event={field=true,person=4}
    map.navigate(w)
    assert(selected and blips[selected].x==403 and gpsCalls==2)
    if mode=="modern" then
        -- Repeated display name changes must not consume new hashes, redraw
        -- the moving blip, or break a route after the legacy caption limit.
        local old=selected
        local key=blips[old].key
        local made=draws
        for n=1,160 do
            w.bases[4].head.name="Rival "..n
            map.leader(w,lead,4,403,91,3)
            map.navigate(w)
        end
        assert(words[key]=="Target - Rival 160 / M7" and selected==old and draws==made)
        assert(count(hashes)==9 and legacy==0 and gpsCalls==2)
    end
    waypoint={122,55,31}
    w.event=nil
    map.navigate(w)
    assert(waypoint and cleared==0 and gpsCalls==2)
    refuse=true
    assert(not map.siteGPS(w,2))
    assert(restored==1 and cleared==1 and waypoint[1]==122 and waypoint[2]==55 and waypoint[3]==31)
    do
        local saved,routes,stopped=vise.native.call,0,0
        vise.native.resolve=function() return "hash" end
        tracker.stop_gps_route=function(_,slot) assert(slot==2) stopped+=1 end
        vise.native.call=function(name,sig,slot,...)
            if name=="PATH::_HAS_ROUTE_IN_GPS_SLOT" or name=="PATH::_IS_PENDING_ROUTE_IN_GPS_SLOT" then
                assert(slot==2) return false
            elseif name=="VISE::_START_GPS_ROUTE_TO_BLIP" then
                local color,flags,id=...
                assert(slot==2 and id==findSite(2) and color==0x0490DEB3 and flags==0)
                routes+=1 return 1
            end
            return saved(name,sig,slot,...)
        end
        assert(map.siteGPS(w,2))
        assert(routes==1 and waypoint[1]==122 and cleared==1)
        waypoint={235,55,31}
        spin(30)
        assert(stopped==1 and cleared==1 and waypoint[1]==235)
        vise.native.call=saved vise.native.resolve=nil
    end
    -- A resolved takeover should visibly replace the clock with a mint flag.
    w.bases[3].owner,w.bases[3].vacantUntil="Crew",nil
    spin(1)
    local _,arrived=findSite(3)
    assert(arrived.style==names.operation_Crew and textAt(3)=="Operation - Site 3 / Our people")
    -- A source identifies one specific officer. Unknown contacts get no
    -- moving marker; an accepted job remains visible without intel.
    local tips={}
    S.informed=function(w,i) return tips[i]==w.bases[i].head.uid end
    S.located=S.informed
    map.leader(w,lead,4,403,91,3)
    assert(count(blips)==9,"active target hidden")
    map.leader(w,lead,5,502,91,3)
    assert(count(blips)==8 and not textAt(5):find("Person 5"),"unknown officer on map")
    map.leader(w,lead,1,103,91,3)
    assert(count(blips)==9,"crew hidden")
    map.clearLeader()
    tips[5]=5
    map.refreshTimers(w,7)
    local leadId,leadIcon=findSite(5)
    local leadPlate=styles[leadIcon.style]
    assert(leadIcon.style==names.operation_Intel_S4S)
    assert(textAt(5)=="Intel - Person 5 / Site 5 / S4S")
    assert(leadPlate.parent==styles[names.operation_S4S].parent)
    if mode=="modern" then
        assert(rows[leadPlate.category].label=="Intel")
        assert(sprites[leadPlate.sprite].rgba==sprites[styles[names.operation_S4S].sprite].rgba)
    elseif mode=="degraded" or mode=="full" then
        assert(leadPlate.frame_color==0xFFF6CE and leadPlate.sprite_color==owners.S4S)
    end
    map.leader(w,lead,5,502,91,3)
    assert(count(blips)==9,"confirmed encounter missing")
    map.update(w,5)
    assert(findSite(5)==leadId and textAt(5)=="Pinned lead - Person 5 / Site 5 / S4S")
    w.options.sites=false
    tips[6]=6
    spin(4)
    assert(count(blips)==6) -- two intel, raid, pin, contract and streamed officer
    assert(textAt(6)=="Intel - Person 6 / Site 6 / M7")
    local base=w.bases[5]
    base.head={uid=500,name="Replacement"}
    map.leader(w,lead,5,502,91,3)
    map.refreshTimers(w,7)
    assert(not blips[leadId] and count(blips)==4,"retired intel leaked to a replacement")
    w.options.sites=true
    tips[5]=500
    spin(4)
    assert(textAt(5)=="Intel - Replacement / Site 5 / S4S")
    assert(map.kind(w,5)=="Intel")
    local task=w.job
    w.job={active=true,site=5,uid=500}
    assert(map.kind(w,5)=="Contract")
    w.job=task
    w.war={site=5}
    assert(map.kind(w,5)=="War")
    w.war=nil
    base.vacantUntil=800
    assert(map.kind(w,5)=="Takeover")
    base.vacantUntil=nil
    tips[5],tips[6]=nil,nil
    spin(4)
    assert(textAt(5)=="Operation - Site 5 / S4S" and textAt(6)=="Operation - Site 6 / M7")
    map.leader(w,lead,4,403,91,3)
    -- Change one operation through every possible owner. Check the default
    -- filter route, the color and the actual emblem silhouette (ignoring tint).
    local seen={}
    for faction,tint in pairs(owners) do
        w.bases[5].owner=faction
        spin(4)
        local _,site=findSite(5)
        local plate=styles[site.style]
        assert(site.style==names["operation_"..faction] and count(blips)==9)
        assert(plate.parent==(if mode=="noProperty" then objective else property))
        local badge=sprites[plate.sprite]
        if mode=="modern" or mode=="root" or mode=="customOnly" then
            assert(badge and badge.ground==tint)
            local shape=""
            for p=1,#badge.rgba,4 do
                shape..=if badge.rgba:byte(p)==0x10 then "#" else "."
            end
            assert(not seen[shape],"repeated silhouette "..faction)
            seen[shape]=true
        else
            assert(plate.sprite_color==tint,"fallback color "..faction)
        end
    end
    map.stop()
    assert(waypoint and not next(blips) and not next(rows) and not next(styles) and not next(words) and not next(sprites))
    spin(6)
    assert(count(blips)==8 and count(hashes)==9)
    -- A single companion stays independent from the sites and the leader.
    local guard={h="member",identity={uid=82,name="Casey Evans"}}
    local x=93
    local function pos(h) assert(h==guard.h) return x,7,2 end
    local function updateGuard(title)
        w.t+=.25
        map.bodyguard(w,guard,pos)
        assert(count(blips)==(if title then 9 else 8))
        if title then
            for key,row in pairs(blips) do if words[row.key]==title then return key,row end end
            error("guard label missing "..title)
        end
    end
    local title="Bodyguard - Casey Evans"
    local shield,person=updateGuard(title)
    assert(person.entity==guard.h and person.style==names.operation_Bodyguard)
    local before=draws
    for _=1,32 do assert(updateGuard(title)==shield) end
    assert(before==draws)
    guard.needsAid=true
    local medical,down=updateGuard("Bodyguard down - Casey Evans / Crew > Roster > First aid")
    assert(not blips[shield] and down.entity==guard.h and down.style==names.operation_Aid)
    if mode=="modern" then
        local onDuty,injured=styles[person.style],styles[down.style]
        assert(rows[onDuty.category].label=="People" and onDuty.category==injured.category)
        assert(onDuty.parent==0xFAAB68A9 and injured.parent==objective)
        assert(sprites[onDuty.sprite].shape=="shield" and sprites[onDuty.sprite].ground==owners.Crew)
        assert(sprites[injured.sprite].ground==0xFFC94A)
        assert(sprites[injured.sprite].rgba~=sprites[onDuty.sprite].rgba)
    end
    guard.usedAid=true guard.aidCheck=w.t+4
    assert(updateGuard("Checking recovery - Casey Evans")==medical)
    guard.aidCheck=nil
    assert(updateGuard("Down, aid used - Casey Evans")==medical)
    guard.needsAid=false
    local healed=updateGuard(title)
    assert(not blips[medical] and blips[healed].entity==guard.h)
    guard.missing=true updateGuard(nil)
    assert(not blips[healed])
    guard.h="rejoined" guard.missing=nil
    local back=updateGuard(title)
    assert(blips[back].entity=="rejoined")
    blips[back]=nil w.t+=3
    assert(updateGuard(title)~=back,"lost marker did not recover")
    map.bodyguard(w,nil,pos)
    assert(count(blips)==8)
    attached=false
    local fallback=updateGuard(title)
    x+=50
    assert(updateGuard(title)==fallback and blips[fallback].x==x)
    -- The same anonymous icon can recur anywhere without renaming, moving
    -- or rerouting a job, companion or site.
    local function mystery()
        local found
        for k,b in pairs(blips) do
            if words[b.key]=="Nearby encounter" then
                assert(not found and b.style==names.operation_Encounter)
                found=k
            end
        end
        return found
    end
    local route,requests,nRows,nWords=selected,gpsCalls,count(rows),count(words)
    map.encounter(w,"walker",301,41,7)
    local point=assert(mystery())
    assert(count(blips)==10 and count(words)==nWords+1 and count(rows)==nRows)
    local key=blips[point].key
    local plate=styles[blips[point].style]
    assert(plate.parent==objective and plate.frame_color==0xFFFFFF)
    if mode=="full" or mode=="degraded" or mode=="noSprites" then
        assert(plate.sprite==0x84BA40CC and plate.sprite_color==0x101926)
    else
        local disk=assert(sprites[plate.sprite])
        assert(disk.shape=="circle" and disk.ground==0xFFFFFF and disk.rim_color==0xFFFFFF)
        -- Sample the centers of the 8x8 blocks used by the key and radar.
        for j,expected in ipairs({0x3C,0x7E,0x66,0x0E,0x18,0x00,0x18,0x18}) do
            local bits=0
            for i=0,7 do
                local pixel=((3*j-2)*24+3*i+1)*4+1
                bits=bits*2+(if disk.rgba:byte(pixel)==0x10 then 1 else 0)
            end
            assert(bits==expected,"unreadable question mark")
        end
    end
    local motion,objects,created,captions,keys=moves,added,draws,labels,legacy
    for _=1,500 do
        w.t+=.02
        map.encounter(w,"walker",301,41,7)
    end
    assert(moves==motion and created==draws and labels==captions and keys==legacy,"idle encounter churn")
    w.t+=.25
    map.encounter(w,"walker",309,50,3)
    assert(mystery()==point and moves==motion+1 and blips[point].x==309 and blips[point].y==50 and blips[point].z==3)
    map.encounter(w,"replacement",812,61,8)
    assert(not blips[point] and blips[mystery()].x==812 and count(blips)==10)
    map.encounter(w,nil)
    map.encounter(w,nil)
    assert(not mystery() and not words[key] and count(blips)==9 and count(words)==nWords)
    for n=1,100 do
        map.encounter(w,"other",n,41,7)
        local b=blips[assert(mystery())]
        assert(b.x==n and (mode=="full" or b.key==key))
        map.encounter(w,nil)
        assert(count(blips)==9 and count(words)==nWords)
    end
    assert(added==objects and route==selected and requests==gpsCalls and waypoint and blips[fallback].x==x)
    map.encounter(w,"last",703,41,7)
    blips[assert(mystery())]=nil
    w.t+=3
    map.encounter(w,"last",709,41,7)
    assert(blips[assert(mystery())].x==709 and count(words)==nWords+1)
    local loss={uid=94,owner="M7",name="Nell West"}
    local spot={x=1732,y=92,z=8,label="Ocean Park"}
    local function service()
        map.memorial(w,loss,spot)
        for h,b in pairs(blips) do
            if b.x==spot.x then
                assert(b.y==spot.y and b.z==spot.z and b.style==names.operation_Encounter)
                assert(words[b.key]=="Funeral / Ocean Park / M7 / "..loss.name)
                return h,b.key
            end
        end
        error("missing funeral")
    end
    map.memorial(w,nil,spot)
    assert(count(words)==nWords+1)
    local mark,token=service()
    local made=draws
    for _=1,120 do w.t+=.03 assert(service()==mark) end
    assert(draws==made and mystery() and count(words)==nWords+2)
    blips[mark]=nil w.t+=3
    assert(service()~=mark,"lost funeral did not recover")
    loss.uid,loss.name=95,"Nova West"
    local replacement,hash=service()
    assert((mode=="full" or hash==token) and count(words)==nWords+2)
    map.memorial(w,nil)
    assert(not blips[replacement] and not words[hash] and mystery() and count(words)==nWords+1)
    service()
    map.stop()
    assert(not next(blips))
    assert(not next(rows) and not next(styles) and not next(words) and not next(sprites))
    assert(#errors==0,table.concat(errors,", "))
    print("PASS map filters, held glyphs, clocks, encounters, GPS and cleanup / "..mode)
end
for _,mode in ipairs({"modern","root","degraded","full","customOnly","noProperty","noSprites"}) do run(mode) end

-- No map style API. Stock clocks and holdings must still share a local
-- parent, while an active mission can keep its long-range objective.
do
    local C={player="Crew",groups={Crew={label="Crew"},M7={label="M7"}},sites={}}
    local w={t=0,world=0,bases={},options={sites=true},job={active=true,site=4}}
    for i=1,4 do
        C.sites[i]={x=i,y=0,z=0,label=tostring(i)}
        w.bases[i]={owner=if i<=2 then "Crew" else "M7"}
    end
    w.bases[1].vacantUntil=3600
    local emitted={}
    local tracker={tick=function() end}
    function tracker:add_coord_blip(x,y,z,opts)
        emitted[x]=opts
        return x
    end
    local nav={BlipTracker={new=function() return tracker end},COLORS={YELLOW=0x96085F9C}}
    local map=mapMarkers({},nav,C,function()end,{},{})
    map.update(w,nil,20000,0)
    assert(emitted[1].style==property and emitted[1].sprite==0xFCB21626)
    assert(emitted[2].style==property and emitted[3].style==property)
    assert(emitted[4].style==objective)
    map.encounter(w,"unremovable",11,2,3)
    assert(not emitted[11])
    function tracker:remove_blip(id) emitted[id]=nil end
    function tracker:cleanup() assert(not next(emitted)) end
    map.encounter(w,"first",12,2,3)
    assert(emitted[12].style==objective and emitted[12].sprite==0x84BA40CC and emitted[12].color==0x41DD2EAF)
    w.t+=2
    map.encounter(w,"first",13,2,3)
    assert(not emitted[12] and emitted[13])
    map.encounter(w,nil)
    assert(not emitted[13])
    tracker.add_coord_blip=nil
    map.encounter(w,"unsupported",14,2,3)
    assert(count(emitted)==4)
    local attempts=0
    function tracker:add_entity_blip(handle,opts)
        attempts+=1
        assert(handle=="second" and not opts.gps_slot)
        if attempts==1 then return end
        emitted[15]=opts
        return 15
    end
    for _=1,100 do map.encounter(w,"second",14,2,3) end
    assert(attempts==1 and not emitted[15])
    w.t+=2
    map.encounter(w,"second",14,2,3)
    assert(attempts==2 and emitted[15].color==0x41DD2EAF)
    map.stop()
    assert(not next(emitted))
    print("PASS local property radar style with no map API")
end
