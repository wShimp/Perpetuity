-- Use the same pixel rows as the pause map. Thin-walled HUD symbols
-- are drawn at this scale so the strokes stay a whole pixel wide.
local function drawKey(a,rect,dot,line,label,face,colors,night,white,body,muted,rule,badge)
    local heading,sub,text=face(32,true),face(20),face(22,true)
    label("Map Key",54,134,490,white,heading)
    label("Territory owners",56,184,430,muted,sub)
    label("Sites",535,184,94,muted,sub,1)
    for k,id in ipairs(a.order) do
        local y=238+(k-1)*49
        local c=colors[id]
        Emblems.draw(id,77,y,17,c,rect,dot,line)
        label(a.labels[id],118,y-13,418,c,text)
        label(tostring(a.counts[id]),539,y-13,89,white,text,1)
    end
    label("Activity",726,135,615,white,heading)
    local function row(id,title,description,n)
        local y=208+n*49
        if id=="Bodyguard" then
            Emblems.draw("Bodyguard",741,y,14,colors.Crew,rect,dot,line)
            Emblems.draw("Aid",765,y,14,{1,.79,.29},rect,dot,line)
        elseif id=="Home" then
            Emblems.draw("Home",749,y,19,colors.Crew,rect,dot,line)
        elseif id=="Intel" then
            Emblems.draw("FinalChapter",749,y-2,16,colors.FinalChapter,rect,dot,line,true)
        elseif id=="Target" then
            Emblems.target(749,y,19,white,rect,dot,line)
        elseif id=="Leader" or id=="Pinned" then
            local dark={.082,.14,.18}
            Emblems.mask(749,y,18,if id=="Leader" then dark else {.32,.87,1},if id=="Leader" then colors.M7 else dark,rect,dot,line)
        elseif id=="Encounter" then
            Emblems.draw(id,749,y,19,{1,1,1},rect,dot,line)
        elseif id=="Search" or id=="Objectives" then
            local color=if id=="Search" then {1,.79,.29} else {1,.57,.24}
            dot(749,y,19,color)
            label("?",728,y-15,42,night,face(28,true),.5)
        else
            badge(id,749,y,18)
        end
        label(title,791,y-13,214,white,text)
        label(description,1011,y-12,389,body,sub)
    end
    row("War","Turf war","Two crews are fighting here.",0)
    row("Planned","Raid tip","An attack is scheduled.",1)
    row("Takeover","Takeover","Your crew is moving in.",2)
    row("Home","Home","Protected from raids.",3)
    row("Intel","Officer located","A pale rim marks a lead.",4)
    row("Objectives","Site objectives","Finish these to claim the site.",5)
    row("Search","Contract area","Search inside the yellow circle.",6)
    row("Target","Target","Follow the contract marker.",7)
    row("Encounter","Encounter","Move closer to find out more.",8)
    row("Leader","Site leader","A mask in their crew's color.",9)
    row("Pinned","Tracked site","Your selected destination.",10)
    row("Bodyguard","Bodyguard","Gold cross when down. Aid in Roster.",11)
end
return drawKey
