-- Local flight history. The event payload is always one small integer.
-- Never put player text, paths, handles, save identifiers or positions on the bus.
local Diagnostics={}
local panes={[1]=11,[3]=12,[4]=13,[5]=14,[6]=15,[7]=16}
local modules={InPerpetuity=1}
for i,key in ipairs({"content","crew","extended","gameplay","handwriting","letters","people","stories","words","world"}) do
    modules["inperpetuity_"..key]=i+1
end
local function trace(log,reason,emit)
    -- Some Luau hosts strip debug information. Keep a source location
    -- from a standard error if possible. No raw trace strings in the export.
    local count=0
    local last
    local function frames(text)
        if type(text)~="string" then return end
        for source,line in text:sub(1,3072):gmatch("([%w_]+%.luau):(%d+)") do
            local id=modules[source:sub(1,-6)]
            if id and #line<=5 and tonumber(line)>0 and line:sub(1,1)~="0" then
                local label=source..":"..line
                if label~=last then
                    if count==0 and emit then
                        pcall(emit,"inperpetuity.diagnostics",{code=1000000+id*100000+tonumber(line)})
                    end
                    log("Trace "..label)
                    last=label
                    count+=1
                    if count>=6 then return end
                end
            end
        end
    end
    frames(reason)
    if count<6 and debug and type(debug.traceback)=="function" then frames(debug.traceback("",4)) end
end
function Diagnostics.open(bus,log)
    local d={}
    local emit=bus and bus.emit
    local now,nextBeat,nextScan=0,45000,0
    local last={}
    function d.note(code)
        if not emit or type(code)~="number" or code<1 or code>28 or code%1~=0 then return end
        -- Bound repeated native warnings, long frames and retry storms.
        if code==8 or code==9 or code==5 or code==24 or code==27 then
            if last[code] and now-last[code]<15000 and now>=last[code] then return end
            last[code]=now
        end
        return pcall(emit,"inperpetuity.diagnostics",{code=code})
    end
    local function handler(code)
        return function(reason)
            local recorded=d.note(code)
            pcall(trace,log,reason,recorded and emit)
            return reason
        end
    end
    d.gameFault=handler(4)
    d.drawFault=handler(5)
    local screen=10
    local job,raid,escort
    function d.observe(rt,ui,w,t)
        if not emit or type(t)~="number" then return end
        if t<now then nextScan=0 nextBeat=t+45000 end
        now=t
        if now<nextScan then return end
        nextScan=now+200
        if now>=nextBeat then
            if rt.ready then d.note(28) end
            nextBeat=now+45000
        end
        local area=if not ui.open then 10 elseif ui.tabs then 17 else panes[ui.tab] or 17
        if area~=screen then screen=area d.note(area) end
        -- Compare scalar states. Holding a character or campaign would
        -- otherwise keep its entire object graph alive across a slot switch.
        local current=w and w.job and w.job.active==true
        local battle=rt.scene and rt.scene.battle~=nil and rt.scene.battle~=false
        local count=if rt.guards then #rt.guards else 0
        if current and not job then d.note(21) end
        if battle and not raid then d.note(20) end
        if count>0 and count~=escort then d.note(22) end
        job,raid,escort=current,battle,count
    end
    return d
end
return Diagnostics
