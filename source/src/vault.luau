-- Perpetuity's SQLite bridge. VISE provides the transport and the Story
-- tag only. A missing reply is never equivalent to an empty campaign.
local Vault={}
local REQUEST,REPLY="inperpetuity.db.request","inperpetuity.db.reply"
local SCHEMA="PerpetuitySchema"
local STEP=3800

-- Length-prefixed UTF-8 values. Preserve numeric keys, sparse tables,
-- exact numbers, empty strings, delimiters and booleans. Never load code.
local function append(out,v,depth)
    local t=type(v)
    if t=="string" then
        assert(not v:find("\0",1,true),"NUL in text")
        table.insert(out,#v..":")
        table.insert(out,v)
    elseif t=="number" then
        assert(v==v and math.abs(v)<math.huge,"nonfinite number")
        table.insert(out,"n"..tostring(v)..";")
    elseif t=="boolean" then
        table.insert(out,if v then "t" else "f")
    else
        assert(t=="table" and depth<48,"invalid object")
        table.insert(out,"{")
        for k,x in pairs(v) do
            assert(type(k)=="string" or type(k)=="number","invalid key")
            append(out,k,depth+1)
            append(out,x,depth+1)
        end
        table.insert(out,"}")
    end
end
function Vault.encode(v)
    local out={"P1"}
    append(out,v,0)
    return table.concat(out)
end
local function parse(s,i,depth)
    local c=s:sub(i,i)
    if c=="{" then
        assert(depth<48)
        local t,k,v={}
        i+=1
        while s:sub(i,i)~="}" do
            k,i=parse(s,i,depth+1)
            assert((type(k)=="string" or type(k)=="number") and t[k]==nil,"invalid save key")
            v,i=parse(s,i,depth+1)
            t[k]=v
        end
        return t,i+1
    elseif c=="t" or c=="f" then return c=="t",i+1
    elseif c=="n" then
        local stop=assert(s:find(";",i+1,true))
        local n=assert(tonumber(s:sub(i+1,stop-1)))
        assert(math.abs(n)<math.huge)
        return n,stop+1
    end
    local sep=assert(s:find(":",i,true))
    local len=assert(tonumber(s:sub(i,sep-1)))
    assert(len>=0 and len%1==0 and sep+len<=#s)
    return s:sub(sep+1,sep+len),sep+len+1
end
function Vault.decode(s)
    assert(s:sub(1,2)=="P1","unsupported save")
    local v,i=parse(s,3,0)
    assert(i==#s+1,"trailing bytes")
    return v
end
local function chunks(s)
    local a={}
    local i=1
    while i<=#s do
        local j=math.min(i+STEP-1,#s)
        while j<#s and math.floor(s:byte(j+1)/64)==2 do
            j-=1
            assert(j>=i,"invalid UTF-8")
        end
        table.insert(a,s:sub(i,j))
        i=j+1
    end
    return a
end
local function transport(bus)
    local id,active=0,nil
    bus.on(REPLY,function(msg)
        if not active or type(msg)~="table" or msg.id~=id then return end
        local total=msg.total or 1
        local index=msg.index or 1
        if msg.ok~=true or (active.count and total~=active.count) or index~=#active+1 and total~=0 then
            active.failed=true
            return
        end
        active.count=total
        if total~=0 then table.insert(active,msg.data or "") end
    end)
    return function(op,key,data)
        id+=1
        local a={}
        active=a
        if data then
            local parts=chunks(data)
            for i,v in ipairs(parts) do
                bus.emit(REQUEST,{op=op,id=id,key=key,index=i,total=#parts,data=v})
                if a.failed then break end
            end
        else
            bus.emit(REQUEST,{op=op,id=id,key=key})
        end
        active=nil
        assert(not a.failed and a.count==#a,"Storage plugin did not confirm "..op)
        if op=="get" and #a==0 then return nil end
        return table.concat(a)
    end
end

function Vault.open(vise,log)
    local db={native=true}
    local legacy=vise.storage
    local request=transport(vise.events)
    local list,position,tx
    local function abort()
        if tx then
            tx=nil
            if not pcall(request,"abort") then db.fault="Save rollback unconfirmed. Restart the runner." end
        end
    end
    local function begin()
        assert(not tx and not db.fault)
        request("begin")
        tx=true
    end
    local function finish()
        local ok,why=pcall(request,"commit")
        if not ok then
            db.fault="Commit unconfirmed. Restart the runner before continuing."
            abort()
            error(why)
        end
        tx=nil
    end
    function db.atomic(fn)
        assert(db.ready and not db.fault)
        if tx then return fn() end
        local ok,why=pcall(function()
            begin()
            assert(fn(),"Save transaction refused")
            finish()
        end)
        if not ok then abort() log("SQLite / "..tostring(why)) end
        return ok
    end
    function db.get(key)
        assert(db.ready and not db.fault)
        local raw=request("get",key)
        if raw~=nil then return Vault.decode(raw) end
        return nil
    end
    function db.set(key,value)
        assert(db.ready and not db.fault)
        request("set",key,Vault.encode(value))
        return true
    end
    function db.remove(key)
        assert(db.ready and not db.fault)
        request("remove",key)
        return true
    end
    function db.keys()
        assert(db.ready and not db.fault)
        local raw=request("keys")
        return if raw=="" then {} else string.split(raw,"\n")
    end
    function db.backup()
        assert(db.ready and not tx and not db.fault)
        request("backup")
        return true
    end
    function db.archive(prefix)
        assert(tx)
        request("archive",prefix)
        return true
    end
    function db.campaigns()
        assert(db.ready and not db.fault)
        local s=request("keys","campaigns")
        return if s=="" then {} else string.split(s,"\n")
    end
    -- One legacy key per tick. A crash before the final commit leaves the
    -- SQLite database uninitialized. Never write to the old VISE file.
    local function migrate()
        if not list then
            local status=request("hello","order1")
            if status:sub(-7)=="+order1" then
                status=status:sub(1,-8)
                function db.order(op,key,body)
                    assert(db.ready and not db.fault and not tx)
                    return request("order"..op,key,body)
                end
            end
            if status=="ready" then
                assert(request("get",SCHEMA)==Vault.encode(1),"Unsupported or incomplete save database")
                db.ready=true
                return
            end
            assert(status=="new" or status=="legacy","Cannot verify storage")
            list=legacy.keys()
            assert(type(list)=="table" and (#list>0 or status=="new"),"Existing VISE save unreadable. Check max_storage_bytes before importing.")
            position=1
            begin()
            return
        end
        if position<=#list then
            local key=list[position]
            assert(key~=SCHEMA)
            local value=legacy.get(key)
            assert(value~=nil,"Missing legacy key")
            local raw=Vault.encode(value)
            request("set",key,raw)
            assert(request("get",key)==raw,"Import verification failed")
            position+=1
            return
        end
        request("set",SCHEMA,Vault.encode(1))
        finish()
        db.ready=true
        log("SQLite import verified / "..#list.." keys. Original VISE storage preserved.")
        list=nil
    end
    function db.step()
        if db.fault then return false,db.fault end
        if db.ready then return true end
        local ok,why=pcall(migrate)
        if not ok then
            abort()
            log("Save database unavailable / "..tostring(why))
            db.fault="Saves paused. Check PerpetuityStorage.asi and vise.log. Original saves preserved."
            return false,db.fault
        end
        if db.ready then log("Perpetuity SQLite ready") return true end
        return false,"Importing Perpetuity saves / "..(position-1).." of "..#list
    end
    db.abort=abort
    return db
end
return Vault
