-- Saved per campaign. Missing switches mean the original campaign behavior.
-- The preset overrides personal choices without overwriting any of them.
local F={}
local rows={
    {"only","Contracts only","Keep John Dog's jobs, guards, search tools and payments. Pause other activity, cancel scheduled raids and hide unrelated names and site markers. Turn this off to restore your settings."},
    {"contracts","Hitman contracts","Receive jobs from John Dog. Turning this off holds an unanswered letter and stops new offers. You can finish an accepted job and collect your money."},
    {"sites","Operations","Master switch for gang sites. Off lets GTA run them and pauses crew spawns, takeovers, handoffs, gang wars, leadership changes and income. It cancels planned raids and hides site markers. You keep your territory and assignments."},
    {"claims","Site takeovers","Taking out a leader can win their site when you leave. Off lets the family appoint a successor. Existing claims and handoffs still finish. Wars can still change ownership.","sites"},
    {"wars","Gang wars","Allow turf wars, raid tips and crew raid orders. Off cancels scheduled attacks. A battle already underway plays out.","sites"},
    {"raids","Raids on your crew","Let rival gangs target your operations. Home stays protected. Off cancels planned attacks on your crew. Active fights still finish.","wars"},
    {"income","Operation income","Turning this off pauses site income and Trust gains. You get no back pay for missed cycles. Pending BuckMe payments and contract rewards still arrive.","sites"},
    {"intrigue","Leadership challenges","Allow veterans to replace a living leader. Vacant posts still get filled when a family loses a leader.","sites"},
    {"street","Street encounters","Allow random meetings, patrols, deals and other street scenes. Turning this off ends the current encounter. Contract parties are separate."},
    {"revenge","Reprisals","Let old enemies stage ambushes and revenge attacks. They keep their histories and can still appear in peaceful reunions.","street"},
    {"drive","Drive-bys","Allow drive-bys during street encounters. Off keeps new encounters on foot.","street"},
    {"funerals","Funerals","Let families gather after a death. Off also removes funeral tips and markers.","street"},
    {"questions","Questioning","Show the prompt and allow questioning with U or L2 / LT + D-pad Right. Other interactions still work."},
    {"ambient","Bystander records","Record people and wildlife you meet in free roam. Off skips new bystanders and hides their labels. Your crew, contracts and encounters still keep their records."},
    {"news","News feed","Collect new stories about gang activity and events in Leonida. Your archive and personal history stay saved."},
    {"runs","Drug runs","Move cargo from owned operations to buyers, dispatch a courier or intercept a rival shipment.","income"},
    {"tough","Tougher targets","Extra protection for contract targets, their guards and gang bosses. Takes effect on the next spawn."},
    {"routines","Target routines","Observe a target's stops and learn when to approach them."},
}
local index={}
for _,r in ipairs(rows) do index[r[1]]=r end
function F.on(w,key)
    local f=w.features
    if key=="only" then return f~=nil and f.only==true end
    if not f then return true end
    if f.only==true and key~="tough" and key~="routines" then return key=="contracts" end
    local parent=index[key][4]
    return f[key]~=false and (not parent or F.on(w,parent))
end
local function locked(w,row)
    if row[1]~="only" and row[1]~="tough" and row[1]~="routines" and F.on(w,"only") then return "Turn off Contracts only to edit individual settings." end
    if row[4] and not F.on(w,row[4]) then return "Turn on "..index[row[4]][2].." first." end
end
local function busy(w,key)
    if (key=="sites" and F.on(w,key)) or (key=="only" and not F.on(w,key)) then
        if w.war then return "Wait for the current battle to finish." end
        if w.claim then return "Leave the site to resolve your takeover first." end
    end
end
function F.change(w,i,cfg,save,crew)
    local row=rows[i]
    local key=row[1]
    local reason=locked(w,row) or busy(w,key)
    if reason then return false,reason end
    local prev,plan,clock=w.features,w.plan,w.warAt
    local hadWars=F.on(w,"wars")
    local f=table.clone(prev or {})
    w.features=f
    if key=="only" then f.only=not f.only else f[key]=f[key]==false end
    if (hadWars and not F.on(w,"wars")) or (plan and w.bases[plan.site].owner==crew and not F.on(w,"raids")) then
        w.plan=nil
        w.warAt=w.t+cfg.warGap
    end
    if not save() then
        w.features,w.plan,w.warAt=prev,plan,clock
        return false,"Could not save. Your previous settings are still in effect."
    end
    return true
end
function F.view(v,ui,w)
    v.settings={}
    v.featureGroups={[1]="Play style",[3]="Territory",[9]="Encounters",[13]="Interaction and news"}
    v.selected=ui.features
    v.tabs=false v.nav="Feature" v.back="Options"
    for i,row in ipairs(rows) do
        local reason=locked(w,row) or busy(w,row[1])
        v.settings[i]={row[2],if F.on(w,row[1]) then "On" else "Off",row[3],reason}
        if i==ui.features then
            v.featureNote=ui.featureError or reason
            if not reason then v.primary="Toggle" end
        end
    end
end
function F.move(i,dy)
    return math.clamp(i+dy,1,#rows)
end
return F
