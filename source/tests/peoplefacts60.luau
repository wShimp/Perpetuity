-- Draw the packed People wall with the cursor, anatomy and language code
-- used in game. No journal, campaign storage or live actors are required.
local _,World,_,_,Display=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local crew=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local P,L=crew.pointer,crew.modules.locale
local function noop() end
local function measure(s,n)
    n=n or 13
    return utf8.len(s)*n*.48,n
end
local out,portrait,scale,sw,sh
local function record(x,y,s)
    assert(not s:find("[\r\n]"),"multiple answers reached a single text draw")
    local u=(x-sw*.5)/scale+720
    local h=(y-sh*.5)/scale+450
    if u>=936 and h>=136 then
        assert(h<812 and u<1404,"facts escaped the paint")
        if portrait and h<396 then assert(u<1208,"text overwrote the likeness") end
        table.insert(out,{s,h})
    end
    return true
end
local surface={viewport_size=function() return sw,sh end,
    load_font=function(_,size) return size end,measure_text=measure,measure_text_px=measure,
    draw_text=record,draw_text_px=record,draw_rect=noop,draw_line=noop,draw_image=function() return true end,
    push_clip_rect=noop,pop_clip_rect=noop}
local cam=P.canvas()
local v={open=true,wall=true,tab=5,pointer=P.new(false),filter=2,first=1,total=1,selected=1,
    studio={draw=function() return portrait end},likeness={uid=1}}
cam.states[5]={pointer=v.pointer}
P.select(cam,5)
cam.views[5]=v
local shell={open=true,wall=true,tab=5,canvas=cam,wallTime=1,pointer=cam.pointer}
local person={uid=1,name="Mia Kim",owner="S4S",role="Member",where="Street",age="Now",group="San4San",status="Met"}
v.people={person}
local function draw()
    out={}
    Display.draw(surface,shell,.38)
end
local function line(text)
    local y
    for _,item in ipairs(out) do
        if item[1]:find(text,1,true) then
            assert(not y,"duplicated "..text)
            y=item[2]
        end
    end
    return assert(y,"missing "..text)
end
local report=table.freeze({answer="Captain / Jean / East\nRaid / North / 16:00\nVacancy / West / 3 hrs\nRaid / North / 16:00",
    severity=3,caption="Pistol",path="Upper ribs",injury="Broken ribs",region="Torso",part="Upper spine",
    frames={{part="Upper spine"},{part="Upper spine"},{part="Left calf"}}})
for _,size in ipairs({{1280,720},{1920,1080},{3440,1440}}) do
    sw,sh=size[1],size[2]
    scale=math.min(sw/1600,sh/900)
    for _,lang in ipairs({"en","fr","es"}) do
        L.select(lang,World)
        portrait=false
        person.report=report
        v.memory=table.freeze({rival=true,trait="Bold",arc="Loyal to Bold",detail="Hardened",
            latest="Eastgate",first="Eastgate",turn="Turned",read={tag="Wary",cue="Kept a lookout."}})
        draw()
        assert(line(L.text("Hardened"))<line("Kept a lookout."))
        assert(line("Eastgate")<line("Jean"))
        assert(line("Jean")<line("16:00") and line("16:00")<line("3 hrs"))
        line(L.text("Upper ribs")) line(L.text("Broken ribs")) line("x2") line("Turned")
        portrait=true
        draw()
        assert(line("Eastgate")<line("16:00"))
        line(L.text("Upper ribs")) line(L.text("Broken ribs"))
    end
end
L.select("en",World)
portrait=false
person.report=nil
person.owner="Crew" person.group="Your crew" person.role="Foreman"
v.memory={first="Shared a lead at Eastgate",trait="Loyal",trust=3}
draw()
line("3/5") line("Strengthens defenses") line("Eastgate")
person.owner="S4S" person.group="San4San" person.role="Member"
v.memory={trait="Loyal",detail="Ally",read={tag="Ally",cue="Can warn you about a raid."}}
draw()
line("Less likely to give up") line("Can warn you about a raid.")
person.status="Dead"
draw()
for _,item in ipairs(out) do assert(not item[1]:find("warn you") and not item[1]:find("give up")) end
print("PASS People facts, lead, relationship, trust, shot path and three distinct answers across locales and resolutions")
