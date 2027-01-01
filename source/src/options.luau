local sandbox=if Extended then Extended.sandbox else require("./sandbox")
local M={sandboxCount=sandbox.count}
local function inSandbox(ui) return ui.sandbox or (not ui.classic and ui.category==5) end
local installed="__PERPETUITY_VERSION__"
local checkRow=17
local languageRow=checkRow+1
local languages={"en","fr","es"}
local titles={en="English",fr="Français",es="Español"}
local choices={[3]={"Off","During Focus","Constant"},[4]={"Everyone nearby","Gang members","Nearby leaders","Contract targets"},
    [18]={titles.en,titles.fr,titles.es}}
local fields={[3]="names",[4]="who",[5]="opacity",[6]="nameRange",[7]="nameSize",[8]="nameHeight",[18]="language"}
local opacity={20,30,40,50,60,70,80,90,100}
local function range(C,k)
    return if k==5 then opacity elseif k>=6 and k<=8 then C[fields[k].."s"] else nil
end
local shortcuts={1,9,13,languageRow}
local sections={[1]="Gameplay and display",[9]="Alerts and contracts",[13]="System",[languageRow]="Campaign"}

-- A check belongs to the running script, never to a campaign or a save slot.
local function version(s)
    local a,b,c=s:match("^(%d+)%.(%d+)%.(%d+)$")
    if a and #a<=5 and #b<=5 and #c<=5 then return (tonumber(a)*100000+tonumber(b))*100000+tonumber(c) end
end
local function excerpt(notes)
    if type(notes)~="string" or #notes>4096 then return nil end
    local plain=notes:gsub("%[([^%]]+)%]%([^%)]*%)","%1"):gsub("[*#\096]","")
    -- Skip the installer preamble in release posts when there are actual changes below it.
    plain=plain:match("^Already have Setup .-\r?\n\r?\n(.+)") or plain
    plain=plain:gsub("[%c%s]+"," "):match("^%s*(.-)%s*$")
    return if plain~="" then plain else nil
end
function M.updates(vise)
    local events=vise.events
    local seq=0
    local u={state="Not checked",hint="Check GitHub for the latest Windows release and preview its notes. Nothing will be installed."}
    local function fail(message)
        u.waiting=nil
        u.changed=true
        u.state="Unavailable"
        u.hint=message
    end
    local function response(r)
        if not u.waiting or type(r)~="table" or r.id~=seq then return end
        u.waiting=nil
        u.changed=true
        local tag=if type(r.tag)=="string" and #r.tag<=24 then r.tag else ""
        local number=tag:match("^v([%d.]+)%-alpha$") or tag:match("^v([%d.]+)$")
        local latest=number and version(number)
        if not latest then
            fail(if r.error=="package" then "The latest Windows release isn't ready. Try again later."
                else "Couldn't check GitHub. You can keep playing offline and try again later.")
            return
        end
        u.latest=number..(if tag:find("-alpha",1,true) then " Alpha" else "")
        u.notes=excerpt(r.notes)
        if latest>version(installed) then
            u.state="Update available"
            u.hint="Close GTA and your runner, then run the Perpetuity installer again to update."
        elseif latest==version(installed) then
            u.state="Up to date"
            u.hint="You're running the latest release of Perpetuity."
        else
            u.state="Newer build"
            u.hint="Your installed build is newer than the latest public release."
        end
    end
    local ready,listener=false,nil
    if events and events.on and events.emit then
        ready,listener=pcall(events.on,"inperpetuity.update.result",response)
    end
    function u.check()
        if u.waiting then return end
        u.latest=nil u.notes=nil
        seq+=1
        u.state="Checking..."
        u.hint="Checking GitHub. You can leave this menu and come back."
        u.waiting=vise.perf.now_ms()+18000
        if ready and listener~=false then
            local ok,result=pcall(events.emit,"inperpetuity.update.check",{id=seq})
            if ok and result~=false then return end
        end
        fail("Update check unavailable. You can still check from Install Perpetuity.exe.")
    end
    function u.refresh()
        if u.waiting and vise.perf.now_ms()>=u.waiting then
            fail("No response. Try again later or check from Install Perpetuity.exe.")
        end
        local changed=u.changed
        u.changed=nil
        return changed
    end
    return u
end
-- Ask once when a new campaign has no saved preference. Older hosts lack language().
local function initialLanguage(host)
    if host and type(host.language)=="function" then
        local ok,tag=pcall(host.language)
        local code=if ok and type(tag)=="string" then tag:match("^([A-Za-z]+)") else nil
        if code and titles[code:lower()] then return code:lower() end
    end
    return "en"
end
function M.load(w,padInput,C,host)
    local o=if type(w.options)=="table" then w.options else {}
    -- Upgrade the old label experiment once. Preserve an explicit Off and all later preferences.
    local prev=tonumber(o.names) or 2
    local names=if o.labelVersion==3 then prev elseif prev==1 then 1 elseif o.labelVersion==2 and prev>2 then 3 else 2
    local who=if o.labelVersion==3 then tonumber(o.who) or 1 elseif o.labelVersion~=2 then 1 elseif prev==3 then 4 elseif prev==4 then 3 else 1
    w.options={sites=o.sites~=false,names=math.clamp(math.floor(names),1,3),who=math.clamp(math.floor(who),1,4),labelVersion=3,alerts=o.alerts~=false,receipts=o.receipts~=false}
    w.options.opacity=math.clamp(math.floor((tonumber(o.opacity) or 100)/10+.5)*10,20,100)
    w.options.nameRange=C.nameRanges[table.find(C.nameRanges,o.nameRange) or 1]
    w.options.nameSize=C.nameSizes[table.find(C.nameSizes,o.nameSize) or 3]
    w.options.nameHeight=C.nameHeights[table.find(C.nameHeights,o.nameHeight) or 3]
    w.options.discovered=o.discovered==true
    w.options.mapFog=o.mapFog~=false
    w.options.showAllSites=o.showAllSites==true
    w.options.searchTips=o.searchTips~=false
    w.options.guidance=o.guidance==true
    w.options.topMessages=o.topMessages==true
    w.options.autoRoute=o.autoRoute~=false
    w.options.offerPins=o.offerPins~=false
    w.options.easy=o.easy==true
    w.options.diagnostics=o.diagnostics==true
    w.options.sounds=o.sounds~=false
    w.options.language=if titles[o.language] then o.language else initialLanguage(host)
    w.options.menuKey=padInput.bind(o.menuKey)
    sandbox.load(w.options,o)
end
function M.view(v,w,S,cfg,ui,slot,operations,padInput,C)
    if inSandbox(ui) then sandbox.view(v,w,ui) return end
    if ui.features then Features.view(v,ui,w) return end
    local o=ui.setting or w.options
    v.editing=ui.setting~=nil
    v.settingSections=sections
    v.title="Options"
    v.slot=slot
    v.campaignSlot=ui.progress.owner
    v.installed=installed
    local u=ui.updates
    v.activeKey=padInput.keyName
    v.binding=ui.binding~=nil
    v.bindError=ui.bindError
    local seen=0
    for _,i in ipairs(operations) do if S.discovered(w,i) then seen+=1 end end
    v.settings={
        {}, -- Gameplay is the first inline category.
        {"Operation icons",if o.sites then "Known sites" else "Tracked only","Controls site icons on GTA's map and radar. Tracked sites and known disputes stay visible."},
        {"Floating names",choices[3][o.names],"Center one person in binoculars, a DSLR or a rifle scope for a moment to add them to People. Off hides labels and stops new sightings."},
        {"Show names for",choices[4][o.who],"Choose whose names you see. Gang members includes your crew. Everyone nearby also includes civilians and animals you interact with."},
        {"Label opacity",o.opacity.."%","Adjust names, roles and disposition together. Lower values make the text more transparent."},
        {"Name distance",o.nameRange.." m","Applies after lowering optics. Identification range starts at 150 m and increases with zoom up to 300 m. Both require a clear view."},
        {"Label size",o.nameSize.."%","Resize floating names and details, including through optics. The default is 90%. Choose 100% for the original size."},
        {"Label height",if o.nameHeight==0 then "0" else string.format("%+d",o.nameHeight),"Raise or lower the whole label above each head. Positive values move it up. Zero restores the usual position."},
        {"Brief alerts",if o.alerts then "On" else "Off","Show jobs, disputes and takeovers. At hostile sites, see the owner and remaining defenders."},
        {"Last credit",if o.receipts then "On" else "Off","Show the latest confirmed BuckMe deposit in the corner of Contracts."},
        if cfg.hunts then {"Search reminders",if o.searchTips==false then "Off" else "On","Show a reminder when you enter a contract area."} else {"Contract sites",if o.discovered then "Discovered only" else "All "..#operations,seen.." of "..#operations.." discovered. Visit a site in free roam and let its local gang appear. Existing offers and jobs stay open."},
        {"Easy contract mode",if o.easy then "On" else "Off","Show the crosshair as soon as you accept a contract. It points to the search area from a distance and follows the target once they appear."},
        {"Site diagnostics",if o.diagnostics then "On" else "Off","Show nearby ownership, GTA objectives, regrouping and guard counts in the lower right."},
        {"Menu and event sounds",if o.sounds~=false then "On" else "Off","Play a short sound when you open the menu, receive a contract or hear major news."},
        {"Map Key","Open","See which gang owns each crest and how to recognize raids, encounters and contract markers."},
        {"Menu hotkey",if ui.binding then "Press a key" else o.menuKey,"Choose the key that opens and closes Perpetuity in this save slot. The controller shortcut stays the same."},
        {"Check for updates",u.state,u.hint},
        {"Language",titles[o.language] or "English","Choose the language for menus, alerts, conversations, news and John Dog's letters. This preference follows your campaign."},
        ui.progress.row(if ui.option==checkRow+2 then ui.setting else nil),
        {"Restart mod",if ui.restartConfirm then "Confirm restart" else "Perpetuity",
            ui.restartError or (if ui.restartConfirm then "Restart now? Your campaign will be saved. Nearby characters may return in new positions. Go back to cancel."
                else "Save and restart Perpetuity without leaving GTA. Contracts, territory and earnings carry over. Nearby encounters can restart."),true},
    }
    local restart=table.remove(v.settings)
    if ui.radio then ui.radio.rows(v.settings,20) end
    v.settings[22]=restart
    v.settings[23]={"Menu layout",if ui.classic then "Classic" else "Experimental",
        "Switch between Classic tabs and the Experimental graffiti wall. Gameplay and progress stay the same."}
    v.settings[24]={"Clear guidance",if o.guidance then "On" else "Off","Show the next contract step on the objective line when available. Story objectives take priority."}
    v.settings[25]={"Message position",if o.topMessages then "Top center" else "Right","Move brief alerts above the phone and away from interaction prompts."}
    v.settings[26]={"Route on acceptance",if o.autoRoute~=false then "On" else "Off","Request GPS after accepting or respawning. Existing waypoints take priority."}
    v.settings[27]={"Job offers on map",if o.offerPins~=false then "On" else "Off","Select a waiting offer on GTA's map and move toward it to read the letter. Acceptance stays manual."}
    v.settings[28]={"Compatibility",ui.compatStatus or "Check","Select to check the VISE runtime, campaign storage, controller and payment support."}
    if ui.classic then v.settings[29]={"Sandbox","Open","Optional assists for bodyguards, turf wars, cash and more. Each one starts off. Saved for this campaign."} end
    v.settings[30]={"Fog of war",if o.mapFog~=false then "On" else "Off","Hide unexplored terrain on the Perpetuity map. Gang site markers are controlled separately."}
    v.settings[31]={"Show all gang sites",if o.showAllSites then "On" else "Off","Show every active site on the Perpetuity map, even in fog. Visits and leader intel still need to be earned."}
    if ui.option==28 and ui.compatReport then v.settings[28][3]=ui.compatReport end
    if not Features.on(w,"sites") then
        v.settings[2][3]="Operations are paused. Your choice takes effect when you turn them back on in Gameplay."
        v.settings[13][3]=v.settings[2][3]
    end
    if Features.on(w,"only") then
        v.settings[4][3]="Contracts only limits labels to targets. Turn it off in Gameplay to use this selection."
    end
    v.selected=ui.option
    v.nav="Setting"
    v.primary=if ui.option==22 then (if ui.restartConfirm then "Confirm" else "Restart") elseif ui.option==1 or ui.option==15 or ui.option==29 then "Open" elseif ui.option>=3 and ui.option<=8 or ui.option==16 then "Choose" else "Toggle"
    if ui.option==checkRow then
        v.update=u
        v.primary=if u.waiting then nil elseif u.state=="Not checked" then "Check" else "Check again"
    end
    if ui.option==languageRow or ui.option==checkRow+2 then v.primary="Choose" end
    local k=ui.option
    v.choices=choices[k]
    v.range=C and range(C,k)
    if v.choices then v.index=if k==languageRow then table.find(languages,o.language) else o[fields[k]]
    elseif v.range then v.index=table.find(v.range,o[fields[k]])
    elseif k==19 and ui.setting then
        v.index=o.cursor v.choices={}
        for i,m in ipairs(o.choices) do
            v.choices[i]=if m.split then "Separate copy" elseif m.all then "All saves / "..m.to elseif m.to then "Link / "..m.to else "Per save"
        end
        v.confirm=o.confirm v.problem=o.problem
    end
    v.optionError=ui.optionError
    if ui.setting then
        v.nav="Value" v.primary=if ui.setting.confirm then "Confirm" elseif v.range then "Done" else "Choose"
        v.back=if v.range then "Back" else "Cancel"
    end
    if ui.restartConfirm then v.back="Cancel" end
end
function M.apply(ui,w,S,cfg,map,save,padInput,rt)
    local k=ui.option
    local old,offer=w.options,w.offerAt
    ui.optionError=nil
    if inSandbox(ui) then
        if sandbox.apply(ui,w,save) and S.guard and S.guard.assists then S.guard.assists() end
        return
    end
    if k==28 then
        if rt.compatibility then ui.compatStatus,ui.compatReport=rt.compatibility() end
        return
    elseif k==23 then
        ui.switchLayout=true
        return
    elseif k==20 or k==21 then
        ui.radioError=not ui.radio.toggle(k-19,rt) or nil
        return
    elseif k==19 then
        if not ui.setting then
            ui.setting=table.clone(old)
            ui.progress.choose(ui.setting)
        elseif ui.progress.commit(ui.setting,save,rt.awaiting) then ui.setting=nil end
        return
    elseif fields[k] or k==16 then
        if not ui.setting then
            ui.setting=table.clone(old)
            if k==16 then ui.binding=padInput.arm() ui.bindError=nil end
            return
        end
        local candidate=ui.setting
        ui.binding=nil ui.setting=nil
        local field=fields[k] or "menuKey"
        if candidate[field]==old[field] then return end
        w.options=table.clone(old)
        w.options[field]=candidate[field]
    else
        local o=table.clone(old)
        w.options=o
        if k==2 then o.sites=not o.sites
        elseif k==9 then o.alerts=not o.alerts
        elseif k==10 then o.receipts=not o.receipts
        elseif k==11 then
            if cfg.hunts then o.searchTips=o.searchTips==false else S.filterOffers(w,not o.discovered) end
        elseif k==12 then o.easy=not o.easy
        elseif k==13 then o.diagnostics=not o.diagnostics
        elseif k==14 then o.sounds=not o.sounds
        elseif k==24 then o.guidance=not o.guidance
        elseif k==25 then o.topMessages=not o.topMessages
        elseif k==26 then o.autoRoute=o.autoRoute==false
        elseif k==27 then o.offerPins=o.offerPins==false
        elseif k==30 then o.mapFog=o.mapFog==false
        elseif k==31 then o.showAllSites=not o.showAllSites
        else w.options=old return end
    end
    if not save() then
        w.options,w.offerAt=old,offer
        if k==16 then ui.bindError=true else ui.optionError=true end
        return
    end
    if k==2 then map.resetSites(w.job and w.job.active and w.job.site)
    elseif k==9 then rt.notices=nil
    elseif k==16 then padInput.bind(w.options.menuKey,rt.notices)
    elseif k==languageRow and ui.localize then ui.localize(w.options.language) end
end
function M.input(ui,dy,dx,enter,padInput,C,action)
    if dy~=0 or dx~=0 then ui.restartConfirm=nil ui.restartError=nil end
    local k=ui.option
    if inSandbox(ui) then
        if enter then action(true) end
        return
    end
    local direct=ui.direct
    ui.direct=nil
    if direct and not ui.setting then action(true) end
    if ui.setting then
        local temp=ui.setting
        local values=range(C,k)
        if values and (direct or dx~=0) then
            local f=fields[k]
            local index=if direct then math.round(direct.fraction*(#values-1))+1
                else math.clamp((table.find(values,temp[f]) or 1)+dx,1,#values)
            temp[f]=values[index]
            if direct and direct.drag then return end
            action(true)
            -- Keyboard steps commit immediately. Keep the range focused.
            if not direct and not ui.optionError then ui.setting=temp end
        elseif k==19 then
            if direct and direct.index then
                ui.progress.select(temp,direct.index-temp.cursor)
                if not direct.browse then action(true) end
            elseif enter then action(true)
            elseif dx~=0 then ui.progress.select(temp,dx) end
        elseif choices[k] and (direct or dx~=0) then
            local f=fields[k]
            local old=if k==languageRow then table.find(languages,temp.language) else temp[f]
            local index=if direct then direct.index else ((old or 1)-1+dx)%#choices[k]+1
            temp[f]=if k==languageRow then languages[index] else index
            if direct then action(true) end
        elseif enter and k~=16 then action(true) end
    elseif ui.option==15 then
        if enter then ui.legend=true padInput.gate() end
    elseif ui.option==checkRow then
        if enter then ui.updates.check() end
    elseif ui.option==22 then
        if enter then
            ui.restartError=nil
            if ui.restartConfirm then ui.restartConfirm=nil ui.restart=true
            else ui.restartConfirm=true end
        end
    elseif enter then action(true) end
end
return M
