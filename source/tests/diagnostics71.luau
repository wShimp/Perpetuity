-- Faults must never expose local paths, campaign text or arbitrary error data.
local module=require("../release/Perpetuity/scripts/lib/inperpetuity_extended").diagnostics
local history,stack={},{}
local function note(event,data)
    assert(event=="inperpetuity.diagnostics")
    assert(type(data.code)=="number" and next(data)=="code" and not next(data,"code"))
    table.insert(history,data.code)
end
local diag=module.open({emit=note},function(frame) table.insert(stack,frame) end)
local rt,ui,w={ready=true},{open=false},{}
diag.note(1)
diag.note(0)
diag.note(29)
diag.note(2.1)
diag.note("private")
assert(#history==1)
for frame=1,5460 do diag.observe(rt,ui,w,frame*1000/60) end
assert(#history==3 and history[2]==28 and history[3]==28,"heartbeat too frequent")
ui.open=true
ui.tabs=true
diag.observe(rt,ui,w,91500)
assert(history[#history]==17)
ui.tabs=false
for i,tab in ipairs({1,3,4,5,6,7}) do
    ui.tab=tab
    diag.observe(rt,ui,w,91500+250*i)
    assert(history[#history]==10+i)
end
ui.open=false
rt.scene={battle="PTT"}
rt.guards={{h="private"}}
w.job={active=true,name="private"}
diag.observe(rt,ui,w,93500)
local n=#history
assert(history[n-3]==10 and history[n-2]==21 and history[n-1]==20 and history[n]==22)
for i=1,50 do diag.observe(rt,ui,w,93500+i*220) end
assert(#history==n,"repeated state emitted events")
for _=1,500 do diag.note(8) diag.note(9) end
assert(#history==n+2,"warning burst flooded recorder")
diag.observe(rt,ui,w,145000)
diag.note(8)
assert(history[#history]==8)
local secret="C:\\Users\\Canary\\Documents\\lib\\inperpetuity_people.luau:120: private contents"
local ok,why=xpcall(function() error(secret,0) end,diag.gameFault)
assert(not ok and why==secret,"changed error semantics")
assert(history[#history-1]==4 and history[#history]==1800120)
assert(stack[1]=="Trace inperpetuity_people.luau:120" and #stack<=6)
for _,s in ipairs(stack) do assert(not s:find("Canary") and not s:find("private")) end
for _,suffix in ipairs({"unknown.luau:1","InPerpetuity.luau:00009","inperpetuity_world.luau:100000","InPerpetuity.luau:0"}) do
    local count=#history
    assert(diag.gameFault(suffix)==suffix)
    assert(#history==count+1 and history[#history]==4)
end
local old=#history
diag.drawFault("InPerpetuity.luau:12: private")
diag.drawFault("InPerpetuity.luau:13: private")
assert(#history==old+2 and history[old+1]==5 and history[old+2]==1100012)
for _,bus in ipairs({false,{}, {emit=function() error("transport offline") end}}) do
    local disabled=module.open(bus,function() error("logging unavailable") end)
    disabled.note(4)
    disabled.observe(rt,ui,w,100000)
    assert(disabled.drawFault(secret)==secret and disabled.gameFault(secret)==secret)
end
print("PASS fault isolation, bounded warnings, menu and gameplay codes, heartbeat and sanitized source positions")
