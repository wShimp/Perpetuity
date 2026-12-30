-- Drive the packaged Options editor and capture the actual nameplate runs.
local Systems,C,cfg,_,display=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local lib=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local options=require("../release/Perpetuity/scripts/lib/inperpetuity_people").options
local wall,pointer=lib.wallOptions,lib.pointer
local S=Systems(C,cfg)
local w=S.new(23)
local function noop() end
local p=pointer.new(false)
local saved,errors,language,reset=0,false,nil,0
local rt={notices={}}
local map={resetSites=function() reset+=1 end}
local function save() saved+=1 return not errors end
local pad={keyName="F3",bind=function() return "F3" end,arm=function() return {} end}
local u={tab=7,category=2,option=3,pointer=p,progress={row=function() return {"Campaign saving","Per save",""} end},
    localize=function(s) language=s end,updates={state="Not checked"},radio={rows=function(rows)
        table.insert(rows,{"Quiet street reports","Off",""})
        table.insert(rows,{"Poses and gunshot paths","On",""})
    end}}
options.load(w,pad,C)
display.useGroups(C.groups)
local texts={}
local surface={
    viewport_size=function() return 1920,1080 end,load_font=function(_,n) return n end,
    measure_text=function(s,f) return utf8.len(s)*f*.46,f end,
    draw_rect=noop,draw_line=noop,draw_image=function() return true end,
    draw_text=function(x,y,s,r,g,b,a,f)
        texts[s]={x=x,y=y,r=r,g=g,b=b,alpha=a,size=f}
    end}
local function render()
    local o=u.setting or w.options
    local v={open=true,wall=true,tab=7,pointer=p,opacity=o.opacity/100,nameSize=o.nameSize,nameHeight=o.nameHeight}
    options.view(v,w,S,cfg,u,"SARC0015",{},pad,C)
    wall.view(u,v)
    table.clear(texts)
    display.draw(surface,v,0)
    assert(not texts.Apply and not texts["<"] and not texts[">"])
    return v
end
local function act() options.apply(u,w,S,cfg,map,save,pad,rt) end
local function step(id,dx,dy)
    p.free=id~=nil or p.slider~=nil p.hover=id
    local x,y,accept=wall.input(u,dx or 0,dy or 0,id~=nil or dx==nil and dy==nil)
    options.input(u,y,x,accept,pad,C,act)
    return render()
end
local v=render()
assert(v.choices and texts["Maya Cruz"] and texts["Civilian / Met"] and texts["Likes you"])
step("value:3:1")
assert(w.options.names==1 and texts["Floating names are off"] and not texts["Maya Cruz"])
step("value:3:2")
step("opt:4")
step("value:4:2")
assert(w.options.who==2 and texts["Noel Pierre"] and texts["Hates you"])
assert(texts["San4San / Captain"].r==1 and texts["San4San / Captain"].g==.46)
step("value:4:4")
assert(texts["Noel Pierre"].g==.77 and texts["Target / Under escort"])
-- The preview uses the same fonts, colors and opacity as gameplay.
step("opt:5")
p.x,p.slider,p.grip=830,5,true
local before=saved
step(nil,0,0)
assert(texts["Noel Pierre"].alpha==.2 and texts.Preview.alpha==1 and saved==before and w.options.opacity==100)
p.x=1080
step(nil,0,0)
assert(texts["Noel Pierre"].alpha==.6 and saved==before)
p.grip=false
step(nil,0,0)
p.slider=nil
assert(saved==before+1 and w.options.opacity==60)
step("opt:6")
p.x=1330 step("range:6")
assert(w.options.nameRange==60)
step("opt:7")
p.x=830 step("range:7")
local small=texts["Noel Pierre"].size
p.x=1330 step("range:7")
assert(texts["Noel Pierre"].size>small and w.options.nameSize==130)
step("opt:8")
p.x=830 step("range:8")
local low=texts["Noel Pierre"].y
p.x=1330 step("range:8")
assert(texts["Noel Pierre"].y<low-70 and w.options.nameHeight==60)
local sample=texts["Noel Pierre"]
display.draw(surface,{opacity=.6,nameSize=130,nameHeight=60,tags={{x=.5,y=.5,owner="S4S",name="Noel Pierre",
    info="Under escort",job=true,disposition="Hates you"}}})
assert(texts["Noel Pierre"].size==sample.size and texts["Noel Pierre"].alpha==sample.alpha)
-- A failed write must not leave a staged toggle, nameplate or language in play.
errors=true
p.x=830
assert(step("range:8").optionError and w.options.nameHeight==60 and not u.setting)
assert(step("opt:2").optionError and w.options.sites and reset==0)
assert(step("opt:13").optionError and not w.options.diagnostics)
step("cat:4")
step("opt:18")
assert(step("value:18:2").optionError and not language and w.options.language=="en")
errors=false
step("value:18:3")
assert(language=="es" and w.options.language=="es")
step("opt:16")
assert(u.binding)
step("opt:18")
assert(not u.binding and u.option==18 and u.setting)
step(nil,1,0)
assert(u.setting.language=="en" and w.options.language=="es")
step("cat:2")
assert(not u.setting and w.options.language=="es")
step("opt:8")
step(nil,-1,0)
assert(w.options.nameHeight==50 and u.setting)
step(nil,0,-1)
assert(u.option==7 and not u.setting)
-- Use the same held LMB, relative movement and release delivered by VISE.
-- The camera must not pan while a range has captured the pointer.
do
    local canvas=pointer.canvas()
    canvas.z=1 canvas.goal=1
    canvas.states[7]=u pointer.select(canvas,7)
    canvas.x,canvas.y=pointer.regions[7].x,pointer.regions[7].y
    canvas.pointer.x,canvas.pointer.y=pointer.screen(canvas,7,830,697)
    local listeners,held={},false
    local input={is_down=function(k) return held and k=="LMB" end,just_pressed=function() return false end}
    local reader=pointer.open({events={on=function(n,f) listeners[n]=f end,emit=noop},input=input})
    local device={pointer=function() return 0,0 end,zoomAxis=function() return 0 end}
    local owner={canvas=canvas,pointer=canvas.pointer}
    local function update(dx)
        if dx then listeners["inperpetuity.wall.pointer"]({w=1600,h=900,x=800,y=450,dx=dx,dy=0,wheel=0}) end
        reader.sample(owner,device,.03,noop)
        local id=pointer.navigate(canvas,.03,0,0)
        assert(id==7 and canvas.x==pointer.regions[7].x)
        local a,b,go=wall.input(u,0,0,p.click)
        options.input(u,b,a,go,pad,C,act)
        render()
    end
    update()
    held=true update()
    local count=saved
    assert(u.setting.nameSize==70 and canvas.slider==7)
    update(100) update(90) update(55)
    assert(u.setting.nameSize==100 and w.options.nameSize==130 and saved==count)
    held=false update()
    assert(not canvas.slider and not u.setting and w.options.nameSize==100 and saved==count+1)
    update()
    assert(saved==count+1)
end
print("PASS named choices, label preview, range drag and keyboard, immediate toggles, cancel and save rollback")
