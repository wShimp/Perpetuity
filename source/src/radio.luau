local R={}
local key="PerpetuityBroadcast1"
local labels={
    {"quiet","Quiet street reports"},
    {"light","Poses and gunshot paths"}
}
local words={
    en={"New letter","New reply","Open Perpetuity to read it.","Gang news","Turf war","Incoming raid","Advance party","One fewer attacker at "," are headed for "},
    fr={"Nouvelle lettre","Nouvelle réponse","Ouvrez Perpetuity pour la lire.","Actu des gangs","Guerre de gangs","Attaque imminente","Avant-garde","Un assaillant de moins à "," se dirigent vers "},
    es={"Nueva carta","Nueva respuesta","Abre Perpetuity para leerla.","Noticias de bandas","Guerra de bandas","Ataque inminente","Avanzadilla","Un atacante menos en "," se dirigen a "}
}
function R.open(vise,cfg,log)
    local db=vise.storage
    local m={words=words[cfg.alertLanguage] or words.en}
    local l=m.words
    local flags={}
    local loaded=false
    function m.start()
        if loaded then return end
        if not db or not db.get then return end
        local ok,data=pcall(db.get,key)
        if not ok or (data~=nil and type(data)~="table") then return end
        flags=table.clone(data or {})
        -- Drop retired switches only on a successful preference change.
        flags.phone=nil flags.wire=nil flags.portraits=nil
        loaded=true
    end
    function m.sync(rt)
        rt.lightReports=flags.light==true
        rt.quiet=flags.quiet==true
        rt.words=l
    end
    local help={
        "Mute routine street and patrol reports.",
        "Record poses and supported gunshot paths in People. Off keeps injury details only."
    }
    function m.rows(list,index)
        for i,row in ipairs(labels) do
            -- Legacy light=true was an explicit opt-out. Missing settings record full detail.
            local enabled=if row[1]=="light" then flags.light~=true else flags[row[1]]==true
            table.insert(list,index+i-1,{row[2],if enabled then "On" else "Off",help[i]})
        end
    end
    function m.toggle(i,rt)
        m.start()
        if not loaded or not labels[i] then return false end
        local prop=labels[i][1]
        local updated=table.clone(flags)
        updated[prop]=updated[prop]~=true
        local ok,written=pcall(db.set,key,updated)
        if not ok or written~=true then log("Could not save Perpetuity preferences.") return false end
        flags=updated
        m.sync(rt)
        return true
    end
    function m.language(code)
        l=words[code] or words.en
        m.words=l
    end
    return m
end
return R
