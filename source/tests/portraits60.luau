-- No game, storage or renderer dependency. Validate ownership and resource lifetime.
local Portrait=require("../src/portrait")
local created,released,uploads,drawn,canvas,buf,first=0,0,0,0
local fail=false
local api={}
function api.canvas_create(w,h)
    assert(not canvas and w==192 and h==240)
    created+=1
    canvas=created
    return canvas
end
function api.canvas_update(handle,pixels)
    assert(handle==canvas and buffer.len(pixels)==184320)
    assert(not buf or pixels==buf)
    buf=pixels
    uploads+=1
    return not fail
end
function api.canvas_draw(handle,x,y,w,h)
    assert(handle==canvas and w==192 and h==240)
    drawn+=1
    return true
end
function api.canvas_destroy(handle)
    assert(handle and handle==canvas)
    released+=1
    canvas,buf=nil,nil
    return true
end
local function recipe(id)
    return {schema=1,verified=true,owner="A",generation=1,uid=id,revision=1,
        paper=0x3490ae,skin=0xb57554,light=0xdab07e,shadow=0x612a22,
        hair=0x231313,shirt=0x278392,cut="short",beard=false}
end
local p=Portrait.new(api)
local a,b=recipe(19),recipe(20)
b.cut="long"
local function draw(d) return p.draw(d,0,0,192,240) end
for i=1,1000 do
    local d=if i%2==0 then a else b
    p.tick(i*16,"A",1,d.uid,d)
    assert(not draw(d))
end
assert(created==0)
p.tick(16120,"A",1,19,a)
assert(draw(a) and not draw(b))
first=buffer.tostring(buf)
for i=1,120 do p.tick(16120+16*i,"A",1,19,a) end
assert(uploads==1)
p.tick(20000,"A",1,20,b)
assert(not draw(a) and not draw(b))
p.tick(20120,"A",1,20,b)
assert(draw(b) and first~=buffer.tostring(buf))
p.tick(21000,"A",1,19,a)
p.tick(21120,"A",1,19,a)
assert(draw(a) and first==buffer.tostring(buf) and created==1)
a.revision=2
a.beard=true
assert(not draw(a))
p.tick(22000,"A",1,19,a)
p.tick(22120,"A",1,19,a)
assert(draw(a) and first~=buffer.tostring(buf))
p.tick(23000,"B",1,19,a)
assert(not draw(a) and not canvas)
for k=1,100 do
    p.tick(0,"A",1,19,a)
    p.tick(120,"A",1,19,a)
    assert(draw(a))
    p.close() p.close()
    assert(not draw(a) and created==released)
end
fail=true
p.tick(0,"A",1,19,a)
p.tick(120,"A",1,19,a)
assert(not draw(a))
p.tick(200,"A",2,19,a)
assert(not canvas)
for _,d in ipairs({{}, {schema=2}, recipe(20),false}) do
    p.tick(0,"A",1,19,d)
    p.tick(120,"A",1,19,d)
    assert(not draw(d) and not canvas)
end
assert(created==released and drawn==104)
print("PASS portrait identity, coalescing, reuse, invalidation and cleanup")
