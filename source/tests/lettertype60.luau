-- Run after build.cjs --release. Capture what the packaged renderer actually
-- sends to VISE, including font quantization, localization and clipping.
local _,_,_,_,Display,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local world=require("../release/Perpetuity/scripts/lib/inperpetuity_world")
local Pointer=require("../release/Perpetuity/scripts/lib/inperpetuity_crew").pointer
local hunts=require("../release/Perpetuity/scripts/lib/inperpetuity_content").hunts
local locale,P=world.locale,world.paperWall
local function noop() end
-- Rounded hundredths of an em for printable ASCII in the bundled Patrick
-- Hand. Use one width per Unicode character, never one per UTF-8 byte.
local advances={
    23,25,30,46,51,64,53,16,33,36,40,48,20,40,21,42,45,36,47,45,38,42,40,50,43,37,23,23,40,57,40,37,
    55,49,51,55,48,44,38,48,47,24,37,52,37,60,53,56,48,66,45,46,47,55,56,62,60,44,51,30,42,30,37,57,
    22,39,41,39,39,40,36,45,42,22,24,42,27,68,45,40,43,46,39,39,34,40,40,46,45,42,43,34,18,33,53}
local function width(s,f)
    local n=0
    for _,c in utf8.codes(s) do n+=advances[c-31] or 42 end
    return n*f.size/100,f.size
end
local rows,scale,context
local surface={
    viewport_size=function() return 1600*scale,900*scale end,
    load_font=function(path,size) return {path=path,size=size} end,
    measure_text=width,draw_rect=noop,draw_line=noop,push_clip_rect=noop,pop_clip_rect=noop,
    draw_image=function() return true end,
    draw_text=function(x,y,s,r,g,b,a,font)
        if not font.path:find("PatrickHand",1,true) then return end
        assert(r<.1 and g<.1 and b<.1,context.." light ink")
        local left=x/scale-80
        local right=left+width(s,font)/scale
        assert(left>=330 and right<=1400 and y/scale>=40 and (y+font.size)/scale<=765,context.." off paper: "..s)
        table.insert(rows,{s=s,x=left,y=y/scale,h=font.size/scale})
    end}
local function clean(s) return (s:gsub("%s+"," "):match("^%s*(.-)%s*$")) end
local function check(chapter,mode)
    local ui={tab=1,choice=0,mail=1,pointer=Pointer.new(false)}
    local seed={rng=12345,t=1,dogSent=1,rep=12,serial=50}
    local v={open=true,wall=true,tab=1,inbox={},total=1,pointer=ui.pointer,wallTime=1,scroll={},
        row={num=tostring(chapter)},opening=Mail.read(2*chapter-1),
        enclosure=hunts.brief(hunts.make(seed,chapter).hunt,chapter)}
    if mode=="receipt" then
        v.closing=Mail.read(2*chapter)
        v.amount=1500 v.count=2 v.assessment=Mail.assessment(chapter,2)
        v.nextJob="Next offer"
    else
        v.contract={base="$1000",extras={"+$250  Stay unseen","+$250  Harm nobody else until exit"},tier=1}
        if mode=="active" then
            v.primary="GPS area" v.retrySpawn=true v.secondary="Abandon"
            v.jobHint="Use Focus, binoculars, a DSLR or a rifle scope."
        else
            v.primary="Accept" v.secondary="Decline"
            v.jobHint="No deadline. Decline to defer for two game hours."
        end
    end
    context=locale.code.." "..chapter.." "..mode.." at "..(scale*900).."p"
    rows={}
    P.view(v,ui,{}, {})
    Display.draw(surface,v,.38)
    local text={}
    local previous
    for _,r in ipairs(rows) do
        table.insert(text,r.s)
        if previous and r.y~=previous.y then
            assert(r.y-previous.y>=previous.h-1,context.." overlap: "..previous.s.." / "..r.s)
        end
        previous=r
    end
    -- Wrapped lines need clear leading. Paragraph starts must stand farther
    -- apart even in a dense closing letter or at the smaller viewport.
    for i,line in ipairs(v.scroll.layout.rows) do
        local prev=rows[i-1]
        local row=rows[i]
        assert(row.s==line[1],context.." text clipped by the display")
        if prev then
            local factor=if line[4]>=1 then 1.5 else 1.05
            assert(row.y-prev.y>=factor*prev.h,context.." crowded rows at "..i)
        end
    end
    local printed=clean(table.concat(text," "))
    local function letter(body)
        local translated={}
        for i=1,4 do translated[i]=locale.text(body[i]) end
        assert(printed:find(clean(table.concat(translated," ")),1,true),context.." missing authored text")
        local sign=translated[4]:match("^(.*,) John Dog$")
        if sign then
            local pos=table.find(text,sign)
            assert(pos and rows[pos+1].s=="John Dog",context.." joined signature")
            assert(rows[pos].x==rows[pos+1].x and rows[pos].x==rows[1].x,context.." indented signature")
            assert(rows[pos+1].y>rows[pos].y and rows[pos+1].y-rows[pos].y<rows[pos].y-rows[pos-1].y,
                context.." detached signature")
        elseif body.outgoing then
            for line in translated[4]:gmatch("[^\n]+") do
                local pos=assert(table.find(text,line),context.." missing echo line")
                assert(rows[pos].x>rows[1].x,context.." outgoing echo must stay right aligned")
            end
        end
    end
    letter(v.opening)
    assert(printed:find(clean(locale.text(v.enclosure)),1,true),context.." clipped enclosure")
    if v.closing then letter(v.closing) end
    local final=rows[#rows-3]
    for i,name in ipairs({"Accept","Decline","Complete"}) do
        local r=rows[#rows-3+i]
        assert(r.s==locale.text(name) and r.y==rows[#rows].y,context.." missing field "..name)
        assert(r.y-final.y-final.h>=10,context.." no clearance for replies")
        if mode=="offer" and i<3 then
            local found=false
            for _,hit in ipairs(v.pointer.hits) do
                if hit.id=="paper:action"..(i-1) then found=r.y>=hit.y-hit.h and r.y+r.h<=hit.y+hit.h end
            end
            assert(found,context.." clipped reply")
        end
    end
end
for _,lang in ipairs({"en","fr","es"}) do
    locale.select(lang)
    for _,k in ipairs({.8,1.2}) do
        scale=k
        for i=1,50 do
            for _,mode in ipairs({"offer","active","receipt"}) do check(i,mode) end
        end
    end
end
locale.select("en")
print("PASS 900 letter layouts, English/French/Spanish, 720p/1080p, authored copy, signatures and replies")
