-- All open screens share a 1440 x 900 design area centered in the live viewport.
-- Rendering is read-only. Only the game tick talks to native game functions.
local Display={newPortrait=Portrait.new}
local white,body,muted={.97,.97,.97},{.92,.93,.94},{.76,.79,.81}
local ink,panel,tile,rule={.018,.024,.034},{.046,.055,.071},{.14,.16,.18},{.235,.255,.28}
local mint,gold,red={.57,.90,.68},{1,.77,.35},{1,.47,.43}
local selection={.094,.235,.289}
local accent,lilac={.41,.87,.95},{.83,.85,.87}
local night=ink
local signalColor={War=red,Planned=red,Takeover=mint,Down=gold,Objectives={1,.57,.24},Contract=gold,Pinned={.32,.87,1},Intel={.91,.89,.79}}
local officerPerk={Cautious="Spots threats from farther away",Hotheaded="Spots threats sooner",
    Loyal="Stronger on defense",Bold="Stronger in turf wars",Resourceful="Brings in extra family funds"}
local questioning={Cautious="More open to a way out",Hotheaded="Resists demands from you",
    Loyal="Less likely to give up a tip",Bold="Harder to intimidate",Resourceful="Often spots a bluff"}
local scarlet={.84,.15,.23}
local symbolPrefix={Cross="",Circle="",["A/Cross"]="A/",["B/Circle"]="B/"}
local colors={Crew=mint,S4S={1,.46,.73},M7={.99,.62,.26},Kingfishers={.27,.77,1},
    FinalChapter={.74,.60,1},Kolt={.93,.87,.37},Polilla={.26,.85,.86},PTT={.64,.86,.33},
    Guardia={.54,.62,1},Independent={.87,.86,.84},Vacant={.45,.52,.59}}
-- Preserve family colors in mixed sentences, including both sides of disputes.
local names={}
-- A wall can repaint an unchanged caption hundreds of times. Cache both
-- matches and misses. A rename or recolor invalidates the stored tints.
local tagged,tagCount={},0
function Display.useGroups(groups)
    table.clear(tagged) tagCount=0
    if groups.Crew and groups.Crew.tint then colors.Crew=groups.Crew.tint end
    if groups.Crew and groups.Crew.crest then content.emblems.art.Crew=groups.Crew.crest end
    table.clear(names) names.s4s=colors.S4S
    for id,g in pairs(groups) do
        if id~="Vacant" and colors[id] and g.label~="" then names[g.label:lower()]=colors[id] end
    end
end
local function mentions(s)
    if tagged[s]~=nil then return tagged[s] end
    local lower=s:lower()
    local hits
    for name,color in pairs(names) do
        local at=1
        while true do
            local a,b=lower:find(name,at,true)
            if not a then break end
            at=b+1
            if (a==1 or not lower:sub(a-1,a-1):match("%w")) and not lower:sub(at,at):match("%w") then
                hits=hits or {}
                table.insert(hits,{a,b,color})
            end
        end
    end
    if hits and #hits>1 then table.sort(hits,function(a,b) return a[1]<b[1] end) end
    if #s<=384 then
        if tagCount>=512 then table.clear(tagged) tagCount=0 end
        tagged[s]=hits or false tagCount+=1
    end
    return hits
end
local tabs={[1]="Contracts",[3]="Crew",[4]="Map",[5]="People",[6]="News",[7]="Options"}
Display.order={1,3,4,5,6,7}
Display.tabCount=#Display.order
Display.noticeCount=2
local portrait={}
do
    local spans="__CONTACT_SPANS__"
    local x,y=0,0
    for i=1,#spans,4 do
        local n,r,g,b=string.byte(spans,i,i+3)
        local stop=x+n-35
        table.insert(portrait,{x,y,stop,(r-35)/85,(g-35)/85,(b-35)/85})
        x=stop
        if x==80 then x=0 y+=1 end
    end
    assert(x==0 and y==80,"Portrait data incomplete")
end
local sites=components.siteView
local shore,landColor,coastline,landBands=sites.shore,sites.land,sites.coastline,sites.bands
local fontCache,probes={},{}
local fontHost,dispatch=nil,0
-- A site card and two alerts can ask for the same strike many times in
-- one pass. A font can still finish loading between consecutive frames.
function Display.beginText(ui)
    dispatch+=1
    table.clear(probes)
    if ui.load_font~=fontHost then
        table.clear(fontCache)
        fontHost=ui.load_font
    end
end
-- Bound custom font requests on hosts with 32 slots. Common fixed section
-- sizes draw as a single native line. Other sizes use the shared atlas.
-- Share 30 sizes between the HUD, live wall and overview. Leave two for
-- player-sized nameplates. The HUD can appear before the first wall frame.
local ladder={
    [0]={8,13,18,23,34},
    [1]={18,20,24,36},
    [2]={7,12,18,25,37},
    [3]={8,14,22,32,48},
    [4]={7,12,18,23,28,40},
    [5]={7,12,18,24,33},
}
local nativeSizes={
    [2]={[14]=true,[15]=true,[16]=true,[17]=true,[19]=true,[21]=true,[24]=true,[25]=true,[28]=true,[35]=true},
    [3]={[31]=true,[39]=true,[41]=true},
    [4]={[18]=true,[21]=true,[24]=true,[28]=true},
    [5]={[18]=true,[21]=true,[24]=true},
}
local family={[0]="Inter-Regular",[1]="Inter-SemiBold",[2]="BarlowCondensed-Bold",
    [3]="PermanentMarker-Regular",[4]="PatrickHand-Regular",[5]="PatrickHand-Mission"}
local function styleOf(bold)
    return if bold==true then 1 else bold or 0
end
local function zoomFont(n,bold,k)
    local best,d
    for _,size in ipairs(ladder[bold or 0]) do
        local distance=math.abs(n-size)
        if not d or distance<d then best=size d=distance end
    end
    return math.clamp(math.floor(best*k+.5),6,128)
end
local function font(ui,px,bold)
    if not ui.load_font then return nil end
    local style=styleOf(bold)
    local key=style*1000+px
    if fontCache[key]==nil then
        local ok,id=pcall(ui.load_font,"InPerpetuityFonts/"..family[style]..".ttf",px)
        fontCache[key]=if ok and id then id else false
    end
    local id=fontCache[key]
    if not id then
        local best
        for i,h in pairs(fontCache) do
            local d=math.abs(i-key)
            if h and i*key>0 and d<128 and (not best or d<best) then id=h best=d end
        end
    end
    if id then
        local m=probes[id]
        if not m then m=ui.measure_text("M",id) probes[id]=m end
        if m>0 then return id end
    end
    return nil
end

-- The sheet, columns, underlines and hits all use one reference measure.
-- Only the final draw chooses a raster size. A sheet can retain these
-- handles across frames without retaining any camera or viewport state.
local design={}
local function lettering(n,style)
    local key=style*1000+n
    local f=design[key]
    if not f then
        f={size=n,style=style}
        design[key]=f
    end
    return f
end

-- One set of glyphs in wall coordinates. All pan/zoom is applied to the
-- painted quads, including the space between letters. Native font slots are
-- only needed for HUD text and the compatibility path on older runners.
-- glyph metrics
local advances={
    [2]="<AEUK^T:CCFJ=D=IKAJJMJJHJJA>JJJJ^MLLMJILM>KMJQOLLLLKLMMYMLIEIEII=KKJKJBJK==K=YKKKKCIAKJUJIFE;EM<AJORP;JF_BLJ0JDFJ@A=KO>99BL[Y`JMMMMMM]LJJJJ>>>>NOLLLLLHQMMMMLLLKKKKKKYJJJJJ;;;;KKKKKKKJKKKKKIKIYYLGT;;EE[BNHHHHHHF",
    [3]="F@NZNWT@FFXS<U>HYCWRSSNSPP>?VSVQ\\ZYUSVS_ZOX_VjY]V]WSTZSlUNXGEHO[]SRONOKWSCPWPaRVOVPLMSMbNHQKDMSF@MSORBV]UKRZ0U]ARGF]R\\>]<KTZ]aQZZZZZZuUVVVVOOOOWY]]]]]M]ZZZZNYhSSSSSSiOOOOOCCCCPRVVVVVRVSSSSHSHymNSe<<IJ^BRFFFFMFA",
    [4]=">?BKNWP:DFHM<H=IKFLKGIHNJF>>HRHFQMNQMKGML>FOFTPQMWKLLQRUTKNBIBFR=HIGGHFKI=>I@YKHJLGGEHHLKIJD;DP>=IQZL:GH^AMM0^H>M>=?>N<H<BNPSPGMMMMMMXQKKKK>>>>SPQQQQQMRQQQQKNPHHHHHHYGHHHH====LKHHHHHOIHHHHIKI_YKIW;=CBREM>>>>M>>",
    [5]=">?CLOXQ:EFIN<I=JLFMLGJINKG>>HSIGRNORMKGNM>GPGUQRNXLLMRSVUKOCJBGS>HIHHHFKJ>>J@ZLIJMHHEIIMLJJE;DQ>=JR[M:HI_BMN0_I>M>>?>O<I<BOQTQGNNNNNNYRKKKK>>>>TQRRRRRNSRRRRKNQHHHHHHZHHHHH>>>>MLIIIIIPJIIIIJLJ`ZKJX<>CCSFN>>>>N>>",
}
-- end metrics
-- Both VISE hosts expose string but omit the optional utf8 library.
-- Resolve atlas positions by the original UTF-8 bytes, including accents.
local glyph="[%z\1-\127\194-\244][\128-\191]*"
local slots={}
for c=32,126 do slots[string.char(c)]=c-32 end
for c=160,255 do slots[string.char(192+math.floor(c/64),128+c%64)]=c-65 end
do
    local n=191
    for c in ("ŒœŸ–—‘’“”…•€→←↑↓×✓°"):gmatch(glyph) do
        slots[c]=slots[c] or n
        n+=1
    end
end
-- Cache fixed font units. The same word can be reused across letter sizes.
local measures={}
-- Built-in weights are measured at a fixed reference size on the wall.
-- Never memoize a missed font or a pixel size tied to a previous viewport.
local pixelsByStyle={[0]={},[1]={},[2]={}}
local measureHost
-- Retire a single measurement on insertion. Clearing all 512 at once
-- made one new name force every other visible label through the host.
local function stored(ring,widths,text)
    local i=widths[text]
    if i then ring.used[i]=true return ring.values[i] end
end
local function remember(ring,limit,widths,text,w)
    local i=ring.at
    -- Give hot labels a second chance. Bound the walk even when all entries
    -- have been read since the last insertion.
    for _=1,24 do
        if not ring.used[i] then break end
        ring.used[i]=nil
        i=if i<limit then i+1 else 1
    end
    local old=ring.maps[i]
    if old then old[ring.keys[i]]=nil end
    widths[text]=i
    ring.used[i],ring.values[i]=nil,w
    ring.maps[i],ring.keys[i]=widths,text
    ring.at=if i<limit then i+1 else 1
end
local pixelRing={at=1,maps={},keys={},used={},values={}}
local function pixelWidth(measure,s,style)
    if measureHost~=measure then
        for _,cache in pairs(pixelsByStyle) do table.clear(cache) end
        measureHost=measure
        pixelRing={at=1,maps={},keys={},used={},values={}}
    end
    local cache=pixelsByStyle[style]
    local w=stored(pixelRing,cache,s)
    if w then return w end
    w=measure(s,32,style)
    if w and w>0 and #s<=384 then remember(pixelRing,640,cache,s,w) end
    return w
end
-- Custom handles are asynchronous. Retry the initial measure on the next
-- dispatch, then reuse successful metrics for this exact face and text.
local strikes,widthRing={},{at=1,maps={},keys={},used={},values={}}
local plateW,plateH,plateSize
local function strikeWidth(ui,key,id,s,probe)
    local cache=strikes[key]
    if not cache or cache.id~=id or cache.host~=ui.measure_text or cache.probe~=probe then
        cache={id=id,host=ui.measure_text,probe=probe,first=dispatch,widths={}}
        strikes[key]=cache
    end
    local w=stored(widthRing,cache.widths,s)
    if w then return w end
    w=ui.measure_text(s,id)
    if dispatch~=cache.first and w and w>0 and #s<=384 then
        remember(widthRing,512,cache.widths,s,w)
    end
    return w
end
-- Negative handles separate HUD and Classic widths from the positive
-- atlas-size keys. A missing custom face uses the current overlay font,
-- whose measurements must never be reused as the requested face.
local function surfaceWidth(ui,s,id)
    if s=="" then return 0 end
    if not id then return ui.measure_text(s,id) end
    return strikeWidth(ui,if type(id)=="number" then -id else id,id,s,probes[id])
end
Display.surfaceWidth=surfaceWidth
local function length(s,f)
    local cache=measures[f.style]
    if not cache or cache[1]>=640 then cache={0} measures[f.style]=cache end
    local n=cache[s]
    if n then return n*f.size/60 end
    n=0
    local a=advances[f.style]
    for c in s:gmatch(glyph) do
        local i=slots[c]
        if not i then return end
        n+=a:byte(i+1)-48
    end
    cache[s]=n cache[1]+=1
    return n*f.size/60
end
-- For runners without canvas support keep a compact byte per glyph. A
-- cached line is independent of scale, color and position during a shuffle.
local encoded,encodedCount,slotBytes={},0,{}
for c,i in pairs(slots) do slotBytes[c]=string.char(i) end
local function paintText(ui,text,x,y,em,r,g,b,alpha,style,sw,sh)
    local a=advances[style]
    local k=em/40
    local top=y-10*k
    local path="InPerpetuityWalls/lettering.png"
    if top>=sh or top+64*k<=0 then return true end
    -- Only called for strings whose glyphs were validated by length().
    local run=encoded[text]
    if not run then
        run=text:gsub(glyph,slotBytes)
        if encodedCount>=320 then table.clear(encoded) encodedCount=0 end
        if #text<=384 then encoded[text]=run encodedCount+=1 end
    end
    local push,draw,pop=ui.push_clip_rect,ui.draw_image,ui.pop_clip_rect
    local cell=64*k
    local d=math.max(0,top)
    local h=math.min(sh,top+cell)-d
    local atlasW,atlasH,origin=2048*k,1792*k,top-(style-2)*7*cell
    for n=1,#run do
        local i=string.byte(run,n)
        local left=x-8*k
        if left>=sw then break end
        if i~=0 and i~=95 and left+cell>0 then
            local u=math.max(0,left)
            push(u,d,math.min(sw,left+cell)-u,h)
            local ok=draw(path,left-(i%32)*cell,origin-math.floor(i/32)*cell,atlasW,atlasH,r,g,b,alpha)
            pop()
            if not ok then return false end
        end
        x+=(string.byte(a,i+1)-48)*em/60
    end
    return true
end
local function drawPage(ui,v,angle,region)
    if not v.open and not v.toast and not v.notices and not v.tags and not v.contact and not v.talk and not v.ask and not v.follow and not v.homeHint and not v.siteCard and not v.diagnostic and not v.specialHealth then return end
    local sw,sh=ui.viewport_size()
    if sw<320 or sh<200 then return end
    local scale=math.min(sw*.90/1440,sh*.845/900)
    local hudScale=scale
    local left,top=(sw-1440*scale)/2,(sh-900*scale)/2
    local Yard=personnel.yard
    local baseScale=math.min(sw/1600,sh/900)
    local clip=(region or v.canvas) and ui.push_clip_rect and ui.pop_clip_rect
    if region then
        scale=baseScale*region.z
        left,top=sw/2+(region.x-720)*scale,sh/2+(region.y-450)*scale
    elseif v.open and v.wall or v.talk then
        scale=baseScale
        left,top=(sw-(if v.tabs or v.canvas then 1600 else 1440)*scale)/2,(sh-900*scale)/2
    end
    local printing=false
    local function rawImage(name,x,y,w,h,a,tint,x1,y1,x2,y2)
        if not ui.draw_image then return false end
        if region and name:match("^tag%d$") then
            if region.title<=0 then return true end
            a=(a or 1)*region.title
        end
        if name=="terrain" and v.fog then
            local ox,oy=left+x*scale,top+y*scale
            local sx,sy=w*scale/304,h*scale/380
            local runs=personnel.paintMap.runs(v.fog)
            if #runs~=1 or runs[1][3]~=304 or runs[1][4]~=380 then
                if not ui.push_clip_rect or not ui.pop_clip_rect then return true end
                -- Discard off-map fog runs before issuing draws, even at high zoom.
                local x0,y0,xmax,ymax=0,0,sw,sh
                if x1 then
                    x0,y0=math.max(0,left+x1*scale),math.max(0,top+y1*scale)
                    xmax,ymax=math.min(sw,left+x2*scale),math.min(sh,top+y2*scale)
                end
                for _,r in ipairs(runs) do
                    local l,t=math.max(x0,ox+r[1]*sx),math.max(y0,oy+r[2]*sy)
                    local right,bottom=math.min(xmax,ox+(r[1]+r[3])*sx),math.min(ymax,oy+(r[2]+r[4])*sy)
                    if l<right and t<bottom then
                        ui.push_clip_rect(l,t,right-l,bottom-t)
                        ui.draw_image("InPerpetuityWalls/terrain.png",ox,oy,w*scale,h*scale,1,1,1,a or 1)
                        ui.pop_clip_rect()
                    end
                end
                return true
            end
        end
        local c=tint or {1,1,1}
        local shown=ui.draw_image("InPerpetuityWalls/"..name..".png",left+x*scale,top+y*scale,w*scale,h*scale,c[1],c[2],c[3],a or 1)
        if name=="paper" and not v.wall then printing=shown==true end
        return shown
    end
    local function image(name,x,y,w,h,a,tint,x1,y1,x2,y2)
        if a==0 or left+x*scale>=sw or top+y*scale>=sh or left+(x+w)*scale<=0 or top+(y+h)*scale<=0 then return true end
        if not x1 or (x>=x1 and y>=y1 and x+w<=x2 and y+h<=y2) then return rawImage(name,x,y,w,h,a,tint) end
        if x>=x2 or y>=y2 or x+w<=x1 or y+h<=y1 then return true end
        if not ui.push_clip_rect or not ui.pop_clip_rect then return false end
        ui.push_clip_rect(left+x1*scale,top+y1*scale,(x2-x1)*scale,(y2-y1)*scale)
        local ok=rawImage(name,x,y,w,h,a,tint,x1,y1,x2,y2)
        ui.pop_clip_rect()
        return ok
    end
    local alpha=if v.open or v.talk then 1 else v.opacity or 1
    local function rect(x,y,w,h,c,r,a)
        if a==0 or alpha==0 then return end
        if v.open and w>=105 and w>2*h then r=0 end
        local u,z=left+x*scale,top+y*scale
        local px,py=math.max(u,0),math.max(z,0)
        local rw,rh=math.min(sw,u+w*scale)-px,math.min(sh,z+h*scale)-py
        if rw<=0 or rh<=0 then return end
        ui.draw_rect(px,py,rw,rh,c[1],c[2],c[3],(a or 1)*alpha,(r or 0)*scale)
    end
    local function dot(x,y,r,c) rect(x-r,y-r,r*2,r*2,c,r) end
    local function line(x,y,u,z,c,thick,opacity)
        if opacity==0 or alpha==0 then return end
        x,y,u,z=left+x*scale,top+y*scale,left+u*scale,top+z*scale
        if clip then
            local pad=math.max(1,(thick or 1)*scale)
            if (x < -pad and u < -pad) or (y < -pad and z < -pad) or (x>sw+pad and u>sw+pad) or (y>sh+pad and z>sh+pad) then return end
        end
        if not clip and (math.min(x,u)<0 or math.max(x,u)>sw or math.min(y,z)<0 or math.max(y,z)>sh) then return end
        ui.draw_line(x,y,u,z,c[1],c[2],c[3],alpha*(opacity or 1),math.max(1,(thick or 1)*scale))
    end
    -- Limit near-identical sizes across tabs. VISE has 32 custom font slots.
    local textured=clip and ui.draw_image and ui.draw_text_px and ui.measure_text_px
    local function face(n,bold)
        local style=styleOf(bold)
        if region or (v.canvas and textured) then return lettering(n,style) end
        if not v.open and not v.talk then
            -- Site cards, notices and contact captions keep their original
            -- screen-space sizes even while the wall uses a different scale.
            n=if n<=19 then 18 elseif n<=21 then 20 elseif bold then 24 else 23
            return font(ui,math.clamp(math.floor(n*scale+.5),10,128),bold)
        end
        local k=if style<=1 then hudScale else baseScale
        return font(ui,zoomFont(n*scale/k,style,k),bold)
    end
    local small,normal,strong,big
    if v.talk or (v.open and not v.canvas) then small,normal,strong,big=face(23),face(26),face(28,true),face(39,true) end
    local function heading(n) return face(n,if n>=30 and v.wall then 3 else true) end
    local translate=Locale.text
    local wallText=region or (v.canvas and textured)
    local pixels=wallText and ui.measure_text_px and ui.draw_text_px
    local refs=wallText and {}
    local function reference(f)
        local r=refs[f.style]
        if not r then
            local k=if f.style<=1 then hudScale else baseScale
            local size=zoomFont(25,f.style,k)
            local id=font(ui,size,f.style)
            local _,h=ui.measure_text("Hg",id)
            r={id=id,size=if h and h>0 then h else size}
            refs[f.style]=r
        end
        return r
    end
    local function width(s,f,literal)
        if not literal then s=translate(s) end
        if not wallText or not f then return surfaceWidth(ui,s,f)/scale end
        if textured and f.style>=2 then
            local w=length(s,f)
            if w then return w end
        end
        if pixels and f.style<=1 then
            local w=pixelWidth(ui.measure_text_px,s,f.style)
            if w and w>0 then return w*f.size/32 end
        end
        local r=reference(f)
        return ui.measure_text(s,r.id)*f.size/r.size
    end
    local function fit(s,span,f)
        local measured=width(s,f,true)
        if measured<=span then return s,measured end
        local function shorten(n)
            while n>0 and n<#s and math.floor(string.byte(s,n+1)/64)==2 do n-=1 end
            return s:sub(1,n).."..."
        end
        local lo,hi=0,#s
        while lo<hi do
            local n=math.ceil((lo+hi)/2)
            if width(shorten(n),f,true)<=span then lo=n else hi=n-1 end
        end
        return shorten(lo)
    end
    -- Small, texture-free silhouettes sized for the radar key, headers and alerts.
    local function badge(kind,x,y,r,owner)
        local c=signalColor[kind] or owner or white
        local u=r/16
        dot(x,y,r+2,night)
        dot(x,y,r,if kind=="War" or kind=="Planned" then scarlet else c)
        if kind=="War" then
            for sign=-1,1,2 do
                local d=sign*u
                line(x-6*d,y+9*u,x+5*d,y-9*u,white,2.6*u)
                line(x+4*d,y-7*u,x+10*d,y-3*u,white,4*u)
                line(x+2*d,y-4*u,x+8*d,y,white,3*u)
            end
        elseif kind=="Planned" then
            rect(x-2*u,y-10*u,4*u,12*u,white,u)
            dot(x,y+7*u,2.4*u,white)
        elseif kind=="Intel" then
            dot(x,y-5*u,4.5*u,night)
            rect(x-8*u,y+u,16*u,7*u,night,3*u)
        elseif kind=="Takeover" then
            dot(x,y,13*u,night)
            line(x,y+u,x,y-6*u,c,2.5*u)
            line(x-u,y-u,x+5*u,y+3*u,c,2.5*u)
        elseif kind=="Objectives" then
            line(x,y-9*u,x,y+2*u,night,3*u)
            dot(x,y+8*u,2*u,night)
        elseif kind=="Down" then
            rect(x-6*u,y-10*u,2.6*u,20*u,night)
            rect(x-4*u,y-9*u,12*u,9*u,night)
        elseif kind=="Pinned" then
            dot(x,y-3*u,8*u,night)
            line(x-4*u,y+2*u,x+u,y+10*u,night,3*u)
            line(x+4*u,y+2*u,x-u,y+10*u,night,3*u)
            dot(x,y-3*u,3*u,c)
        elseif kind=="Contract" then
            rect(x-10*u,y-7*u,20*u,14*u,night,1)
            line(x-10*u,y-6*u,x,y+u,c,2*u) line(x,y+u,x+10*u,y-6*u,c,2*u)
        else
            rect(x-8*u,y-4*u,16*u,12*u,night)
            line(x-9*u,y-3*u,x+u,y-9*u,night,3*u) line(x-u,y-9*u,x+9*u,y-3*u,night,3*u)
            rect(x-5*u,y,10*u,8*u,c)
            rect(x-5*u,y+3*u,10*u,1.6*u,night)
        end
    end
    local function label(s,x,y,w,c,f,align,literal)
        if not s or s=="" then return end
        if region and not f then f=face(22) end
        if not literal then s=translate(s) end
        -- Keep family-colored names legible on white selections in both palettes.
        local hits=if printing or c==ink or c==night or (c[1]<.19 and c[2]<.16) then nil else mentions(s)
        local measured
        s,measured=fit(s,w,f)
        local fixed=if wallText then measured or width(s,f,true) else nil
        if align then x+=(w-(fixed or measured or width(s,f,true)))*align end
        local raster=f
        local offset=0
        local words=false
        local usePx=pixels and f.style<=1
        local sheet=textured and wallText and f.style>=2 and length(s,f)~=nil
        if wallText and not usePx and not sheet then
            local k=if f.style<=1 then hudScale else baseScale
            local target=f.size*scale
            -- Share the two smallest Inter strikes at overview scale.
            local style=if f.style==1 and target<15*k then 0 else f.style
            local size=zoomFont(target/k,style,k)
            -- Pick a single size for a paragraph, including its short last
            -- line. The final margin never changes the size of one row.
            if size>target*1.05 then
                local best=size
                for _,n in ipairs(ladder[style]) do
                    local candidate=math.clamp(math.floor(n*k+.5),6,128)
                    if candidate>=size then break end
                    best=candidate
                end
                size=best
            end
            raster=font(ui,size,style)
            offset=(target-size)*.5
            -- Pin each word of long lines to the paper if the available
            -- custom strike is narrower than the intended advance.
            words=clip and fixed>230 and size<target*.97 and s:find(" ",1,true)
        end
        local function draw(a,b,tone)
            if b<a or alpha==0 or (a==b and s:byte(a)==32) then return end
            local px=x+(if a==1 then 0 else width(s:sub(1,a-1),f,true))
            local r,g,bv=tone[1],tone[2],tone[3]
            if printing then r,g,bv=0,0,0 end
            local u,z,text=left+px*scale,top+y*scale+offset,s:sub(a,b)
            if not wallText then u=math.floor(u) z=math.floor(z) end
            if sheet then
                -- Measure the real font once, and keep the atlas fallback for
                -- unavailable slots, incompatible metrics and split color runs.
                if nativeSizes[f.style][f.size] and a==1 and b==#s and ui.load_font then
                    local px=math.floor(f.size*scale+.5)
                    local key=f.style*1000+px
                    if fontCache[key]==nil then font(ui,px,f.style) end
                    local id=fontCache[key]
                    if id then
                        local actual=strikeWidth(ui,key,id,text)
                        local goal=fixed*scale
                        if actual and actual>0 and actual<=w*scale and math.abs(actual-goal)<=goal*.14 then
                            ui.draw_text(u+(goal-actual)*(align or 0),z,text,r,g,bv,alpha,id)
                            return
                        end
                    end
                end
                -- Dense maps used to submit one image and two scissor calls
                -- per glyph if a condensed strike was unavailable. Prefer a
                -- complete bold run when it fits, keeping hand-painted script
                -- and tightly spaced labels on their original glyph sheet.
                if f.style==2 and a==1 and b==#s and #text>1 then
                    local em=f.size*scale
                    local px=pixelWidth(ui.measure_text_px,text,2)
                    if px and px>0 then
                        local size=math.min(em,w*scale*32/px)
                        if size>=em*.92 then
                            local tx=u+(fixed*scale-px*size/32)*(align or 0)
                            if ui.draw_text_px(tx,z+(em-size)*.5,text,size,r,g,bv,alpha,2,0) then return end
                        end
                    end
                end
                if paintText(ui,text,u,z,f.size*scale,r,g,bv,alpha,f.style,sw,sh) then return end
                raster=reference(f).id
            end
            if usePx then
                local n=f.size*scale
                if (clip or (u>=0 and z>=0 and u+fixed*scale<=sw and z+n<=sh))
                    and ui.draw_text_px(u,z,text,n,r,g,bv,alpha,f.style,0) then return end
                local size=zoomFont(n/hudScale,f.style,hudScale)
                raster=font(ui,size,f.style)
            end
            if words then
                local x0=u
                for word,gap in text:gmatch("(%S+)(%s*)") do
                    ui.draw_text(x0,z,word,r,g,bv,alpha,raster)
                    x0+=width(word..gap,f,true)*scale
                end
                return
            end
            if region and align and a==1 and b==#s then
                u+=(fixed*scale-ui.measure_text(text,raster))*align
            end
            if not clip and (region or v.canvas) then
                local tw,th=ui.measure_text(text,raster)
                if u<0 or z<0 or u+tw>sw or z+(th or 0)>sh then return end
            end
            ui.draw_text(u,z,text,r,g,bv,alpha,raster)
        end
        local start=1
        if hits then
            for _,h in ipairs(hits) do
                if h[1]>#s then break end
                draw(start,h[1]-1,c)
                draw(h[1],h[2],h[3])
                start=h[2]+1
            end
        end
        draw(start,#s,c)
    end
    local function paragraph(s,x,y,w,c,f,row,limit,align)
        s=translate(s)
        local n,part=1,""
        local hits=mentions(s)
        if hits then
            for _,h in ipairs(hits) do
                s=s:sub(1,h[1]-1)..s:sub(h[1],h[2]):gsub(" ","\1")..s:sub(h[2]+1)
            end
        end
        for gap,word in s:gmatch("(%s*)(%S+)") do
            if hits then word=word:gsub("\1"," ") end
            local t=if part=="" then word else part..gap..word
            if n<limit and part~="" and width(t,f,true)>w then
                label(part,x,y,w,c,f,align,true)
                y+=row n+=1 part=word
            else part=t end
        end
        label(part,x,y,w,c,f,align,true)
        return y+row
    end
    local function attitude(d)
        if d=="Hates you" or d=="Dislikes you" or d=="Rival" then return red end
        if d=="Likes you" or d=="Respects you" then return mint end
        return body
    end
    -- The overlay font may lack PlayStation glyphs. Reserve the same space for either shape.
    local function keyWidth(key,f)
        local prefix=symbolPrefix[key]
        if prefix then return if prefix=="" then 24 else width(prefix,f)+27 end
        return width(key,f)
    end
    local function keyText(key,x,y,w,c,f,bg)
        local prefix=symbolPrefix[key]
        if not prefix then label(key,x,y,w,c,f,.5) return end
        local span=keyWidth(key,f)
        x+=(w-span)/2
        if prefix~="" then label(prefix,x,y,span-24,c,f) end
        x+=span-12 y+=12
        if key=="Cross" or key=="A/Cross" then
            line(x-8,y-8,x+8,y+8,c,3.5)
            line(x-8,y+8,x+8,y-8,c,3.5)
        else
            dot(x,y,11,c)
            dot(x,y,7.5,bg)
        end
    end
    -- Each cue is a pair of marker tags with a broken underline and a flick.
    -- Measure the localized pair together so long words can use the key's spare width.
    local function control(x,y,w,key,verb,c,align,big)
        if region then return end
        local gap=if big then 51 else 20
        local n=if big then 31 else 27
        local f=face(n,3)
        local vf=if big then face(44,3) else f
        local kw,vw=keyWidth(key,f),width(verb,vf)
        while kw+vw+gap>w-8 and n>18 do
            if big and vf~=f then vf=f
            else n=if n>27 then 27 else n-3 f=face(n,3) vf=f end
            kw,vw=keyWidth(key,f),width(verb,vf)
        end
        local stacked=kw+vw+gap>w-8
        if stacked then
            if vw>w-5 then vf=face(23,2) end
            vw=math.min(width(verb,vf)+4,w)
        else
            vw+=4
            x+=math.max(0,w-kw-vw-gap-4)*(align or 0)
        end
        local u=x+(if stacked then (w-kw)/2 else 0)
        local z=y-(if stacked then 22 elseif big then 13 else n*.5)
        local sx=if stacked then x+(w-vw)/2 else x+kw+gap
        local sy=if stacked then y+1 elseif big and vf~=f then y-25 else y-n*.5-2
        keyText(key,u,z,kw+3,if big then white else c,f,night)
        local paper=if big then c else white
        label(verb,sx,sy,vw,paper,vf)
        if not stacked then
            local a,b=u+kw+4,y+2
            if big then
                line(a+6,b+3,a+34,b-2,c,5)
                line(a+25,b-10,a+36,b-2,c,4)
                line(a+22,b+9,a+36,b-2,c,4)
            else
                line(a+2,b+6,a+9,b-7,c,3)
            end
            local l,r=if big then sx-6 else u-2,if big then sx+vw+2 else u+kw
            local q=y+(if big then 26 else 17)
            line(l,q+3,r,q-3,c,if big then 6 else 3)
            line(l+(r-l)*.24,q+6,r+5,q-3,c,if big then 3 else 1.5)
            if big then
                dot(l-7,q+5,2.8,c)
                dot(r+10,q-5,2,c)
                line(l+18,q+2,l+17,q+13,c,3)
            end
        end
    end
    if v.talk then
        local t=v.talk
        if t.house then
            return modules.gameplay.home.draw(v,rect,dot,line,label,face,paragraph,width,image,control,personnel.crewName,colors,white,body,muted,mint,gold,night,translate)
        end
        local tone=colors[t.owner] or mint
        local items=if t.sub then t.approaches else t.items
        -- Fixed baselines keep the speaker, answers and first approach in place.
        local y=474
        local l,w=-left/scale,sw/scale
        for i=1,10 do rect(l,y-194+16*i,w,16,night,0,.088*i-.022) end
        rect(l,y-18,w,(sh-top)/scale-y+18,night,0,.88)
        local function signed(n) return if n==0 then "0" else (if n>0 then "+" else "")..n end
        local function fit(s,x,pos,span,tint,size,style,align)
            local f=face(size,style)
            if width(s,f)>span then f=face(math.max(18,size-4),style) end
            label(s,x,pos,span,tint,f,align)
        end
        local state=if t.chat then "Conversation" elseif t.down==false then "Wounded" else "Incapacitated"
        fit(t.name,28,y-4,448,white,36,2)
        fit(t.group.."   /   "..t.rank,29,y+40,459,tone,25,2)
        fit(t.trait.."   /   "..state..(if t.motive then "   /   "..t.motive else ""),29,y+73,460,body,21,false)
        if t.chat then
            if t.owner=="Crew" then
                fit("Trust   "..(t.actor.identity.trust or 1).." / 5",28,y+126,448,mint,26,2)
            end
            local detail=t.items[t.row].note
            if detail then paragraph(detail,28,y+180,448,tone,face(22,true),26,2) end
        else
            local score=t.resolve or t.fear
            label("Willingness",28,y+126,322,white,face(28,2))
            label(score.." / 100",347,y+125,127,mint,face(28,2),1)
            for i=1,20 do
                local x=20+22.5*i
                local active=score>=5*i-2
                line(x-9,y+183,x-1,y+166,if active then mint else muted,if active then 6 else 2)
            end
            local mood=if t.fear>=80 then "Terrified" elseif t.fear>=55 then "Shaken" else "Guarded"
            label("Fear  "..t.fear,28,y+202,125,gold,face(23,2))
            fit(mood..(if t.cue then "  /  "..t.cue else ""),151,y+203,323,body,20,false,1)
            fit("Trust   "..signed(t.trust or 0).."     /     Loyalty   "..signed(t.loyalty or 0),28,y+235,453,muted,20,false)
            if t.sub and questioning[t.trait] and (t.actor.identity.tier or (t.trait~="Hotheaded" and t.trait~="Resourceful")) then
                paragraph(questioning[t.trait],28,y+285,448,tone,face(22,true),26,2)
            end
        end
        local result=if t.sub then "One approach per encounter" else t.revealed or t.result
        if result then
            fit(result,532,y,852,if t.result and not t.sub and t.result:find("(-",1,true) then gold else mint,24,2)
            paragraph(t.prompt,532,y+32,858,white,face(21),24,3)
        else
            paragraph(t.prompt,532,y+3,858,white,face(26,true),30,3)
        end
        local checking=false
        for i,item in ipairs(items) do
            local row=y+107+43*(i-1)
            if v.hit then v.hit((if t.sub then "tactic:" else "ask:")..i,498,row,900,43) end
            local active=i==(t.sub or t.row)
            local chance=not t.sub and t.chances[i]
            local note,style=nil,muted
            if chance then
                local why=chance.reason
                if not why then note=chance.odds.."% chance" style=gold
                elseif why=="told" then note="Answered" style=mint
                elseif why=="wait" then note="Wait   "..chance.seconds.."s"
                elseif why=="unknown" then note="No raid intel"
                elseif why=="noVacancy" then note="No vacancies"
                elseif why=="vacant" then note="No boss"
                elseif why=="noLead" then note="No new leads"
                elseif chance.required then
                    note=(if why=="repeatAsk" then "Retry at " else "Need ")..chance.required.." willingness"
                else note="Refused" end
            elseif t.sub and t.preview then note=t.preview[i] style=if i==3 or t.remembered==i then gold else mint
            elseif item.press then note=if t.press then "Already used" else "Choose approach" end
            local title=if item.mercy and t.confirmMercy then "Confirm truce   /   Close contract without payment" elseif item.topic=="locate" then t.lookup or item[1] else item[1]
            if active then
                line(500,row+29,519,row+20,tone,3) line(504,row+11,519,row+20,tone,3)
                image("swipe",528,row+36,math.clamp(width(title,face(25,2))+18,95,528),6,1,tone)
            end
            local blocked=(chance and chance.reason) or (item.press and t.press)
            if active and blocked then checking=true end
            fit(title,532,row+6,if note then 542 else 850,if blocked then muted elseif active then white else body,if active then 25 else 22,if active then 2 else false)
            if note then
                local x=math.clamp(567+width(title,face(25,2)),912,1081)
                fit(note,x,row+6,1390-x,style,23,2,0)
            end
        end
        local p=v.buttons
        local mouse=v.pointer and v.pointer.free and not p
        if not mouse then control(508,855,266,if p then "D-pad" else "W / S","Move",tone,0) end
        control(788,855,290,if p then p.accept elseif mouse then "LMB" else "Enter",if checking then "Check" else "Select",tone,.5)
        control(1080,855,319,if p then p.back elseif mouse then "RMB" else "Backspace",if t.sub then "Back" else "Leave",tone,1)
        return
    end
    -- Placement uses pixel coordinates so a crowded group stays readable at low resolutions.
    local function tagText(s,x,y,c,f)
        x=math.floor(x+.5) y=math.floor(y+.5)
        if type(f)=="table" and f.style then
            if ui.draw_text_px(x,y,s,f.size,c[1],c[2],c[3],alpha,f.style,0) then return end
            f=font(ui,zoomFont(f.size/hudScale,f.style,hudScale),f.style)
        end
        ui.draw_text(x,y,s,c[1],c[2],c[3],alpha,f)
    end
    -- Keep a name out of the alert column and the interaction controls.
    local occupied={}
    local function reserve(x,y,h)
        table.insert(occupied,{left=x-6,top=y-4,bottom=y+h+4})
    end
    local woundedYellow={1,.90,.18}
    local function nameplates(tags)
        -- Size and offset are screen-space controls. Keep the lens, line of
        -- sight, distance checks and subject coordinates independent.
        local size=(v.nameSize or 90)/100
        local z=if region then region.z else 1
        local lift=(v.nameHeight or 0)*hudScale*z
        -- Don't allocate new font handles for every frame of a wall zoom.
        -- At reading scale the sample and the live HUD share both strikes.
        local function strike(n,style)
            local px=math.max(10,math.round(n*size))
            if z==1 then return font(ui,px,style) end
            if pixels and ui.measure_text_px("M",px*z,style)>0 then return {size=px*z,style=style} end
            return font(ui,zoomFont(px*z/hudScale,style,hudScale),style)
        end
        local title=strike(math.max(13,18*hudScale),1)
        local caption=strike(math.max(11,14*hudScale),0)
        -- Use the bounded width cache on the live HUD only. Preview
        -- strikes can change every frame while zooming on the wall.
        local live=not (region or v.open or v.talk)
        if live then
            if sw~=plateW or sh~=plateH or size~=plateSize then
                plateW,plateH,plateSize=sw,sh,size
                strikes.name,strikes.caption=nil,nil
            end
        end
        local function measure(s,f)
            if type(f)=="table" and f.style then return ui.measure_text_px(s,f.size,f.style) end
            if live and f then return strikeWidth(ui,if f==title then "name" else "caption",f,s) end
            return ui.measure_text(s,f)
        end
        local row=math.ceil(math.max(12,math.ceil(math.max(16,21*hudScale)*size))*z)
        local height=row*2+3
        local used={}
        local function free(x,y,r)
            if x-r<4 or x+r>sw-4 or y<4 or y+height>sh-4 then return false end
            for _,u in ipairs(used) do
                if math.abs(x-u.x)<r+u.half and math.abs(y-u.y)<height then return false end
            end
            return true
        end
        for _,t in ipairs(tags) do
            if not (t.x and t.y and t.x>0 and t.x<1 and t.y>0 and t.y<1) then continue end
            local name=t.name
            -- Both the officer and ambient nameplates append injury at the
            -- end. Split before translation so the affiliation retains its ink.
            local wounded=t.info=="Wounded" or t.info:sub(-#" / Wounded")==" / Wounded"
            local status=if wounded then translate("Wounded") else nil
            local info=translate((if t.job then "Target / " else "")..(if wounded then t.info:sub(1,-1-#"Wounded") else t.info))
            local tone=if t.job then gold else colors[t.owner] or body
            local attitudeText=translate(t.disposition)
            local wa=measure(name,title)
            local wb=measure(if status then info..status else info,caption)
            local attitudeWidth=if attitudeText then measure(attitudeText,caption) else 0
            local wc=if attitudeText then attitudeWidth+math.ceil(14*hudScale*size*z) else 0
            local half=math.min((sw-16)/2,math.ceil(math.max(wa,wb+wc)/2)+6)
            local x,y=t.x*sw,t.y*sh-lift
            if region and (x-half<4 or x+half>sw-4 or y-height-5<4 or y>sh-4) then continue end
            local origin=math.clamp(y-height-5,5,sh-height-5)
            local mid=math.clamp(x,half+5,sw-half-5)
            local px,py
            -- First try the same height beside a neighbor. Raise only as far as necessary.
            local step=(half+6)*(if mid<sw/2 then -1 else 1)
            for _,dir in ipairs({-1,1}) do
                for n=0,#used do
                    local a=origin+dir*n*height
                    if a<4 or a+height>sh-4 then break end
                    local limit=sw-4-half
                    for _,b in ipairs(occupied) do
                        if a+height>b.top and a<b.bottom then limit=math.min(limit,b.left-half) end
                    end
                    local anchor=math.min(mid,limit)
                    if free(anchor,a,half) then px=anchor
                    elseif anchor+step<=limit and free(anchor+step,a,half) then px=anchor+step
                    elseif anchor-step<=limit and free(anchor-step,a,half) then px=anchor-step end
                    if px then py=a break end
                end
                if px then break end
            end
            if not py then continue end
            table.insert(used,{x=px,y=py,half=half})
            if px~=mid or py~=origin then
                local tip=if py>origin then py-3 else py+height-3
                local edge=math.clamp(x,px-half+9,px+half-9)
                local dist=math.min(1,row/math.max(1,math.abs(y-tip),math.abs(x-edge)))
                ui.draw_line(edge,tip,edge+(x-edge)*dist,tip+(y-tip)*dist,tone[1],tone[2],tone[3],alpha*.76,1)
            end
            tagText(name,px-wa/2,py,if t.job then gold else white,title)
            if info~="" then tagText(info,px-(wb+wc)/2,py+row,tone,caption) end
            if status then
                tagText(status,px+(wb-wc)/2-measure(status,caption),py+row,woundedYellow,caption)
            end
            if attitudeText then tagText(attitudeText,px+(wb+wc)/2-attitudeWidth,py+row,attitude(t.disposition),caption) end
            if t.job and t.focus and x>15 and x<sw-15 and y>2 and y<sh-10 then
                for _,d in ipairs({-1,1}) do ui.draw_line(x+7*d*size,y,x,y+5*size,gold[1],gold[2],gold[3],alpha,2*size) end
            end
        end
    end
    if not v.open and v.contact then
        local p=v.contact
        local x,y=.86*sw,.953*sh
        local f=face(20,true)
        local g=p.disposition and face(18)
        local wa=surfaceWidth(ui,p.name,f)
        local wb=if p.disposition then surfaceWidth(ui,p.disposition,g) else 0
        reserve(x-math.max(wa,wb),y-24*scale,44*scale)
        tagText(p.name,x-wa,y-24*scale,white,f)
        if p.disposition then tagText(p.disposition,x-wb,y,attitude(p.disposition),g) end
    end
    local function alerts()
        if v.specialHealth then
            Extended.tactics.meter(v.specialHealth,rect,label,face,ink,white,gold,red)
            reserve(left+565*scale,top+42*scale,34*scale)
        end
        if v.homeHint then
            local h=v.homeHint
            local f=face(25,2)
            local prompt=if h.progress or h.expires then h.text else h.text.."    /    H   •   D-pad Left"
            if h.expires and h.u and h.v and h.u>.025 and h.u<.975 and h.v>.05 and h.v<.95 then
                local x,y=(h.u*sw-left)/scale,(h.v*sh-top)/scale
                line(x-11,y-13,x,y,mint,4)
                line(x+11,y-13,x,y,mint,4)
                dot(x,y-17,4,white)
            end
            local span=math.max(215,width(prompt,f)+58)
            local x=(sw*.5-left)/scale
            local y=(sh*.887-top)/scale
            reserve(sw*.5-span*scale*.5,top+(y-14)*scale,69*scale)
            image("swipe",x-span*.58,y-8,span*1.16,54,.88,ink)
            label(prompt,x-span*.5,y,span,white,f,.5)
            if h.progress then line(x-span*.48,y+33,x+span*(h.progress-.5)*.96,y+33,mint,4) end
        end
        if v.ask or v.follow then
            local prompt=if v.ask then (v.askVerb or "Question").."     "..v.ask.." or LT/L2 + D-pad Right" else v.follow
            local f=face(21,true)
            local span=width(prompt,f)+36
            left=sw-(span+29)*scale
            top=sh-217*scale
            reserve(left,top,46*scale)
            label(prompt,0,11,span,white,f,.5)
        end
        local bottom=if v.contact or v.ask or v.follow then 242 else 36
        if v.diagnostic then
            left=sw-477*scale
            top=sh-(bottom+120)*scale
            reserve(left-15*scale,top-10*scale,140*scale)
            for n,t in ipairs(v.diagnostic) do
                label(t,0,(n-1)*24,433,if n==1 then mint else body,face(if n==1 then 21 else 18,n==1))
            end
            bottom+=162
        elseif v.siteCard then
            left=sw-407*scale
            local height=if v.siteCard.attackers then 145 else 119
            if v.siteCard.hint then height+=24 end
            top=sh-(bottom+height)*scale
            reserve(left,top,height*scale)
            sites.draw(v.siteCard,face,width,rect,dot,line,label,content.emblems,colors,night,white,body,mint,red,gold)
            bottom+=height+9
        end
        local notices=v.notices or (v.toast and {v.toast})
        if not notices then return end
        local head=if v.topMessages then (if v.specialHealth then .19 else .065) else .235
        Notices.draw(notices,Display.noticeCount,0,face,width,rect,line,label,paragraph,badge,
            function(w,offset,h,opacity,dx)
                left=if v.topMessages then (sw-w*scale)/2 else sw-(w+29-dx)*scale
                top=sh*head+(offset-h)*scale
                alpha=opacity
                reserve(left,top,h*scale)
            end)
        alpha=1
    end
    if not v.open then
        alpha=1
        alerts()
        alpha=v.opacity or 1
        if v.tags then nameplates(v.tags) end
        return
    end
    if v.canvas then
        return Yard.canvas(ui,v,angle,drawPage,personnel.pointer.regions,personnel.pointer.hub,tabs,Display.order,
            rect,dot,line,label,face,image,control,baseScale,sw,sh)
    end
    if v.live and v.live.show then
        Yard.live(v.live,sw,sh,scale,left,top,line,label,face)
        return
    end
    if v.tabs and v.wall then
        Yard.home(v,tabs,Display.order,rect,dot,line,label,face,image,-left/scale,-top/scale,sw/scale,sh/scale,colors.Crew,control)
        return
    end
    local wallId=if v.people or v.inspect then 5 elseif v.team or v.naming then 3 elseif v.legend then 4 else v.tab
    local accent=Yard.color(wallId)
    local selection=if wallId==7 then {.02,.31,.16} elseif wallId==3 then {.59,.071,.25} else {.15,.29,.28}
    local gold=accent
    local section=heading(29)
    local function headingFit(text,x,y,span,fg,size,align)
        local f=heading(size)
        if width(text,f)>span then f=heading(math.max(17,math.floor(size*span/width(text,f)))) end
        label(text,x,y,span,fg,f,align)
    end
    if region then Yard.ink(v,region.id,line,image,ui,left,top,scale)
    else Yard.section(v,tabs,rect,dot,line,label,face,image,-left/scale,-top/scale,sw/scale,sh/scale) end
    if v.explore then
        personnel.paintMap.explore(v,rect,line,dot,image,label,face,sites,colors,0,0,1440,900,control,width,paragraph)
        control(31,849,353,if v.buttons then v.buttons.back else "Backspace",v.back or "Wall",accent)
        control(416,849,305,if v.pad then "Left stick" else "W A S D","Move",accent)
        control(745,849,312,if v.pad then "Right stick" else "Wheel","Zoom",accent)
        control(1060,849,335,if v.buttons then v.buttons.accept else "Enter",v.primary or "Select",accent,1)
        return
    end
    if v.teamWall and modules.crewWall.draw(v,rect,dot,line,label,face,paragraph,width,image,colors,control) then return end
    if modules.paperWall.draw(v,rect,dot,line,label,face,paragraph,width,image,colors,control,translate,if region then 1 else scale,personnel.broadcast,left,top,scale) then return end
    local function preview(x,y)
        local s,k=v.settings,v.selected
        if s[3][2]=="Off" and k<=6 then
            label("Floating names are off",x-266,y-47,532,muted,face(22),.5)
            return
        end
        local all=s[4][2]=="Everyone nearby"
        local target=s[4][2]=="Contract targets"
        if k==8 then
            for _,d in ipairs({-1,1}) do line(x+188*d,y,x+235*d,y,muted,2) end
        end
        local original=alpha
        alpha=v.opacity or 1
        nameplates({{name=if all then "Maya Cruz" else "Noel Pierre",owner=if all then "Civilian" else "S4S",
            info=if all then "Civilian / Met" elseif target then "Under escort" else "San4San / Captain",
            job=target,disposition=if all then "Likes you" else "Hates you",
            x=(left+x*scale)/sw,y=(top+y*scale)/sh}})
        alpha=original
    end
    if personnel.wallOptions.draw(v,line,label,face,paragraph,image,control,dot,preview) then return end
    if v.people and v.wall then
        return Lineup(v,image,dot,line,label,face,width,control,colors,accent,white,muted,rect,paragraph,angle,function(p)
            if v.studio and v.likeness and v.likeness.uid==p.uid then
                return v.studio.draw(v.likeness,left+1208*scale,top+146*scale,190*scale,250*scale)
            end
            return false
        end,questioning,region and clip and ui.draw_line,left,top,scale)
    end
    top-=62*scale
    if v.alert then
        paragraph(v.alert,1200,14,230,red,face(20),23,3)
    elseif v.conflict then
        local e=v.conflict
        local c=signalColor[e.kind]
        local hot=e.kind=="War"
        line(1194,19,1191,86,c,3)
        badge(e.kind,1222,27,16)
        headingFit(if hot then "Turf war" else "Raid tip",1245,15,96,c,22)
        if hot then label(e.time,1359,17,67,white,face(22,true),1) end
        local lines=width(e.place,face(20,true))>218
        if hot then paragraph(e.place,1212,if lines then 49 else 56,218,white,face(20,true),23,2)
        else
            label(e.short,1337,18,96,white,face(18),1)
            paragraph(e.place,1212,if lines then 40 else 46,218,white,if lines then face(18,true) else face(20,true),20,2)
            label(e.time,1212,if lines then 81 else 72,218,body,face(19))
        end
    end
    top+=62*scale
    local pad=v.buttons
    -- Actions are painted directly on the current section.
    local confirm=if pad then pad.accept else "Enter"
    local back=if pad then pad.back else "Backspace"
    local function keycap(x,key,verb,w,primary)
        control(x,841,w,key,verb,accent,if primary then 1 else 0)
    end
    if v.people and not v.linkedHeadline and not v.record then
        return Lineup(v,image,dot,line,label,face,width,control,colors,accent,white,muted,function(p) return p.group.."  /  "..p.role end,Yard)
    end
    if v.inbox then
        keycap(40,back,v.back,268)
        if v.pane=="text" then
            if v.scroll.last>0 then keycap(350,"Up / Down","Scroll",375) end
            keycap(1040,confirm,"Done",354,true)
        else
            if v.total>1 then keycap(322,"Up / Down","Contracts",355) end
            if v.primary then keycap(686,"Left / Right","Choose",369) end
            if v.total>0 then keycap(1070,confirm,"Select",337,true) end
        end
    else
        keycap(40,back,v.back,258)
        if v.atlas then
            keycap(316,"Up / Down",if v.atlas.selectedSite then "Site" else "Owner",290)
            if not v.atlas.selectedSite then
                keycap(632,"Left / Right","Choose",387)
                for i,name in ipairs({"Sites","Family","Map","Map Key"}) do
                    local x=51+(i-1)*280
                    local active=v.mapAction==i
                    label(name,x,66,264,if active then accent else muted,face(28,2))
                    if active then image("swipe",x,101,math.min(230,width(name,face(28,2))+7),6,.96,accent) end
                end
            end
        elseif v.tree then
            if v.nav then keycap(316,"Up / Down",v.nav,310) end
            if not v.tree.focus and v.tree.operation then
                keycap(639,"Left / Right","Choose",428)
                for i,s in ipairs({"Set GPS","Officers","Raid"}) do
                    if i~=3 or not v.tree.crew then label(s,368+260*(i-1),64,237,if i==v.familyAction then accent else muted,face(28,2)) end
                end
            end
        elseif v.tabs then keycap(316,if pad then "D-pad" else "<  >","Change tab",410)
        elseif v.naming then
            keycap(316,if pad then "D-pad" else "W A S D","Move",330)
        elseif v.team then
            if v.team.cash and v.team.cash.picking then
                if not v.team.cash.confirm then keycap(313,"Up / Down","Amount",316) end
            elseif v.team.cursor then -- selection remains on the section strip
            else keycap(313,"Up / Down","Move",295) end
            if not v.team.posting and not v.team.manage and not (v.team.cash and v.team.cash.picking) then keycap(626,"Left / Right",if v.team.style and not v.team.cursor then "Change" else "Section",389) end
        elseif v.inspect then
            if v.selectHit then keycap(316,"Up / Down","Choose hit",420)
            else
                keycap(316,"Left / Right","Rotate",364)
                keycap(713,"Up / Down","Zoom",334)
            end
        elseif v.linkedStory then
            keycap(316,"Up / Down","Story",306)
            if v.earlier then keycap(640,"Left / Right","Choose",425) end
        elseif v.linkedHeadline then
            -- Back returns to the article.
        elseif v.settingSections and not v.editing then
            keycap(316,"Up / Down",v.nav,313)
            keycap(643,"Left / Right","Section",414)
        elseif v.nav then
            keycap(316,if v.editing then "Left / Right" else "Up / Down",v.nav,478)
        elseif v.secondary then keycap(316,"<  >","Choose",390) end
        if v.tabs then
            keycap(1055,confirm,if v.atlas then "Choose owner" else "Open "..tabs[v.tab],345,true)
        elseif v.primary and v.secondary then
            keycap(856,if v.secondarySelected then "<" else confirm,v.primary,245,not v.secondarySelected)
            keycap(1123,if v.secondarySelected then confirm else ">",v.secondary,277,v.secondarySelected)
        elseif v.primary then
            keycap(1095,confirm,v.primary,305,true)
        elseif v.foot and not v.news then label(v.foot,if v.earlier or v.linkedStory then 1000 else 866,831,if v.earlier or v.linkedStory then 400 else 534,muted,small,1) end
    end

    -- A few drops of paint replace the scroll track.
    local function rail(x,y,h,n,start,total)
        if not total or total<=n then return end
        local z=y+11+(h-22)*(start-1)/(total-n)
        dot(x,z,4.4,accent) dot(x-2,z+8,2.4,accent) dot(x+1,z+14,1.6,accent)
    end
    local function listRow(i,selected,y,w,h,inactive)
        local active=selected==i

        if active then
            local col=if inactive then body else accent
            local z=y+h*.5
            if wallId==7 then
                label(">>",7,y+3,44,accent,face(29,2),nil,true)
            else
                line(7,z+3,41,z-2,col,4)
                line(29,z-11,41,z-2,col,5)
                line(24,z+12,41,z-2,col,4)
                image("swipe",43,y+h-4,math.min(w*.53,314),7,.91,col)
            end
        end
        return active
    end
    local playerX,playerY
    local function locator(x,y,w,h,z)
        local project=sites.locator(rect,line,label,face,muted,x,y,w,h,z,image)
        if v.mapPlayer then playerX,playerY=project(v.mapPlayer) end
        return project
    end
    local function finishMap()
        if playerX then personnel.paintMap.player(playerX,playerY,v.wallTime,line,dot,true) end
    end
    if v.order then components.orders.draw(v.order,rect,line,dot,label,paragraph,face,headingFit,colors,locator,ink,white,muted,body,rule,mint,gold,red) finishMap() return end
    if v.legend then return content.mapKey(v.legend,rect,dot,line,label,face,colors,night,white,body,muted,rule,badge) end
    if v.atlas and personnel.paintMap.draw(v,rect,dot,line,label,face,paragraph,width,image,colors,badge,content.emblems,sites) then return end
    if v.atlas or v.ops then content.atlas(v,rect,dot,line,label,face,heading,colors,landBands,coastline,shore,landColor,night,rule,white,muted,accent,badge,paragraph,width,rail,listRow,signalColor,mint,gold,body,locator) finishMap() return end
    if v.naming then return personnel.crewName.draw(v.naming,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,accent,mint,lilac,image) end
    if v.team then content.crewPanel(v.team,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,accent,mint,lilac,rail,listRow,width,v.tabs,locator,components.funds,content.emblems,image) finishMap() return end
    if v.inbox then
        local function drawContact()
            if image("john",510,114,86,91) then return end
            local px,py,step=math.round(left+523*scale),math.round(top+128*scale),64*scale/80
            for _,s in ipairs(portrait) do
                local dx=math.sqrt(1600-(s[2]+.5-40)^2)
                local x,y=math.round(math.max(40-dx,s[1])*step),math.round(s[2]*step)
                local w,h=math.round(math.min(40+dx,s[3])*step)-x,math.round((s[2]+1)*step)-y
                if w>0 and h>0 then ui.draw_rect(px+x,py+y,w,h,s[4],s[5],s[6],1,0) end
            end
        end
        return content.inbox(v,portrait,rect,dot,line,label,paragraph,face,width,rail,listRow,
            white,body,muted,ink,panel,tile,rule,selection,accent,mint,gold,red,scale,drawContact,translate,Locale.code,image)
    end
    local function affiliation(p)
        return if p.role=="Police officer" then p.role else p.group.."    /    "..p.role
    end
    local function condition(t)
        return if t=="Dead" then red elseif t=="Wounded" or t=="Incapacitated" then gold else mint
    end
    local function health(p)
        return if p.status=="Dead" then "Dead" else (p.report and p.report.outcome) or p.status
    end
    local function hitCaption(item)
        if item.caption then return (if item.equipped then "Equipped   /   " else "Weapon   /   ")..item.caption end
        return nil
    end
    local function lastSeen(p,x,y,w)
        local state=health(p)
        headingFit(state,x,y,w*.48,condition(state),31)
        local age="Last seen  /  "..p.age
        label(if width(age,face(20))>w*.52 then p.age else age,x+w*.48,y+7,w*.52,muted,face(20),1)
        label(p.where,x,y+37,w,body,small)
    end
    if v.inspect then
        local p=v.inspect
        local r=p.report or {}
        local state=health(p)
        local tint=condition(state)
        local frames=r.frames
        local multi=frames and #frames>1
        local hit=if frames then frames[v.frame] or r else r
        local offset=if multi then 278 else 0
        if multi then
            label("Hit history",45,143,175,white,face(26,true))
            label((#frames+1-v.frame).." / "..#frames,219,146,73,body,small,1)
            local slot=260/#frames
            for i=1,#frames do dot(40+(i-.5)*slot,186,if i==v.frame then 5 else 2,if i==v.frame then accent else muted) end
            for i,item in ipairs(frames) do
                local top=207+(i-1)*96
                local on=i==v.frame
                local active=on and v.selectHit
                if on then image("news-mark",24,top-12,301,107,.87,accent) end
                label(tostring(#frames+1-i),55,top+27,32,if active then white elseif on then accent else muted,strong,.5)
                label(item.part or "Unknown",99,top+15,194,if on then white else body,face(21,true))
                label(if i==1 then "Latest" elseif frames[1].t==item.t then "Same second" else (frames[1].t-item.t).."s earlier",99,top+48,191,if active then white else muted,face(20))
            end
        end
        local mode,direction,located,estimated=Figure.draw(line,dot,rect,41+offset,139,782-offset,575,hit,Figure.subject(p),state=="Dead",angle or .38,v.zoom)
        label(mode or "Pose unavailable",45+offset,730,356,muted,small)
        label(string.format("%.2fx",v.zoom),692,729,130,white,face(22,true),1)
        label(if v.selectHit then "Hit history" else "Inspect",873,125,359,accent,face(31,3))
        label("#"..p.uid,1234,145,154,muted,small,1)
        headingFit(p.name,873,176,515,white,43)
        label(affiliation(p),873,227,515,colors[p.owner] or body,small)
        lastSeen(p,873,277,515)
        local which=if multi then "Hit "..(#frames+1-v.frame).." of "..#frames else "Hit"
        label(if hit.region then which.."    /    "..(hit.part or hit.region) elseif r.outcome then "Impact location unknown" else "No injury recorded",873,373,515,if hit.region then white else muted,if hit.region then strong else small)
        local caption=hitCaption(hit)
        if caption then label(caption,873,411,515,body,face(21)) end
        if hit.injury then
            label(if hit.path then "Simulated path" else "Estimated injury",873,457,280,muted,face(22,true))
            if hit.severity then
                label(({"Minor","Moderate","Severe","Critical"})[hit.severity],1176,456,210,if hit.severity==4 then red elseif hit.severity==3 then gold else body,face(22,true),1)
            end
            paragraph(hit.path or hit.injury,873,488,515,white,face(24,true),26,2)
        end
        if direction then
            for i=0,4 do line(873+i*10,562,879+i*10,562,tint,2.5) end
            label(if estimated then "Estimated point and direction" else "Estimated direction",940,549,433,muted,face(21))
        elseif hit.region then
            label(if located then "Direction unavailable" else "Region only   /   No exact impact point",873,549,515,muted,face(21))
        end
        local y=if hit.region then 608 elseif caption then 478 else 447
        local lines=math.floor((758-y-36)/24)
        if r.answer and r.answer~="Refused to talk" then
            label("Questioning",873,y,512,muted,face(22,true))
            y+=35
            for tip in r.answer:gmatch("[^\n]+") do
                y=paragraph(tip,873,y,515,body,face(18),19,2)+2
            end
        elseif p.life then
            label("John Dog's file",873,y,512,white,face(24,true))
            paragraph(p.life..(if p.sighting then "  "..p.sighting.text else ""),873,y+34,512,body,face(21),24,lines)
        elseif p.sighting then
            label("Visual identification",873,y,512,white,face(24,true))
            paragraph(p.sighting.where..". "..p.sighting.text,873,y+34,512,body,small,27,3)
        else
            if v.selectHit then
                label("Select a hit to rotate and zoom.",873,661,515,body,face(21,3))
            elseif multi then
                label("Back returns to hit history.",873,661,515,body,face(21,3))
            end
        end
        return
    end
    if v.news then
        return personnel.broadcast(v,rect,dot,line,label,face,paragraph,width,image)
    end
    if v.people then
        local items,sel=v.people,v.selected
        if v.linkedHeadline then
            label("News",54,141,568,accent,face(31,3))
            local y=paragraph(v.linkedHeadline,54,198,560,white,face(43,2),50,3)
            paragraph(v.linkedBody or "",54,y+44,560,body,small,30,11)
            if #items==0 then label("Record unavailable",710,332,640,muted,strong) return end
        elseif v.record then
            image("burst",67,130,614,604,.84,accent)
        end
        local p=items[sel]
        if not p then return end
        if v.live then label(if v.pad then "Hold confirm for live view" else "Hold Enter for live view",708,744,675,gold,face(21,3),1) end
        do
            local tone=colors[p.owner] or body
            local m=v.memory
            if v.formerGang then m=m or {} end
            local r,state=p.report or {},health(p)
            local x=if v.record then 677 else 927
            local animal=p.owner=="Animal"
            local shown=false
            if v.record then
                if animal then Figure.draw(line,dot,rect,153,175,432,460,r,Figure.subject(p),state=="Dead",angle or .38,1)
                elseif v.studio and v.likeness and v.likeness.uid==p.uid then
                    shown=v.studio.draw(v.likeness,left+208*scale,top+182*scale,326*scale,407*scale)
                end
                if not animal and not shown then image("people",121,166,488,459,.95) end
            elseif animal then
                local mode=Figure.draw(line,dot,rect,710,208,188,198,r,Figure.subject(p),state=="Dead",angle or .38,1)
                label(mode or "Pose unavailable",710,409,188,muted,face(18),.5)
            else
                if v.studio and v.likeness and v.likeness.uid==p.uid then
                    shown=v.studio.draw(v.likeness,left+708*scale,top+204*scale,192*scale,240*scale)
                end
                if not shown then x=710 end
            end
            local span=1387-x
            label(if m and m.rival then "Rival" else state,x,182,span-329,if m and m.rival then gold else condition(state),face(27,3))
            label("Last seen   /   "..p.age,1060,184,327,muted,face(24,2),1)
            local f=if v.record and width(p.name,face(54,3))<=span then face(54,3) elseif width(p.name,face(44,3))<=span then face(44,3) else face(32,true)
            if width(p.name,f)>span then f=face(24,true) end
            label(p.name,x,225,span,white,f,nil,true)
            local y=304
            label(affiliation(p),x,y,span,tone,if width(affiliation(p),face(27,3))<span then face(27,3) else face(23,2))
            label(p.where,x,y+42,span,body,face(26))
            if v.record then label("#"..p.uid,160,668,428,accent,face(24,3),.5,true) end
            local headline=if r.region then (if r.frames and #r.frames>1 then #r.frames.." hits" else "Hit").."   /   "..(r.part or r.region)
                elseif r.outcome then "Impact location unknown" elseif p.sighting then "Visual identification" else "No injury recorded"
            label(headline,x,409,span,if r.region then gold else muted,face(24,true))
            local notes,rows={},0
            local function note(title,text)
                if not text or text=="" then return end
                local lines=if width(text,face(20))>510 then 2 else 1
                rows+=lines
                table.insert(notes,{title,text,lines})
            end
            if m then
                note("First meeting",m.first)
                note("Former gang",v.formerGang)
                note("Turning point",m.change or m.turn)
                note(if m.rival then "Rival" else "Relationship",m.detail or m.bond)
                if m.read then note(m.read.tag,m.read.cue)
                elseif m.arc and m.arc~=m.trait then note("Personality",m.arc) else note("Latest",m.latest) end
                local hint=if p.owner=="Crew" then Team.management[m.trait] else questioning[m.trait]
                if hint then note("Trait",m.trait.."   /   "..hint) end
                note("Nickname",m.earned)
            end
            if r.personal and p.status~="Dead" then note("Contact",if p.waiting then "Outcome pending" else "Remembers you") end
            if r.joined then note("Recruited by",r.joined) end
            if r.answer then
                local tips=string.split(r.answer,"\n")
                note("Questioning",if #tips>1 then #tips.." answers   /   Inspect for details" else tips[1])
            end
            note("Evidence",hitCaption(r))
            if p.life then note("John Dog's file",p.life)
            elseif p.sighting then note("Through optics",p.sighting.text) end
            if rows==0 then note("History","No other encounters recorded.") end
            local per=if v.record then 3 else 9
            local pages=math.ceil(#notes/per)
            local page=(v.memo or 0)%pages
            if pages>1 and v.record then
                control(400,841,600,"Up / Down","History",accent,.5)
                label((page+1).." / "..pages,1180,445,206,accent,face(21,3),1)
            end
            local step=if v.record then 83 else math.min(55,math.floor(260/math.min(11,rows)))
            y=475
            for n=page*per+1,math.min(#notes,(page+1)*per) do
                local item=notes[n]
                local lines=if step<32 then 1 else item[3]
                if v.record then
                    label(item[1],x,y,191,accent,if width(item[1],face(24,3))<191 then face(24,3) else face(23,2))
                    paragraph(item[2],x+202,y,span-202,body,face(23),29,2)
                    y+=step
                else
                    label(item[1],710,y,155,accent,face(23,2))
                    paragraph(item[2],874,y,510,body,face(20),math.min(26,step),lines)
                    y+=step*lines
                end
            end
        end
        return
    end

    if v.settings then
        local s,k=v.settings,v.selected
        local groups=v.featureGroups or v.settingSections or {[1]="Gameplay and display"}
        local opt=s[k]
        local selectedGroup=groups[1]
        for i=1,k do selectedGroup=groups[i] or selectedGroup end
        label(selectedGroup,65,104,620,accent,face(35,2))
        label(k.." / "..#s,656,112,128,muted,face(23,2),1)
        local first=math.clamp(k-5,1,math.max(1,#s-10))
        for i=first,math.min(first+10,#s) do
            local item=s[i]
            local y=175+(i-first)*56
            local on=i==k
            local c=if on then accent elseif not v.featureGroups and i==#s then red else white
            if on then
                label(">",28,y,29,accent,face(29,2),nil,true)
                image("swipe",65,y+39,math.min(410,width(item[1],face(28,true))+6),5,.86,accent)
            end
            label(item[1],65,y,441,c,if width(item[1],strong)>441 then face(26,2) else face(24,true))
            local status=item[2] or ""
            if status=="Open" then status=">" end
            label(status,520,y,264,if on then accent elseif status=="Off" then muted else body,face(26,2),1)
        end
        local val=opt[2] or ""
        local lift=0
        label(val,851,159+lift,534,if opt[2]=="Off" then muted else accent,if width(val,face(44,3))<526 then face(44,3) else face(31,2))
        local nextY=paragraph(opt[3],853,231+lift,534,if v.update and v.update.state=="Update available" then gold else body,small,29,7)
        if v.update then
            local u=v.update
            label("Installed",853,nextY+36,196,muted,small)
            label(v.installed.." Alpha",1050,nextY+36,337,white,small,1)
            label("Latest release",853,nextY+75,196,muted,small)
            label(u.latest or "Unknown",1050,nextY+75,337,if u.latest then mint else muted,small,1)
            if u.notes then
                label("Release notes",853,nextY+141,534,accent,face(24,true))
                paragraph(u.notes,853,nextY+185,534,body,small,29,8)
            end
            return
        end
        if v.featureGroups then
            paragraph(v.featureNote or "Saved with this campaign.",853,nextY+41,531,if v.featureNote then gold else muted,small,29,4)
            return
        end
        if k==1 then return end
        if k==#s or opt[1]=="Campaign saving" then
            label("Campaign",853,nextY+33,230,muted,small)
            label(v.campaignSlot or v.slot,1089,nextY+33,297,white,small,1)
            if opt[1]=="Campaign saving" then
                label("Story / BuckMe",853,nextY+72,280,muted,small)
                label(v.slot,1138,nextY+72,248,white,small,1)
            end
            return
        end
        if k==15 then return end
        if opt[1]=="Language" then
            for i,title in ipairs({"English","Français","Español"}) do
                local y=nextY+30+50*(i-1)
                local active=opt[2]==title
                if active then image("swipe",856,y+39,195,9,1,accent) end
                label(title,867,y+8,500,if active then accent else body,face(23,active),nil,true)
            end
            return
        end
        if k==16 then
            if v.binding then label("Press a key",853,nextY+37,500,accent,face(26,true)) end
            label("Current key",853,nextY+103,230,muted,small)
            label(v.activeKey,1089,nextY+103,297,white,small,1)
            return
        end
        -- Preview follows the description, even for the one-line settings.
        top+=math.min(0,nextY+33-461)*scale
        label("Preview",853,461,347,white,face(24,3))
        local x=1120
        if k>=3 and k<=8 then
            preview(x,650)
            if k>=5 then
                local n=if k==5 then (v.opacity-.2)/.8 elseif k==6 then (tonumber(opt[2]:match("%d+"))-15)/45
                    elseif k==7 then (v.nameSize-70)/60 else (v.nameHeight+20)/80
                image("swipe",870,705,503,12,.4,muted)
                if n>0 then image("swipe",870,704,503*n,14,.97,accent) end
                dot(874+492*n,711,12,white)
                label(({"20%","15 m","70%","-20"})[k-4],865,734,115,muted,face(18))
                label(({"100%","60 m","130%","+60"})[k-4],1262,734,115,muted,face(18),1)
            end
        elseif k==2 or k==12 or opt[1]=="Contract sites" then
            for _,d in ipairs({-174,-75,35,151}) do line(x+d,526,x+d+44,729,rule,8) end
            line(857,652,1383,573,rule,11)
            line(857,725,1383,646,rule,7)
            if k~=12 then
                content.emblems.mask(955,660,19,{.32,.87,1},night,rect,dot,line)
                if k==2 then badge("Planned",x,610,20) end
                if opt[2]:find("^All") then
                    content.emblems.draw("M7",1034,569,19,colors.M7,rect,dot,line)
                    content.emblems.draw("Crew",1280,650,19,mint,rect,dot,line)
                end
            elseif opt[2]=="On" then
                content.emblems.target(x,628,27,white,rect,dot,line)
            else
                rect(x-83,545,166,166,gold,83,.34)
                dot(x,628,19,gold)
                label("?",x-18,613,36,night,face(28,true),.5)
            end
        else
            local sample=({
                [10]={"BuckMe","Last credit   +$120"},[11]={"Search area","Look for the person in the letter."},
                [14]={"Menu open","New message from John Dog","Promotion, loss or revenge"},
                [13]={"Nova Auto Junkyard","GTA tasks 3   /   Regroup no","Defenders 8   /   Reassigned 0   /   Raiders 0"}})[k]
            if opt[2]=="Off" then label("Hidden during play",854,556,532,muted,small,.5)
            elseif k==9 then
                left+=925*scale top+=522*scale
                sites.draw({preview=true,id="M7",owner="M7",title="Nova Auto Junkyard",action="Alerted",status="Leader active",remaining=8},
                    face,width,rect,dot,line,label,content.emblems,colors,night,white,body,mint,red,gold)
            else
                for i,text in ipairs(sample) do
                    label(text,875,540+32*(i-1),490,if i==1 then white else body,face(if i==1 then 23 else 20,i==1))
                end
            end
        end
        return
    end
    if v.tree then
        personnel.familyView(v,rect,line,dot,label,paragraph,headingFit,face,width,badge,colors,ink,panel,rule,white,body,muted,
            selection,mint,red,gold,accent,lilac,officerPerk,Team.management,locator)
        finishMap() return
    end
    label(v.kicker,55,162,1300,mint,normal)
    label(v.title,55,216,1312,white,big)
    local y=304
    for i,s in ipairs(v.lines) do
            local active=not v.tabs and i==v.history
            if active then image("swipe",50,y+65,440,9,.95,accent) end
            paragraph(s,71,y+12,1290,body,normal,28,2)
            y+=78
    end
end

function Display.prepareInk(view)
    local c=view and view.open and view.canvas
    local v=c and c.active and c.focus==1 and c.views[1]
    if not v or not v.inbox then return end
    if not v.typeset then
        local valid=true
        local function advance(s,f)
            local n=length(s,f)
            if not n then valid=false return 0 end
            return n
        end
        local q=modules.paperWall.typeset(v,lettering,advance,Locale.text,1,true)
        if not valid then
            if v.scroll then v.scroll.layout=nil end
            return
        end
        v.typeset=q
    end
    local stack=v.stack
    return v.typeset.layout,stack and stack.previous and stack.flip==v.wallTime
end

function Display.draw(ui,v,angle)
    Display.beginText(ui)
    if v.open or v.talk then personnel.pointer.register(v) end
    if v.canvas then drawPage(ui,v,angle)
    else personnel.yard.transition(ui,v,angle,drawPage) end
    personnel.pointer.draw(ui,v)
end
-- Both layouts draw from the same bounded set of VISE fonts.
Display.classicFont=font
Display.classicPortrait=portrait
return Display

