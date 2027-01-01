-- One row of categories, with the live settings painted directly underneath.
local O={}
local sandbox=if Extended then Extended.sandbox else require("./sandbox")
local tabs={"Gameplay","Display","Alerts & jobs","System","Sandbox"}
local groups={{},{23,2,30,31,3,4,5,6,7,8,13,21},{9,10,11,12,14,20,24,25,26,27},{15,16,17,18,19,22,28},{}}
for i=1,sandbox.count do groups[5][i]=i end
for i=1,18 do groups[1][i]=i end
function O.cancel(ui)
    ui.setting=nil ui.binding=nil ui.bindError=nil ui.direct=nil ui.optionError=nil
    ui.restartConfirm=nil ui.radioError=nil ui.featureError=nil
end
local function category(ui,n)
    O.cancel(ui)
    ui.category=n ui.features=if n==1 then 1 else nil
    ui.option=groups[n][1] ui.atTab=true
end
local start,length=830,500
function O.input(ui,dx,dy,enter)
    local p=ui.pointer
    local id=if p.free then p.hover or "" else ""
    local tab=tonumber(id:match("^cat:(%d+)$"))
    local row=tonumber(id:match("^opt:(%d+)$"))
    if enter and tab then category(ui,tab) return 0,0,false end
    local n=ui.category
    local rows=groups[n]
    local k=ui.features or ui.option
    local slider=p.slider or (enter and tonumber(id:match("^range:(%d+)$")))
    if slider and slider==k and n==2 then
        ui.direct={fraction=math.clamp((p.x-start)/length,0,1),drag=p.grip}
        ui.atTab=nil ui.changed=true
        return 0,0,false
    end
    if enter and not ui.features then
        local field,i=id:match("^value:(%d+):(%d+)$")
        local browse=tonumber(id:match("^source:(%d+)$"))
        if (field and tonumber(field)==k) or (browse and k==19) then
            ui.direct={index=browse or tonumber(i),browse=browse}
            ui.atTab=nil
            return 0,0,false
        end
        if id=="choice:confirm" and k==19 and ui.setting and ui.setting.confirm then return 0,0,true end
    end
    if ui.setting and dy==0 and not (enter and row and row~=k) then
        return dx,0,enter and not p.free
    end
    if dx~=0 then
        category(ui,math.clamp(n+dx,1,#tabs))
        return 0,0,false
    elseif ui.atTab and not p.free then
        if dy>0 or enter then ui.atTab=nil end
        return 0,0,false
    elseif dy~=0 then
        O.cancel(ui)
        local j=(table.find(rows,k) or 1)+dy
        if j<=0 then ui.atTab=true return 0,0,false end
        row=rows[math.min(#rows,j)]
    elseif p.free and not row then return 0,0,false end
    if row and table.find(rows,row) then
        ui.atTab=nil
        if row~=k then O.cancel(ui) end
        if ui.features then ui.features=row else ui.option=row end
    end
    return 0,0,enter
end
function O.view(ui,v)
    v.category=ui.category or 1 v.atTab=ui.atTab
    v.radioError=ui.radioError
    if not ui.pointer.free then
        ui.pointer.focus=if ui.atTab then "cat:"..v.category elseif v.confirm then "choice:confirm"
            elseif ui.setting and v.choices then "value:"..v.selected..":"..v.index else "opt:"..v.selected
    end
end
local mint,pale,white,amber={.14,1,.66},{.75,.91,.84},{1,.98,.91},{1,.78,.25}
function O.draw(v,line,label,face,paragraph,image,control,dot,preview)
    if not v.settings or not v.category then return false end
    if not image("tag5",21,38,255,106,1,mint) then label("Options",15,68,250,mint,face(46,3)) end
    local hover=v.pointer and v.pointer.hover
    for i,title in ipairs(tabs) do
        local x=277+(i-1)*229
        local id="cat:"..i
        v.hit(id,x,59,224,85)
        local active=i==v.category
        local size=if i==3 then 26 else 32
        label(title,x,78+(39-size)*.5,224,if hover==id then amber elseif active then mint else white,face(size,3),.5)
        if active then line(x+25,132,x+200,124,mint,5) end
        if hover==id then line(x+53,136,x+183,131,amber,3) end
    end
    local group=groups[v.category]
    local step=math.min(64,621/#group)
    -- Left-align values beside their labels. Allow room for translated
    -- names in Alerts and longer status text in Display and System.
    local value=({415,441,485,427,488})[v.category]
    local edge=({556,749,703,736,731})[v.category]
    local keyFont=face(if v.category==2 or v.category==3 or v.category==5 then 24 else 26,true)
    for j,i in ipairs(group) do
        local y=178+(j-1)*step
        local item=v.settings[i]
        if not item then continue end
        local active=i==v.selected and not v.atTab
        local bottom=y+15+step/2
        v.hit("opt:"..i,28,bottom-step,edge-28,step)
        local over=hover=="opt:"..i
        local shade=if active and v.editing or over and not active then amber else mint
        if active then
            line(32,y+7,44,y+15,shade,4) line(44,y+15,33,y+23,shade,4)
            line(54,bottom-1,edge-9,bottom-3,shade,3)
            line(value-15,bottom-1,edge-2,bottom-5,shade,2,.8)
        else
            line(60,bottom-1,edge-10,bottom-2,if over then amber else pale,1.4,if over then 1 else .34)
        end
        label(item[1],62,y,value-80,if active or over then shade else white,keyFont)
        local toggle=(v.sandbox and i<sandbox.count) or v.category==1 or (v.category==3 and i~=25) or v.category==2 and (i==2 or i==13 or i==21 or i==30 or i==31)
        if dot and toggle then
            local on=item[2]=="On" or item[2]=="Known sites" or item[2]=="Discovered only"
            local ink=if over then amber elseif on then mint else pale
            line(value+10,y+15,value+37,y+15,ink,6,.65)
            dot(value+(if on then 37 else 10),y+15,10,ink)
            label(item[2],value+57,y+3,edge-value-60,if active then shade else pale,face(20))
        else label(item[2],value,y+3,edge-value-9,if active then shade else pale,face(22)) end
    end
    local item=v.settings[v.selected]
    label(item[1],798,199,596,mint,face(33,3))
    if v.choices or v.range or v.selected==19 then
        paragraph(item[3] or "",800,255,588,white,face(21),27,7)
    else paragraph(item[3] or "",800,273,548,white,face(24),34,8) end
    if v.update then
        local u=v.update
        label("Installed",800,449,232,mint,face(22,true))
        label(v.installed.." Alpha",1040,449,300,white,face(21),1)
        label("Latest release",800,490,232,mint,face(22,true))
        label(u.latest or "Unknown",1040,490,300,white,face(21),1)
        if u.notes then
            label("Release notes",800,555,522,mint,face(22,true))
            paragraph(u.notes,800,598,539,white,face(20),25,8)
        end
    end
    if v.optionError then
        label("Could not save. Try again.",800,786,595,amber,face(23,true))
    elseif v.featureNote or v.radioError then
        paragraph(v.featureNote or "Could not save. Try again.",800,558,555,amber,face(21,true),29,3)
    end
    if v.binding then
        label("Press a key",800,493,570,amber,face(38,3))
        label("Esc to cancel",800,563,555,pale,face(23))
    elseif v.bindError and v.selected==16 then
        label("Could not save. Try again.",800,493,570,amber,face(25,true))
    elseif v.range then
        local k=v.selected
        local id="range:"..k
        local y,n=697,#v.range
        local tip=start+length*(v.index-1)/(n-1)
        local tone=if hover==id or v.editing then amber else mint
        v.hit(id,start-22,y-35,length+44,70)
        line(start,y,start+length,y,pale,4,.6)
        if tip>start then line(start,y,tip,y,tone,6) end
        local unit=if k==6 then " m" elseif k==8 then "" else "%"
        for i,value in ipairs(v.range) do
            local x=start+length*(i-1)/(n-1)
            line(x,y-10,x,y+10,if i<=v.index then tone else pale,2)
            if i==1 or i==n or k==6 or i==v.index then
                local s=(if k==8 and value>0 then "+" else "")..value..unit
                label(s,x-51,y+22,102,if i==v.index then tone else pale,face(19,i==v.index),.5)
            end
        end
        dot(tip,y,13,tone) dot(tip,y,6,white)
    elseif v.choices then
        local n=#v.choices
        local first=1+math.floor((v.index-1)/6)*6
        for i=first,math.min(first+5,n) do
            local x=800+(i-first)%2*300
            local y=455+math.floor((i-first)/2)*52
            local id="value:"..v.selected..":"..i
            local ink=if hover==id then amber elseif i==v.index then mint else pale
            v.hit(id,x,y-9,294,47)
            if dot then
                dot(x+13,y+13,10,ink) dot(x+13,y+13,7,{.02,.08,.07})
                if i==v.index then dot(x+13,y+13,5,ink) end
            end
            label(v.choices[i],x+33,y,260,ink,face(26,2),0,v.selected==18)
        end
        if v.selected==19 then
            local function source(id,s,x)
                v.hit(id,x,612,262,47)
                label(s,x,618,262,if hover==id then amber else pale,face(23,true),.5)
            end
            if first>1 then source("source:"..(first-1),"Previous",803) end
            if first+5<n then source("source:"..(first+6),"Next",1100) end
            if v.confirm and not v.problem then
                v.hit("choice:confirm",841,670,491,67)
                label("Confirm",841,681,491,if hover=="choice:confirm" then amber else mint,face(35,3),.5)
            end
        end
    end
    if preview and v.category==2 and v.selected>=3 and v.selected<=8 then
        label("Preview",799,if v.range then 458 else 566,372,white,face(25,3))
        preview(1080,if v.range then 628 else 742)
    end
    control(24,848,342,if v.buttons then v.buttons.back else "Backspace",v.back or "Wall",mint)
    control(374,848,336,"Left / Right",if v.editing then "Change" else "Category",mint)
    control(718,848,332,"Up / Down","Setting",mint)
    control(1074,848,320,if v.buttons then v.buttons.accept else "Enter",v.primary or "Select",mint,1)
    return true
end
return O
