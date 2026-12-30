-- GTA and VISE can report the same physical press on different ticks.
return function(input,cfg,call,log,events)
    local c={key=cfg.key,keyName=cfg.key}
    local held,wait,neutral,first,age=nil,0,false,nil,0
    local directions={"DPAD_LEFT","DPAD_RIGHT","DPAD_UP","DPAD_DOWN"}
    local xbox={accept="A",back="B",tabs="LB / RB",ask="X",stick="RS"}
    local playstation={accept="Cross",back="Circle",tabs="L1 / R1",ask="Square",stick="R3"}
    local nintendo={accept="B",back="A",tabs="L / R",ask="Y",stick="RS"}
    local generic={accept="A/Cross",back="B/Circle",tabs="L1/R1",stick="R3"}
    -- VISE ui_kit_game menu, script pad and frontend bindings, plus the
    -- script/menu right-stick click and dedicated left-stick controls.
    local aliases={
        DPAD_UP={0x911CB09E,0x0DC15ADD,0x6319DB71,0x8CFFE0A1,0x9CA97399},
        DPAD_DOWN={0x4403F97F,0xB1DA5574,0x05CA7C52,0x78114AB3,0x63898D36},
        DPAD_LEFT={0xAD7FCC5B,0x1AF81D9E,0xA65EBAB4,0x06C089D4},
        DPAD_RIGHT={0x65F9EC5B,0x82A9B758,0xDEB34313,0x5BDBE841},
        A={0x43DBF61F,0x37933367,0xC7B5340A},
        B={0x308588E6,0x22A3B800,0x156F7119},
        -- These buttons are tracked only for release before returning to GTA.
        X={0xFBD7B3E6,0xA4DB0458,0x6DB8C62F},
        Y={0xD596CFB0,0x771D6E13,0x7C0162C0},
        LB={0xCBD5B26E,0xE624C062,0xE885EF16},
        RB={0x110AD1D2,0x91E9231C,0x17BEC168},
        RS={0x89EA3FA5,0xD04E9FE2,0x9959A6F0},
        LT={0x2B314A1E,0xF84FA74F,0xF8982F00,0xC13A6564},
    }
    local down,edge,seen,keys,muted,pulse={},{},{},{},{},{}
    -- Use a single source per key. Delayed GTA actions must never repeat
    -- a physical press or carry an accept over to GPS.
    local bits={A=1,B=2,LB=4,RB=8,DPAD_UP=16,DPAD_DOWN=32,DPAD_LEFT=64,DPAD_RIGHT=128,RS=256,LT=512}
    local queryTap=false
    local watching,renew,ttl,mask,pending,coverage=false,0,0,0,0,0
    local sticks,analogOnly
    local function forget()
        ttl=0 mask=0 pending=0 coverage=0 queryTap=false sticks=nil
    end
    if events and events.on and events.emit then
        events.on("inperpetuity.pad.cross",function(msg)
            if not watching or type(msg)~="table" or type(msg.down)~="boolean" then return end
            if (msg.drive==true)~=(watching=="drive") then return end
            local full=type(msg.nav)=="number"
            if msg.query and watching~="query" then return end
            if watching=="query" then
                if not full then return end
                -- Older bridges only report Right. GTA still supplies L2.
                coverage=if msg.query then 640 else 128
            else
                coverage=if not full then 1 elseif watching=="drive" then 288 else 511
            end
            if analogOnly then coverage=0 end
            if watching=="menu" and type(msg.lx)=="number" and type(msg.ly)=="number" and type(msg.ry)=="number"
                and math.abs(msg.lx)<=1000 and math.abs(msg.ly)<=1000 and math.abs(msg.ry)<=1000 then
                sticks=msg
            else sticks=nil end
            local current=if full then bit32.band(msg.nav,coverage) elseif msg.down then 1 else 0
            if ttl>0 then
                if current==640 and mask~=640 then queryTap=true end
                pending=bit32.bor(pending,bit32.band(current,bit32.bnot(mask)))
            else
                -- The initial report is a baseline. Don't reuse the opener
                -- or a button already held while moving into the menu.
                for key,flag in pairs(bits) do
                    if bit32.btest(current,flag) then muted[key]=true end
                end
            end
            mask=current
            ttl=.8
        end)
    end
    function c.listen(menu,dt,car,ask)
        if not events or not events.emit or not input.pad_connected then return end
        local want=false
        local connected=input.pad_connected()
        -- Some GameInput devices report buttons as a generic pad with no
        -- axis data. Keep the VISE button edges in that case.
        local fallback=menu and connected and input.pad_backend and input.pad_backend()=="gameinput"
        if fallback then want="menu"
        elseif (menu or (car and cfg.padOpen) or ask) and not connected then
            want=if menu then "menu" elseif car and cfg.padOpen then "drive" else "query"
        end
        renew-=dt or 0
        ttl=math.max(0,ttl-(dt or 0))
        if ttl==0 or want~=watching or analogOnly~=fallback then forget() end
        analogOnly=fallback
        if want~=watching or (want and renew<=0) then
            watching=want renew=.4
            pcall(events.emit,"inperpetuity.pad.watch",{active=want~=false,drive=if want=="drive" then true else nil,query=if want=="query" then true else nil})
        end
    end
    local mirrors={A="ENTER",B="BACKSPACE",DPAD_UP="UP",DPAD_DOWN="DOWN",DPAD_LEFT="LEFT",DPAD_RIGHT="RIGHT",RB="Q"}
    local wasd={DPAD_LEFT="A",DPAD_RIGHT="D",DPAD_UP="W",DPAD_DOWN="S"}
    local fromGame={}
    -- Driving can swap out the gameplay layer while the runner still has
    -- no raw pad. Read the mapped actions before falling back to script
    -- buttons. Frontend navigation and stick axes would also match steering.
    local driving={
        DPAD_DOWN={0x0F39B3D4,0x972F8D1E}, -- radar mode, character wheel
        RS={0xCAE9B017,0x7DA48D2A}, -- INPUT_VEH_LOOK_BEHIND, INPUT_FRONTEND_RS
    }
    local function sample(b,limit,car)
        local raw=input.pad_is_down(b)
        local state=raw
        local src=if car then "VISE vehicle" else "VISE"
        local bit=bits[b]
        local direct=ttl>0 and bit and bit32.btest(coverage,bit) and not raw
        if direct then
            src=if car then "DualSense vehicle" else "DualSense"
            state=bit32.btest(mask,bit)
        elseif not raw then
            for i,h in ipairs(aliases[b]) do
                if limit and i>limit then break end
                if call("0x6A8DA5B50C5DE432","i32,u32->b",0,h)==true then
                    state=true src=if car then "GTA vehicle "..i else "GTA" break
                end
            end
            if car and not state then
                for i,h in ipairs(driving[b]) do
                    if call("0x6A8DA5B50C5DE432","i32,u32->b",0,h)==true then
                        state=true src="Vehicle action "..i break
                    end
                end
                if not state then
                    local value=call("0x13ADF63AA47B2F63","i32,u32->f32",0,aliases[b][2])
                    state=type(value)=="number" and value>.55
                    src="Vehicle script"
                end
            end
        end
        -- Vodka and TrueKeys can echo keyboard presses through different GTA aliases.
        local k=mirrors[b]
        local key=k and (input.is_down(k) or input.just_pressed(k))
        local letter=not limit and wasd[b]
        if letter and not raw then key=key or input.is_down(letter) or input.just_pressed(letter) end
        if b=="DPAD_RIGHT" or (b=="RB" and not raw) then key=key or input.is_down("E") or input.just_pressed("E") end
        if not raw then
            if b=="A" then key=key or input.is_down("SPACE") or input.just_pressed("SPACE") end
            if b=="LB" then key=key or input.is_down("Q") or input.just_pressed("Q") end
        end
        local tapped=input.pad_just_pressed(b)
        fromGame[b]=not raw and not tapped and not direct
        if direct then
            tapped=bit32.btest(pending,bit)
            pending=bit32.band(pending,bit32.bnot(bit))
            -- A release and another tap can both arrive between game ticks.
            muted[b]=state and not tapped and muted[b]
            edge[b]=tapped
        else
            muted[b]=state and (key or keys[b] or muted[b] or (not raw and pulse[b]))
            edge[b]=(state or tapped) and not down[b] and not muted[b]
        end
        pulse[b]=tapped and not state
        keys[b]=key
        down[b]=state
        if edge[b] and not seen[src..b] then
            seen[src..b]=true
            log("Pad "..src.." / "..b.." / "..tostring(input.pad_type and input.pad_type()))
        end
    end
    local x,y,ry,vehicle=0,0,0,false
    local virtualX,virtualY=0,0
    function c.virtualCursor() return virtualX,virtualY end
    local panGate,zoomGate,zoomDir,zoomWait=false,false,0,0
    local function axis(v)
        return if type(v)=="number" and v==v then math.clamp(v,-1,1) else 0
    end
    local function active(b)
        return edge[b] or (down[b] and not muted[b])
    end
    local function directionHeld()
        if x*x+y*y>.09 then return true end
        for _,b in ipairs(directions) do if active(b) then return true end end
        return false
    end
    local function zoomHeld()
        return math.abs(ry)>.30 or active("LB") or active("RB")
    end
    function c.hasSticks()
        return sticks~=nil or input.pad_axis~=nil and (not input.pad_connected or input.pad_connected())
    end
    function c.sample(menu,car,dt,ask)
        vehicle=not not car
        virtualX,virtualY=0,0
        c.listen(menu,dt,car,ask)
        if not menu then
            if cfg.padOpen then sample("DPAD_DOWN",3,car) sample("RS",nil,car) end
            sample("LT")
            if down.LT or watching=="query" then sample("DPAD_RIGHT",3) else down.DPAD_RIGHT=false edge.DPAD_RIGHT=false end
            return
        end
        local arrows=keys.DPAD_UP or keys.DPAD_DOWN or keys.DPAD_LEFT or keys.DPAD_RIGHT
        for b in pairs(aliases) do sample(b) end
        x=axis(input.pad_axis and input.pad_axis("LX"))
        y=-axis(input.pad_axis and input.pad_axis("LY"))
        ry=axis(input.pad_axis and input.pad_axis("RY"))
        -- VISE's SDL3 mouse-look device reports mouse motion on the right
        -- stick. Never repurpose a real or unidentified controller's zoom.
        if input.pad_axis and input.pad_name and input.pad_name()=="VISE Virtual Controller" then
            virtualX,virtualY=axis(input.pad_axis("RX")),-ry
            ry=0
        end
        if sticks then
            if x*x+y*y<=.0625 then x,y=sticks.lx/1000,-sticks.ly/1000 end
            if math.abs(ry)<=.25 then ry=sticks.ry/1000 end
        end
        if x*x+y*y<=.09 and not (arrows or keys.DPAD_UP or keys.DPAD_DOWN or keys.DPAD_LEFT or keys.DPAD_RIGHT) then
            x=axis(call("0xACD84A9C13C36472","i32,u32->f32",0,0x1F8EEF84))
            y=axis(call("0xACD84A9C13C36472","i32,u32->f32",0,0x5418D8AB))
        end
        -- Frontend aliases can turn a single tilt into a D-pad tap and a
        -- second stick step. Keep the angle and strength of the real axis.
        if x*x+y*y>.09 then
            for _,b in ipairs(directions) do
                if fromGame[b] and down[b] then muted[b]=true edge[b]=false end
            end
        end
        if panGate and not directionHeld() then panGate=false end
        if zoomGate and not zoomHeld() then zoomGate=false end
    end
    function c.question()
        local hit=queryTap or (down.LT and edge.DPAD_RIGHT)
        queryTap=false
        return hit
    end
    function c.help()
        sample("DPAD_LEFT",3)
        return edge.DPAD_LEFT
    end
    function c.pressed(b) return edge[b] end
    function c.down(b) return down[b] or input.pad_is_down(b) end
    function c.labels()
        local kind=if input.pad_type then input.pad_type() else nil
        if ttl>0 or kind=="dualsense" or kind=="dualshock" then return playstation end
        if kind=="none" or kind=="unknown" or not kind then return generic end
        return if kind=="nintendo" then nintendo else xbox
    end
    function c.opener()
        if not cfg.padOpen then return c.keyName end
        local chord=c.labels().stick.." + D-pad Down"
        -- Vodka can send GTA controls without reporting a connected pad to VISE.
        if input.pad_connected and input.pad_connected() then return chord end
        return chord.."   /   "..c.keyName
    end
    function c.openHint()
        return "Press "..c.opener():gsub("   /   "," or ").." to open."
    end
    -- Bind one foreground keyboard event only while the player is editing.
    -- Ignore held keys until release. Mouse buttons used by the wall and
    -- Escape (cancel) must remain available during and after a rebind.
    local names={[4]="Middle mouse",[5]="Mouse 4",[6]="Mouse 5",[8]="Backspace",[9]="Tab",
        [13]="Enter",[16]="Shift",[17]="Ctrl",[18]="Alt",[19]="Pause",[20]="Caps Lock",
        [32]="Space",[33]="Page Up",[34]="Page Down",[35]="End",[36]="Home",
        [37]="Left",[38]="Up",[39]="Right",[40]="Down",[44]="Print Screen",[45]="Insert",
        [46]="Delete",[106]="Num *",[107]="Num +",[109]="Num -",[110]="Num .",[111]="Num /",
        [144]="Num Lock",[145]="Scroll Lock",[186]=";",[187]="=",[188]=",",[189]="-",
        [190]=".",[191]="/",[192]="`",[219]="[",[220]="\\",[221]="]",[222]="'",[226]="OEM 102"}
    for i=48,90 do if i<=57 or i>=65 then names[i]=string.char(i) end end
    for i=96,105 do names[i]="Num "..(i-96) end
    for i=112,135 do names[i]="F"..(i-111) end
    local codes={}
    for vk,name in pairs(names) do
        codes[name]=if vk==33 or vk==34 or vk>=112 and vk<=123 or vk>=48 and vk<=90
            then name:upper():gsub(" ","") else vk
    end
    function c.arm()
        local held={}
        for name,code in pairs(codes) do
            if input.is_down(code) then held[name]=true end
        end
        return held
    end
    function c.capture(held)
        if input.just_pressed(27) or input.just_pressed("RMB") or c.pressed("B") then return false end
        for name,code in pairs(codes) do
            local down=input.is_down(code)
            if held[name] then
                if not down then held[name]=nil end
            elseif down or input.just_pressed(code) then return name end
        end
        return nil
    end
    local waiting=false
    function c.bind(key,notices)
        c.keyName=if codes[key] then key else cfg.key
        c.key=codes[c.keyName] or cfg.key
        waiting=input.is_down(c.key)
        for _,n in ipairs(notices or {}) do
            if n.title=="Perpetuity loaded" then n.body=c.openHint()
            elseif n.title=="New message from "..cfg.broker then n.shortcut=c.opener() end
        end
        return c.keyName
    end
    function c.keyPressed()
        -- A polling gap can lose the edge. Also recognize a fresh down
        -- transition, but never reuse the press held through a rebind.
        local was=waiting
        waiting=input.is_down(c.key)
        local edge=input.just_pressed(c.key)
        return not was and (edge or waiting)
    end
    function c.reset()
        first=nil held=nil neutral=false
        panGate=false zoomGate=false zoomDir=0 zoomWait=0
    end
    -- Prompt stick first. Input events can still reach the mod in either order.
    function c.open(dt)
        if not cfg.padOpen then return false end
        -- Leave shoulder combinations to other mods outside our own menu.
        if active("LB") or active("RB") then first=nil age=0 return false end
        local a,b="DPAD_DOWN","RS"
        local left,right=edge[a],edge[b]
        age+=dt
        if first and (age>(if first==b and not vehicle then .8 else .18) or not down[first]) then first=nil end
        if (left and right) or (first==a and right) or (first==b and left) then
            c.reset()
            return true
        end
        if left or right then first=if left then a else b age=0 end
        return false
    end
    local pointed
    function c.gate()
        pointed=nil
        held=nil
        neutral=directionHeld()
        panGate=neutral
        zoomGate=zoomHeld()
        zoomDir=0 zoomWait=0
    end
    -- Preserve the actual stick vector for rings with more than eight targets.
    function c.aim()
        if panGate then return 0,0,false end
        if x*x+y*y>.31 then return x,y,true end
        local dx=if edge.DPAD_LEFT then -1 elseif edge.DPAD_RIGHT then 1 else 0
        local dy=if edge.DPAD_UP then -1 elseif edge.DPAD_DOWN then 1 else 0
        return dx,dy,false
    end
    -- The cursor moves continuously. A short D-pad pulse can start and end
    -- between two ticks, so include its edge as well as the held state.
    function c.pointer(continuous)
        local len=math.sqrt(x*x+y*y)
        if (panGate and not continuous) or len<=.25 or keys.DPAD_UP or keys.DPAD_DOWN or keys.DPAD_LEFT or keys.DPAD_RIGHT then return 0,0 end
        local s=math.min(1,(len-.25)/.75)^1.45/len
        return x*s,y*s
    end
    function c.zoomAxis()
        return math.sign(ry)*math.max(0,(math.abs(ry)-.25)/.75)
    end
    function c.mapMove()
        if panGate then return 0,0 end
        local dx=(if active("DPAD_RIGHT") then 1 else 0)-(if active("DPAD_LEFT") then 1 else 0)
        local dy=(if active("DPAD_DOWN") then 1 else 0)-(if active("DPAD_UP") then 1 else 0)
        if dx~=0 or dy~=0 then
            local len=math.sqrt(dx*dx+dy*dy)
            return dx/len,dy/len
        end
        local len=math.sqrt(x*x+y*y)
        if len<=.30 then return 0,0 end
        local scale=math.min(1,(len-.30)/.70)/len
        return x*scale,y*scale
    end
    -- RY is positive up in VISE. Button-only bridges can use the bumpers.
    function c.mapZoom(dt,stickOnly)
        if zoomGate then return 0 end
        local up,dn=active("RB"),active("LB")
        local dir=0
        if not stickOnly and (up or dn) then
            if up~=dn then dir=if up then 1 else -1 end
        elseif math.abs(ry)>=.58 or ry*zoomDir>.30 then dir=math.sign(ry) end
        if dir==0 then zoomDir=0 return 0 end
        if dir~=zoomDir or edge.RB or edge.LB then
            zoomDir=dir zoomWait=.36
            return dir
        end
        zoomWait-=dt
        if zoomWait<=0 then zoomWait=.16 return dir end
        return 0
    end
    -- The mural uses a radial stick, independent of the step repeater used in lists.
    function c.point()
        local dx=if edge.DPAD_LEFT then -1 elseif edge.DPAD_RIGHT then 1 else 0
        local dy=if edge.DPAD_UP then -1 elseif edge.DPAD_DOWN then 1 else 0
        if dx~=0 or dy~=0 then
            if dx==0 then dx=if active("DPAD_LEFT") then -1 elseif active("DPAD_RIGHT") then 1 else 0 end
            if dy==0 then dy=if active("DPAD_UP") then -1 elseif active("DPAD_DOWN") then 1 else 0 end
            return dx,dy,false
        end
        local length=x*x+y*y
        if length<.12 then neutral=false pointed=nil return 0,0,false end
        if neutral or length<.34 then return 0,0,false end
        local ax,ay=math.abs(x),math.abs(y)
        -- All four diagonal directions reach the nearest corner.
        local ratio=.40
        if pointed then ratio=if math.abs(pointed)==1 or math.abs(pointed)==3 then .47 else .33 end
        if math.min(ax,ay)>ratio*math.max(ax,ay) then dx=math.sign(x) dy=math.sign(y)
        elseif ax>ay then dx=math.sign(x) else dy=math.sign(y) end
        local key=dx*3+dy
        if key==pointed then return 0,0,false end
        pointed=key
        return dx,dy,true
    end
    -- One axis per step, with a lower release threshold so a shaky thumb won't double-step.
    function c.move(dt,repeatX,repeatY)
        local dx,dy,fresh,turned=0,0,false,false
        for i,b in ipairs(directions) do
            if edge[b] then
                fresh=true
                dx=if i==1 then -1 elseif i==2 then 1 else 0
                dy=if i==3 then -1 elseif i==4 then 1 else 0
                break
            end
        end
        if not fresh then
            if down.DPAD_LEFT and not muted.DPAD_LEFT then dx=-1
            elseif down.DPAD_RIGHT and not muted.DPAD_RIGHT then dx=1
            elseif down.DPAD_UP and not muted.DPAD_UP then dy=-1
            elseif down.DPAD_DOWN and not muted.DPAD_DOWN then dy=1
            else
                local ax,ay=math.abs(x),math.abs(y)
                if math.max(ax,ay)>(if held or neutral then .30 else .58) then
                    if ax>ay then dx=math.sign(x) else dy=math.sign(y) end
                    turned=held and ((dx~=0 and math.abs(held)==2) or (dy~=0 and math.abs(held)==1))
                        and math.max(ax,ay)>.58 and math.abs(ax-ay)>.25
                end
            end
        end
        if dx==0 and dy==0 then held=nil neutral=false return 0,0 end
        if neutral and not fresh then return 0,0 end
        neutral=false
        local dir=2*dy+dx
        if fresh or not held or dir==-held or turned then
            held=dir wait=.36
            return dx,dy
        end
        if dir~=held then return 0,0 end
        wait-=dt
        if wait<=0 and ((dx~=0 and repeatX) or (dy~=0 and repeatY)) then
            wait=.115
            return dx,dy
        end
        return 0,0
    end
    return c
end
