-- Run after build.cjs --release. Click the packaged controls at actual
-- rendered positions, at a fixed size with no outer zoom.
local _,_,_,_,Display,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local crew=require("../release/Perpetuity/scripts/lib/inperpetuity_crew")
local P,Paper,O=crew.pointer,crew.modules.paperWall,crew.wallOptions
local function noop() end
local function near(a,b) return math.abs(a-b)<.0001 end
local sw,sh,base,c,clipping,ink,preview
local nativeAccept
local function measure(s,f)
    -- Matching Patrick Hand advance for the native-font test. The second
    -- render omits font loading entirely to exercise the atlas instead.
    if s=="Accept" then return 2.43333*f,f end
    return utf8.len(s)*f*.46,f
end
local surface={
    viewport_size=function() return sw,sh end,load_font=function(_,px) return px end,
    measure_text=measure,measure_text_px=measure,draw_rect=noop,draw_line=noop,
    draw_text=function(x,y,text,r,g,b,a,font)
        if text=="Maya Cruz" then preview=font end
        if text=="Accept" then nativeAccept=true end
    end,
    draw_text_px=function(x,y,text,px)
        if text=="Maya Cruz" then preview=px end
        return true
    end,
    push_clip_rect=function(x,y,w,h) table.insert(clipping,{x=x,y=y,w=w,h=h}) end,
    pop_clip_rect=function() assert(table.remove(clipping)) end,
    draw_image=function(path,x,y,w,h)
        if path~="InPerpetuityWalls/lettering.png" then return true end
        local box=assert(clipping[#clipping])
        local cell=w/32
        assert(near(h,28*cell) and box.w>0 and box.h>0 and box.x>=0 and box.y>=0)
        assert(box.x+box.w<=sw+.001 and box.y+box.h<=sh+.001)
        if near(box.w,cell) and near(box.h,cell) then
            local col,row=(box.x-x)/cell,(box.y-y)/cell
            assert(near(col,math.round(col)) and near(row,math.round(row)))
            col,row=math.round(col),math.round(row)
            assert(col>=0 and col<32 and row>=0 and row<28)
            local style=2+math.floor(row/7)
            if style==4 or style==5 then
                local i=row%7*32+col
                local glyph=if i<95 then string.char(32+i) else "?"
                local px=800+(box.x+cell*8/64-sw/2)/base
                local py=450+(box.y+cell*10/64-sh/2)/base
                local u,v=P.localPoint(c,1,px,py)
                table.insert(ink,{style=style,glyph=glyph,x=u,y=v,em=cell*40/64/base/c.z})
            end
        end
        return true
    end}
local function aim(id,x,y)
    local p=c.pointer
    p.x,p.y=P.screen(c,id,x,y)
    assert(p.x>33 and p.x<1567 and p.y>33 and p.y<867)
    local a,b,z=c.x,c.y,c.z
    assert(P.navigate(c,.016,0,0,crew.yard.move)==id and c.active)
    assert(c.x==a and c.y==b and c.z==z and c.goal==z,"unexpected camera jump")
    local q=c.states[id].pointer
    assert(near(q.x,x) and near(q.y,y))
    return q
end
local function center(id,dx,dy)
    local v=c.views[id]
    P.select(c,id)
    c.views[id]=v
    aim(id,720+dx,450+dy)
end
local function draw(id)
    clipping,ink,preview={},{},nil
    Display.draw(surface,{open=true,wall=true,canvas=c,pointer=c.pointer,wallTime=2,tab=id},.4)
    assert(#clipping==0,"unclosed glyph or region clip")
end
local function click(id,key,x,y)
    c.pointer.click=true
    local q=aim(id,x,y)
    assert(q.click and q.hover==key,"wrong target at "..c.z..": "..tostring(q.hover))
    c.pointer.click=nil
end
local function check(z)
    c=P.canvas()
    c.z,c.goal=z,z
    for id in pairs(P.regions) do c.states[id]={tab=id,pointer=P.new(false)} end
    for id in pairs(P.regions) do center(id,0,0) end
    local ui=c.states[1]
    ui.choice,ui.mail=0,1
    local v={open=true,wall=true,tab=1,inbox={},total=1,pointer=ui.pointer,wallTime=2,
        row={num="01"},opening=Mail.read(1),primary="Accept",secondary="Decline",
        contract={name="Test",site="Garage",group="Test",base="$1000",extras={"+$250  Stay unseen"},tier=1}}
    local world,rt={},{view=v}
    Paper.view(v,ui,world,rt)
    c.views[1]=v
    center(1,0,105)
    nativeAccept=false
    draw(1)
    assert(nativeAccept,"common letter sizes must draw whole lines with compatible native fonts")
    local load=surface.load_font
    surface.load_font=nil
    draw(1)
    surface.load_font=load
    -- Recover the visible word from atlas cells. Its lettering and hit
    -- area must stay aligned even when the top of the page is offscreen.
    local word,bold="",false
    for _,g in ipairs(ink) do
        if g.style==5 then bold=true end
        if g.style==4 and near(g.y,702) and g.x>=401 and g.x<607 then
            assert(near(g.em,28))
            if word=="" then assert(near(g.x,402)) end
            word..=g.glyph
        end
    end
    assert(bold,"mission details missing from bold atlas")
    assert(word=="Accept","misplaced reply at "..z..": "..word)
    for i=0,1 do
        click(1,"paper:action"..i,443+i*313,716)
        local _,_,accept=Paper.input(ui,world,rt,0,0,false)
        assert(accept and ui.choice==i)
    end
    local settings={}
    for i=1,23 do settings[i]={"Setting "..i,"Off","Help"} end
    settings[3][2],settings[4][2],settings[5][2]="Constant","Everyone nearby","80%"
    local a=c.states[7]
    a.category,a.option=2,5
    local view={open=true,wall=true,tab=7,pointer=a.pointer,settings=settings,selected=5,
        opacity=.8,nameSize=90,nameHeight=0,range={20,30,40,50,60,70,80,90,100},index=7}
    O.view(a,view)
    c.views[7]=view
    center(7,360,180)
    draw(7)
    assert(preview and preview>0,"missing display preview at "..z)
    for _,f in ipairs({0,.5,1}) do
        click(7,"range:5",830+500*f,697)
        O.input(a,0,0,true)
        assert(a.direct and near(a.direct.fraction,f))
    end
    -- A slider press takes precedence over a simultaneous wheel tick.
    local p=c.pointer
    p.x,p.y=P.screen(c,7,1080,697)
    p.start,p.grip,p.zoom=true,true,1
    assert(P.navigate(c,.016,0,0,crew.yard.move)==7 and c.z==z and c.goal==z)
    O.input(a,0,0,false)
    assert(a.direct.drag and near(a.direct.fraction,.5))
    p.start,p.grip,p.click=false,false,true
    assert(P.navigate(c,.016,0,0,crew.yard.move)==7)
    O.input(a,0,0,true)
    assert(not c.slider and not a.direct.drag and near(a.direct.fraction,.5))
    -- No slider or wheel event can change the surrounding screen.
    p.click,p.zoom=false,-1
    assert(P.navigate(c,.016,0,0,crew.yard.move)==7 and c.z==1 and c.goal==1)
    assert(a.pointer.hover=="range:5" and not a.pointer.click)
    if z>.2 then assert(near(a.pointer.x,1080)) end
    return preview/z
end
for _,size in ipairs({{1280,720},{1920,1080},{3440,1440}}) do
    sw,sh=size[1],size[2]
    base=math.min(sw/1600,sh/900)
    check(1)
end
print("All six regions, reply lettering and controls, display preview and range at fixed scale on three viewports")
