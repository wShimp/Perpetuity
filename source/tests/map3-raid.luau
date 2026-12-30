-- Exercise the real campaign clock and map together. No installed scripts, saves or game process.
local C=require("../src/catalog")
local cfg=require("../src/config")
local S=require("../src/sim")(C,cfg)
local make=require("../src/markers")
local index
for i,site in ipairs(C.sites) do if site.label=="Nova Auto Junkyard" then index=i break end end
local site=assert(C.sites[index])
local function run(legacy)
    local w=S.new(400)
    S.discover(w,index)
    w.options={sites=false}
    w.job=nil
    w.t=5
    w.world=90
    w.lastCalendar=3*3600+4*60
    w.plan={at=6*3600,site=index,attacker="S4S",uid=w.bases[index].head.uid}
    local point,radius,words,styles,glyphs,leases=nil,nil,{},{},{},{}
    local created,areas,writes,serial=0,0,0,40
    local function nextId() serial+=1 return serial end
    local tracker={}
    function tracker:add_coord_blip(x,y,z,opts)
        assert(not point and x==site.x and y==site.y and z==site.z,"duplicate or misplaced raid marker")
        created+=1
        point={id=nextId(),opts=opts}
        return point.id
    end
    function tracker:add_radius_blip(x,y,z,r,opts)
        assert(not radius and w.war and r==cfg.radius and opts.color==5 and x==site.x and y==site.y)
        radius=nextId()
        areas+=1
        return radius
    end
    function tracker:remove_blip(id)
        if id==radius then radius=nil
        else assert(point and point.id==id) point=nil end
    end
    function tracker:tick() end
    function tracker:cleanup() assert(not radius and not point) end
    local mapApi={}
    function mapApi.sprite_add(name,opts)
        local hash=nextId()
        glyphs[hash]=opts
        return hash
    end
    function mapApi.style_add(name,opts)
        local hash=nextId()
        styles[hash]=opts
        return hash
    end
    function mapApi.sprite_remove(hash) glyphs[hash]=nil return true end
    function mapApi.style_remove(hash) styles[hash]=nil return true end
    local game={map=if legacy then nil else mapApi}
    function game.text_set(hash,text) words[hash]=text writes+=1 return true end
    function game.text_clear(hash) words[hash]=nil return true end
    function game.text_key(text)
        local h=nextId()
        words[h]=text
        leases[text]=true
        writes+=1
        return h
    end
    function game.text_key_release(h) words[h]=nil return true end
    local function call(name,sig,id,key)
        assert(name=="MAP::_BLIP_SET_TEXT_BY_HASH" and point and id==point.id and words[key])
        point.hash=key
    end
    local vise={native={call=call},gameui=game}
    if not legacy then vise.joaat=function() return 421 end end
    local nav={BlipTracker={new=function()return tracker end},COLORS={RED=5,YELLOW=6}}
    local map=make(vise,nav,C,function()end,S,cfg)
    local function label() return words[point.hash] end
    map.refreshTimers(w) -- pause immediately on getting the tip
    assert(point and not radius and created==1 and writes==1)
    local first=point
    if legacy then
        assert(point.opts.color==5 and point.opts.style==0x1857A152)
        assert(label()=="Raid at 6:00 AM")
    else
        local plate=assert(styles[point.opts.style])
        local glyph=assert(glyphs[plate.sprite])
        assert(plate.parent==0x1857A152 and glyph.shape=="circle" and glyph.ground==0xD52D41)
        local function pixel(x,y)
            local i=1+(24*y+x)*4
            local r,g,b,a=string.byte(glyph.rgba,i,i+3)
            assert(a==255)
            return r*65536+g*256+b
        end
        assert(pixel(12,2)==0xFFFFFF and pixel(12,16)==0xD52D41 and pixel(12,21)==0xFFFFFF)
        assert(label()=="Raid at 6:00 AM (2h 56m) / Nova Auto Junkyard")
    end
    for i=1,240 do
        w.t+=.02
        map.update(w,if i%2==0 then index else nil)
    end
    assert(point==first and created==1 and writes==1 and not radius)
    w.lastCalendar+=59
    map.update(w,index)
    assert(writes==1)
    w.lastCalendar+=1
    map.update(w,index)
    map.refreshTimers(w,index)
    assert(point==first and created==1)
    if not legacy then assert(writes==2 and label()=="Raid at 6:00 AM (2h 55m) / Nova Auto Junkyard") end
    w.lastCalendar=w.plan.at-1
    map.update(w)
    if not legacy then assert(label()=="Raid at 6:00 AM (1m) / Nova Auto Junkyard") end
    w.lastCalendar=w.plan.at
    w.plan=nil
    w.war={site=index,attacker="S4S",ends=w.t+180,uid=w.bases[index].head.uid}
    map.refreshTimers(w)
    local fight=point
    if not legacy then
        local plate=assert(styles[fight.opts.style])
        local glyph=assert(glyphs[plate.sprite])
        assert(plate.parent==0x1857A152 and glyph.shape=="circle" and glyph.ground==0xD52D41)
        local function white(x,y)
            local n=1+(24*y+x)*4
            return glyph.rgba:sub(n,n+3)=="\255\255\255\255"
        end
        assert(white(4,7) and white(19,7) and not white(11,4),"both flag panels separated")
        assert(white(12,12) and white(6,20) and white(17,20) and not white(12,20),"crossed flag poles")
    end
    assert(created==2 and areas==1 and radius and fight~=first and label():find("Turf war - 3:00",1,true))
    local before=writes
    for i=1,180 do
        w.lastCalendar+=150
        w.t=w.war.ends-180+i
        map.update(w,index)
        map.update(w)
        assert(areas==1 and created==2 and point==fight)
    end
    assert(writes==before+(if legacy then 0 else 180))
    map.refreshTimers(w)
    assert(label():find("Turf war - Live",1,true))
    local overtime=writes
    w.t+=90
    map.update(w)
    assert(writes==overtime and point==fight,"overtime rewrote a stable caption")
    if legacy then
        local n=0
        for _ in pairs(leases) do n+=1 end
        assert(n==3,"legacy host exhausted its caption pool")
    else assert(next(leases)==nil) end
    w.war=nil
    map.refreshTimers(w)
    assert(not point and not radius and not next(words))
    w.lastCalendar=23*3600
    w.plan={site=index,at=25*3600}
    map.update(w)
    assert(label():find("1:00 AM tomorrow",1,true))
    w.lastCalendar=24*3600
    map.refreshTimers(w)
    assert(not label():find("tomorrow",1,true) and created==3 and not radius)
    w.plan=nil
    map.refreshTimers(w)
    assert(not point and not radius and not next(words))
    map.stop()
    assert(not next(styles) and not next(glyphs))
    print("PASS one raid alert, live minutes and seconds, immediate map open, cancellation, battle radius / "..(if legacy then "stock" else "VISE 0.9.1"))
end
run(false)
run(true)
