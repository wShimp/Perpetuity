-- One illustrative head study from explicit, verified feature swatches.
-- No guesses from UID, name, gender, faction, outfit or model. No disk IO.
-- Colors are 0xRRGGBB, not model hashes. Shape IDs belong to this art style.
local P={}
local W,H=192,240
local fields={"paper","skin","light","shadow","hair","shirt"}
local function valid(d,owner,generation,uid)
    if type(d)~="table" or d.schema~=1 or d.verified~=true or d.owner~=owner
        or d.generation~=generation or d.uid~=uid or type(uid)~="number"
        or type(d.revision)~="number" or not (d.revision>=0 and d.revision%1==0)
        or (d.cut~="short" and d.cut~="long" and d.cut~="crop")
        or type(d.beard)~="boolean" then return false end
    for _,key in ipairs(fields) do
        local c=d[key]
        if type(c)~="number" or c%1~=0 or c<0 or c>0xffffff then return false end
    end
    return true
end
local function rgba(n)
    return 0xff000000+bit32.lshift(n%256,16)+bit32.band(n,0xff00)+bit32.rshift(n,16)
end
-- Rasterize once after focus settles. No mesh, texture or pixel work on stable frames.
local function paint(buf,d)
    local paper,skin,light,shade,hair,shirt=rgba(d.paper),rgba(d.skin),rgba(d.light),rgba(d.shadow),rgba(d.hair),rgba(d.shirt)
    local ink=rgba(0x19242a)
    local function run(y,a,b,c)
        local x=math.max(0,math.floor(a+.5))
        local n=math.min(W,math.floor(b+.5))-x
        if n<=0 then return end
        local offset=(y*W+x)*4
        buffer.writeu32(buf,offset,c)
        local count=1
        while count<n do
            buffer.copy(buf,offset+4*count,buf,offset,4*math.min(count,n-count))
            count*=2
        end
    end
    local cuts={}
    local function polygon(c,p)
        local lo,hi=H,0
        for k=2,#p,2 do lo=math.min(lo,p[k]) hi=math.max(hi,p[k]) end
        for y=math.max(0,lo),math.min(H,hi)-1 do
            table.clear(cuts)
            local j=#p
            for k=2,#p,2 do
                local a,b=p[j],p[k]
                if (a>y)~=(b>y) then
                    table.insert(cuts,p[j-1]+(p[k-1]-p[j-1])*(y-a)/(b-a))
                end
                j=k
            end
            table.sort(cuts)
            for k=1,#cuts,2 do run(y,cuts[k],cuts[k+1],c) end
        end
    end
    for y=0,H-1 do
        run(y,0,W,paper)
        if y>=18 and y<=182 then
            local dx=math.sqrt(82^2-(y-100)^2)
            run(y,107-dx,107+dx,rgba(0xffdfa0))
        end
    end
    polygon(ink,{-22,250,5,204,54,181,67,155,119,155,132,175,180,199,204,249})
    if d.cut=="long" then polygon(hair,{30,185,35,59,63,27,107,21,143,36,156,71,170,198}) end
    polygon(skin,{63,118,62,174,100,219,127,176,117,115})
    polygon(shade,{63,119,62,172,102,207,91,180,117,157,120,127})
    polygon(skin,{50,88,38,80,42,114,55,123,65,146,96,171,118,165,140,136,146,81,127,46,78,40,48,60})
    polygon(light,{92,61,126,50,143,72,141,88,122,84,111,93,107,84,76,83})
    polygon(light,{115,96,127,117,117,121,112,118})
    polygon(light,{124,109,142,99,137,124,130,131,123,119})
    polygon(light,{76,101,108,103,106,114,90,121})
    polygon(light,{93,143,125,141,117,158,103,159})
    polygon(shade,{55,67,88,49,71,81,64,100,76,121,71,139,93,160,65,145,51,110,42,94,51,98})
    polygon(shade,{81,92,111,95,105,107,91,104})
    polygon(shade,{121,93,142,92,133,103,123,102})
    polygon(shade,{112,93,108,117,101,121,111,126,122,122,111,118})
    if d.cut=="short" then
        polygon(hair,{47,96,34,47,45,43,46,34,56,34,60,25,68,28,79,17,87,21,100,14,107,19,121,16,125,23,137,25,139,31,149,33,148,41,156,46,143,80,134,60,83,60,67,76,61,99,56,85})
    elseif d.cut=="long" then
        polygon(hair,{45,85,38,44,68,21,126,21,154,80,120,44,99,64,59,76,58,102})
    else
        polygon(hair,{44,83,39,50,56,36,81,25,111,25,140,37,146,73,130,53,77,62,66,57,61,79,55,93})
    end
    polygon(hair,{74,86,94,84,107,90,104,94,86,90,73,92})
    polygon(hair,{119,90,133,85,144,88,141,92,130,90,121,94})
    polygon(ink,{80,98,93,94,103,99,94,97,84,100})
    polygon(ink,{121,99,133,94,140,98,131,97})
    for y=96,101 do run(y,92,98,ink) run(y,129,135,ink) end
    polygon(ink,{92,136,106,132,112,133,118,131,128,135,113,136})
    polygon(shade,{102,142,120,140,114,144})
    if d.beard then
        polygon(hair,{58,106,74,131,90,145,104,151,120,148,139,128,137,144,120,168,97,173,69,154,58,132})
        polygon(hair,{87,134,100,125,114,127,121,125,130,132,109,130})
    end
    polygon(shirt,{-8,236,17,204,55,184,91,240})
    polygon(shirt,{120,240,136,182,173,205,196,243})
    polygon(paper,{61,165,99,215,80,202,62,210,49,182})
    polygon(paper,{123,163,107,212,125,197,138,206,136,179})
end

function P.new(ui)
    local canvas,pixels,owner,generation,uid,revision,due,ready
    local session={}
    function session.close()
        if canvas then pcall(ui.canvas_destroy,canvas) end
        canvas,pixels,owner,generation,uid,revision,due,ready=nil,nil,nil,nil,nil,nil,nil,nil
    end
    function session.tick(now,campaign,load,id,d)
        if not campaign or not load or not valid(d,campaign,load,id)
            or not (ui.canvas_create and ui.canvas_update and ui.canvas_draw and ui.canvas_destroy) then
            if uid then session.close() end
            return
        end
        if owner~=campaign or generation~=load then session.close() end
        if uid~=id or revision~=d.revision then
            owner,generation,uid,revision=campaign,load,id,d.revision
            ready,due=false,now+120
        end
        if not due or now<due then return end
        due=nil
        local ok,value=pcall(function()
            if not canvas then
                local handle=ui.canvas_create(W,H)
                if type(handle)~="number" or handle<=0 then return false end
                canvas=handle
            end
            pixels=pixels or buffer.create(W*H*4)
            paint(pixels,d)
            return ui.canvas_update(canvas,pixels)
        end)
        ready=ok and value==true
    end
    function session.draw(d,x,y,w,h)
        if not ready or not valid(d,owner,generation,uid) or d.revision~=revision then return false end
        local ok,shown=pcall(ui.canvas_draw,canvas,x,y,w,h)
        if not ok or not shown then ready=false end
        return ready
    end
    return session
end
return P
