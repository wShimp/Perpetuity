-- Bold 8x8 silhouettes survive radar scale. Each is cut out of a field
-- in the same color as the family in Operations. Different marks and
-- outlines distinguish owners even where the tints look alike.
local crests={
    War={"circle"},
    Encounter={"circle",0x3C,0x7E,0x66,0x0E,0x18,0x00,0x18,0x18}, -- ?
    Bodyguard={"shield",0x18,0x3C,0x3C,0x18,0x00,0x7E,0xFF,0x3C},
    Aid={"shield",      0x18,0x18,0x18,0xFF,0xFF,0x18,0x18,0x18},
    --                 top row to bottom, high bit at left
    S4S={"rounded",   0x66,0x66,0x66,0x7F,0x7F,0x06,0x06,0x06}, -- 4
    M7={"diamond",    0xFF,0xFF,0x07,0x0E,0x1C,0x38,0x70,0x60}, -- 7
    Kingfishers={"shield",0x18,0x99,0xDB,0xFF,0x7E,0x7E,0x00,0x7E}, -- crown
    FinalChapter={"circle",0xC3,0xE7,0x7E,0x3C,0x3C,0x7E,0xE7,0xC3}, -- crossed bars
    Kolt={"hexagon",  0xC3,0xC7,0xCE,0xFC,0xFC,0xCE,0xC7,0xC3}, -- K
    Polilla={"rounded",0x81,0xC3,0xFF,0x7E,0x3C,0x7E,0x66,0x42}, -- moth
    PTT={"circle",    0xFF,0xFF,0x00,0x7E,0x7E,0x00,0x3C,0x3C}, -- three stripes
    Guardia={"shield",0x7E,0xFF,0xC0,0xDF,0xDF,0xC3,0xFF,0x7E}, -- G
    Independent={"hexagon",0x18,0x3C,0x66,0xC3,0xC3,0x66,0x3C,0x18},
    Vacant={"rounded",0x00,0x00,0x00,0x7E,0x7E,0x00,0x00,0x00},
    Crew={"hexagon",  0x7F,0x7E,0x7C,0x7E,0x7F,0x60,0x60,0x60}, -- pennant
    Home={"shield",   0x18,0x7E,0xE7,0x81,0x18,0x7E,0xE7,0x81},
    Planned={"circle",0x3C,0x3C,0x3C,0x18,0x18,0x00,0x18,0x18}, -- raid alert
    Takeover={"circle",0x18,0x18,0x18,0x18,0x1C,0x0E,0x07,0x02}
}

-- At radar size use the full 24-pixel grid for the crossed flags.
-- Coordinates use the same slant and pennant placement as the HUD.
local function flags(bg,fg)
    local pixels={}
    for j=1,24 do
        local row={}
        local y=j-12.5
        for k=1,24 do
            local x=k-12.5
            local pole=math.abs(math.abs(x)-math.abs(y)*.65)<1.45 and math.abs(y)<11
            local a=math.abs(x)+.65*y
            local b=y-.65*math.abs(x)
            local cloth=a>=0 and a<=8.7 and b>=-11.2 and b<=-4.3
            row[k]=if pole or cloth then fg else bg
        end
        pixels[j]=table.concat(row)
    end
    return table.concat(pixels)
end
local function draw(id,x,y,r,c,rect,dot,line,pin)
    local art=if type(id)=="table" then id else crests[id]
    if not art then return end
    local shape=art[1]
    local dark={.063,.098,.149}
    if pin then
        local edge={1,.965,.808}
        dot(x,y,r+2,edge)
        for k=0,3 do
            local d=r*(4-k)/7
            rect(x-d,y+r*.76+k*r*.14,2*d,r*.18,edge)
        end
        shape="circle"
    end
    if shape=="diamond" or shape=="shield" or shape=="hexagon" then
        for k=-8,7 do
            local d=math.abs(k+.5)/8
            local w=if shape=="diamond" then r*1.18*(1-d) elseif shape=="hexagon" then r*math.min(1,1.95-1.62*d)
                else r*math.min(1,if k>0 then 1.56-1.47*d else 1.6-.92*d)
            rect(x-w,y+k*r/8,2*w,r/8+.45,c)
        end
    else rect(x-r,y-r,2*r,2*r,c,if shape=="rounded" then r*.42 else r) end
    local unit=r*(if shape=="diamond" then .155 elseif shape=="circle" or shape=="shield" then .177 else .195)
    for j=1,8 do
        local n,first=art[j+1],nil
        for k=0,8 do
            if k<8 and bit32.extract(n,7-k)==1 then
                if not first then first=k end
            elseif first then
                rect(x+(first-4)*unit,y+(j-5)*unit,(k-first)*unit+.2,unit+.3,dark)
                first=nil
            end
        end
    end
end
local function target(x,y,r,white,rect,dot,line)
    local red={.83,.19,.24}
    dot(x,y,r,red)
    dot(x,y,r*.61,white) dot(x,y,r*.45,red)
    local p,q=r*.78,r*.34
    line(x-p,y,x-q,y,white,r*.12) line(x+q,y,x+p,y,white,r*.12)
    line(x,y-p,x,y-q,white,r*.12) line(x,y+q,x,y+p,white,r*.12)
    dot(x,y,r*.12,white)
end
local function mask(x,y,r,bg,c,rect,dot,line)
    dot(x,y,r,bg)
    rect(x-r*.47,y-r*.69,.94*r,1.35*r,c,.43*r)
    rect(x-r*.34,y+r*.24,.68*r,.48*r,c,.12*r)
    for n=-1,1,2 do
        line(x+n*.36*r,y-.22*r,x+n*.08*r,y-.13*r,bg,r*.15)
    end
    rect(x-r*.23,y+.15*r,.46*r,.16*r,bg,r*.06)
end
return {art=crests,flags=flags,draw=draw,preview=draw,target=target,mask=mask}
