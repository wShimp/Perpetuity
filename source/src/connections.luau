-- A small set of personal histories, separate from the injury log. Only scalar
-- facts and persistent campaign IDs go into the save. No live entity handles.
local function connections(C,S,w,rivals)
    local bonds=if Extended then Extended.bonds else require("./bonds")
    local archive=if Extended then Extended.archive else require("./archive")
    local pocket=if Extended then Extended.circumstances else require("./circumstances")
    local M,index={},{}
    rivals=rivals or {}
    local titles={
        Cautious={"The Ghost","Cold Hands"},Hotheaded={"The Fuse","The Hammer"},
        Resourceful={"Nine Lives","The Locksmith"},Loyal={"The Holdout","The Keeper"},Bold={"Double Down","The Undertaker"}}
    local function title(p)
        local r=index[p.uid]
        return p.nickname or (r and r.nickname) or (titles[p.trait] or titles.Loyal)[if p.originWin then 2 else 1]
    end
    -- Jobs and journal rows only know the person's ID and plain name. Never
    -- write display punctuation back into those records or the name index.
    function S.displayName(p)
        local name=p.name
        local q,r=rivals[p.uid],index[p.uid]
        local nick=p.nickname or (q and title(q)) or (r and r.nickname) or (p.tier and title(p))
        if not nick or nick=="" or not name or name==nick or name:find('"',1,true) then return name end
        local first,rest=name:match("^(%S+)(.*)$")
        if not first then return name end
        return first..' "'..nick..'"'..rest
    end
    -- Older rivals used the first entry of each trait/outcome pair. Only a
    -- new rivalry draws from the larger banks, before personality evolution.
    local banks,reason={},{}
    local function bank(key,words,why,legacy)
        local list=string.split(words,"|")
        banks[key]=list
        for _,word in ipairs(list) do reason[word]=why end
        if legacy then for _,word in ipairs(string.split(legacy,"|")) do reason[word]=why end end
    end
    local function pair(trait,escaped,won,oldEscapes,oldWins)
        local t=titles[trait]
        bank(trait,escaped,"Survived you twice. They were "..trait.." then.",t[1].."|"..oldEscapes)
        bank(trait.."Win",won,"Beat you when their temperament was "..trait..".",t[2].."|"..oldWins)
    end
    pair("Cautious","Ghost|Side Door|Shadow|Low Tide|Smoke|Tiptoe|Slips|Eel",
        "Cold Hands|Watch|Quiet|Night Shift|Still|Slow Mo|Owl|Slow Hand",
        "The Shadow|Backstep|Slipstream|The Eel","The Watchman|Quiet Storm|Stillwater|Long Wait|The Owl")
    pair("Hotheaded","Fuse|Firefly|Sparks|Short Wick|Flash|Hotwire|Burnout|Rocket",
        "Hammer|Knuckles|Redline|Wildfire|Riot|Thunder|Blaze|Bull",
        "The Spark|Bottle Rocket","The Brawler|The Riot|The Bull")
    pair("Resourceful","Nine Lives|Fix|Spare Key|Cat|Plan B|Patch|Fox|Lucky",
        "Keys|Broker|Chess|Shark|Hustle|Dealer|Ringer|Numbers",
        "The Fixer|The Cat|The Fox|Lucky Break","The Broker|Checkmate|The Shark|The Hustler|The Dealer|The Ringer|The Accountant")
    pair("Loyal","Holdout|Anchor|Old Faithful|Rock|Roots|Oak|Last One|True Blue",
        "Keeper|Wall|Gates|Bulldog|Shield|Saint|Steady|Warden",
        "The Rock|The Oak|The Last One","The Wall|The Gatekeeper|The Bulldog|The Shield|The Saint|The Steward|The Warden")
    pair("Bold","Double Down|Dare|High Roller|Seven|Showboat|Ace|No Brakes|Stunts",
        "Lights Out|Full House|Blackjack|Champ|Big Time|Top Bill|All In|Big Shot",
        "The Dare|Lucky Seven|The Showboat|The Stunt","The Champ|The Headliner|The Favorite")
    bank("loss","Black Tie|Black Rose|Blues|Last Call|Ash|Sunday Best|Bells|Flowers",
        "They lost a friend before the rivalry began.","The Mourner|The Wake|The Bell|Pallbearer")
    bank("broken","Bad Blood|Grudge|Split|No Deal|Payback|Tabs|Past Due|Cash",
        "Your peace agreement fell apart.","The Grudge|The Split|The Reckoning|The Debt|The Collector")
    bank("local","Milk|Next Door|Main Street|Block|Homegrown|New Blood|Rookie|Townie",
        "They joined a gang after you met them as a civilian.","The Local|The Neighbor|The Rookie")
    bank("moved","Drift|Ex|Wheels|Stray|Roadie|Nomad|Miles|Suitcase",
        "They lost their post when the site changed hands.","The Drifter|The Exile|The Rover|The Nomad|The Pilgrim")
    bank("asked","Witness|Talks|Scoop|Mum|Question Mark|Echo|Hot Seat|Radio",
        "You questioned them before the rivalry began.","The Witness|The Interview|The Source|The Sphinx|The Echo|The Oracle")
    bank("turf","Bailiff|Boundary|Deeds|Landlord|Fence Line|Sheriff|Surveyor|Claim", "They came after you over a territorial grudge.")
    bank("fight","Bounce|Lucky Break|Scar|Round Two|Comeback|Last Stand|Tin Man|Second Wind","They made it out of a personal fight with you.")
    bank("books","Dimes|Stacks|Penny|Nickels|Count|Books|Tally|Change|Dough|Tips|Rolls|Bank",
        "Reached Trust 3 running a high-income post.")
    bank("watch","Latch|Radar|Eyes|Locks|Fence|Spot|Scout|Relay|Clock|Lids|Blink|Shades",
        "Reached Trust 3 balancing income and security.")
    bank("gate","Brick|Tank|Bear|Rocky|Chain|Diesel|Ox|Mack|Crash|Bam|Iron|Stone",
        "Reached Trust 3 as a defensive manager.")
    bank("escort","Shotgun|Six|Wing|Rideout|Cover|Tailgun|Right Hand|Road Dog|Ace High|Trip|Sidekick|Pillar",
        "Reached Trust 3 backing you up on a contract.")
    local function earn(p,work)
        local r=index[p.uid] or {}
        if p.nickname or r.nickname then p.nickname=p.nickname or r.nickname return end
        local taken={}
        for uid,q in pairs(rivals) do if uid~=p.uid then taken[title(q)]=true end end
        for _,q in pairs(index) do if q.nickname then taken[q.nickname]=true end end
        for _,q in ipairs(w.crew or {}) do if q.nickname then taken[q.nickname]=true end end
        for _,b in ipairs(w.bases) do if b.head.nickname then taken[b.head.nickname]=true end end
        local function draw(key)
            local list=banks[key]
            if not list then return end
            local start=math.floor((p.uid*48271%2147483647)/97)
            for k=0,#list-1 do
                local name=list[(start+k)%#list+1]
                if not taken[name] then return name end
            end
        end
        if work then
            p.nickname=draw(work) or banks[work][p.uid%#banks[work]+1]
            return
        end
        local past=if p.motive then p.motive elseif r.arc=="broken" or r.turn=="Truce broken" or r.turn=="Alliance broken" then "broken"
            elseif r.loss then "loss" elseif p.recruited then "local"
            elseif p.family and p.origin then "moved" elseif r.question then "asked" else nil
        p.nickname=draw(past) or draw(p.trait..(if p.originWin then "Win" else "")) or title(p)
    end
    -- Save just the last turning point in the packed contact, never a new
    -- list per person. The roster trait still drives their actual behaviour.
    local changes={
        win={"Bold","after beating you"},
        escape={"Cautious","after escaping you"},
        veteran={"Resourceful","after repeated escapes"},
        deputy={"Loyal","after an earlier promotion"},
        command={"Resourceful","after taking command"},
        loss={"Hotheaded","after losing a friend"},
        broken={"Hotheaded","after a broken truce"},
        peace={"Loyal","after making peace"},
    }
    local function change(p,r,key)
        local trait=changes[key][1]
        if p.fallen or r.dead or p.trait==trait then return end
        if p.tier then r.nickname=title(p) end
        r.before=p.trait
        p.trait=trait
        r.arc=key
    end
    local function evolve(p,r,key)
        if not p.tier or r.ally or (r.blames and not r.peace) then return end
        -- Surviving the attack that broke a truce doesn't undo the betrayal.
        if r.arc=="broken" and (key=="escape" or key=="veteran") then return end
        change(p,r,key)
    end
    local function track(p)
        if p and p.tier and not p.fallen then rivals[p.uid]=p end
    end
    for _,b in ipairs(w.bases) do
        if b.owner==C.player or b.vacantUntil then continue end
        track(b.head)
        for _,p in ipairs(b.vets or {}) do track(p) end
    end
    for _,p in ipairs(w.displaced or {}) do track(p) end
    S.trackRival=track
    function S.retireRival(p) rivals[p.uid]=nil end
    local rows=w.links or {}
    for _,r in ipairs(rows) do
        index[r.uid]=r
        -- Earlier 0.2.4 saves already recorded this fact in personal history.
        if not r.dead and not r.harm and not r.peace then
            for _,k in ipairs({"first","turn","latest"}) do
                if r[k] and r[k]:match("^You wounded them") then r.harm=1 break end
            end
        end
    end
    -- Existing recruits already keep the prior family on their roster record.
    if S.crew then
        for _,post in ipairs(S.crew.list(w)) do
            local p=post.person
            if index[p.uid] and C.groups[p.originCrew] then index[p.uid].priorCrew=p.originCrew end
        end
    end
    local function unlink(r)
        local q=index[r.friend]
        if q and q.friend==r.uid then q.friend=nil end
        r.friend=nil
    end
    local function touch(p)
        local r=index[p.uid]
        if r then
            if rows[1]==r then return r end
            table.remove(rows,table.find(rows,r))
        else
            if #rows>=96 then
                local last=#rows
                for i=last,1,-1 do
                    local old=rows[i]
                    if not old.leaveSite and not rivals[old.uid] and not old.friend and not old.peace and not old.question then last=i break end
                end
                local old=table.remove(rows,last)
                local rival=rivals[old.uid]
                if rival and old.nickname then rival.nickname=old.nickname end
                unlink(old)
                index[old.uid]=nil
            end
            r={uid=p.uid,name=p.name}
            index[p.uid]=r
        end
        table.insert(rows,1,r)
        w.links=rows
        return r
    end
    local function note(p,text,weight)
        local r=touch(p)
        archive.contact(w,p.uid,text,r)
        if not r.first then r.first=text
        elseif text~=r.first and text~=r.turn then
            if weight and weight>=(r.weight or 0) then
                r.turn=text r.weight=weight r.latest=nil
            else r.latest=text end
        end
        return r
    end
    local function place(i)
        return if C.sites[i] then " at "..C.sites[i].label else " on the street"
    end
    function S.trusted(p,escort)
        local work=if escort then "escort" elseif p.trait=="Resourceful" then "books" elseif p.trait=="Cautious" or p.trait=="Loyal" then "watch" else "gate"
        earn(p,work)
        touch(p).nickname=p.nickname
    end
    function M.escort(p)
        note(p,"Backed you up on contract "..w.jobs.."   /   Trust "..p.trust.."/5",3)
    end
    function M.aid(p,why,owner,site)
        local r=note(p,pocket.reason(why),4)
        if not r.dead and not S.hostile(p.uid) then pocket.help(w,p,why,owner,site) end
    end
    -- One current motive, derived from real encounters. Values used by the
    -- street director and questioning screen come from the same record.
    function S.rivalRead(id)
        local p,r=rivals[id],index[id]
        if (r and r.dead) or (p and p.fallen) then return end
        if not p and not (r and (r.spared or r.hunted or r.crossed or r.blames or r.priorCrew==C.player)) then return end
        r=r or {}
        local function read(tag,cue,pressure,escort,trust)
            return {tag=tag,cue=cue,pressure=pressure,escort=escort,trust=trust,spared=r.spared}
        end
        if r.ally then
            return read("Ally",if r.owes then "Can warn you about a raid." else "Willing to talk.",-1,false,0)
        elseif r.peace then
            if r.spared then return read("Spared",if r.owes then "Owes one raid tip. Easier to question."
                else "You gave up the fee. Easier to question.",-1,false,6) end
            return read("Truce","Another peaceful reunion can earn trust.",-1,false,0)
        elseif r.blames and not r.settled then
            return read("Revenge","You killed a friend. Expects backup.",1,true,-8)
        elseif r.crossed or (p and r.arc=="broken") then
            return read("Betrayed","You broke the truce. Expects backup.",1,true,-8)
        elseif r.hunted then
            return read("Survived a hit","Travels with backup when possible.",1,true,-5)
        elseif r.priorCrew==C.player then
            return read("Defector","Former crew. More likely to retaliate.",1,false,-6)
        elseif p and (p.beat or 0)>0 and (p.lastWin or not p.escaped) then
            return read("Overconfident","More likely to retaliate. Easier to question.",1,false,4)
        elseif p and p.motive=="turf" and not p.escaped then
            return read("Territorial","Came looking for you over gang territory.",1,true,-5)
        elseif p and (p.escaped or 0)>=1 then
            return read("Wary","Looks for backup. Harder to question.",0,true,-4)
        end
    end
    -- Learning takes a committed approach, never just opening the question list.
    function M.tactic(p,choice)
        if not p.tier or p.fallen then return end
        local r=index[p.uid]
        if r and r.dead then return end
        if choice then touch(p).tactic=choice return end
        return r and r.tactic
    end
    -- A bereaved friend may return without ever having been wounded. Record a
    -- separate dated motive to avoid inventing an injury or awarding a tier.
    function S.grievanceAt(id)
        local r=index[id]
        if r and r.blames and not (r.peace or r.dead or r.settled) then return r.lossAt end
    end
    -- A motive can bring someone back before a second escape. Never
    -- promote on a map marker, a crossfire casualty, or a missed event.
    function S.rivalCause(p,seeking)
        local r=index[p.uid] or {}
        if p.tier or p.fallen or p.defected or r.dead or r.ally or r.peace then return end
        if r.crossed then return "broken" end
        if r.blames and not r.settled then return "loss" end
        if r.question and not seeking then return "asked" end
        if seeking and (p.grudge or 0)>=2 then return "turf" end
        if seeking and (p.escaped or 0)>0 then return "fight" end
        if not seeking and ((r.harm or 0)>=2 or (r.harm==1 and r.fought)) then return "fight" end
    end
    function S.challenge(p)
        local why=S.rivalCause(p,true)
        if not why then return end
        p.tier=1 p.motive=why
        p.metAt=w.t
        earn(p)
        track(p)
        local r=note(p,"Came looking for you",4)
        r.nickname=p.nickname
        return true
    end
    function M.view(id,hire)
        local r=index[id]
        local p=rivals[id]
        if not r and not p and not (hire and hire.nickname) then return end
        r=r or {}
        local q=index[r.friend]
        local bond=if r.dead then nil elseif r.ally then "Ally" elseif r.peace then "Truce" else nil
        if not bond and not p then bond=S.hostile(id) end
        if q then bond=(if bond then bond.."   /   " else "").."Friend of "..S.displayName(q) end
        local nickname=if p then title(p) else r.nickname or (hire and hire.nickname)
        local detail
        if p then
            local rank=({"Proven","Hardened","Veteran"})[p.tier]
            local score=if p.beat then p.beat..(if p.beat==1 then " win" else " wins").." over you"
                elseif p.escaped then p.escaped..(if p.escaped==1 then " escape" else " escapes")
                elseif p.motive then "Seeking revenge" else "Previous rival"
            detail=rank.."   /   "..score..(if bond then "   /   "..bond else "")
            bond=nickname.."   /   "..detail
        elseif r.slights and bond and not r.dead then
            detail=bond.."   /   "..r.slights..(if r.slights==1 then " slight" else " slights")
            if r.leaveSite then detail..="   /   Leaving" end
        end
        local a=changes[r.arc]
        local arc=if a and r.before then r.before.." to "..a[1].." "..a[2] elseif p then p.trait else nil
        -- The full history remains available. The People and Families headers
        -- already show the nickname, so avoid repeating it on the next line.
        local turn=r.turn
        if nickname and turn then
            if turn=="Joined your crew   /   "..nickname then turn="Joined your crew"
            elseif turn=="Rivalry ended   /   "..nickname then turn="Rivalry ended" end
        end
        return {first=r.first,turn=r.turn,latest=r.latest,bond=bond,rival=p~=nil,arc=arc,priorCrew=r.priorCrew,
            detail=detail or bond,change=turn,earned=if p and banks[p.motive] then reason[banks[p.motive][1]] else reason[nickname],trait=(hire or p or r).trait,read=S.rivalRead(id)}
    end
    function M.status(id)
        local r=index[id]
        if r and not r.dead then
            if r.ally then return "Ally" elseif r.peace then return "Truce" end
        end
    end
    S.peaceful=M.status
    -- Never return hostility from S.peaceful. Its callers use a truthy
    -- value to grant a truce and unlock recruitment.
    function S.hostile(id)
        local r=index[id]
        if not r or r.dead or r.peace or r.ally then return end
        local score=(r.harm or 0)+(r.slights or 0)
        if r.fought or (r.blames and not r.settled) or score>0 then
            return if score>=3 then "Hates you" else "Dislikes you"
        end
    end
    function M.offend(p,i,warning)
        local r=index[p.uid]
        if r and r.dead then return end
        r=note(p,(if warning then "They took your words as a threat" else "You antagonized them")..place(i),1)
        r.warningOnly=if warning and not r.slights then true else nil
        r.slights=math.min(3,(r.slights or 0)+1)
        S.resent(p,true)
    end
    -- Keep a reason to leave on the same contact that holds the grudge.
    -- A hostile order from the native site script isn't a personal injury.
    function M.disgruntled(p,i,model)
        local r=index[p.uid]
        if not r or r.leaveSite or not S.hostile(p.uid) or not ((r.harm or 0)>0 or r.slights) then return end
        -- One inferred warning can sour relations. Require another incident
        -- before ending employment on the strength of that signal alone.
        if r.warningOnly and not ((r.harm or 0)>0) then return end
        r.leaveSite=i
        r.leaveModel=model
        r.leaveTrait=p.trait
        note(p,"Considering leaving your crew",4)
        return true
    end
    function M.departed(p,owner)
        local r=note(p,"Defected to "..C.groups[owner].label,6)
        r.priorCrew=C.player
    end
    function M.clearDeparture(r)
        r.leaveSite=nil r.leaveModel=nil r.leaveTrait=nil
    end
    function M.fight(p,i)
        local r=index[p.uid]
        if r and (r.dead or r.fought or r.peace or r.ally or (r.harm or 0)>0) then return end
        note(p,"Fought you"..place(i),1).fought=true
    end
    function S.context(p)
        local r=index[p.uid]
        local loss
        if r and r.dead then loss=r.mourning
        elseif r and r.loss then
            local where=if r.lossSite then place(r.lossSite) else ""
            loss=if r.lossBy then r.lossBy.." killed "..p.name.."'s friend "..r.loss..where.."."
                else p.name.." lost a friend when "..r.loss.." died"..where.."."
            if r.blames then loss..=if r.peace or p.originCrew then " You made peace afterward." else " They blame you." end
        end
        if p.tier then
            local n=p.beat or 0
            if n==0 and p.motive and banks[p.motive] then
                return S.displayName(p).." is a rival. "..reason[banks[p.motive][1]]..(if loss then " "..loss else "")
            end
            local history=if n>0 then "beat you "..(if n==1 then "once" else n.." times")
                else "survived "..(p.escaped or 2).." of your encounters"
            return S.displayName(p).." "..history.."."..(if loss then " "..loss else "")
        end
        if loss then return loss end
        if not r then return end
        local past=r.question or r.first
        return past and ("From your history   /   "..past..".")
    end
    function M.hurt(p,i)
        pocket.cancel(w,p.uid,false,true)
        local r=note(p,"You wounded them"..place(i),2)
        r.harm=math.min(3,(r.harm or 0)+1)
        if r.peace and p.tier then change(p,r,"broken") end
        S.resent(p,true)
    end
    function S.resent(p,personal,post)
        pocket.cancel(w,p.uid)
        local r=index[p.uid]
        if not r or not (r.peace or r.ally) then return end
        r.allyAt=nil
        local pawn=post and r.ally
        note(p,if pawn then "Used you to take command"..place(post)..". Alliance ended" elseif r.ally then "Alliance broken" else "Truce broken",if pawn then 6 else 4)
        -- A faction can also break ties following a takeover or succession.
        -- Only a personal attack or provocation teaches distrust of the player.
        if personal then r.crossed=true end
        r.ally=nil r.peace=nil r.owes=nil
        return pawn
    end
    -- Repair inherited alliances once. A later peace earned during this same
    -- posting is a new event and must survive a save and reload.
    for i,b in ipairs(w.bases or {}) do
        local p=b.head
        local r=p and index[p.uid]
        if r and r.ally and not r.dead and r.allyAt~=i and b.owner~=C.player and b.owner~="Vacant"
            and not (p.due or p.fallen or b.vacantUntil or b.tasks) then S.resent(p,false,i) end
    end
    -- Resolve a friend's current posting only on a personal loss. Promotions
    -- and a change of hands can separate the pair before either one dies.
    local function bereaved(id)
        for i,b in ipairs(w.bases) do
            if b.vacantUntil or b.owner==C.player then continue end
            local p=S.roster(w,i,id)
            if p then return p end
        end
        for _,p in ipairs(w.displaced or {}) do if p.uid==id then return p end end
        return nil
    end
    function M.death(p,playerCaused,i,killer,gang)
        pocket.cancel(w,p.uid,true)
        if p.tier and not p.fallen then
            local nickname=title(p)
            p.fallen=true
            S.retireRival(p)
            note(p,"Rivalry ended   /   "..nickname,6).nickname=nickname
        end
        local r=bonds.restore(w,p,index,touch,gang~=false)
        if not r or r.dead then return end
        local q=index[r.friend]
        if q and not q.dead and q.friend==r.uid then
            q.loss=p.name
            q.lossSite=if C.sites[i] then i else nil
            q.blames=playerCaused==true and not bonds.protected(C,S,w,q) or nil
            q.lossAt=if q.blames then w.t else nil
            q.settled=nil
            if q.blames then
                S.resent(q)
                local friend=bereaved(q.uid)
                if friend and not friend.fallen then
                    friend.grudge=math.min(5,friend.grudge+1)
                    change(friend,q,"loss")
                end
            end
            local text
            text,r.mourning=bonds.loss(w,r,q,playerCaused,killer)
            note(q,text,4)
        end
        unlink(r)
        M.clearDeparture(r)
        r.dead=true r.ally=nil r.peace=nil r.owes=nil
        note(p,"Died")
    end
    function M.question(p,i)
        local r=note(p,"You questioned them"..place(i),3)
        r.question="You questioned them"..place(i)
    end
    function M.post(p,i,role)
        track(p)
        local r=index[p.uid] or (p.tier and touch(p))
        if r and not r.dead then
            evolve(p,r,"command")
            note(p,role..place(i))
        end
    end
    function M.recruit(p,i)
        note(p,"Joined "..C.groups[w.bases[i].owner].label,3)
    end
    function S.hired(p)
        if p.tier then p.nickname=title(p)
        elseif index[p.uid] and index[p.uid].nickname then p.nickname=index[p.uid].nickname end
        local was=if p.tier then "   /   "..p.nickname else ""
        S.retireRival(p)
        local r=note(p,"Joined your crew"..was,6)
        if p.trust==2 and not r.ally and pocket.eager(w,p.uid) then
            note(p,"Short on cash. Your offer of steady work earned extra trust")
        end
        if p.nickname then r.nickname=p.nickname end
        if C.groups[p.originCrew] then r.priorCrew=p.originCrew end
        M.clearDeparture(r)
        r.peace=nil r.ally=nil r.allyAt=nil r.owes=nil r.fought=nil r.harm=0 r.slights=nil r.settled=r.blames
        r.warningOnly=nil
        r.spared=nil r.hunted=nil r.crossed=nil r.tactic=nil r.lossAt=nil
    end
    function S.won(p,i,first)
        if first then earn(p) end
        track(p)
        local r=note(p,"Beat you"..place(i),5)
        r.hunted=nil
        if first then r.nickname=p.nickname or r.nickname end
        evolve(p,r,"win")
    end
    function S.survived(p,i,confirmed,first)
        if confirmed==false then return end
        if first then earn(p) end
        track(p)
        local r=index[p.uid]
        if p.tier then
            r=note(p,"Survived a fight with you"..place(i),4)
            if first then r.nickname=p.nickname or r.nickname end
            evolve(p,r,if (p.escaped or 0)>=3 then "veteran" else "escape")
        elseif not r then note(p,"Survived an earlier encounter")
        elseif not r.dead then note(p,"Survived the encounter",1) end
    end
    -- Pick only someone who can really return at this posting. A missing
    -- or promoted friend isn't replaced by a stranger with the same name.
    function S.companion(i,p)
        local b=w.bases[i]
        local r=index[p.uid]
        local function eligible(q)
            if not q or q.due or q==p or q==b.head or q.uid==p.uid or S.stillHere(q.uid) then return false end
            if w.job and w.job.uid==q.uid then return false end
            local other=index[q.uid]
            if other and other.dead then return false end
            local partner=(other and other.friend) or bonds.partner(w,q.uid)
            return not partner or partner==p.uid
        end
        local friendId=(r and r.friend) or bonds.partner(w,p.uid)
        if friendId then
            local q=S.roster(w,i,friendId)
            return if eligible(q) then q.uid else nil
        end
        local friend
        for _,q in ipairs(b.vets or {}) do
            if eligible(q) and (not friend or q.trait=="Loyal") then friend=q end
        end
        if friend then return friend.uid end
        if not b.vets or #b.vets<8 then return 0 end -- identify the actual second actor on arrival
    end
    function M.pair(p,q)
        if not q or p.uid==q.uid then return end
        local r=touch(p)
        local t=touch(q)
        if r.dead or t.dead or r.friend or t.friend or not bonds.pair(w,r,t) then return end
        r.friend=q.uid t.friend=p.uid
        note(p,"Seen with "..q.name)
        note(q,"Seen with "..p.name)
        return true
    end
    function M.backed(p,q)
        note(p,q.name.." came to their side")
        note(q,"Stood by "..p.name)
    end
    function M.defended(p,site)
        local r=index[p.uid]
        if not (r and r.dead) then note(p,"Defended the site"..place(site),2) end
    end
    function M.lead(p,site,ally)
        note(p,(if ally then "Shared a lead" else "You overheard them name the officer")..place(site))
    end
    function M.peace(p,sharedLead)
        local r=index[p.uid]
        if r and r.dead then return end
        p.grudge=math.max(0,p.grudge-1)
        r=touch(p)
        M.clearDeparture(r)
        r.fought=nil r.harm=0 r.slights=nil r.warningOnly=nil
        r.hunted=nil r.crossed=nil r.lossAt=nil
        r.peace=(r.peace or 0)+1
        if not r.ally and p.grudge==0 and r.peace>=2 then
            r.ally=true r.owes=true r.allyAt=nil
            for i,b in ipairs(w.bases or {}) do
                if b.head and b.head.uid==p.uid and b.owner~=C.player then r.allyAt=i break end
            end
            if p.trait=="Hotheaded" or p.tier then
                change(p,r,"peace")
                note(p,"Became a loyal ally after a second chance",4)
            else note(p,"Became an ally after a second chance",4) end
            return true
        elseif r.ally then
            if not sharedLead then note(p,"Passed you without trouble") end
        else note(p,"You let each other walk away",3) end
    end
    function S.contractChoice(p,i,choice)
        if not p or not p.uid or p.fallen or (index[p.uid] and index[p.uid].dead) then return end
        if choice=="mercy" then
            M.peace(p)
            local r=note(p,"You spared them and gave up the fee"..place(i),5)
            r.spared=w.jobs or 0
            r.owes=true
            p.hurtAt=w.t p.metAt=w.t
        elseif choice=="escape" then
            -- The failed contract already handles the grudge. A living
            -- survivor remembers being hunted even before becoming a rival.
            note(p,"Survived your contract"..place(i),4).hunted=true
        elseif choice=="pass" and p.tier then
            -- The player remembers declining. The target never heard about it.
            note(p,"You passed on a contract for them"..place(i),2)
        end
    end
    -- A tip delays the next real dispute involving that person's current
    -- family. It never creates a second raid or writes a destination.
    function S.warning(attacker,defender,i)
        for _,r in ipairs(rows) do
            if not r.owes or r.dead or (w.job and r.uid==w.job.uid) then continue end
            for k,b in ipairs(w.bases) do
                if b.vacantUntil or (b.owner~=attacker and b.owner~=defender) then continue end
                local p=S.roster(w,k,r.uid)
                if p and (p.grudge==0 or (r.spared and r.peace)) and not (S.stillHere and S.stillHere(p.uid)) then
                    r.owes=nil
                    note(p,"Warned you about "..C.sites[i].label)
                    return p.name
                end
            end
        end
        return pocket.warning(w,C,S,attacker,defender,i)
    end
    return M
end
return connections
