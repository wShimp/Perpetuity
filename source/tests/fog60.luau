local M=require("../src/paintmap")
local geo=require("../src/siteview")
local sites=require("../src/catalog").sites
local p={x=-2722,y=1084,z=2}
local f
local function query(name,sig,x,y,z,area)
    assert(name=="MAP::_IS_LOCATION_REVEALED_IN_FOW_AREA" and sig=="v3,u32->b" and z==2 and area==0)
    return x< -2722
end
for _=1,201 do f=M.survey(f,query,geo,p,true) end
local r=M.runs(f)
assert(#r==1 and r[1][1]==0 and r[1][2]==0 and r[1][3]==152 and r[1][4]==380)
for _=1,201 do f=M.survey(f,function()return true end,geo,p,true) end
assert(#M.runs(f)==1 and M.runs(f)[1][3]==304)
local fallback=M.survey(nil,function()return nil end,geo,p,false)
assert(fallback.unsupported and #M.runs(fallback)==1 and M.runs(fallback)[1][3]==12)
local x,y=geo.project(sites[1])
local cam={x=x,y=y,z=8}
assert(not M.target(cam,geo,sites,{}))
assert(M.target(cam,geo,sites,{true})==1)
print("Fog sampling, merging, fallback and hidden cursor targets OK")
