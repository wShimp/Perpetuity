-- Check the equipped item before interpreting camera zoom.
local binoculars=0x9B1C613C -- weaponspec_tool_binoculars_default
local empty=string.rep("\0",16)
local function yes(value)
    return value==true or value==1
end
local function validFov(value)
    return type(value)=="number" and value>=1 and value<180
end
local base=150*math.tan(math.rad(12))
return function(call)
    local item=buffer.create(16)
    local previous,kind
    local actor,sampled,raised,reach,fov,lens
    return function(me,now)
        if type(me)~="string" or #me~=16 or me==empty then actor=nil return false end
        if actor==me and now>=sampled and now-sampled<(if kind then 40 else 75) then return raised,reach,fov,lens end
        actor,sampled,raised,reach,fov,lens=me,now,false,nil,nil,nil
        buffer.fill(item,0,0)
        if not yes(call("WEAPON::GET_CURRENT_PED_WEAPON","h,buf,i32,b->b",me,item,0,false)) then return false end
        local hash=buffer.readu32(item,0)
        if hash~=previous then
            local complete=true
            local function matches(native)
                local result=call(native,"u32->b",hash)
                if result==nil then complete=false end
                return yes(result)
            end
            kind=nil
            if hash~=0 then
                if hash==binoculars or matches("WEAPON::_IS_WEAPON_BINOCULARS") then kind="binoculars"
                elseif matches("WEAPON::_IS_WEAPON_CAMERA") then kind="camera"
                elseif matches("WEAPON::_IS_WEAPON_SNIPER") then kind="sniper"
                elseif matches("WEAPON::IS_WEAPON_RIFLE") then kind="rifle" end
            end
            previous=if kind or complete then hash else nil
        end
        if not kind then return false end
        fov=call("CAMERA::GET_FINAL_RENDERED_CAM_FOV","->f32")
        if not validFov(fov) then fov=call("CAMERA::GET_GAMEPLAY_CAM_FOV","->f32") end
        if not validFov(fov) then fov=nil end
        local zoom=fov~=nil and fov<35
        if (kind=="rifle" or kind=="sniper") and not zoom then return false end
        local first=yes(call("CAMERA::IS_FIRST_PERSON_AIM_CAM_ACTIVE","->b"))
        local aiming=first or yes(call("CAMERA::IS_AIM_CAM_ACTIVE","->b"))
        -- A rifle can have plain sights. Require a zoomed aiming view.
        if kind=="rifle" then raised=first
        elseif kind=="sniper" then raised=aiming
        elseif kind=="camera" then raised=first or (aiming and zoom)
        else raised=zoom or aiming end
        if raised then
            lens=hash
            reach=if fov then math.clamp(math.floor(base/math.tan(math.rad(fov/2))+.5),150,300) else 150
        end
        return raised,reach,fov,lens
    end
end
