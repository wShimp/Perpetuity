-- Archive all distinct dispatches. Only a counter and compact job details need to be saved.
-- 0.1.2 story IDs start at 101. Retain them separately from the numbered sequence.
local Mail={}
local function put(w)
    w.dogSent+=1
    if #w.letters>=100 then table.remove(w.letters) end
    table.insert(w.letters,1,(w.dogSent-1)%100+1)
end
function Mail.init(w)
    if w.dogVersion~=1 then
        local old={}
        if type(w.letters)=="table" then
            for _,id in ipairs(w.letters) do
                if type(id)=="number" and id>=101 and id<=1812 then table.insert(old,id) end
            end
        end
        w.oldMail=old
        w.dogVersion=1
        w.dogSent=0
        w.letters={}
    end
    if not w.letters then
        w.letters={}
        for n=1,math.min(w.dogSent,100) do
            w.letters[n]=(w.dogSent-n)%100+1
        end
    end
    w.oldMail=w.oldMail or {}
    if w.job and not w.job.chapter then
        w.job.chapter=Mail.open(w)
        w.job.note=Mail.preview(2*w.job.chapter-1)
    end
end
function Mail.snapshot(w)
    local out=table.clone(w)
    out.news=nil
    out.letters=nil
    if out.oldMail and #out.oldMail==0 then out.oldMail=nil end
    -- History is stored independently. Keep a short fallback for 0.1.2 readers.
    if #w.feed>8 then
        out.feed={}
        table.move(w.feed,1,8,1,out.feed)
    end
    return out
end
-- VISE caps each saved value at 1024 nodes, regardless of the file size.
-- Compact only large snapshots. Keep money, jobs and officer identities readable
-- and commit all the optional records in the same atomic campaign write.
local function nodes(v)
    local n=1
    for _,a in pairs(v) do n+=if type(a)=="table" then nodes(a) else 1 end
    return n
end
local function pack(rows)
    if not rows then return end
    local result={}
    for _,r in ipairs(rows) do
        local fields={}
        for k,v in pairs(r) do
            local t=type(v)
            assert(t=="string" or t=="number" or t=="boolean")
            local s=tostring(v):gsub("[%%~|]",function(c) return string.format("%%%02X",string.byte(c)) end)
            table.insert(fields,k.."="..t:sub(1,1)..s)
        end
        table.insert(result,table.concat(fields,"|"))
    end
    return table.concat(result,"~")
end
local function unpackRows(s)
    if not s or s=="" then return end
    local rows={}
    for _,line in ipairs(string.split(s,"~")) do
        local row={}
        for _,entry in ipairs(string.split(line,"|")) do
            local k,t,v=entry:match("^(%w+)=([nsb])(.*)$")
            assert(k)
            row[k]=if t=="s" then v:gsub("%%(%x%x)",function(h) return string.char(tonumber(h,16)) end)
                elseif t=="b" then v=="true" else assert(tonumber(v))
        end
        table.insert(rows,row)
    end
    return rows
end
function Mail.storage(w)
    local out=Mail.snapshot(w)
    -- A shared campaign can hold many independent bank records. Preserve
    -- every receipt and unresolved payment inside the same atomic write.
    if w.slotLedgers and nodes(w.slotLedgers)>32 then
        out.buckMeSlots={}
        for slot,account in pairs(w.slotLedgers) do
            local scalar=table.clone(account)
            scalar.receipt=nil scalar.transfer=nil scalar.johnCredits=nil
            local records={scalar,account.receipt or {empty=true},account.transfer or {empty=true}}
            if account.johnCredits then
                table.move(account.johnCredits,1,#account.johnCredits,4,records)
            end
            out.buckMeSlots[slot]=pack(records)
        end
        out.slotLedgers=nil
    end
    -- Pack small groups so a long history stays below the per-value node
    -- limit and never needs a separate write or a separate reset key.
    if w.links then
        out.links=nil
        out.contacts={}
        for i=1,#w.links,12 do
            table.insert(out.contacts,pack(table.move(w.links,i,math.min(i+11,#w.links),1,{})))
        end
    end
    if nodes(out)<980 then return out end
    local mem={displaced=pack(w.displaced),locals=pack(w.locals)}
    out.displaced=nil out.locals=nil
    if w.claim and w.claim.guards then
        mem.guards=pack(w.claim.guards)
        out.claim=table.clone(w.claim)
        out.claim.guards=nil
    end
    out.bases={}
    for i,base in ipairs(w.bases) do
        local b=table.clone(base)
        out.bases[i]=b
        local rows={}
        for _,key in ipairs({"head","next"}) do
            local p=b[key]
            -- Preserve the row offsets used by the existing journal.
            if not p and key=="next" then table.insert(rows,{uid=0}) continue end
            b[key]={uid=p.uid,name=p.name,trait=p.trait,grudge=p.grudge,wins=p.wins}
            local extras={uid=p.uid}
            for k,v in pairs(p) do if b[key][k]==nil then extras[k]=v end end
            table.insert(rows,extras)
        end
        table.insert(rows,b.localMember or {uid=0})
        for _,p in ipairs(b.vets or {}) do table.insert(rows,p) end
        b.vets=nil b.localMember=nil
        mem["b"..i]=pack(rows)
    end
    out.memory18=mem
    -- Expanded rosters with gear and owned-site watches can exceed 1,024
    -- nodes even after compacting the regular officer records. Keep the
    -- roster readable and join its optional fields by persistent UID.
    if nodes(out)>=980 then
        local function groups(rows)
            local chunks={}
            for i=1,#rows,6 do
                table.insert(chunks,pack(table.move(rows,i,math.min(i+5,#rows),1,{})))
            end
            return chunks
        end
        if w.crew and w.crew[1] then
            local extras={}
            out.crew={}
            for i,p in ipairs(w.crew) do
                local key={uid=p.uid,name=p.name,originCrew=p.originCrew,trait=p.trait,trust=p.trust}
                out.crew[i]=key
                local add={uid=p.uid}
                for k,v in pairs(p) do if key[k]==nil then add[k]=v end end
                table.insert(extras,add)
            end
            mem.hires=groups(extras)
        end
        local posts={}
        for i,b in ipairs(out.bases) do
            if b.watchName or b.watchDog or b.postCount or b.paidPosts then
                table.insert(posts,{i=i,uid=b.head.uid,owner=b.owner,
                    watchDog=b.watchDog,watchName=b.watchName,postCount=b.postCount,paidPosts=b.paidPosts})
                b.watchName=nil b.watchDog=nil b.postCount=nil b.paidPosts=nil
            end
        end
        if posts[1] then mem.watches=groups(posts) end
        -- Very dense campaigns can still be over VISE's per-value cap.
        -- Move the remaining officer stats into their existing UID rows.
        -- The standard reader already joins those rows before validation.
        if nodes(out)>1024 then
            for i,b in ipairs(out.bases) do
                local rows=unpackRows(mem["b"..i])
                for n,k in ipairs({"head","next"}) do
                    local p=b[k]
                    if p then
                        rows[n].trait,rows[n].wins,rows[n].grudge=p.trait,p.wins,p.grudge
                        b[k]={uid=p.uid,name=p.name}
                    end
                end
                mem["b"..i]=pack(rows)
            end
        end
    end
    return out
end
function Mail.restore(w)
    if w.buckMeSlots then
        assert(w.slotLedgers==nil)
        w.slotLedgers={}
        for slot,s in pairs(w.buckMeSlots) do
            local rows=unpackRows(s)
            local account=rows[1]
            if not rows[2].empty then account.receipt=rows[2] end
            if not rows[3].empty then account.transfer=rows[3] end
            if #rows>3 then account.johnCredits=table.move(rows,4,#rows,1,{}) end
            w.slotLedgers[slot]=account
        end
        w.buckMeSlots=nil
    end
    if w.contacts then
        w.links={}
        for _,s in ipairs(w.contacts) do
            local rows=unpackRows(s)
            table.move(rows,1,#rows,#w.links+1,w.links)
        end
        w.contacts=nil
    end
    local mem=w.memory18
    if not mem then return end
    if mem.hires then
        local hired={}
        for _,p in ipairs(w.crew or {}) do hired[p.uid]=p end
        for _,chunk in ipairs(mem.hires) do
            for _,row in ipairs(unpackRows(chunk)) do
                local p=hired[row.uid]
                if not p then continue end
                for k,v in pairs(row) do if p[k]==nil then p[k]=v end end
            end
        end
    end
    for _,chunk in ipairs(mem.watches or {}) do
        for _,row in ipairs(unpackRows(chunk)) do
            local b=w.bases[row.i]
            if b and row.uid==b.head.uid and row.owner==b.owner then
                b.watchName=b.watchName or row.watchName
                b.watchDog=b.watchDog or row.watchDog
                b.postCount=b.postCount or row.postCount
                b.paidPosts=b.paidPosts or row.paidPosts
            end
        end
    end
    w.displaced=unpackRows(mem.displaced)
    w.locals=unpackRows(mem.locals)
    if mem.guards then w.claim.guards=unpackRows(mem.guards) end
    for i,b in ipairs(w.bases) do
        local rows=unpackRows(mem["b"..i])
        -- A rollback can have changed the roster since this snapshot.
        if rows[1].uid~=b.head.uid or rows[2].uid~=(if b.next then b.next.uid else 0) then continue end
        for k,v in pairs(rows[1]) do b.head[k]=v end
        if b.next then for k,v in pairs(rows[2]) do b.next[k]=v end end
        if rows[3].uid~=0 then b.localMember=rows[3] end
        if #rows>3 then b.vets=table.move(rows,4,#rows,1,{}) end
    end
    w.memory18=nil
end
function Mail.open(w)
    if not w.letters or w.dogVersion~=1 then Mail.init(w) end
    if w.dogSent%2==0 then put(w) end
    return math.ceil(w.letters[1]/2)
end
function Mail.read(key)
    if key>100 then return Legacy.read(key) end
    return Dispatches[key]
end
function Mail.preview(key)
    local p=Mail.read(key)
    if key==69 then return p[4] end
    local text=p[1]
    if #text>77 then
        local first=text:match("^.-[%.%?!]")
        if first and #first<=77 then return first end
        return (text:sub(1,74):gsub("%s+%S*$","")).."..."
    end
    return text
end
local remarks={
    [0]={"That wasn't the arrangement. The fee stands.","Not how I would have done it. Payment follows.","I saw the report. The agreed minimum stands."},
    [1]={"One condition slipped. I've adjusted the amount.","A detail changed. So did the figure.","That took a different turn. The fee was adjusted."},
    [2]={"As arranged. The full amount is due.","Everything accounted for. Full payment.","The terms were met. That closes it."}
}
function Mail.assessment(chapter,count)
    local options=remarks[count]
    return options[(chapter-1)%#options+1]
end
-- A clean exit amends the existing receipt without creating another letter.
function Mail.receipt(w,chapter,site,name,fee,count,street)
    local pattern="~"..chapter.."|[^~]*"
    local row=table.concat({chapter,site,fee,count,if street then 1 else 0,(name:gsub("[~|]"," "))},"|")
    w.dogLedger="~"..row..((w.dogLedger or ""):gsub(pattern,""))
end
function Mail.finish(w,j,fee,count,street)
    local chapter=j.chapter or Mail.open(w)
    local key=chapter*2
    if w.letters[1]~=key-1 then return end
    put(w)
    -- Each of the 50 correspondence slots retains at most one closed job.
    -- Accepting, deferring and revising payment never arm the stamp.
    local pending=w.dogStamps or string.rep(".",50)
    w.dogStamps=pending:sub(1,chapter-1).."x"..pending:sub(chapter+1)
    local notes=(w.dogNotes or ""):gsub("~"..chapter.."|[^~]*","")
    if j.aside then notes="~"..chapter.."|"..j.aside:gsub("~"," ")..notes end
    w.dogNotes=if notes~="" then notes else nil
    w.lastReceipt=w.world
    if key==98 then w.echoPending=true end
    -- Keep the latest receipt for each story installment. No simulated money enters the bank here.
    Mail.receipt(w,chapter,if j.hunt then (if j.hunt.edition==2 then 200 else 100)+j.hunt.index else j.site,j.name,fee,count,street)
    return chapter
end
function Mail.details(w,chapter)
    local site,fee,count,street,name=(w.dogLedger or ""):match("~"..chapter.."|(%d+)|(%d+)|(%d+)|(%d+)|([^~]+)")
    if not site then return end
    return tonumber(site),fee,count,street=="1",name
end
function Mail.count(w)
    return #w.letters+#w.oldMail
end
function Mail.at(w,index)
    return w.letters[index] or w.oldMail[index-#w.letters]
end
-- One row per completed job, plus the current chapter. On a new cycle the
-- previous receipt remains readable until this chapter is completed again.
function Mail.rows(w)
    local n=w.dogSent
    return math.min(50,math.floor(n/2))+n%2+#w.oldMail
end
function Mail.thread(w,i)
    local n=w.dogSent
    if n%2==1 and i==1 then return n%100,false end
    local k=i-n%2
    local count=math.floor(n/2)
    if k>math.min(count,50) then return w.oldMail[k-math.min(count,50)],false end
    return (count-k)%50*2+1,true
end
return Mail
