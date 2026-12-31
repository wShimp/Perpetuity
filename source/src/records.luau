-- Save only changed identity blocks and individual injury reports.
-- Never acknowledge dirty state until SQLite confirms the whole transaction.
local R={}
-- Resident IDs and category totals stay cheap. Only committed pages may
-- leave memory. Dirty blocks survive a failed transaction until retry.
local function remember(j,b)
    if b.hot then return end
    local q=j.hot
    if #q>=8 then
        local old=table.remove(q,1)
        old.hot=nil
        if rawget(old,"data")==old.written then
            old.data=nil old.written=nil
        end
    end
    b.hot=true
    table.insert(q,b)
end
local function bucket(s)
    local n=0
    for i=1,#s do n=(n*131+s:byte(i))%4294967296 end
    return math.max(1,n)
end
function R.paging(j)
    j.hot={}
    j.pages={__index=function(b,k)
        if k~="data" then return end
        local text=j.storage.get("people."..b.id)
        if type(text)~="string" or #text~=b.bytes or not text:match("^~") then
            j.locked=true
            error("Unreadable People page")
        end
        b.data=text b.written=text
        remember(j,b)
        return text
    end}
    -- One 24-byte entry per identity. A fixed set of chain heads and
    -- small slabs avoid large table resizes during a load or long session.
    -- The UID is a double to preserve every integer supported by the save.
    -- Two independent chains share the same entry, keyed by ID and spelling.
    local size,group=24,512
    local idHeads=buffer.create(65536)
    local nameHeads=buffer.create(65536)
    local slabs,blocks={},{}
    local used,serial=0,0
    local get,put=buffer.readu32,buffer.writeu32
    local function entry(n)
        return slabs[math.floor((n-1)/group)+1],((n-1)%group)*size
    end
    local function locate(id,create)
        local head=(id%16384)*4
        local first=get(idHeads,head)
        local n=first
        while n~=0 do
            local a,o=entry(n)
            if buffer.readf64(a,o)==id then return a,o,n end
            n=get(a,o+8)
        end
        if not create then return end
        if used%group==0 then table.insert(slabs,buffer.create(group*size)) end
        used+=1
        local a,o=entry(used)
        buffer.writef64(a,o,id)
        put(a,o+8,first)
        put(idHeads,head,used)
        return a,o,used
    end
    local function lookup(_,id)
        if type(id)~="number" then return end
        local a,o=locate(id,false)
        if a then return blocks[get(a,o+12)] end
    end
    local function assign(_,id,b)
        local a,o,n=locate(id,b~=nil)
        if not a then return end
        if b and not b.slot then
            serial+=1
            b.slot=serial
            blocks[serial]=b
        end
        put(a,o+12,if b then b.slot else 0)
        return a,o,n
    end
    j.retire=function(b)
        if b.slot then blocks[b.slot]=nil end
    end
    j.index=setmetatable({},{__index=lookup,__newindex=assign})
    j.reserve=function(name,uid,b)
        local a,o,num=assign(nil,uid,b)
        local code=bucket(name)
        local old=get(a,o+16)
        -- Zero is reserved for a missing name. Unlink on a rename.
        if old~=0 then
            if code==old then return end
            local prev,pos=nameHeads,(old%16384)*4
            while true do
                local link=get(prev,pos)
                local t,z=entry(link)
                if t==a and z==o then
                    put(prev,pos,get(a,o+20))
                    break
                end
                prev,pos=t,z+20
            end
        end
        local head=(code%16384)*4
        put(a,o+16,code)
        put(a,o+20,get(nameHeads,head))
        put(nameHeads,head,num)
    end
    setmetatable(j.names,{__index=function(_,name)
        local code=bucket(name)
        local n=get(nameHeads,(code%16384)*4)
        while n>0 do
            local a,o=entry(n)
            if get(a,o+16)==code then
                local b=blocks[get(a,o+12)]
                if b then
                    local data=b.data
                    local first=data:find(string.format("~%.0f|",buffer.readf64(a,o)),1,true)
                    if first then
                        local spelling=data:match("^~%d+|%a%a|%d+|%d+|[^|]+|([^|]+)|",first)
                        if spelling and spelling:lower()==name then return true end
                    end
                end
            end
            n=get(a,o+20)
        end
    end})
end
-- The native worker receives only matching sort keys and IDs. The current
-- campaign, pending edits and translations stay authoritative in Luau.
function R.order(send)
    send("Start")
    local batch,bytes,count={},0,0
    local function flush()
        if bytes>0 then
            send("Rows",nil,table.concat(batch))
            table.clear(batch)
            bytes=0
        end
    end
    local stream={}
    function stream.add(key,uid)
        local line=#key..":"..key..uid..";"
        if bytes+#line>3800 then flush() end
        table.insert(batch,line)
        bytes+=#line
        count+=1
    end
    function stream.finish()
        flush()
        send("Finish")
    end
    local start,ids
    function stream.page(first,limit)
        local last=math.min(count,first+limit-1)
        if not start or first<start or last>=start+#ids then
            local from=math.max(1,first-16)
            local list={}
            repeat
                local page=send("Page",tostring(from+#list))
                if page=="pending" then return end
                local values=string.split(page," ")
                assert(tonumber(values[1])==count and (#values>1 or from+#list>count),"Incomplete People order")
                for i=2,#values do table.insert(list,assert(tonumber(values[i]))) end
            until from+#list>last
            start,ids=from,list
        end
        return ids,count,start
    end
    return stream
end
function R.clean(j,b)
    local data=rawget(b,"data")
    if not data or not j.hot then return end
    b.written=data b.bytes=#data
    setmetatable(b,j.pages)
    remember(j,b)
end
local sessions=setmetatable({},{__mode="k"})
function R.bind(w,storage)
    local news=storage.get("editions") or {serial=0,rows={}}
    assert(type(news.serial)=="number" and type(news.rows)=="table")
    sessions[w]={store=storage,news=news,dirty={}}
end
function R.retire(w,story)
    local s=sessions[w]
    if not s then return end
    local a=s.news
    if #a.rows>=40 then
        a.serial+=1
        s.dirty["editions."..a.serial]=a.rows
        a.rows={}
    end
    table.insert(a.rows,1,story)
    s.dirty.editions=a
end
function R.more(w,S,list,cursor)
    local s=sessions[w]
    if not s or cursor<#list-6 then return end
    local a=s.news
    if s.list~=list then
        s.list=list s.older=a.serial+1
    end
    if s.older<=0 then return end
    local key="editions."..s.older
    local rows=if s.older>a.serial then a.rows else s.dirty[key] or s.store.get(key)
    assert(type(rows)=="table","Missing archived edition")
    for _,item in ipairs(S.city.edition(rows)) do table.insert(list,item) end
    s.older-=1
end
function R.save(w)
    local s=sessions[w]
    for key,v in pairs(s.dirty) do
        if not s.store.set(key,v) then return false end
    end
    return true
end
-- A descriptor is useful only when a provider has verified this exact
-- identity in the current generation. Store a whitelist, never handles.
function R.portrait(w,generation,uid,d)
    local s=sessions[w]
    if not s then return end
    local key="portrait."..uid
    if type(d)=="table" and d.schema==1 and d.verified==true and d.uid==uid
        and d.owner==s.store.owner and d.generation==generation and type(d.revision)=="number"
        and d.revision>=0 and d.revision%1==0 and type(d.beard)=="boolean"
        and (d.cut=="short" or d.cut=="long" or d.cut=="crop") then
        if s.uid==uid and s.face and s.face.revision==d.revision then return s.face end
        local face={schema=1,owner=d.owner,uid=uid,revision=d.revision,cut=d.cut,beard=d.beard,verified=true,generation=generation}
        for _,k in ipairs({"paper","skin","light","shadow","hair","shirt"}) do
            local c=d[k]
            if type(c)~="number" or c<0 or c>0xffffff or c%1~=0 then return end
            face[k]=c
        end
        s.face,s.uid=face,uid
        s.dirty[key]=face
        return face
    end
    if s.uid~=uid then
        local face=s.dirty[key] or s.store.get(key)
        if face and face.owner==s.store.owner and face.uid==uid and face.verified then
            face=table.clone(face)
            face.generation=generation
        else face=nil end
        s.uid,s.face=uid,face
    end
    return s.face
end
function R.injury(j,uid,frame,prior)
    if not frame then return end
    local r=j.pending[uid]
    if not r then return end
    j.hits=j.hits or {}
    -- First observation after migration also stores surviving pre-upgrade
    -- pose frames. The five-frame overlay remains cheap to render.
    if not r.hitCount and prior then
        local previous=string.split(prior,"|")
        for i=#previous,1,-1 do
            r.hitCount=(r.hitCount or 0)+1
            j.hits["impact."..uid.."."..r.hitCount]=previous[i]
        end
    end
    r.hitCount=(r.hitCount or 0)+1
    j.hits["impact."..uid.."."..r.hitCount]=frame
end
-- Keep the wireframe's five-row view stable. Fetch adjacent frames only
-- when the cursor crosses the edge, even for years of injury reports.
function R.hit(ui,j,dy,figure,injuries)
    local person=ui.inspect
    local r=person.report
    local count=r.hitCount or #r.frames
    local offset=r.offset or 0
    local nextHit=(offset+ui.frame-1+dy)%count+1
    if nextHit>offset and nextHit<=offset+#r.frames then
        ui.frame=nextHit-offset
        return
    end
    offset=math.clamp(if dy>0 then nextHit-5 else nextHit-1,0,count-5)
    if nextHit==count then offset=count-5 end
    local tracks={}
    for i=1,5 do
        local key="impact."..person.uid.."."..(count-offset-i+1)
        local item=(j.hits and j.hits[key]) or j.storage.get(key)
        if not item then return end
        tracks[i]=item
    end
    local subject=figure.subject(person)
    local page=figure.details({track=table.concat(tracks,"|")},subject)
    if #page.frames~=5 then return end
    local pet=person.owner=="Animal" and (figure.species(subject) or "Animal")
    r.frames=injuries(page,pet).frames
    r.offset=offset
    ui.frame=nextHit-offset
end
function R.writePeople(j)
    local db=j.storage
    if j.reportsDirty then
        for uid,row in pairs(j.pending) do
            if not db.set("injury."..uid,row) then return false end
        end
        for key,frame in pairs(j.hits or {}) do if not db.set(key,frame) then return false end end
        if not j.plan and not db.set("encounterReports",{}) then return false end
    end
    if j.dirty or not j.plan then
        local plan={version=2,serial=if j.plan then j.plan.serial else 0,ids={}}
        local keep={}
        for i,b in ipairs(j.blocks) do
            local id=b.id
            if not id then plan.serial+=1 id=plan.serial end
            if not b.id or b.written~=rawget(b,"data") then
                if not db.set("people."..id,b.data) then return false end
            end
            plan.ids[i]=id
            keep[id]=true
        end
        if j.plan then
            for _,id in ipairs(j.plan.ids) do
                if not keep[id] and not db.remove("people."..id) then return false end
            end
        end
        if not db.set(j.key,plan) then return false end
        j.nextPlan=plan
    end
    return true
end
function R.saved(w,j)
    if j.nextPlan then
        j.plan=j.nextPlan j.nextPlan=nil
        for i,b in ipairs(j.blocks) do b.id=j.plan.ids[i] R.clean(j,b) end
    end
    if j.hits then table.clear(j.hits) end
    table.clear(j.pending)
    j.dirty,j.reportsDirty=false,false
    table.clear(sessions[w].dirty)
end
return R
