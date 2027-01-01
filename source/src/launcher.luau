-- A home-grid shortcut, registered once per script. VISE owns the phone.
-- Consume only launches for our tile and release only our overlay token.
return function(vise,log)
    local self={}
    local id,key,owner,clicked
    local retry,reported=0,false
    local lastPoll,wasReady
    local function invoke(fn,...)
        if type(fn)~="function" then return nil end
        local ok,v,why=pcall(fn,...)
        if ok then return v,why end
        return nil,v
    end
    local function pending(why)
        if not reported then
            reported=true
            log("Phone shortcut pending / "..tostring(why))
        end
    end
    local function add(g,p,now)
        retry=now+3000
        if not (p.app_add and p.app_poll and p.app_remove and g.picture_load) then return end
        if not key then
            local k,why=invoke(g.picture_load,"InPerpetuityWalls/king.png","InPerpetuityPhone")
            if not ((type(k)=="string" and k~="" and not k:match("^0[xX]0+$")) or (type(k)=="number" and k~=0)) then
                pending(why) return
            end
            key=k
        end
        local n,why=invoke(p.app_add,"InPerpetuity","Perpetuity",key)
        if type(n)~="number" or n<=0 then
            -- Ordinary tile loss can reuse the icon. Only discard a picture
            -- rejected by the current registry, never on a full home grid.
            if why=="not_found" or why=="game ui bridge changed" then
                invoke(g.picture_release,key)
                key=nil
            end
            pending(why) return
        end
        id=n reported=false
        log("Phone shortcut registered / "..id)
    end
    function self.poll(now,ready)
        local g=vise.gameui
        local p=g and g.phone
        if not p then return end
        if not id and ready and now>=retry then add(g,p,now) end
        if not id then return end
        -- App launches queue until consumed. Coalesce extra script callbacks
        -- within 4 ms, but always drain at readiness and clock transitions.
        if lastPoll and wasReady==ready and now>=lastPoll and now-lastPoll<4 then return end
        lastPoll,wasReady=now,ready
        local opened,why=invoke(p.app_poll,id)
        if opened==id then
            lastPoll=nil
            clicked=true
            -- A tile queues its launch. Discard stale launches after the
            -- player leaves the phone or another script occupies the grid.
            local state=invoke(p.screen_state)
            if type(state)=="table" and (state.home_active==false or
                (state.overlay_token~=id and (state.native_overlay_busy==true or
                    (state.overlay_token and state.overlay_token~=0)))) then return end
            return true
        elseif why=="not_found" or why=="game ui bridge changed" then
            self.finish(false)
            id=nil lastPoll=nil retry=now+1000
        end
    end
    function self.claim()
        if not clicked or not id then return end
        owner=id
        invoke(vise.gameui.phone.overlay_set,id,true,"Perpetuity")
    end
    function self.finish(visible)
        local token=owner or (clicked and id)
        if token and not (visible and owner) then
            local p=vise.gameui and vise.gameui.phone
            if p then invoke(p.overlay_set,token,false,"Perpetuity") end
            owner=nil
        end
        clicked=nil
    end
    function self.unload()
        self.finish(false)
        local g=vise.gameui
        if id and g and g.phone then invoke(g.phone.app_remove,id) end
        if key and g then invoke(g.picture_release,key) end
        key=nil id=nil lastPoll=nil retry=0
    end
    return self
end
