-- Patrick Hand ink is typeset once per sheet. VISE can only stream RGBA
-- buffers, so reuse one short strip and keep the finished pair on the GPU.
local shapes=if type(vise)=="table" then require("inperpetuity_handwriting") else cliModule("./lib/inperpetuity_handwriting")
local W,H=976,172
local pattern="[%z\1-\127\194-\244][\128-\191]*"
local palette={}
for k=0,47 do palette[string.char(33+k)]=string.char(9,8,6,math.round(k*255/47)) end
for k=1,46 do palette[string.char(80+k)]=string.rep("\0",4*k) end
local decoded={}
local function mask(style,set,c)
    local sheet=decoded[style]
    if not sheet then sheet={} decoded[style]=sheet end
    local m=sheet[c]
    if not m then
        local s=set[c]
        if not s then return end
        local a,w=s:byte(1,2)
        local pixels=s:sub(3):gsub(".",palette)
        -- The baked font has generous ascender and descender space. Keep
        -- the pen advance, but don't store or copy empty scanlines for each
        -- occurrence of each glyph. The strip is cleared before composition.
        local pitch=(w-33)*4
        local first=pixels:find("[^%z]")
        local top=if first then math.floor((first-1)/pitch) else 0
        local bottom=if first then #pixels/pitch-math.floor((pixels:reverse():find("[^%z]")-1)/pitch) else 0
        m={buffer.fromstring(pixels:sub(top*pitch+1,bottom*pitch)),(a-33)*(style%1000)/60,w-33,bottom-top,top}
        sheet[c]=m
    end
    return m
end
local function compose(pixels,t,base)
    buffer.fill(pixels,0,0)
    for _,r in ipairs(t.rows) do
        local f=r.font
        local style=f.style*1000+f.size
        local y=math.round(r.y-f.size*.09)+4-base
        if y>=H or y+math.ceil(f.size*1.4)<=0 then continue end
        local set=shapes[style]
        if not set then return false end
        local x=8+(W-16-t.cap)*.5
        if r[3] then
            local n=0
            for c in r[1]:gmatch(pattern) do
                local m=mask(style,set,c)
                if not m then return false end
                n+=m[2]
            end
            x+=(t.cap-n)*r[3]
        end
        for c in r[1]:gmatch(pattern) do
            local m=mask(style,set,c)
            if not m then return false end
            local start=math.round(x)
            x+=m[2]
            if c==" " then continue end
            if start<0 or start+m[3]>W then return false end
            local pitch=m[3]*4
            local size=math.min(m[3],math.round(x)-start)*4
            local gy=y+m[5]
            local dest=(start+gy*W)*4
            for j=math.max(0,-gy),math.min(m[4],H-gy)-1 do
                buffer.copy(pixels,dest+j*W*4,m[1],j*pitch,size)
            end
        end
    end
    return true
end
-- The completed letter's two broken rings were 69 line submissions per
-- frame. Rasterize their original radii, gaps and opacity at 2x once. One
-- quadrant supplies the other three. Never touch the two letter textures.
local function imprint()
    local pixels=buffer.create(120*120*4)
    local function paint(x,y,j,r,coverage)
        if j==9 or (j==23 and r==27) then return end
        local a=math.round(255*coverage*(.65+.09*(j%4)))
        buffer.writeu32(pixels,(y*120+x)*4,0x091bc7+16777216*a)
    end
    for _,r in ipairs({22,27}) do
        local thick=if r==27 then 3 else 1.5
        local inside,outside=2*r-thick-.5,2*r+thick+.5
        for y=0,math.floor(outside-.5) do
            local v=y+.5
            local lo=math.floor(math.sqrt(math.max(0,inside^2-v^2)))
            local hi=math.floor(math.sqrt(outside^2-v^2))
            for x=lo,hi do
                local u=x+.5
                local coverage=math.clamp(thick+.5-math.abs(math.sqrt(u*u+v*v)-2*r),0,1)
                local j=1+math.floor(math.atan2(v,u)*18/math.pi)
                paint(60+x,60+y,j,r,coverage)
                paint(59-x,60+y,19-j,r,coverage)
                paint(59-x,59-y,18+j,r,coverage)
                paint(60+x,59-y,37-j,r,coverage)
            end
        end
    end
    return pixels
end
local Ink={}
function Ink.bind(ui,front)
    if not (ui.canvas_create and ui.canvas_update and ui.canvas_draw and ui.canvas_destroy) then return end
    local slots={{},{}}
    local pending,pixels,failed,covered
    local stamp,wanted,ready
    local function dropStamp()
        if stamp then pcall(ui.canvas_destroy,stamp) end
        stamp,wanted,ready=nil,nil,false
    end
    local function prepareStamp()
        local handle=ui.canvas_create(120,120)
        if type(handle)~="number" or handle<=0 then return false end
        stamp=handle
        return ui.canvas_update(stamp,imprint())
    end
    local function seal(x,y,scale)
        if ready==nil then wanted=true end
        if not ready then return false end
        local ok,shown=pcall(ui.canvas_draw,stamp,x-30*scale,y-30*scale,60*scale,60*scale)
        ready=ok and shown==true
        return ready
    end
    local function release()
        for _,item in ipairs(slots) do
            for _,id in ipairs(item) do pcall(ui.canvas_destroy,id) end
            table.clear(item)
        end
        dropStamp()
        ready=nil
        pixels=nil pending=nil covered=nil
    end
    local function prepare()
        local item=pending
        local k=item.ready+1
        pixels=pixels or buffer.create(W*H*4)
        if not compose(pixels,item.layout,(k-1)*H) then
            item.unsupported=true pending=nil return
        end
        if not item[k] then
            item[k]=ui.canvas_create(W,H)
            -- The optional imprint never takes priority over readable
            -- letters on a runner with only eight handles to spare.
            if not item[k] and stamp then
                dropStamp()
                item[k]=ui.canvas_create(W,H)
            end
            -- A portrait, cursor or other live surface may leave enough
            -- room for just one sheet. Transfer a compatible spare strip
            -- instead of giving up on handwriting for the whole visit.
            local back=slots[2]
            if not item[k] and #back>0 then
                item[k]=table.remove(back)
                back.ready=math.min(back.ready,#back)
            end
        end
        if not item[k] or not ui.canvas_update(item[k],pixels) then
            failed="upload" pending=nil return
        end
        item.ready=k
        if k==item.count then pending=nil end
    end
    local function request(t)
        if failed or not t or not t.rows or not t.rows[1] or t.used>H*4-10 then pending=nil return end
        if slots[1].layout==t then return end
        -- Reopening a job may rebuild the view. Match the rendered text
        -- and available height, never a job number or a stale saved flag.
        for k,item in ipairs(slots) do
            local old=item.layout
            if old and old.cache==t.cache and old.height==t.height and old.fontKey==t.fontKey
                and old.measure==t.measure and old.scale==t.scale and not item.unsupported then
                slots[1],slots[k]=item,slots[1]
                item.layout=t
                pending=if item.ready<item.count then item else nil
                return
            end
        end
        slots[1],slots[2]=slots[2],slots[1]
        local item=slots[1]
        if item.layout~=t then
            item.layout=t item.ready=0 item.unsupported=nil
            item.count=math.clamp(math.ceil((t.used+10)/H),1,4)
        end
        pending=if not item.unsupported and item.ready<item.count then item else nil
    end
    -- Two short jobs can stage a whole sheet before the first visible draw.
    -- Each runs in its own VISE handler. A missing glyph or unavailable
    -- canvas falls back to the line renderer, without touching gameplay.
    local function stage(part)
        if part==1 and front then
            local layout,hidden=front()
            -- Keep the line fallback for the rest of this visit. A refused
            -- canvas can recover after leaving Contracts. Drop every stale
            -- handle before arming the next visit, never retry while reading.
            if not layout then
                if failed=="upload" then release() failed=nil end
                wanted=nil pending=nil return
            end
            request(layout)
            -- On the first frame of a shuffle the outgoing page still
            -- completely covers the incoming ink. Split its four uploads
            -- over two frames. An open page always gets both jobs in full.
            covered=hidden and pending and pending.ready==0
        end
        -- Never add a stamp upload to a cold letter. The line version
        -- stays visible until a spare second-stage callback can bake it.
        if part==2 and not pending and wanted then
            wanted=nil
            local ok,value=pcall(prepareStamp)
            if ok and value==true then ready=true else dropStamp() end
        end
        if pending and not covered then prepare() end
        if pending then prepare() end
    end
    for part=1,2 do
        ui.on_hud(function()
            if not failed or (part==1 and failed=="upload") then
                local ok=pcall(stage,part)
                if not ok then failed="upload" pending=nil end
            end
        end)
    end
    local function show(t,x,y,scale)
        if failed then return false end
        for _,item in ipairs(slots) do
            if item.layout~=t or item.ready~=item.count then continue end
            local ox,oy=x-W*.5*scale,y-4*scale
            for k=1,item.count do
                local ok,shown=pcall(ui.canvas_draw,item[k],ox,oy+(k-1)*H*scale,W*scale,H*scale)
                if not ok then failed="upload" pending=nil return false end
                if not shown then return false end
            end
            return true
        end
        return false
    end
    return {request=request,show=show,release=release,seal=seal}
end
return Ink
