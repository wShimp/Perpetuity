-- Screen placement and direction must stay in sync through the whole branch.
local y=require("../src/yard")
local function route(old,new,dx,dy)
    local x,z=y.travel(old,new)
    assert(x==dx and z==dy,"unexpected travel "..x..", "..z)
    x,z=y.travel(new,old)
    assert(x==-dx and z==-dy,"Back did not retrace the arrival")
end
local hub={tabs=true,tab=1,wall=true,open=true,wallTime=1}
local slots={[1]={-1,-1},[3]={-1,0},[4]={-1,1},[5]={1,-1},[6]={1,0},[7]={1,1}}
local function view(tab,t)
    t=t or {} t.tab=tab t.open=true t.wall=true t.wallTime=1
    return t
end
for id,d in pairs(slots) do route(hub,view(id),d[1],d[2]) end
local contracts=view(1,{pane="actions"})
route(contracts,view(1,{pane="text"}),0,-1)
route(contracts,view(1,{pane="list"}),0,0)
route(contracts,view(1,{pane="actions",credit="$1500 paid"}),0,0)
route(view(3,{team={tab=1}}),view(3,{team={tab=6,cursor=6}}),0,0)
route(view(3,{team={tab=6,cursor=6}}),view(3,{team={tab=6,style=true}}),0,0)
route(view(4,{atlas={}}),view(4,{explore={}}),1,0)
route(view(4,{explore={}}),view(4,{ops={}}),0,1)
route(view(4,{ops={}}),view(4,{ops={},siteAction=2}),-1,0)
route(view(5),view(5,{filterCursor=1}),0,0)
route(view(5),view(5,{find={col=2}}),0,0)
route(view(5,{find={col=3}}),view(5,{find={col=3,choice=1}}),0,0)
route(view(5,{record=true}),view(5,{inspect={}}),1,0)
route(view(6),view(6,{linkedHeadline="Turf"}),1,0)
route(view(7),view(7,{featureGroups={}}),0,1)
route(view(7,{settings={},selected=1}),view(7,{settings={},selected=14}),0,0)
local count=0
for _,n in ipairs({1,2,3,4,6,8,11}) do
    local points=y.spots(n)
    local reachable={}
    local function visit(i)
        if i then
            if reachable[i] then return end
            reachable[i]=true
        end
        for _,v in ipairs({{-1,0},{1,0},{0,-1},{0,1}}) do visit(y.aim(n,i,v[1],v[2],false)) end
    end
    visit(nil)
    for i,p in ipairs(points) do
        local x,z=(p[1]-720)/510,(p[2]-426)/300
        assert(y.aim(n,nil,x,z,true)==i and reachable[i])
        assert(y.spots(n)[i]==p,"wheel moved")
        count+=1
    end
end
-- Exercise the same scissor and translation calls the running HUD uses.
local clips,calls=0,{}
local overlay={
    push_clip_rect=function(x,b,w,h)
        assert(x>=0 and b>=0 and x+w<=1600 and b+h<=900 and w>0 and h>0)
        clips+=1
    end,
    pop_clip_rect=function() clips-=1 end,
    viewport_size=function() return 1600,900 end,
    draw_rect=function() end,
    draw_line=function(x,b,u,v) assert(x+30==u and b-50==v) end,
    draw_text=function(x,b) table.insert(calls,{x,b}) end,
    draw_image=function() return true end,
}
local function draw(ui)
    ui.draw_text(800,450,"focus")
    ui.draw_line(300,400,330,350)
end
local function render(t,layer)
    layer.wallTime=t
    table.clear(calls)
    y.transition(overlay,layer,0,draw)
    assert(clips==0)
end
for id,d in pairs(slots) do
    local page=view(id)
    render(0,{}) render(.1,hub) render(1,page)
    render(1.125,page)
    assert(#calls==2)
    assert(calls[1][1]==800-800*d[1] and calls[1][2]==450-450*d[2])
    assert(calls[2][1]==800+800*d[1] and calls[2][2]==450+450*d[2])
    render(1.4,page) assert(#calls==1 and calls[1][1]==800)
    render(1.5,hub) render(1.61,hub)
    local a,b=calls[1][1],calls[1][2]
    render(1.61,page)
    assert(calls[2][1]==a and calls[2][2]==b,"reversal jumped")
    render(2,page) assert(#calls==1)
end
print("PASS 6 two-way wall slides and interrupted reversals, nested travel, keyboard and analog aiming",count)
