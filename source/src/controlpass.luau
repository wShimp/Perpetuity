-- Vodka can mirror menu actions between groups. Never disable a navigation
-- binding on either group, even after sampling it on this tick.
return function(vise,log)
    local gameplay={
        -- VISE UI kit gameplay actions, including phone and radar.
        0x4CF871D0,0x0F39B3D4,0x972F8D1E,0xE8342FF2,0x580C4473,0xF1301666,
        0xAC4BD4F1,0xD9D0E1C0,0x8FFC75D6,0xCEFD9220,0x07CE1E61,0xF84FA74F,
        0xB2F377E8,0xE30CD707,0xDE794E3E,0xDB096B85,0x06052D11,0x7DCA9C75,
        0xB73BCA77,0xF19BE385,0x9469BE68,0xCEE12B50,0xD0842EDF,0xF78D7337,
        0x7F8D09B8,0x9959A6F0,0xF8982F00,0xF63A17F9,0x26A18F47,0x09A92B8B,
        0xF6BB7378,0x424BD2D2,0xFEFAB9B4,0x63A0D258,0x65D24C98,0x22E0F7E7,
        0x9785CE13,0x889A626F,0xCAE9B017,0xF4330038,0xD7CAFCEF,
        0x080B8809, -- INPUT_SELECT_WEAPON, separate from opening the wheel
        -- Context A/B/X/Y/LT/RT, pickup, HUD, map and combat variants.
        0x5181713D,0x3B24C470,0xE3BF959B,0xD51B784F,0xC13A6564,0x07B8BEAF,
        0xE6360A8E,0xCF8A4ECA,0xE31C6A41,0x406ADFAE,0x73846677,0x215BD5F2,
        0xB5EEEFB7,0x2277FAE9,0xADEAF48C,
        0xDD833287,0x72C288E6, -- cellphone cancel, alternate heavy action
    }
    local actions={
        -- Directional movement, look, cinematic camera and inspect.
        0x8FD015D8,0xD27782E3,0x7065027D,0xB4E465B4,0xA987235F,0xD2047988,
        0xC0651D40,0x8ED92E16,0x08F8BC6D,0xA1EB1353,0x6BC904FC,0x84574AE8,
        0x1788C283,0xF9781997,0x53296B75,
        0x4D8FB4C1,0xFDA83190,
        -- Vehicle look behind, car, passenger, bike, boat and flight controls.
        0xF1E2852C,0x8A81C00C,0x9DF54706,0x97A8FD98,0xDEBD7EF6,0x5B9FD4E2,
        0x6E1F639B,0xAA56B926,0x3BD38D43,0xB9F544B0,
        0xD1887B3F,0x5572F386,0xEE2804D0,0x27AD4433,0x585E942D,0xFD8D64A7,
        0xF8CBAFB5,0xF03EE151,0xB341E812,0xD8DFCAB3,0xE67E1E57,0x3C8AB570,
        0x084DFF95,0x7232BAB3,0x31589AD1,0xBD143FC6,0x307FC4C1,0x52F25C96,
    }
    -- Mask gameplay only while captured. Leave fight bindings nonexclusive.
    local call=vise.native.call
    local warned={}
    local function attempt(name,sig,...)
        local ok,err=pcall(call,name,sig,...)
        if not ok and not warned[name] then
            warned[name]=true
            log(name.." failed. "..tostring(err))
        end
    end
    -- TrueKeys maps the same key to different GTA actions by context. Only
    -- reserve the additional actions of the key being used in the overlay.
    -- Keep frontend, script pad and game menu navigation available to VISE.
    local byKey={
        BACKSPACE={0xF1142FE4}, -- rest
        Q={ -- character switch, cover, weapon actions and interactions
            0x970EED9E,0x36423803,0x1ECA87D4,0x16F0C00F,0x2B3CB3D5,0xE2B557A3,
            0x272BD8BA,0xDB8D69B8,0x66AB9127,0x31219490,0xB3F388BC,0x0EA7F792,
            0x93D6723F,0xC0EF1871,
        },
        E={ -- native E and the timed F21 / F22 interaction sequence
            0x468911EE,0xE3238029,0x41AC83D1,0x2EAB0795,0x9EFB5650,0xC75C27B0,
            0x3F6367B0,0x948B3EA7,0x9FA5AD07,0xF311100C,0x399C6619,0xD6D48982,
            0x23A58864,0xE71F89B8,0x2589EFAA,
        },
        UP={0x59E9DC49,0x360F061B,0x3076E97C,0x733901F3,0x760A9C6F,0x9352939D,0xCB73EFB9},
        DOWN={0x7DBCD016,0x293BF09C,0x84543902,0x57260F88},
        LEFT={ -- player menu, quick use, detonate, lights and radio
            0x3A87B2D8,0x80F28E95,0x540B2C5C,0x1C69712E,0x73AE2036,0xF2B5002A,
            0xB727B129,0xE4FBA92E,0x7D7CF35A,0x9046260A,0xCD5E4FF4,0x1036A436,0x532DC05E,
        },
        RIGHT={ -- phone, camera, quick use and vehicle controls
            0x9E9C0EE4,0xF72F6DE8,0x953B1C10,0xEED15F18,0x50BA1A77,0xC1989F95,
            0x35FE20E3,0x83A3CD53,0x3E7CF9A4,0xB985AA5E,0x5D1BFA76,0x41E80497,
            0xC870B7ED,0x51B5B887,0x619669D1,
        },
    }
    -- Only these interactions outlive a short E press (0-80 and 115-195 ms).
    local delayed={0xE6360A8E,0xB73BCA77,0xD51B784F,0x7DCA9C75,0x09A92B8B,
        0x41AC83D1,0x2EAB0795,0x399C6619,0x9FA5AD07,0x23A58864,0x9EFB5650,
        0xC75C27B0,0x3F6367B0,0x948B3EA7,0xF311100C,0xD6D48982}
    local function disable(list)
        for _,h in ipairs(list) do
            attempt("PAD::DISABLE_CONTROL_ACTION","i32,u32,b->",0,h,true)
            attempt("PAD::DISABLE_CONTROL_ACTION","i32,u32,b->",2,h,true)
        end
    end
    local tail=0
    local function guardKeys(capturing,dt)
        if capturing then
            for k,hashes in pairs(byKey) do
                if vise.input.is_down(k) or vise.input.just_pressed(k) then
                    disable(hashes)
                    if k=="E" then tail=.24 end
                end
            end
        end
        if tail>0 then
            -- A release can fall on the first frame after the menu closes.
            -- Leave walking, aiming, firing and all pad navigation alone.
            if not capturing or not vise.input.is_down("E") then
                disable(delayed)
                tail=math.max(0,tail-dt)
            end
        end
    end
    local lastFrame,lastTime
    local function blockGame(gameTick)
        -- Several VISE ticks can occur within one rendered GTA frame.
        -- The two PAD masks below last for that frame. Never suppress
        -- key sampling, key-specific guards or a mask on a new frame.
        -- A repeated timer alone is insufficient during slow motion.
        if type(gameTick)=="number" then
            local ok,frame=pcall(call,"MISC::GET_FRAME_COUNT","->i32")
            if ok and type(frame)=="number" and frame>0 then
                if frame==lastFrame and gameTick==lastTime then return end
                lastFrame,lastTime=frame,gameTick
            else lastFrame=nil end
        else lastFrame=nil end
        for _,h in ipairs(actions) do attempt("PAD::DISABLE_CONTROL_ACTION","i32,u32,b->",0,h,true) end
        disable(gameplay)
    end
    return blockGame,guardKeys
end
