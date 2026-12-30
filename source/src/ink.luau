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
        m={buffer.fromstring(pixels),(a-33)*(style%1000)/60,w-33,#pixels/4/(w-33)}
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
            local dest=(start+y*W)*4
            for j=math.max(0,-y),math.min(m[4],H-y)-1 do
                buffer.copy(pixels,dest+j*W*4,m[1],j*pitch,size)
            end
        end
    end
    return true
end
local Ink={}
function Ink.bind(ui,front)
    if not (ui.canvas_create and ui.canvas_update and ui.canvas_draw and ui.canvas_destroy) then return end
    local slots={{},{}}
    local pending,pixels,failed
    local function release()
        for _,item in ipairs(slots) do
            for _,id in ipairs(item) do pcall(ui.canvas_destroy,id) end
            table.clear(item)
        end
        pixels=nil pending=nil
    end
    local function prepare()
        local item=pending
        local k=item.ready+1
        pixels=pixels or buffer.create(W*H*4)
        if not compose(pixels,item.layout,(k-1)*H) then
            item.unsupported=true pending=nil return
        end
        if not item[k] then item[k]=ui.canvas_create(W,H) end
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
                and old.measure==t.measure and item.ready==item.count then
                slots[1],slots[k]=item,slots[1]
                item.layout=t pending=nil return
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
            local layout=front()
            -- Keep the line fallback for the rest of this visit. A refused
            -- canvas can recover after leaving Contracts. Drop every stale
            -- handle before arming the next visit, never retry while reading.
            if not layout then
                if failed=="upload" then release() failed=nil end
                pending=nil return
            end
            request(layout)
        end
        if pending then prepare() end
        if pending then prepare() end
    end
    for part=1,2 do
        ui.on_hud(function()
            if not failed or (part==1 and failed=="upload") then
                local ok=pcall(stage,part)
                if not ok then failed=true pending=nil end
            end
        end)
    end
    local function show(t,x,y,scale)
        if failed then return false end
        for _,item in ipairs(slots) do
            if item.layout~=t or item.ready~=item.count then continue end
            local ox,oy=x-W*.5*scale,y-4*scale
            for k=1,item.count do
                if not ui.canvas_draw(item[k],ox,oy+(k-1)*H*scale,W*scale,H*scale) then
                    return false
                end
            end
            return true
        end
        return false
    end
    return {request=request,show=show,release=release}
end
return Ink
