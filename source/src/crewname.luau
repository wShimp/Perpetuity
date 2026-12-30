-- Directions and confirm operate the same keyboard on every device.
local Name={}
local limit=22
local rows={"1234567890","QWERTYUIOP","ASDFGHJKL'","ZXCVBNM-.,","!@$&()_+?="}
local actions={"Case","Space","Backspace","Cancel","Save"}
local last=#rows+1

function Name.clean(value)
    if type(value)~="string" then return "" end
    local s=value:gsub("[^%w '.,!@$&()_+?=%-]",""):gsub(" +"," "):gsub("^ ","")
    return (s:sub(1,limit):gsub(" $",""))
end

function Name.open(currentName)
    return {text=if currentName=="Your crew" then "" else Name.clean(currentName),
        row=2,col=1,upper=true}
end

local function edit(s,key)
    if key=="Cancel" then return false end
    if key=="Save" then
        local text=Name.clean(s.text)
        if text~="" then return text end
        s.warning=if s.pet then "Enter a name first" else "Enter a crew name first"
    elseif key=="Case" then s.upper=not s.upper
    elseif key=="Backspace" then
        s.text=s.text:sub(1,-2)
        s.warning=nil
    else
        if key=="Space" then key=" " end
        if key==" " and (s.text=="" or s.text:sub(-1)==" ") then return nil end
        if #s.text>=(if s.pet then 18 else limit) then
            s.warning="Name is full"
        else
            s.text..=key
            s.warning=nil
        end
    end
    return nil
end

local function keyAt(s,row,col)
    if row==last then return actions[col] end
    local key=rows[row]:sub(col,col)
    return if s.upper then key else key:lower()
end

function Name.navigate(s,dx,dy,enter)
    if enter then return edit(s,keyAt(s,s.row,s.col)) end
    -- Action keys span two columns. Preserve the exact column on a
    -- vertical round trip so a quick trip to Space doesn't drift left.
    local row=(s.row-1+dy)%last+1
    if row==last and s.row~=last then
        s.side=(s.col-1)%2
        s.col=math.ceil(s.col/2)
    elseif row~=last and s.row==last then
        s.col=2*s.col-1+s.side
    end
    s.row=row
    s.col=(s.col-1+dx)%(if row==last then #actions else #rows[row])+1
    return nil
end

function Name.draw(s,rect,dot,line,label,paragraph,face,heading,colors,night,rule,white,muted,pink,mint,lilac,image,hit)
    local limit=if s.pet then 18 else limit
    local x,w=120,1200
    label(s.warning or "Select letters below",x+23,146,w-54,
        if s.warning then pink else muted,face(26,2))
    if image then
        image("swipe",x+20,261,math.max(120,34*#s.text),10,.95,pink)
        image("swipe",x+19,270,math.max(85,20*#s.text),3,.87,pink)
    end
    label(if s.text=="" then (if s.pet then "Guard dog" else "Your crew") else s.text,x+24,209,w-200,
        if s.text=="" then muted else white,face(37,true),0,s.text~="")
    label(tostring(#s.text).." / "..limit,x+w-144,220,120,
        if #s.text==limit then pink else muted,face(20,true),1)
    -- Keep upper and lower case distinct while typing.
    local letters,commands=face(31,3),face(24,3)
    for row=1,last do
        local command=row==last
        local count=if command then #actions else #rows[row]
        local step=(w+8)/count
        local y=296+(row-1)*74+(if command then 12 else 0)
        for col=1,count do
            local key=keyAt(s,row,col)
            local selected=row==s.row and col==s.col
            local left=x+(col-1)*step
            if s.pet and hit then hit("key:"..row..":"..col,left,y,step,70) end
            if selected then
                if image then image("burst",left+4,y-5,step-17,79,.8,pink) end
                line(left+21,y+61,left+step-19,y+56,white,3)
            end
            local drift=if command then 0 else (row*5+col*7)%9-4
            local color=if selected then white elseif key=="Save" then mint
                elseif command then lilac else white
            label(key,left+8,y+11+drift,step-24,color,if command then commands elseif key:match("^%p$") then face(34,true) else letters,.5)
        end
    end
end

return Name
