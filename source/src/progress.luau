-- A confirmed Story slot is always the bank identity. Sharing redirects just the
-- mod campaign and its history. No native save or external account is touched.
local P={}
local Budget=if Extended then Extended.saveBudget else require("./savebudget")
local INDEX="PerpetuitySharing1"
local ledger={"pending","banked","receipt","transfer","johnCredits","payAt","lastCalendar"}
local function valid(s)
    return type(s)=="string" and (s:match("^SARC%d%d%d%d$")~=nil or s:match("^SAVE%d%d%d%d$")~=nil)
end
local function extract(w)
    local t={}
    for _,k in ipairs(ledger) do t[k]=w[k] end
    return t
end
local function apply(w,t)
    for _,k in ipairs(ledger) do w[k]=t[k] end
end
local function validIndex(t)
    if type(t)~="table" or type(t.links)~="table" or type(t.archives)~="table" or t.version~=1 then return false end
    if t.all and not (valid(t.all) and t.archives[t.all]) then return false end
    for s,done in pairs(t.archives) do if not valid(s) or done~=true then return false end end
    for s,to in pairs(t.links) do
        if not valid(s) or not valid(to) or t.links[to] or not t.archives[to] then return false end
    end
    return true
end
local function target(index,slot)
    return index.all or index.links[slot] or slot
end
local function label(mode)
    if mode.split then return "Separate copy" end
    return if mode.all then "All saves / "..mode.to elseif mode.to then "Link / "..mode.to else "Per save"
end

function P.open(vise,slot,key,log,validateSource)
    assert(valid(slot),"No confirmed story slot")
    local db=vise.storage
    local ok,index=pcall(db.get,INDEX)
    local savedIndex=index
    if ok and index==nil then index={version=1,links={},archives={}} end
    if not ok or not validIndex(index) then
        log("Cannot read campaign links for "..slot..". No writes allowed.")
        return nil
    end
    local owner=target(index,slot)
    local prefix=owner.."."
    local p={owner=owner,slot=slot,native=db.native,atomic=db.atomic,order=db.order}
    local budget=if db.native then {
        used=0,read=function()end,refresh=function()end,
        set=function(name,value) return db.set(prefix..name,value) end,
        summary=function() return "SQLite / automatic backups" end
    } else Budget.open(db,prefix,key,log)
    p.budget=budget
    budget.read(INDEX,savedIndex)
    local deferred={}
    local primary,others=nil,nil
    local last="none this session"
    local function describe()
        return "story "..slot.." / campaign "..owner
    end
    if slot~=owner then log("Linked "..describe()) end
    if db.native then
        function p.keys()
            local a={}
            for _,k in ipairs(db.keys()) do
                if k:sub(1,#prefix)==prefix then table.insert(a,k:sub(#prefix+1)) end
            end
            return a
        end
        function p.remove(k) return db.remove(prefix..k) end
    end
    function p.get(k)
        local worked,value=pcall(db.get,prefix..k)
        if not worked then
            log("Read exception / "..describe().." / "..k)
            p.readError=true
            error("Storage read failed")
        end
        budget.read(prefix..k,value)
        return value
    end
    -- Only the active slot's ledger enters the simulation. Keep the original
    -- ledger at the top level for compatibility with independent saves.
    function p.enter(w,validate)
        if w==nil then
            -- A missing campaign with surviving history is an incomplete
            -- read or a damaged save, never evidence of a new game.
            return owner==slot and not index.archives[slot] and p.get("worldNews")==nil
                and p.get("encounterReports")==nil and p.get("inPerpetuityJournalV1")==nil
        end
        if w.slotLedgers~=nil and type(w.slotLedgers)~="table" then return false end
        for sid,account in pairs(w.slotLedgers or {}) do
            if not valid(sid) or sid==owner or type(account)~="table"
                or type(account.pending)~="number" or type(account.banked)~="number" then return false end
        end
        if owner==slot then return true end
        others=table.clone(w.slotLedgers or {})
        primary=extract(w)
        local t=others[slot]
        if t==nil then t={pending=0,banked=0} end
        if type(t)~="table" then return false end
        apply(w,t)
        w.slotLedgers=nil
        return validate(w)
    end
    function p.snapshot(w,pack)
        if owner==slot then return pack(w) end
        local t=table.clone(w)
        local list=table.clone(others)
        list[slot]=extract(w)
        t.slotLedgers=list
        apply(t,primary)
        return pack(t)
    end
    function p.failed(reason,k)
        if p.failure~=reason then
            log("Save "..reason.." / "..describe().." / "..(k or key).." / last campaign write "..last..
                (if db.native then ". Check PerpetuityStorage.asi, disk space and the database folder." else ". Check the runner's scripts/.data write access, disk space and VISE storage limit."))
        end
        p.failure=reason
        return false
    end
    function p.set(k,v)
        if p.readError then return p.failed("blocked after read error",k) end
        local now=vise.perf.now_ms
        local t=now()
        local worked,saved=pcall(budget.set,k,v)
        local ms=now()-t
        if ms>=5 then log(string.format("Save %s %.1f ms",k,ms)) end
        if not worked or saved~=true then
            local reason=if worked then "refused" else "exception"
            if k==key then return p.failed(reason) end
            if not deferred[k] then log("Save "..reason.." / "..describe().." / "..k.." / last campaign write "..last) end
            deferred[k]=true
            p.deferred=k
            return false
        end
        if k==key then
            last=owner.." seq "..tostring(v.seq).." at "..math.floor(t/1000).."s"
            if p.failure then log("Campaign write recovered / "..last) end
            p.failure=nil
        elseif deferred[k] then
            deferred[k]=nil
            p.deferred=next(deferred)
        end
        return true
    end
    local function current()
        return {to=index.all or index.links[slot],all=index.all~=nil}
    end
    function p.row(edit)
        local m=if edit then edit.choices[edit.cursor] else current()
        local note
        if edit then
            note=edit.problem or edit.preview
        else
            note=p.message or ("Playing "..owner..". Choose a separate campaign, link this save to another, or share one across this runner. BuckMe stays per save. Changes apply on the next Story load.")
        end
        return {"Campaign saving",label(m),note}
    end
    function p.select(edit,step)
        edit.cursor=(edit.cursor+step-1)%#edit.choices+1
        edit.problem=nil edit.confirm=nil
        local m=edit.choices[edit.cursor]
        if m.split then
            edit.preview="For a copied Story save. Start a new, separate campaign and ledger. After confirming, save GTA in the copy and reload it. The original campaign stays intact."
            return
        end
        local to=m.to or slot
        local read,w=pcall(db.get,to.."."..key)
        if read and w==nil and not m.to and not index.archives[to] then
            edit.preview="Stop sharing. Begin a separate campaign on this save at the next Story load. Other explicit links stay in effect."
            return
        end
        if not read or type(w)~="table" or type(w.jobs)~="number" then
            edit.problem="Source unavailable. No changes made."
            return
        end
        local preview=to.." / "..tostring(w.jobs).." jobs. "
        local hint=if m.all then "All saves on this runner, including new games, will use this campaign."
            elseif m.to and index.all then "Stop sharing across this runner. Link this save only. Its original campaign stays separate."
            elseif m.to then "Only link saves from one playthrough. This save's original campaign stays separate."
            elseif index.all then "Stop sharing across this runner. Other explicit links stay in effect. Restore this save's own campaign."
            else "Restore this save's independent campaign. Other saves keep their choices."
        edit.preview=preview..hint.." BuckMe stays per save. Applies on next Story load."
    end
    function p.choose(edit)
        local choices={{},{all=true,to=owner}}
        local otherUser=false
        for _,to in pairs(index.links) do if to==slot then otherUser=true end end
        local listed,keys=pcall(db.campaigns or db.keys)
        if not otherUser and listed and type(keys)=="table" then
            table.sort(keys)
            for _,k in ipairs(keys) do
                local to=k:match("^(%w+)%.campaign$")
                if valid(to) and to~=slot and not index.links[to] then table.insert(choices,{to=to}) end
            end
        end
        if p.split and not index.all then table.insert(choices,{split=true}) end
        edit.choices=choices edit.cursor=1
        for i,m in ipairs(choices) do if label(m)==label(current()) then edit.cursor=i break end end
        p.select(edit,0)
    end
    -- Complete the one-time source backup before exposing a route. Each key
    -- stays below VISE's independent node cap. Never overwrite an older backup.
    local function archive(to,created)
        local path=to..".beforeSharing."
        for _,k in ipairs({key,"worldNews","encounterReports","inPerpetuityJournalV1"}) do
            local v=db.get(to.."."..k)
            assert(v~=nil or k~=key)
            if v~=nil then
                local dst=path..k
                assert(db.get(dst)==nil and db.set(dst,v)==true)
                table.insert(created,dst)
            end
        end
    end
    function p.commit(edit,save,awaiting)
        if edit.problem then return false end
        local m=edit.choices[edit.cursor]
        if label(m)==label(current()) then return true end
        if not edit.confirm then
            edit.confirm=true
            edit.preview="Confirm "..label(m).."? "..edit.preview
            return false
        end
        if awaiting or not save() or p.deferred then
            edit.problem="Wait for payments and saving to finish, then try again."
            return false
        end
        if m.split then
            local id,why=p.split()
            if not id then edit.problem=why return false end
            p.message="Separate copy "..id.." reserved. Save GTA in the copy and reload it. This session still uses "..owner.."."
            p.split=nil
            return true
        end
        local nextIndex={version=1,links=table.clone(index.links),archives=table.clone(index.archives)}
        if m.all then nextIndex.all=m.to else nextIndex.links[slot]=m.to end
        local created={}
        local function link()
            local source=m.to or slot
            local v=db.get(source.."."..key)
            if v or m.to or index.archives[source] then assert(validateSource(v)) end
            if m.to and not nextIndex.archives[m.to] then
                if db.native then assert(db.archive(m.to..".")) else archive(m.to,created) end
                nextIndex.archives[m.to]=true
            end
            assert(validIndex(nextIndex) and db.set(INDEX,nextIndex)==true)
            return true
        end
        local wrote=pcall(function()
            if db.native then assert(db.backup() and db.atomic(link)) else link() end
        end)
        if not wrote then
            -- Never remove a pre-existing key, even following a partial write.
            for _,k in ipairs(created) do pcall(db.remove,k) end
            log("Sharing change failed / "..describe()..". Check source, backup keys and available storage.")
            edit.problem="Could not verify the campaign or save its backup and links. Check vise.log. No switch made."
            return false
        end
        index=nextIndex
        budget.refresh()
        p.message="Saved. Still playing "..owner..". Load a Story save to switch. Independent campaigns and per-save BuckMe records are kept."
        return true
    end
    return p
end
return P
