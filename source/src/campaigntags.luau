-- Adapted from Bessv2's Perpetuity Extended RC20, campaigns.luau.
-- Tags identify independent ledgers. Progress separately chooses the campaign
-- owner. A legacy SARC can only be supplied by an exact slot reply.
return function(vise)
    local store,api=vise.storage,vise.gameui
    local key,counter="InPerpetuitySlot","PerpetuityTagCounter1"
    local self={}
    local reserved,forGeneration,previous
    local function valid(tag)
        return type(tag)=="string" and tag:match("^SAVE%d%d%d%d$")
    end
    function self.read()
        local ok,gen,tag,err=pcall(api and api.save_get,key)
        if not ok or type(gen)~="number" or gen<1 then return 0 end
        if err or (tag~=nil and not valid(tag)) then return gen,nil,"Unreadable Story tag. Reload this save before continuing." end
        return gen,tag
    end
    function self.supported()
        return api and type(api.save_set)=="function" and store and type(store.set)=="function"
    end
    function self.create(gen,expected)
        if not self.supported() then return nil,"Waiting for a Story identity. Check the VISE version." end
        local now,tag,err=self.read()
        if err or now~=gen or tag~=expected then return nil,err or "The Story save changed. Try again." end
        local ok,result=pcall(function()
            local n=store.get(counter) or 0
            if type(n)~="number" or n%1~=0 or n<0 or n>=9999 then return end
            -- Never recycle an earlier campaign, even if a partial restore
            -- brought an older counter back alongside a newer ledger.
            local names={}
            if store.keys then
                for _,k in ipairs((store.campaigns or store.keys)()) do
                    local id=k:match("^(SAVE%d%d%d%d)%.")
                    if id then names[id]=true end
                end
            end
            local index=store.get("PerpetuitySharing1")
            local id
            repeat
                n+=1
                if n>9999 then return end
                id=string.format("SAVE%04d",n)
            until id~=tag and not names[id] and not store.get(id..".campaign")
                and not (index and (index.links[id] or index.archives[id]))
            -- Retry the same reservation after a refused VISE write, without
            -- consuming one of the finite tag IDs every second.
            if reserved and gen==forGeneration and expected==previous
                and store.get(counter)==reserved and not names[string.format("SAVE%04d",reserved)] then
                id=string.format("SAVE%04d",reserved)
            else
                if store.set(counter,n)~=true then return end
                reserved,forGeneration,previous=n,gen,expected
            end
            if api.save_set(key,gen,id)==true then return id end
        end)
        if ok and result then reserved=nil return result end
        return nil,"Could not reserve a separate Story tag. Check VISE storage and reload."
    end
    return self
end
