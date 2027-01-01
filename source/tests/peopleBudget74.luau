-- The view reads one person's full details, regardless of the number of names.
local service=require("../release/Perpetuity/scripts/lib/inperpetuity_content").services
local w={t=65}
local C={groups={Crew={label="South"}},sites={{label="Quiet street"}}}
local S={crew={find=function(_,uid) return {name="Hire "..uid} end},
    displayName=function(p) return p.name end,
    mapKnown=function() return false end,
    hunts={life=function(name) return "History of "..name end}}
local reads,decodes,notes,injuries=0,0,0,0
local journal={detail=function(_,uid)
    reads+=1
    if uid~=2 then return {outcome="Wounded",track="test"} end
end}
local people={poses={[2]="resting"},injury=function(i) injuries+=1 return i==3 end}
local news={notes=function(i) notes+=1 return {where="Location "..i} end}
local figure={subject=function(p) return p.uid end,details=function(record,i)
    decodes+=1
    if record then return {frames={{pose=i}},outcome=record.outcome} end
end}
local function inspect(classic,selected)
    reads,decodes,notes,injuries=0,0,0,0
    local v={selected=selected,people={}}
    local count=if classic then 6 else 16
    for i=1,count do
        v.people[i]={uid=i,name="Name "..i,owner=if i==3 then "Crew" else "Civilian",
            site=if i==3 then 1 else nil,role=if i==4 then "Contract target" else "Member",t=1,status="Seen"}
    end
    service.decoratePeople(v,w,S,C,"Crew",journal,people,news,figure,classic)
    assert(v.people[3].name=="Hire 3")
    assert(reads==(if classic then count else 1))
    assert(decodes==1 and notes==1 and injuries==1)
    local p=v.people[selected]
    if classic then
        assert(v.people[1].report.outcome=="Wounded" and not v.people[1].report.frames)
        assert(v.people[1].age=="1 min ago" and v.people[3].group=="South")
    end
    assert(p.age=="1 min ago")
    if selected==2 then assert(p.report.pose=="resting" and p.where=="Location 2")
    elseif selected==3 then assert(p.waiting and p.where=="Location unknown" and p.report.frames[1].pose==3)
    else assert(p.life=="History of Name 4" and p.report.frames[1].pose==4) end
end
for _,classic in ipairs({true,false}) do
    for selected=2,4 do inspect(classic,selected) end
end
print("PASS People display / one detail decode per selection, Classic row health and crew names preserved")
