-- Dedicated cs_* actors only. VISE model_hash64 on Kerosene's GTA VI
-- ped catalog, matched to Rockstar cast and character names. No generic
-- outfits, player models, stage roles or inferred family members. A fallback
-- only supplies display text. It cannot create a persistent campaign ID.
local story={}
for id,name in ([[
F9B2513AFA3DB54C Abel
E51C07D47574E857 Ali
04531AD4B3DB3B07 Alicia
D37303220D88BA9F Alvan West
E9648A99E2870F62 Andrea
8A7A70E96C6F56A8 Andrés de León
F2E14BD4FCEBB54F Andy
0870A89DFBAA8DE1 Annabelle
EA6FAF33F6C82D0C Benedict Halifax
2B7C732FAAC1D224 Bert
E80FCCC0D913FF5F Bianca Celestino
0FEB4E18559AAB0E Big Mike
D6883F2119D3CF93 Billy
40BE76D2B3922BDB Bledar
80A5A1F395CFDB51 Bones
1AC332332A7E7C3F Boobie Ike
DA412F9F920173BC Bret Vogel
B6912A80ED6C91A8 Brian Heder
6A5A1E6A82D9B48C Briana
1F43AFCF42AF58B2 Burim
93953B7A07999C07 Bush
78B26FDE46360CD8 Cal Hampton
9848B1FDD0FE7391 Cameron
7D475B7131A025B2 Cerise
E5871D63E02803C6 César Navarro
0273B6861BEE4F7B Chester
C2102A73EA3491B8 Cullen
FF4643A0DDD8FA46 Dante Fresh
F86525C8B70A3672 Dardan
E0DC02F70672B1B0 Debora
23A7832683914DDC DJ Pretzel
2B0C04BE04A78598 Dodo Steve
9FC8A0398122A316 Donatello Lambrini
83F67AB793458094 Donnie
C2BDC94330BA6E27 Dook
3294430CA07D09DF Dorean
E9DE170957DE53D4 Doug
89A8C70FDD1586B4 Dr. Bill
ED445A06288453DE Dr. Merle
7BECE0542858499B Dre'Quan Priest
9778D5251724F0BC Dunk
D2BE373AECA72031 DWNPLY
4FE4325A8E0EE0A4 Elonzo
76EA8FAE9274D7CB Emelda
8D5DAF70F32CAC46 Erjon
A7832C67CBFB22DE Ernesto
0F449C920C32C876 Evelyn Andrews
B530F1D8BEA1BB96 Felipe
21E1B093672CB59C Felix the Ten
0A6895FE9887E668 Frankie Delight
3C19DC56336CA738 Freddie
FA11175EA847539D Gil Reynolds
FC9A08357559795F Giorgio Gallo
89A812A4B73AF802 Gustavo Herrera
9011E026190E714D Hank
40E0E49A387FCABB Jacki
FCF77EDD716046EB Jalen Wang
925D0FE954ABF111 Janice
C8AD120985B78ED9 Jasir
4B7141805EFB05E7 Jaylah
1B40CBE9B70A631B Jerry Turner
CEB6A4F38C4B2053 Joey
D52B14AB471F5EB6 Kai
7FCE5ACD0EA927B3 Kamal
F04E30C86AED4EDB Karim
73DAF6954737F08F KD
B42A05C22F1BC892 Kent Andrews
A27C3730945B0C1C Kenton Rees
C9AAE11315F59002 Kevin Kueh
0E60896E7DE02D39 Kordell Grant
5D695AD7FA3BD255 Lavaughn
3982C0C6DD7E540C Leif Åland
A7424D94DA17BA53 Levi
EF81C48F4BD40ADD Lexy Campbell
DA3D607F0CD55424 Linda
4CB45E275795D02A Liz Jackson
FA190CF18324A6F2 Lorena Caminos
02DF496E0482EB58 Lori Heder
1624E1A96E07BB8E Maleek Rivers
95460BFDB3907738 Mandy
F1E441649D940C24 Manny Muscles
9E284887CDD94A13 Marcel
0A231E3CF60FEC44 Marco
74501E287A8C33DA Marissa Tercio
16B8C33402F3DDC5 Maryam Ansari
E344F3E3EDE0DC42 Mattia Tauro
AC322D97811B1901 Mia Caminos
76C91BA0F5379A32 Moses Watkins
83B2F7D66155D398 Bae-Luxe
607D06DA3E308A2C Roxy Rashad
51BB15FE764813B4 Nate Bozer
2D01873C887F0976 Nicole Park
81379303F4ECADD1 Omar Dawoud
8F452476FE52D30E Papa Audacity
643CBE8ADDDC9C02 Percy
068490B0DFF2CD9C Petra Navarro
B1F37F6DA0F3B21D Pilot Pete
95FDE9269319160E Raina Koleva
021677E295606662 Randy Kozlov
0520920FDF951443 Raul Bautista
802A4242F58999E5 Raymond
8E62D2355B0825DD Rhonda
8C3490CCB950FAAF Rocky Chavez
53F68F5128B70123 Rolo Cristóbal
FC8B0D7F53E843CD Roscoe
6B9599B1BFD25C45 Sam the Bookie
8F229052DC6956C0 Santino
E4D48E328CA57B92 Shanese
F46EB42F183DD48B Shirley Baker
CCC9F72EB8F17FBE Sparky
4568010501D960A9 Terro
62052CE2A2E08B1C Tyrone Russo
93C2CF3838498DD7 Valentina
63073D1EE4A0783A Vicki
D3993191EAB01790 Vinny Capsik
18CFE8DEEB846F47 Viper
A3747638CB2DB98B Vypertec-100
91C022B6A00AAF95 Wax
76596606902DA9B0 Wyman
62F4988DC9E3215F Yago Jiménez
473B27CB891444AC Yasmani Cabrera
10998CCAD8ECAA4C Yolanda
E83F85303D56C1D2 Zeek
]]):gmatch("(%x+) ([^\r\n]+)") do story["0X"..id]=name end
return function(call,factionLabels)
    local out,kind=buffer.create(256),buffer.create(8)
    local faction
    local generic={
        stranger=true,unknown=true,unnamed=true,none=true,null=true,man=true,woman=true,
        civilian=true,["local"]=true,ped=true,person=true,pedestrian=true,cop=true,officer=true,
        ["police officer"]=true,["taxi driver"]=true,["cab driver"]=true,driver=true,
        stripper=true,dancer=true,["club dancer"]=true,bartender=true,customer=true,
        ["unknown person"]=true,["gang member"]=true
    }
    local function number(n)
        return type(n)=="number" and n>0 and n<4294967295
    end
    local function clean(s)
        if type(s)~="string" or #s>48 or s:find('[%c~|_<>\\"]') or not validLabel(s) then return end
        s=s:match("^%s*(.-)%s*$")
        local key=s:lower()
        if factionLabels[key] then faction=faction or factionLabels[key] return end
        if #s<2 or generic[key] or s:find("^0[xX]") or s:find("^%d+$") then return end
        return s
    end
    local function label(key)
        if not number(key) then return end
        local n=call("VISE::_GET_TEXT_LABEL","u32,buf,i32->i32",key,out,256)
        if type(n)=="number" and n>0 and n<=48 then return clean(buffer.readstring(out,0,n)) end
    end
    return function(h,model)
        faction=false
        local pc=call("PERSCHAR::_GET_PERSCHAR_INDEX_FROM_PED_INDEX","h->h",h)
        local info
        if type(pc)=="string" and #pc==16 and pc~=string.rep("\0",16) then
            local key=call("PERSCHAR::_GET_PERSCHAR_INFO_HASH","h->u32",pc)
            if number(key) then info=key end
        end
        local key=call("PLAYER::GET_DISCOVERABLE_NAME_HASH_AND_TYPE_FOR_ENTITY","h,buf->u32",h,kind)
        local name=info and label(call("PERSCHAR::_GET_PERSCHAR_NAME","u32->u32",info))
        if not name and number(key) then
            name=label(key) or label(call("PLAYER::_GET_DISCOVERABLE_LINKED_NAME_HASH","u32->u32",key))
        end
        name=name or clean(call("PLAYER::_GET_DISCOVERABLE_NAME_STRING_FOR_ENTITY","h,b->str",h,false))
        if not name and (info or number(key)) then
            name=label(call("ENTITY::_GET_ENTITY_LABEL_HASH","h->u32",h))
        end
        return name or story[model],info,info~=nil or number(key),faction
    end
end
