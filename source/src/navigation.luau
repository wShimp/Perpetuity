-- A single arc tracks where the player is, across every destination.
return function(v,tabs,rect,dot,line,label,face,ink,muted,white,selection,accent,rail,order)
    local gold={1,.69,.34}
    local a,b=(if v.buttons then v.buttons.tabs else "Q / E"):match("(%w+)%s*/%s*(%w+)")
    local index=table.find(order,v.tab) or 1
    local function mark(i)
        return 230+(i-1)*168,-16+math.abs(i-3.5)^2*5
    end
    label("P E R P E T U I T Y",40,-53,315,white,face(27,2))
    label(a or "Q",20,15,76,gold,face(20,true),.5)
    label(b or "E",1318,34,76,gold,face(20,true),.5)
    local u,z=110,32
    for i,id in ipairs(order) do
        local x,y=mark(i)
        line(u,z,x,y,rail,1.7)
        u,z=x,y
        label(tabs[id],x-80,y+24,160,if id==v.tab then gold else muted,face(if id==v.tab then 34 else 24,2),.5)
    end
    line(u,z,1304,32,rail,1.7)
    for i,id in ipairs(order) do
        local x,y=mark(i)
        if index==i then
            line(x-22,y,x+22,y,gold,1.5)
            line(x,y-17,x,y+16,gold,1.5)
            dot(x,y,8,gold) dot(x,y,3,ink)
        else dot(x,y,4,muted) end
    end
    line(28,795,1412,795,rail,1.2)
end
