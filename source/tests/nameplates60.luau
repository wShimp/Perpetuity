-- Verify that the packaged HUD draws each label directly.
local bundle=require("../release/Perpetuity/scripts/InPerpetuity")
local C,display=bundle[2],bundle[5]
local L=require("../release/Perpetuity/scripts/lib/inperpetuity_world").locale
local sw,sh=1280,720
local runs={}
local function measure(text,px) return utf8.len(text)*px*.5,px end
local ui={
    viewport_size=function() return sw,sh end,
    measure_text=measure,
    load_font=function(_,px) return px end,
    draw_text=function(x,y,text,r,g,b,opacity,px)
        assert(r+g+b>0,"Unexpected black text stroke on a character")
        if r+g+b>0 then
            assert(opacity==.8)
            table.insert(runs,{x=x,y=y,text=text,color={r,g,b},width=measure(text,px)})
        end
    end
}
local function color(run,r,g,b)
    assert(run.color[1]==r and run.color[2]==g and run.color[3]==b,run.text)
end
local function show(owner,info,job)
    table.clear(runs)
    display.draw(ui,{opacity=.8,tags={{x=.5,y=.5,owner=owner,name="Cruz",info=info,
        disposition="Hates you",job=job}}})
    assert(runs[1].text=="Cruz" and runs[#runs].text==L.text("Hates you"))
    color(runs[#runs],1,.47,.43)
end
display.useGroups(C.groups)
for _,lang in ipairs({"en","fr","es"}) do
    L.select(lang,C)
    for _,size in ipairs({{1280,720},{1920,1080},{3440,1440}}) do
        sw,sh=size[1],size[2]
        for _,owner in ipairs({"Crew","S4S","M7","Kingfishers","Kolt","Civilian","Animal"}) do
            local base=if C.groups[owner] then C.groups[owner].label.." / Member" else owner
            show(owner,base)
            local initial=runs[2]
            assert(#runs==3)
            show(owner,base.." / Wounded")
            assert(#runs==4 and runs[3].text==L.text("Wounded"))
            color(runs[3],1,.90,.18)
            color(runs[2],table.unpack(initial.color))
            assert(runs[2].text..runs[3].text==L.text(base.." / Wounded"))
            assert(runs[2].y==runs[3].y and math.abs(runs[2].x+runs[2].width-runs[3].x)<=1)
            assert(runs[3].x+runs[3].width<runs[4].x)
            show(owner,base.." / Incapacitated")
            assert(#runs==3)
            color(runs[2],table.unpack(initial.color))
        end
        show("S4S","San4San / Captain / Wounded",true)
        color(runs[1],1,.77,.35) color(runs[2],1,.77,.35) color(runs[3],1,.90,.18)
        show("S4S","Wounded / Member")
        assert(#runs==3)
        color(runs[2],1,.46,.73)
    end
end
print("PASS Wounded in yellow / affiliation, target and attitude colors / three languages and sizes")
