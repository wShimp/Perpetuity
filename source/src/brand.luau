-- A compact pen drawing for the corner of the menu. All curves are sampled
-- once. The renderer only needs the same lines and fills as the rest of F3.
local paths={}
local function stroke(p)
    local x,y,w=p[1],p[2],p[3]
    for j=4,#p,5 do
        local cx,cy,u,z,k=p[j],p[j+1],p[j+2],p[j+3],p[j+4]
        local px,py=x,y
        for i=1,4 do
            local t=i*.25
            local s=1-t
            local a,b=s*s*x+2*t*s*cx+t*t*u,s*s*y+2*t*s*cy+t*t*z
            table.insert(paths,{px,py,a,b,w*s+k*t})
            px,py=a,b
        end
        x,y,w=u,z,k
    end
end
-- P and a single linked lowercase hand, rising slightly over the horizon.
stroke{16,51,2, 17,31,49,27,3, 71,25,61,43,5, 53,56,31,55,2}
stroke{46,33,4, 37,44,25,76,6, 22,82,20,80,1}
local function e(x,y)
    stroke{x-3,y-1,2, x+14,y-7,x+14,y-16,3, x+13,y-21,x+5,y-13,4, x-6,y+4,x+9,y,3, x+13,y-1,x+19,y-9,2}
end
e(44,68)
stroke{63,59,2, 71,45,66,47,3, 61,52,75,50,3, 63,72,79,57,3}
stroke{85,45,4, 75,65,70,81,5, 68,85,66,85,1}
stroke{78,58,2, 93,36,94,48,4, 94,58,82,63,4, 90,65,98,56,2}
e(98,62)
local function cross(x,y)
    stroke{x-2,y-7,2, x+11,y-30,x+12,y-29,4, x-13,y+18,x+8,y-1,4, x+11,y-4,x+13,y-7,2}
    stroke{x-4,y-18,2, x+2,y-19,x+19,y-21,2}
end
cross(117,60)
stroke{131,42,4, 116,73,137,49,4, 140,44,142,41,4, 130,69,149,48,3}
stroke{153,39,4, 139,68,161,46,3}
stroke{156,33,4, 157,32,158,30,4}
cross(162,55)
stroke{176,36,4, 162,68,184,43,4, 187,39,189,35,4, 174,70,165,72,5, 155,72,169,60,2, 187,48,200,38,2}
stroke{42,79,1, 89,63,161,62,4, 113,62,63,75,1}
local shade={.09,.06,.06}
local sun={}
for y=8,93,3 do
    local t=(y-8)/85
    local dx=math.sqrt(47^2-(y-54)^2)
    if y<47 or (y-47)%9<=3 then
        table.insert(sun,{100-dx,y,2*dx,if y<47 then 3.1 else 2.8,{1,.74-.48*t,.34+.09*t}})
    end
end
local function palm(line,x,y,size,c)
    local function mark(a,b,u,v,w)
        line(x+a*size,y+b*size,x+u*size,y+v*size,c,size*w)
    end
    mark(0,0,-6,26,3) mark(-6,25,-9,56,4)
    for _,p in ipairs({{-12,-14,-25,-5},{-16,-5,-24,12},{-12,6,-12,19},{5,-17,18,-13},{12,-8,23,4},{10,4,14,18},{1,-10,-4,-20}}) do
        mark(0,0,p[1]*.7,p[2]*.75,4)
        mark(p[1]*.7,p[2]*.75,p[1],p[2],3)
        mark(p[1],p[2],p[3],p[4],1.6)
    end
end
return function(rect,dot,line,night,white)
    for _,r in ipairs(sun) do rect(r[1],r[2],r[3],r[4],r[5]) end
    palm(line,79,26,.92,night)
    palm(line,122,32,.57,night)
    for _,p in ipairs(paths) do line(p[1]+6,p[2]+2,p[3]+6,p[4]+2,shade,p[5]+2.5) end
    for _,p in ipairs(paths) do line(p[1]+5,p[2],p[3]+5,p[4],white,p[5]) end
end
