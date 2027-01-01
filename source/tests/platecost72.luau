-- HUD width reuse must follow live text, resolution, name size, font
-- availability and the rendering host. No real VISE or game required.
local package=require("../release/Perpetuity/scripts/InPerpetuity")
local C,D=package[2],package[5]
D.useGroups(C.groups)
local sw,sh=1920,1080
local factor,calls=1,0
local drawn={}
local function width(s,f) return utf8.len(s)*(f or 13)*.45*factor end
local function measure(s,f)
    if s~="M" then calls+=1 end
    return width(s,f),f
end
local ui={
    viewport_size=function() return sw,sh end,
    load_font=function(_,px) return px end,
    measure_text=measure,
    draw_text=function(x,y,s,r,g,b,a,f)
        drawn[s]=x+width(s,f)/2
    end,
    draw_line=function() end
}
local v={opacity=.9,tags={},nameSize=100}
for i=1,12 do
    v.tags[i]={x=.14+((i-1)%4)*.24,y=.22+math.floor((i-1)/4)*.28,name="Rival "..i,
        owner="M7",info="M7 / Member / Wounded",disposition="Hostile"}
end
local function frame()
    calls=0
    table.clear(drawn)
    D.draw(ui,v)
    for _,t in ipairs(v.tags) do
        assert(drawn[t.name] and math.abs(drawn[t.name]-sw*t.x)<1,t.name)
    end
    return calls
end
local first=frame()
factor=.95 -- a custom face finishes loading in the next dispatch
local second=frame()
local total=0
for i=1,60 do total+=frame() end
assert(total==0,"stable metrics should not be remeasured")
print("HUD nameplate measurements (excludes font ready probes)",first,second,total)
local t=v.tags[1]
t.name="Pat"
assert(frame()>0 and drawn.Pat)
v.nameSize=115
factor=.89 assert(frame()>0)
assert(frame()>0)
sw,sh=1921,1080
factor=.85 assert(frame()>0)
assert(frame()>0)
ui.measure_text=function(s,f) return measure(s,f) end
factor=.98 assert(frame()>0)
assert(frame()>0)
print("PASS HUD metrics follow font load, text, size, viewport and API changes")

-- A constantly changing label must not flush all unrelated values at once.
frame()
frame()
local peak,total=0,0
for i=1,1800 do
    t.name="Passerby "..i
    local n=frame()
    total+=n
    peak=math.max(peak,n)
end
print("HUD width calls across 1800 new names / total and worst frame",total,peak)
assert(peak<=4, "rebuilding a full page of unrelated names")
-- A new host after several full turns must not inherit the old widths.
ui.measure_text=function(s,f) return measure(s,f) end
factor=.93
assert(frame()>0 and frame()>0 and frame()==0)
