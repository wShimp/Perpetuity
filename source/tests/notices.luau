-- Standalone, no game process or sound device. The native audio mock
-- verifies only when and which file the runner would be asked to play.
local N=require("../src/notices")
local function fresh()
    local w={t=100,news={{who="Death",text="Old report."}},options={alerts=true},links={
        {uid=3,name="Ari",loss="Noah",lossAt=47,blames=true},{uid=4,name="Bo",crossed=true}}}
    local rt={notices={}}
    local f={w=w,rt=rt,ui={},vise={audio={}},sounds={}}
    local roles={}
    function rt.deathRole(uid) return roles[uid] end
    function f.vise.audio.play(path)
        table.insert(f.sounds,path)
        return true
    end
    function f.add(k,body,seconds)
        table.insert(rt.notices,{title=k,body=body,remaining=(seconds or 5)+3})
        return rt.notices[#rt.notices]
    end
    function f.post(k,body,feed,brief,role)
        local uid=if role then #w.news+1 else nil
        if uid then roles[uid]=role end
        table.insert(w.news,1,{who=k,text=body,brief=brief,time=w.t,actor=uid})
        if feed then return f.add(k,body) end
        return nil
    end
    function f.tick(dt)
        w.t+=dt or .1
        N.tick(f.vise,w,rt,f.ui,f.add)
    end
    function f.check(key,count)
        assert(#f.sounds==count and f.sounds[count]=="InPerpetuityAudio/"..key..".wav",table.concat(f.sounds,", "))
    end
    function f.open() N.menu(f.vise,w,rt) end
    N.reset(w,rt)
    return f
end

do
    local f=fresh()
    f.tick(4)
    assert(#f.rt.notices==0 and #f.sounds==0)
    f.open()
    f.open()
    f.check("menu",1)
    local offer=f.add("New message from John Dog","A contract.")
    offer.offer={active=false}
    f.ui.open=true
    f.tick(4)
    f.check("menu",1)
    f.ui.open=false
    f.tick()
    f.check("contract",2)
    f.tick(6)
    f.check("contract",2)
    assert(offer.heard and offer.motif=="contract")
    f.w.options.sounds=false
    f.open()
    f.post("Promotion","Drew is now Captain at the docks.")
    f.tick()
    assert(#f.sounds==2 and f.rt.notices[2].motif=="promotion")
    f.w.options.sounds=true
    f.tick(8)
    f.check("contract",2)
    local old=f.w.news
    f.w.news=table.clone(old)
    table.insert(f.w.news,1,{who="Death",text="Another slot."})
    f.tick()
    assert(#f.rt.notices==2)
end
do
    local f=fresh()
    f.w.options.alerts=false
    f.post("Betrayal","Nina walked away.")
    f.post("Death","Jim died.")
    f.w.links[1].crossed=true
    f.tick(2)
    f.w.options.alerts=true
    f.tick(1)
    assert(#f.sounds==0 and not f.rt.notices[1])
    f.vise.audio=nil
    f.open()
    f.post("DriveBy","A car sped away.")
    f.tick(3)
    assert(f.rt.notices[1].title=="Drive-by" and #f.sounds==0)
    f.vise.audio={play=function() error("No device") end}
    f.open()
    f.post("Promotion","Ren took the top spot.")
    f.tick(3)
end
print("PASS silence on resume, no menu overlap, offer on reveal, options, missing audio")
do
    local f=fresh()
    for i=1,18 do f.post("Death","Guard "..i.." died.",false,true,"Member") end
    f.post("Death","Your rival Jo died.",false,false,"Member")
    f.post("Death","Another raider died.",false,false,"Raider")
    f.post("Death","An older guard record.",false,true)
    f.tick()
    assert(#f.w.news==22 and #f.rt.notices==0 and #f.sounds==0,"ordinary deaths should stay in News only")
    f.post("Death","Your rival Jay died. The last known posting was Pier 5.",false,false,"Captain")
    f.tick()
    local cards=f.rt.notices
    assert(#cards==1 and cards[1].title=="Death" and cards[1].body=="Your rival Jay died.")
    f.check("death",1)
    f.post("Death","One more died.",false,false,"Lieutenant")
    f.post("Death","A guard died.",false,true,"Member")
    f.tick(.7)
    assert(#cards==1 and cards[1].title=="2 deaths" and #f.sounds==1)
    f.post("Succession","Pier 5 has no leader.")
    f.tick(8)
    assert(#cards==1)
    f.post("Promotion","Jan is now a lieutenant.")
    f.post("Promotion","Danny is now a captain.")
    f.post("Succession","Ella now leads the family.",true)
    f.tick(1)
    assert(#cards==2 and cards[2].title=="3 promotions")
    f.check("promotion",2)
    f.tick(12)
    f.check("promotion",2)
    local single=fresh()
    local direct=single.add("Bodyguard","Max Doe died.")
    single.post("Death","Max Doe of Your crew died.",false,true,"Bodyguard")
    single.tick()
    assert(#single.rt.notices==1 and direct.motif=="death" and direct.title=="Bodyguard")
    single.check("death",1)
    single.tick(.09)
    single.open()
    single.check("death",1)
    single.tick(.08)
    single.open()
    single.check("menu",2)
    for _,role in ipairs({"Boss","Captain","Lieutenant","Enforcer","Manager","Foreman","Reserve"}) do
        single.post("Death",role.." died.",false,true,role)
    end
    single.tick()
    assert(#single.rt.notices==2 and direct.title=="Bodyguard" and single.rt.notices[2].title=="7 deaths")
end
do
    local f=fresh()
    local card=f.post("Crew","Jay defected to the Night Owls.",true)
    f.tick()
    assert(#f.rt.notices==1 and card.motif=="betrayal")
    f.check("betrayal",1)
    card=f.post("Rival","Tess has come looking for you.",true)
    f.tick(3)
    assert(#f.rt.notices==2 and card.motif=="revenge")
    f.check("revenge",2)
    f.w.links[1].crossed=true
    f.tick(7)
    assert(f.rt.notices[3].body:find("Ari remembers",1,true))
    f.check("betrayal",3)
    local q=f.w.links[2]
    q.blames,q.lossAt,q.loss=true,f.w.t,"Nia"
    f.tick(4)
    assert(f.rt.notices[4].body:find("Bo blames",1,true))
    f.check("revenge",4)
    f.tick(30)
    assert(#f.rt.notices==4)
end
do
    local f=fresh()
    local card=f.add("In memory of Eve","Stand quietly with the mourners.")
    f.post("Funeral","The family held a wake.")
    f.post("Ambush","Get to cover.",true)
    f.add("Informant","Sam has a tip. Meet them on foot within 5 m.")
    f.post("Informant","I have a tip.",true)
    f.tick()
    assert(#f.rt.notices==3 and card.motif=="death")
    f.check("death",1)
    f.add("Checking","Message")
    local war=f.add("Defend your turf","At the pier.")
    war.signal="War"
    f.tick(10)
    assert(#f.sounds==1 and not war.heard)
    table.remove(f.rt.notices,1)
    f.tick()
    f.check("event",2)
    assert(war.signal=="War" and war.heard)
end
print("PASS merged reports, major casualty precedence, betrayal, revenge, funeral, visible cues")

-- Run the actual layout at all transition phases. Every text and symbol
-- must stay inside the assigned card and above the question prompt.
do
    local function face(px) return px end
    local function width(s,f) return #s*f*.5 end
    local function test(arrival,slide)
        local previous=242
        local w,h
        local function anchor(size,offset,height,opacity,dx)
            assert(offset<=1030 and offset-height>=previous-.001)
            assert(opacity>0 and opacity<=1 and dx<=29)
            w,h,previous=size,height,offset
        end
        local function inside(x,y,u,v)
            assert(x>=-1 and y>=0 and x+u<=w+1.01 and y+v<=h+4)
        end
        local function stroke(x,y,u,v)
            inside(x,y,0,0)
            inside(u,v,0,0)
        end
        local function label(_,x,y,size,_,font) inside(x,y,size,font) end
        local function paragraph(s,x,y,size,c,font,row)
            label(s,x,y,size,c,font)
            return y+row*(if width(s,font)>size then 2 else 1)
        end
        local function badge(_,x,y,r) inside(x-r,y-r,2*r,2*r) end
        local stack={}
        for _,key in ipairs({"promotion","death","betrayal","revenge"}) do
            table.insert(stack,{title="Story",body=string.rep("Long name ",7),motif=key,arrival=arrival})
        end
        stack[1].slide=slide
        N.draw(stack,4,242,face,width,function() error("Unexpected notification panel") end,stroke,label,paragraph,badge,anchor)
        previous=242
        stack[1]={title="New message from John Dog",body=string.rep("Long name ",8),motif="contract",
            shortcut="R3 + D-pad Down   /   F3",pay="$1250 base   /   Up to $600 in bonuses",arrival=arrival,slide=slide}
        stack[2].motif="event"
        N.draw(stack,4,242,face,width,function() error("Unexpected notification panel") end,stroke,label,paragraph,badge,anchor)
    end
    for i=0,10 do
        test(i/10,0)
        test(1,i/10)
    end
end
print("PASS frameless alert bounds, all custom marks, entrance and exit spacing")
