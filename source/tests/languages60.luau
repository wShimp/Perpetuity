-- Run against the generated libraries to catch packaging, character encoding
-- and lookup regressions together. No game, profile or network is needed.
local L=require("../lib/inperpetuity_world").locale
local words=require("../lib/inperpetuity_words")
local stories=require("../lib/inperpetuity_stories")
local phrases=require("../lib/inperpetuity_letters")
local letters=phrases.entries
for _,sizes in pairs(phrases.lengths) do
    for i,n in ipairs(sizes) do assert(n<=300 and (i==1 or sizes[i-1]>n),"longest phrase first") end
end
local catalogs={words,stories,letters}
local original,count={},0
local function valid(s)
    return type(s)=="string" and s:find("%S") and utf8.len(s) and not s:find("�",1,true) and not s:find("▁",1,true)
end
for _,dictionary in ipairs(catalogs) do
    assert(next(dictionary),"missing dictionary")
    for k,pair in pairs(dictionary) do
        assert(valid(k) and #pair==2 and valid(pair[1]) and valid(pair[2]),"invalid translation "..tostring(k))
        assert(not original[k],"duplicate catalog source "..k)
        local start=k:match("^([%a][%w']*)")
        if start and #k<=300 then assert(table.find(phrases.lengths[start],#k),"phrase missing "..k) end
        original[k]=pair
        count+=1
    end
end
assert(words.Crew and words.Language and words["Per save"] and letters["Kind regards, John Dog"])
assert(words.Classic and words.Experimental and words["Menu layout"] and words["Switch to Experimental"])
assert(words["Fog of war"] and words["Show all gang sites"])
assert(stories["Return to the target's last known location."])
assert(stories["Choose the language for menus, alerts, conversations, news and John Dog's letters. This preference follows your campaign."])
for slot,lang in ipairs({"fr","es"}) do
    L.select(lang)
    for k,pair in pairs(original) do assert(L.text(k)==pair[slot],"wrong "..lang.." lookup for "..k) end
    assert(L.text("Crew")==({"Équipe","Banda"})[slot])
    assert(L.text("Language")==({"Langue","Idioma"})[slot])
    assert(L.text("Contracts")==({"Contrats","Contratos"})[slot])
    assert(L.text("Per save")==({"Par sauvegarde","Por partida"})[slot])
    assert(L.text("2 defenders left")==({"2 défenseurs restants","2 defensores restantes"})[slot])
    assert(L.text("Crew / 3 operations")==({"Équipe / 3 affaires","Banda / 3 negocios"})[slot])
    assert(L.text("Crewman / Crew_1 / X2Crew / éCrew / Crewé")=="Crewman / Crew_1 / X2Crew / éCrew / Crewé")
    assert(L.text("LT / L2 + F3")=="LT / L2 + F3")
    assert(L.text("Upper ribs, Left lung, Heart")==({"Côtes supérieures, Poumon gauche, Cœur","Costillas superiores, Pulmón izquierdo, Corazón"})[slot])
    assert(L.text("John Dog")=="John Dog" and L.text("Lucía Álvarez")=="Lucía Álvarez")
    assert(L.text(nil)==nil and L.text(27)==27 and L.text("")=="")
    -- A user may name their crew after a common label. Protection must
    -- override exact matches and already cached composite strings.
    local C={sites={{label="Target",storefront="Search"}},groups={
        Crew={label="Home"},Vacant={label="Vacant"},Independent={label="Independent"}}}
    L.select(lang,C)
    assert(L.text("Home")=="Home" and L.text("Target")=="Target" and L.text("Search")=="Search")
    assert(L.text("Vacant")==words.Vacant[slot] and L.text("Independent")==words.Independent[slot])
    local name="Scout / Crew"
    assert(L.text(name)~=name)
    L.protect(name)
    assert(L.text(name)==name and C.groups.Crew.label=="Home")
    L.select(lang)
    assert(L.text(name)~=name and L.text("Home")==words.Home[slot])
    for i=1,1300 do assert(L.text("Crew / "..i)==words.Crew[slot].." / "..i) end
end
for _,language in ipairs({"en","unknown"}) do
    L.select(language)
    for k in pairs(original) do assert(L.text(k)==k,"English fallback changed "..k) end
end
print("PASS",count,"localized entries, accents, dynamic counts, controls, protected names, cache resets and English fallback")
