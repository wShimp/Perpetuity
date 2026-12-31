-- Encounter journal. One isolated storage key, one atomic save, no engine handles.
-- Blocks store newest first. A small UID index locates the block, and per-block
-- counts let the reader skip whole pages without decoding old encounters.
local Journal = {}
Journal.__index = Journal
local KEY, MAX, BLOCK, BYTES = "inPerpetuityJournalV1", 10000, 128, 94
local category = {G="Gang", C="Civilian", A="Animal"}
local states = {S="Seen", M="Met", W="Wounded", D="Dead", P="Promoted", R="Replaced", X="Departed"}
local codes = {}
for k,v in pairs(states) do codes[v]=k end

local function block(data)
    return {data=data, All=0, Gang=0, Civilian=0, Animal=0, Dead=0, MetLocal=0}
end
local function count(b,group,status,n)
    local filter=category[group]
    b.All+=n
    b[filter]+=n
    if group=="C" and status=="M" then b.MetLocal+=n end
    if status=="D" then b.Dead+=n end
end
local function integer(n)
    return type(n)=="number" and n>=0 and n<=9007199254740991 and n%1==0
end
local function field(s)
    if type(s)~="string" or #s==0 then return nil end
    -- Delimiters and JSON escape characters cannot expand a block on disk.
    return (s:gsub('[%c~|"\\]'," "))
end
local function clip(s,n)
    if #s<=n then return s end
    while n>0 and math.floor(string.byte(s,n+1)/64)==2 do n-=1 end
    return s:sub(1,n)
end
local function decode(s,personalName)
    local uid,g,code,t,site,owner,name,role=s:match("^~(%d+)|([GCA])([SMWDPRX])|(%d+)|(%d+)|([^|]+)|([^|]+)|([^|]+)$")
    if not g then return nil end
    uid=tonumber(uid)
    -- Read old faction-only labels consistently without rewriting the
    -- journal, changing its recency order, or touching the injury records.
    if personalName and g~="A" then name=personalName(uid,name) end
    local rig
    if g=="A" then
        local base,kind=role:match("^(.+)@(%a+)$")
        if kind then role=base rig=kind end
    end
    return {uid=uid,rig=rig,status=states[code],t=tonumber(t),site=tonumber(site),
        owner=owner,name=name,role=if role=="Soldier" or role=="Second" then "Member" else role},g,code
end

-- Keep the in-memory V1 rows for lookups. The common civilian prefix
-- repeats thousands of times. Fold it once per changed block on disk.
-- '~' cannot occur in a field, and the leading marker makes older
-- readers lock the journal instead of interpreting a partial block.
local function fold(data)
    local s,n=data:gsub("~(%d+)|C(%a)|(%d+)|0|Civilian|","~%1!%2!%3|")
    return if n>0 then "!"..s else data
end
local function load(self,items,limit)
    if items==nil then return true end
    if type(items)~="table" or (not self.plan and #items>160) or (#items==0 and next(items)~=nil) then return false end
    for i=#self.blocks+1,math.min(#items,#self.blocks+limit) do
        local data=items[i]
        if self.plan then
            if type(data)~="number" or data<1 or data%1~=0 or data>self.plan.serial then return false end
            data=self.storage.get("people."..data)
        end
        if type(data)~="string" or #data>BLOCK*BYTES then return false end
        if data:sub(1,1)=="!" then
            data=data:sub(2):gsub("~(%d+)!([SMWDPRX])!(%d+)|","~%1|C%2|%3|0|Civilian|")
            if #data>BLOCK*BYTES or self.plan or fold(data)~=items[i] then return false end
        end
        if data:sub(1,1)~="~" then return false end
        local b=block(data)
        if self.plan then
            b.id=items[i]
            b.written=data
        elseif self.storage.budget and not self.storage.native then
            b.source=data
            b.disk=if items[i]==data then fold(data) else items[i]
            if b.disk~=items[i] then self.dirty=true end
        end
        local start=1
        -- Plain delimiter searches avoid spending the host's VM interrupt
        -- allowance on a multi-capture pattern for every stored record.
        while start<=#data do
            local stop=data:find("~",start+1,true) or #data+1
            local sep=data:find("|",start+1,true)
            if not sep or stop-start>BYTES or sep>=stop-3 then return false end
            local k=tonumber(data:sub(start+1,sep-1))
            local g,code=data:sub(sep+1,sep+1),data:sub(sep+2,sep+2)
            if not integer(k) or k<=0 or self.index[k] or not category[g] or not states[code] then return false end
            -- Skip time, site and owner to reserve the saved spelling.
            local first=sep+4
            for _=1,3 do
                local bar=data:find("|",first,true)
                if not bar or bar>=stop then return false end
                first=bar+1
            end
            local last=data:find("|",first,true)
            if not last or last>=stop or last==first then return false end
            local name=data:sub(first,last-1):lower()
            if self.reserve then self.reserve(name,k,b)
            else self.names[name]=true self.index[k]=b end
            count(b,g,code,1)
            start=stop
        end
        if b.All==0 or b.All>BLOCK then return false end
        self.blocks[i]=b
        self.total+=b.All
        if self.plan then self.reader.clean(self,b) end
    end
    return self.storage.native or self.total<=MAX
end

-- The runtime calls this once per callback until all IDs are available.
-- A failed read at any point discards the partial index and locks writes.
function Journal:loadNext(limit)
    local items=self.loading
    local ok,valid=pcall(load,self,items,limit or (if self.reserve then 3 else 8))
    if not ok or not valid then
        self.log("Journal unreadable. Original records preserved.")
        self.blocks,self.index,self.names,self.total,self.locked={},{},{},0,true
        self.dirty=nil
    elseif items and #self.blocks<#items then return end
    self.loading=nil
end

function Journal.new(storage,log,incremental)
    local self=setmetatable({storage=storage,log=log or function() end,blocks={},index={},names={},total=0},Journal)
    -- A campaign imported from an earlier release may already own a version-one journal.
    -- Keep its key so an upgrade never creates a second copy of a large journal.
    self.key=KEY
    local read,history=pcall(storage.get,"encounterReports")
    self.reportsUnavailable=not read or (history~=nil and type(history)~="table")
    self.entries=if read and type(history)=="table" then history else {}
    self.byId={}
    for _,row in ipairs(self.entries) do
        if type(row)~="table" or not integer(row.uid) or self.byId[row.uid] then
            self.reportsUnavailable=true
            break
        end
        self.byId[row.uid]=row
    end
    local ok,items=pcall(storage.get,KEY)
    if storage.native then
        self.reader=if Extended then Extended.records else require("./records")
        self.reader.paging(self)
        self.pending={}
        self.misses={}
        if type(items)=="table" and items.version==2 then
            self.plan=items
            items=items.ids
            ok=type(items)=="table" and type(self.plan.serial)=="number"
        elseif items then self.dirty=true end
        if self.reportsUnavailable then ok=false end
        if #self.entries>0 and not self.reportsUnavailable then
            self.reportsDirty=true
            for _,r in ipairs(self.entries) do self.pending[r.uid]=r end
        end
    end
    if ok and items==nil and not storage.native and type(storage.keys)=="function" then
        local listed,keys=pcall(storage.keys)
        if listed and type(keys)=="table" then
            for _,key in ipairs(keys) do
                if type(key)=="string" and key~=KEY and key:match("JournalV1$") then
                    self.key=key
                    ok,items=pcall(storage.get,key)
                    break
                end
            end
        end
    end
    self.loading=if ok then items else false
    self:loadNext(if incremental then nil else math.huge)
    return self
end

-- After an update, merge adjacent small blocks. This keeps the saved array
-- below 160 strings even when players repeatedly revisit the oldest people.
local function compact(self,b)
    local blocks=self.blocks
    local i=table.find(blocks,b)
    if b.All==0 then
        table.remove(blocks,i)
        if self.retire then self.retire(b) end
        return
    end
    if i>1 and blocks[i-1].All+b.All<=BLOCK then i-=1 end
    local a,other=blocks[i],blocks[i+1]
    if not other or a.All+other.All>BLOCK then return end
    a.data..=other.data
    for uid in other.data:gmatch("~(%d+)|") do self.index[tonumber(uid)]=a end
    for _,k in ipairs({"All","Gang","Civilian","Animal","Dead","MetLocal"}) do a[k]+=other[k] end
    table.remove(blocks,i+1)
    if self.retire then self.retire(other) end
end

-- Earlier builds stored a discoverable family label in the personal-name field.
-- Fix the packed rows in place so page order, filters, and injury IDs stay aligned.
function Journal:members(labels,assign)
    if self.locked then return end
    local needed=false
    for label in pairs(labels) do if self.names[label] then needed=true break end end
    if not needed then return end
    for _,b in ipairs(self.blocks) do
        b.data=b.data:gsub("~(%d+)|([GC])(%a)|(%d+|%d+|)([^|]+)|([^|]+)|([^~]+)",function(id,g,state,stamp,owner,name,role)
            local family=labels[name:lower()]
            if not family then return end
            local civilian=g=="C"
            if civilian then
                if owner~="Civilian" or (role~="Member" and role~="Local") then return end
                b.Civilian-=1 b.Gang+=1
                if state=="M" then b.MetLocal-=1 end
                owner=family role="Member"
            end
            local head="~"..id.."|G"..state.."|"..stamp..owner.."|"
            local full=assign(tonumber(id),family,not civilian)
            self.dirty=true
            return head..clip(full,BYTES-#head-1-#role).."|"..role
        end)
    end
end

-- A short-lived optics bug stored discoverable vehicle labels in People.
-- Repair only exact, sighting-only records with a matching field note.
-- Names generated for unidentified objects cannot be distinguished safely.
local models={["'95 Impaler SZ"]=true,["'98 Stanier"]=true,["Stanier G2"]=true,D7700=true,Allander=true}
function Journal:cleanSightings(w)
    if self.locked or self.loading or self.reportsUnavailable or type(w.sightings)~="string" then return end
    local notes=w.sightings:gsub("~(%d+)|([^~]*)",function(key,note)
        -- Match the field-note layout written by LocalNews.spotted, including
        -- the empty timestamp used before the world clock is available.
        if not note:match("^[1-9]%d*|[^|]+|[^|]*|%d+|[^|]+$") then return end
        local uid=tonumber(key)
        local b=self.index[uid]
        if not b or self.byId[uid] or (w.job and w.job.uid==uid) then return end
        local first=b.data:find("~"..key.."|CS|",1,true)
        if not first then return end
        local stop=b.data:find("~",first+1,true) or #b.data+1
        local name=b.data:sub(first,stop-1):match("^~%d+|CS|%d+|0|Civilian|([^|]+)|Local$")
        if not models[name] then return end
        b.data=b.data:sub(1,first-1)..b.data:sub(stop)
        count(b,"C","S",-1)
        self.index[uid]=nil
        self.total-=1
        compact(self,b)
        if self.total==0 then table.clear(self.names) end
        self.dirty=true self.search=nil
        return ""
    end)
    w.sightings=notes
end

function Journal:record(row)
    if self.locked or type(row)~="table" or not integer(row.uid) or row.uid==0
        or not integer(row.t) or not integer(row.site) or row.site>999 then return false end
    local code,owner,name,role=codes[row.status],field(row.owner),field(row.name),field(row.role)
    if not code or not owner or not name or not role or #owner>18 then return false end
    local g=if owner=="Animal" then "A" elseif owner=="Civilian" then "C" else "G"
    local prefix=string.format("~%.0f|",row.uid)
    local head=prefix..g..code..string.format("|%.0f|%d|",row.t,row.site)..owner.."|"
    local room=BYTES-#head-1
    local rig=if g=="A" and type(row.rig)=="string" and row.rig:match("^%a+$") and #row.rig<=18 then row.rig else nil
    local suffix=if rig then "@"..rig else ""
    room-=#suffix
    role=clip(role,math.max(room-#name,math.floor(room/3)))
    name=clip(name,room-#role)
    local packed=head..name.."|"..role..suffix
    local b=self.index[row.uid]
    local blocks=self.blocks
    if b then
        local start=b.data:find(prefix,1,true)
        local stop=b.data:find("~",start+1,true) or #b.data+1
        local prior,group,status=decode(b.data:sub(start,stop-1))
        if not prior or status=="D" or row.t<prior.t or (code=="S" and status~="S") then return false end
        if not row.reunion and prior.status==row.status and prior.name==name and prior.owner==owner
            and prior.role==role and prior.rig==rig and prior.site==row.site then return false end
        b.data=b.data:sub(1,start-1)..b.data:sub(stop)
        count(b,group,status,-1)
        compact(self,b)
    elseif self.total>=MAX and not self.storage.native then
        local tail=blocks[#blocks]
        local pos=tail.data:match("()~[^~]+$",-BYTES)
        local old,group,status=decode(tail.data:sub(pos))
        if not old then return false end
        self.index[old.uid]=nil
        tail.data=tail.data:sub(1,pos-1)
        count(tail,group,status,-1)
        compact(self,tail)
    else
        self.total+=1
    end
    local front=blocks[1]
    if not front or front.All>=BLOCK then
        front=block("")
        table.insert(blocks,1,front)
    end
    front.data=packed..front.data
    if self.reserve then
        self.reserve(name:lower(),row.uid,front)
        -- Generated names are provisional until recorded. The durable
        -- index now answers both reservation checks and identity lookups.
        rawset(self.names,name:lower(),nil)
        if self.assigned and self.assigned[row.uid]==name then self.assigned[row.uid]=nil end
    else self.names[name:lower()]=true self.index[row.uid]=front end
    count(front,g,code,1)
    self.search=nil
    self.dirty=true
    return true
end

-- Keep the default view on the original six-row path. For a custom order,
-- index compact records in small batches. Only decode the visible rows.
local order={"Recent","Name A-Z","Family","Rank"}
local roles={"All ranks","Boss","Captain","Lieutenant","Enforcer","Member","Raider","Foreman"}
local ordinals={}
for i,role in ipairs(roles) do ordinals[role]=string.char(64+i) end
local types={"All","Gang","Civilian","Animal","Dead","Rivals"}
local fields={"order","family","rank"}

-- Rivalries can change without a journal entry. Snapshot only membership,
-- and visit the indexed blocks in journal order to retain recency ties.
local function sameRivals(q,active)
    local n=0
    for uid,yes in pairs(active) do
        if yes then
            if not q.ids[uid] then return false end
            n+=1
        end
    end
    return n==q.count
end

-- The highlighted query drives both the list and the detail pane. Never
-- clamp the saved row or discard the saved filters while browsing choices.
function Journal:preview(ui)
    if not ui.filterCursor and not ui.pick then return ui end
    local q={filter=ui.filter,order=ui.order,family=ui.family,rank=ui.rank,person=ui.person}
    if ui.filterCursor and ui.filterCursor~=ui.filter then
        q.filter=ui.filterCursor q.person=1
        if q.filter==3 or q.filter==4 then
            q.family=1 q.rank=1
            if q.order>2 then q.order=1 end
        end
    elseif ui.pick then
        q.findCol=ui.findCol q.pick=ui.pick
        local field=fields[ui.findCol]
        q.committed=ui[field]
        q[field]=ui.pick
        if ui.pick~=q.committed then q.person=1 end
    end
    return q
end

function Journal:filters(C,teams,ui)
    local families=self.families
    if not families then
        families={"All families"}
        for _,key in ipairs(teams) do table.insert(families,C.groups[key].label) end
        self.families=families
    end
    local gang=ui.filter~=3 and ui.filter~=4
    local col=ui.findCol
    local labels={order[ui.order],families[ui.family],roles[ui.rank]}
    local choices=if col==2 then families elseif col==3 then roles
        elseif gang then order else {"Recent","Name A-Z"}
    return {labels=labels,enabled=gang,col=col,field=fields[col],choice=ui.pick,committed=ui.committed,choices=if ui.pick then choices else nil,
        size=#choices,color=teams[ui.family-1],active=ui.family>1 or ui.rank>1}
end

function Journal:find(C,teams,ui,first,limit)
    local filter=types[ui.filter]
    local active=if filter=="Rivals" then self.rivalIds or {} else nil
    if not active and ui.order==1 and ui.family==1 and ui.rank==1 then
        self.search=nil
        return self:page(filter,first,limit)
    end
    local q=self.search
    local family,rank,sort=teams[ui.family-1],if ui.rank>1 then roles[ui.rank] else nil,ui.order
    if not q or q.category~=filter or q.sort~=sort or q.family~=family or q.rank~=rank
        or (active and not sameRivals(q,active)) then
        q={category=filter,sort=sort,family=family,rank=rank,keys={},cursor=1}
        if active then
            q.ids,q.count,q.blocks={},0,{}
            local needed={}
            for uid,yes in pairs(active) do
                if not yes then continue end
                q.ids[uid]=true
                q.count+=1
                local b=self.index[uid]
                if b then needed[b]=true end
            end
            for _,b in ipairs(self.blocks) do
                if needed[b] then table.insert(q.blocks,b) end
            end
        end
        if self.storage.order and sort~=1 and not active and self.total>4096 then
            q.stream=self.reader.order(self.storage.order)
            self.ordered=true
        end
        self.search=q
    end
    local keys=q.keys
    if not q.done and not q.unpackAt and not q.poll then
        local blocks=q.blocks or self.blocks
        local last=math.min(q.cursor+5,#blocks)
        for i=q.cursor,last do
            local b=blocks[i]
            if b[filter]==0 or (family or rank) and b.Gang==0 then continue end
            for start,uid,g,status,owner,name,role,stop in b.data:gmatch("()~(%d+)|([GCA])([SMWDPRX])|%d+|%d+|([^|]+)|([^|]+)|([^~]+)()") do
                if active then
                    if status=="D" or not q.ids[tonumber(uid)] then continue end
                elseif filter~="All" and category[g]~=filter and not (filter=="Dead" and status=="D") then continue end
                if family and owner~=family then continue end
                if role=="Soldier" or role=="Second" then role="Member" end
                if rank and role~=rank then continue end
                local key=""
                if sort==2 then
                    if self.personalName and g~="A" then name=self.personalName(tonumber(uid),name) end
                    key=name:lower()
                elseif sort==3 then key=if C.groups[owner] then C.groups[owner].label:lower() else "z"..owner
                elseif sort==4 then key=ordinals[role] or "Z" end
                -- Record order is newest first. Break ties without relying on sort stability.
                if q.stream then q.stream.add(key,uid)
                elseif self.reserve then
                    table.insert(keys,if sort==1 then tonumber(uid) else key..string.pack(">BI4d",1,#keys,tonumber(uid)))
                else
                    local prefix=if sort==1 then "" else key..string.format("\001%05d",#keys)
                    table.insert(keys,prefix..b.data:sub(start,stop-1))
                end
            end
        end
        q.cursor=last+1
        if last<#blocks then return {},0,true end
        if q.stream then
            q.stream.finish()
            q.poll=true
        else
            if sort~=1 then table.sort(keys) end
            if self.reserve and sort~=1 then q.unpackAt=1 else q.done=true end
        end
    end
    -- Retain only IDs after sorting. Limit conversion work per menu tick.
    if q.unpackAt then
        local last=math.min(#keys,q.unpackAt+2047)
        for i=q.unpackAt,last do keys[i]=string.unpack(">d",keys[i],-8) end
        q.unpackAt=last+1
        if last<#keys then return {},0,true end
        q.done=true q.unpackAt=nil
    end
    local total,origin=#keys,1
    if q.stream then
        keys,total,origin=q.stream.page(first,limit)
        if not keys then return {},0,true end
        q.done=true
    end
    local rows={}
    -- Alphabetical neighbours often live in completely different blocks.
    -- Reuse overlapping rows when scrolling, never expose cached tables
    -- to the display layer which adds session-specific fields.
    local visible=if self.reserve and limit<=24 then {} else nil
    for n=first,math.min(total,first+limit-1) do
        local key=keys[n-origin+1]
        local row
        if self.reserve then
            row=(q.visible and q.visible[key]) or self:lookup(key)
            if row and visible then
                visible[key]=row
                row=table.clone(row)
            end
        else
            local start=key:find("~",1,true)
            row=decode(key:sub(start),self.personalName)
        end
        if row then table.insert(rows,row) end
    end
    q.visible=visible
    return rows,total,false
end

function Journal:lookup(uid)
    local b=self.index[uid]
    if not b then return end
    -- Literal delimiters let the VM skip unrelated entries in one search.
    -- A pattern scan for every saved contact can exhaust a VISE tick.
    local start=b.data:find(string.format("~%.0f|",uid),1,true)
    if not start then return end
    local stop=b.data:find("~",start+1,true) or #b.data+1
    return (decode(b.data:sub(start,stop-1),self.personalName))
end
-- Only read recent introductions when the recruitment page is opened.
-- Skip ambient sightings without decoding every pedestrian in the journal.
function Journal:introductions(limit)
    local rows={}
    for _,b in ipairs(self.blocks) do
        if b.MetLocal==0 then continue end
        for line in b.data:gmatch("~%d+|CM|[^~]+") do
            local r=decode(line,self.personalName)
            if r and r.role=="Local" then
                table.insert(rows,r)
                if #rows>=limit then return rows end
            end
        end
    end
    return rows
end
function Journal:page(filter,first,limit)
    local rows,total={},0
    local skip=math.max(0,math.floor(first or 1)-1)
    limit=math.clamp(math.floor(limit or 10),0,MAX)
    for _,b in ipairs(self.blocks) do
        local n=b[filter]
        if type(n)~="number" then return {},0 end
        total+=n
        if skip>=n then skip-=n
        elseif #rows<limit then
            for start,g,status,stop in b.data:gmatch("()~%d+|([GCA])([SMWDPRX])|[^~]*()") do
                if filter=="All" or category[g]==filter or (filter=="Dead" and status=="D") then
                    if skip>0 then skip-=1
                    else
                        local row=decode(b.data:sub(start,stop-1),self.personalName)
                        if row then table.insert(rows,row) end
                        if #rows>=limit then break end
                    end
                end
            end
            skip=0
        end
    end
    return rows,total
end

function Journal:detail(uid,write)
    local r=self.byId[uid]
    if self.pending and not r and not self.locked and not self.misses[uid] then
        r=self.pending[uid] or self.storage.get("injury."..uid)
        if r then
            assert(r.uid==uid)
            self.byId[uid]=r
            table.insert(self.entries,r)
        else
            if (self.missCount or 0)>=256 then table.clear(self.misses) self.missCount=0 end
            self.misses[uid]=true self.missCount=(self.missCount or 0)+1
        end
    end
    if self.pending and r and not write and #self.entries>128 then
        self.byId[table.remove(self.entries,1).uid]=nil
    end
    if not write or self.locked then return r or (if write then {} else nil) end
    if r then table.remove(self.entries,table.find(self.entries,r))
    else r={uid=uid} self.byId[uid]=r end
    table.insert(self.entries,1,r)
    if self.pending then self.pending[uid]=r self.misses[uid]=nil end
    if #self.entries>96 then self.byId[table.remove(self.entries).uid]=nil end
    self.reportsDirty=true
    return r
end
function Journal:save(part)
    if self.locked or self.loading then return false end
    if self.storage.native then return self.reader.writePeople(self) end
    if self.reportsDirty and part~=3 then
        local ok,done=pcall(self.storage.set,"encounterReports",self.entries)
        if ok and done then self.reportsDirty=false else self.log("Report save deferred.") end
    end
    if part==2 or not self.dirty then return true end
    local values={}
    for i,b in ipairs(self.blocks) do
        if self.storage.budget and b.source~=b.data then
            b.source,b.disk=b.data,fold(b.data)
        end
        values[i]=b.disk or b.data
    end
    local ok,stored=pcall(self.storage.set,self.key,values)
    if not ok or not stored then
        if not self.warned then self.log("Journal save deferred. Records remain in memory.") end
        self.warned=true
        return false
    end
    self.dirty,self.warned=false,false
    return true
end
return Journal
