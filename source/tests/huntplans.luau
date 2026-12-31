-- Intended geometry is testable offline. Native probes still decide if the
-- actual road, water, airspace or walking surface is usable during play.
local places=require("../src/venues")
local plans=require("../src/huntplans")
local sites=require("../src/catalog").sites
local function distance(a,b)
    return math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2)
end
local pin={0,0}
local counts={foot=0,bike=0,car=0,airboat=0,boat=0,heli=0}
local prompts,waters={},{}
local legs=0
assert(#plans==50 and #plans==#places,"Expected a plan for each venue")
for i,p in ipairs(plans) do
    local v=places[i]
    local function check(ok,msg)
        assert(ok,v.label.." / "..msg)
    end
    check(p.poi==v.poi,"plan index no longer matches landmark")
    check(counts[p.mode]~=nil,"unknown mode")
    counts[p.mode]+=1
    check(not prompts[p.activity],"repeated tip")
    prompts[p.activity]=true
    for _,hint in ipairs({p.activity,p.fallback}) do
        check(#hint<=60 and hint:match("^%u.+%.$"),"long or incomplete hint")
    end
    -- Include every leg, including the return to the first stop. Keep the
    -- unmodified routes clear of gang sites even between their endpoints.
    local function checkPath(points,foot)
        check(#points>=3,"no loop")
        for k,a in ipairs(points) do
            local reverse=not foot and p.shuttle and k==#points
            local b=points[if reverse then k-1 else k%#points+1]
            local d=distance(a,b)
            check(distance(a,pin)<=(if foot then v.limit else v.radius-5),"outside search area")
            check(d>=(if foot then 7 else 24),"stops overlap")
            if foot then
                check(d<=38 and a[3]>=4 and a[3]<=10,"walking pace")
                check(a[4]:match("^stand_%w") and a[5]:match("^stand_%w") and a[4]~=a[5],"scenario choices")
                check(a[4]~="stand_wait","generic wait")
            elseif p.mode=="heli" then
                check(a[3]>=38 and a[3]<=65,"altitude above local elevation")
            end
            for _,site in ipairs(sites) do
                if site.retired then continue end
                local dx,dy=b[1]-a[1],b[2]-a[2]
                local u,w=site.x-v.x-a[1],site.y-v.y-a[2]
                local t=math.clamp((u*dx+w*dy)/(d*d),0,1)
                check((u-dx*t)^2+(w-dy*t)^2>=170^2,"near "..site.label)
            end
            legs+=1
        end
    end
    checkPath(p.stops,true)
    if p.mode=="foot" then
        check(not p.route and p.guards==nil,"foot security should use the usual draw")
    else
        check(p.activity~=p.fallback,"must give a new clue on foot")
        check(p.guards>=0 and p.guards<=(if p.mode=="car" then 3 else 1),"seating limit")
        checkPath(p.route,false)
        local approach=distance(p.stops[1],p.route[1])
        if p.mode=="heli" then check(approach>=16 and approach<=25,"rotor clearance")
        elseif p.mode=="boat" or p.mode=="airboat" then
            check(approach<=80,"shore departure")
            if p.mode=="boat" then waters[v.area]=true end
        else check(approach>=5 and approach<=25,"curb too far or too close") end
    end
end
assert(counts.foot==37 and counts.bike==2 and counts.car==4 and counts.heli==2)
assert(counts.boat==4 and waters.keys and waters.island and waters.city)
assert(counts.airboat==1 and plans[44].mode=="airboat" and plans[44].guards==0)
assert(plans[9].mode=="bike" and plans[9].guards==0)
assert(plans[37].mode=="bike" and plans[37].guards==1 and plans[37].shuttle)
print("PASS 50 venue activities / 13 motor routes / "..legs.." path segments")
