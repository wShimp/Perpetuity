-- The interface preference belongs to this runner. Never put a menu state,
-- or the choice of renderer, in a Story slot or a shared campaign.
local Mode={}
local key="PerpetuityInterface1"
function Mode.new(db)
    local m={}
    function m.read()
        if m.loaded then return m.classic end
        local ok,data=pcall(db.get,key)
        m.loaded=true
        m.classic=ok and type(data)=="table" and data.layout=="classic"
        return m.classic
    end
    function m.swap()
        local classic=not m.read()
        m.switched=true
        local ok,saved=pcall(db.set,key,{layout=if classic then "classic" else "experimental"})
        m.classic=classic
        m.problem=if ok and saved==true then nil else "Layout changed for this session only."
    end
    function m.recover()
        -- Escape a failing renderer without rewriting the preferred layout.
        if not m.classic and not m.switched then return end
        m.classic=not m.read()
        m.switched=false
        m.problem="Menu draw failed. Using the other layout this session."
    end
    function m.shortcut(input,pad,ui)
        local code=if pad.key==9 then "F2" else 9
        local keyTap=input.just_pressed(code)
        local held=keyTap or input.is_down(code)
        local lb,rb=pad.pressed("LB"),pad.pressed("RB")
        local together=(lb or pad.down("LB")) and (rb or pad.down("RB"))
        local hit=(lb or rb) and together and not m.chord
        local tapped=keyTap and not m.key
        m.key,m.chord=held,together
        if ui.binding or ui.naming or (ui.crewWall and ui.crewWall.capture) then return false end
        if tapped and (input.is_down(17) or input.is_down(18)) then return false end
        if tapped or hit then
            ui.gamepad=not tapped
            return true
        end
        return false
    end
    function m.decorate(v,ui,pad)
        v.switchKey=if ui.gamepad then (pad.labels().tabs:gsub("%s*/%s*","+")) elseif pad.key==9 then "F2" else "Tab"
        v.switchError=m.problem
        v.classic=ui.classic
        if ui.binding or ui.naming or (ui.crewWall and ui.crewWall.capture) then v.switchKey=nil end
        return v
    end
    return m
end
return Mode
