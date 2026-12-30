-- The accelerated paths must match the original drawing and input semantics.
local P=require("../src/wallpointer")
local F=require("../src/figure")
local Map=require("../src/paintmap")
local controls=require("../src/controlpass")
local frame,calls=17,0
local block=controls({native={call=function(name)
    if name=="MISC::GET_FRAME_COUNT" then return frame end
    calls+=1
end}},error)
block(12)
local batch=calls
assert(batch>150)
block(12) assert(calls==batch)
frame+=1
block(12) assert(calls==2*batch)
block(13) assert(calls==3*batch)
frame=nil
block(13) block(13) assert(calls==5*batch)
frame=0
block(13) block(13) assert(calls==7*batch)
local c=P.canvas()
local q=P.new(false)
c.states[5]={pointer=q}
P.select(c,5)
local v={canvas=c,pointer=c.pointer}
P.register(v)
for i=1,195 do v.hit("old"..i,80,0,80,40,5) end
assert(#q.hits==195 and #q.hitPool==160)
local slot=q.hits[1]
P.register(v)
v.hit("new",140,40,160,32,5)
v.hit("hidden",140,40,160,32,4)
assert(#q.hits==1 and q.hits[1]==slot and slot.id=="new" and slot.w==80)
local cam=Map.open(10)
assert(not Map.settled(cam,q,10.15))
cam.z=2
q.x,q.y=710,600
assert(Map.settled(cam,q,11))
for _,p in ipairs({{455,600},{1040,600},{710,70},{710,810}}) do
    assert(not Map.settled(cam,{x=p[1],y=p[2]},11))
end
local function skip() end
local total=0
for _,scale in ipairs({.8,1.2,2.4}) do
    local ox,oy=31,5
    local lines={}
    local function stroke(...) table.insert(lines,{...}) end
    local function line(x,y,a,b,c,w)
        stroke(x*scale+ox,y*scale+oy,a*scale+ox,b*scale+oy,c[1],c[2],c[3],1,math.max(1,(w or 1)*scale))
    end
    for _,zoom in ipairs({1,2.5,1}) do
        for _,angle in ipairs({0,1.27,3.8}) do
            local record={region="Head",bone=31086}
            lines={}
            F.draw(line,skip,skip,467,143,427,586,record,false,false,angle,zoom)
            local expected=lines
            lines={}
            F.draw(line,skip,skip,467,143,427,586,record,false,false,angle,zoom,stroke,ox,oy,scale)
            assert(#lines==#expected and #lines>100)
            for i,row in ipairs(lines) do
                for j=1,9 do assert(math.abs(row[j]-expected[i][j])<.000001) end
            end
            total+=#lines
        end
    end
end
print("PASS frame guards, pooled hit targets, map edge pan and matching wireframe lines",total)
