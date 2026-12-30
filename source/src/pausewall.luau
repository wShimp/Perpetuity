-- Hold Perpetuity's simulation while the wall has input. VISE native
-- calls require a script tick. Its HUD cannot release a global pause if
-- the pause also suspends ticks. Never change GTA's pause or time scale.
local M={}

-- A repeated world timer must not stall the cursor, motion or a pending
-- confirmation. This fallback uses only the host's monotonic clock.
function M.elapsed(rt,t,dt)
    local last=rt.wallClock
    rt.wallClock=t
    if dt>0 or not last or not t then return dt end
    return math.clamp((t-last)/1000,0,.15)
end

-- Relative deadlines use w.t / w.world, neither of which advances while
-- reading. Move the two absolute calendar deadlines with the calendar so
-- opening the wall just before a raid or payday cannot skip its countdown.
function M.hold(rt,w,open,call)
    local held=rt.wallHeld
    rt.wallHeld=open and rt.started or nil
    if not held and not rt.wallHeld then return false end
    local cal=call("CLOCK::_GET_SECONDS_SINCE_BASE_YEAR","->i32")
    if type(cal)=="number" and (not w.lastCalendar or cal>=w.lastCalendar) then
        local gap=cal-(w.lastCalendar or cal)
        if w.payAt then w.payAt+=gap end
        if w.plan and w.plan.at then w.plan.at+=gap end
        w.lastCalendar=cal
    end
    return rt.wallHeld==true,held==true
end

return M
