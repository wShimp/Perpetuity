local Systems,World,Settings,Start,Interface,Mail=table.unpack(require("../release/Perpetuity/scripts/InPerpetuity"))
local function getLibs(vise)
local nav=(function()
--!strict
-- VISE World Navigation, Zones & Objective Blip Library (`scripts/lib/world_nav.luau`)
--
-- Clean-room MIT gameplay navigation utilities for GTA VI 1.0.2.1 (VISE C ABI 1.1):
--   * Pure-Luau 2D/3D distance, GTA VI radian heading, and heading-relative offsets
--   * Flicker-free hysteresis zone watcher (`ZoneWatch`)
--   * Stepped ground-Z probe (`resolve_ground_z`) with safe height fallback
--   * Tracked waypoint, GPS route, and objective blip helper (`BlipTracker`) with
--     cross-script removal retry and automatic `vise.on_unload` cleanup
--
-- Threading Contract:
--   * Pure math helpers (`dist2d`, `dist3d`, `heading_between`, `offset_from_heading`,
--     `is_within`, `normalize_heading`, `angle_delta`, `ZoneWatch`) make ZERO native
--     calls and are safe anywhere (init, `vise.on_tick`, or `vise.ui.*` callbacks).
--   * Native-calling helpers (`player_coords`, `resolve_ground_z`, `BlipTracker`
--     mutators, `tick`, `cleanup`) MUST only be called inside `vise.on_tick`.
--
-- Quick start:
--   local WorldNav = require("world_nav")
--   local zone = WorldNav.ZoneWatch.new(120.0, -440.0, 14.0, 8.0, 12.0)
--   local blips = WorldNav.BlipTracker.new()
--   vise.on_tick(function()
--       blips:tick()
--       local ok, px, py, pz = WorldNav.player_coords()
--       if ok and zone:update(px, py, pz) == "entered" then
--           vise.log("Arrived at drop-off!")
--       end
--   end)

local WorldNav = {}

local TWO_PI = math.pi * 2.0
local ZERO_HANDLE = string.rep("\0", 16)
local DEFAULT_GROUND_OFFSETS: { number } = { 2.0, 15.0, 50.0, 150.0, 400.0 }
local DEFAULT_GROUND_CEILINGS: { number } = { 600.0, 1000.0 }
local MIN_VALID_Z = -200.0
local MAX_VALID_Z = 4000.0

-- Binary-verified GTA VI 1.0.2.1 blip style & HUD color hashes (JOAAT32).
WorldNav.BLIP_STYLE_WAYPOINT = 0x85C4987B

WorldNav.COLORS = {
    WHITE = 0x41DD2EAF,
    YELLOW = 0x96085F9C,
    RED = 0x333FC632,
    OBJECTIVE = 0x0490DEB3,
}

export type ZoneState = "entered" | "inside" | "exited" | "outside"

export type ZoneWatchOpts = {
    use_2d: boolean?,
    max_dz: number?,
}

export type GroundProbeOpts = {
    request_collision: boolean?,
    probe_offsets: { number }?,
    fallback_heights: { number }?,
    use_approx_fallback: boolean?,
}

export type BlipOpts = {
    style: number?,
    sprite: number?,
    color: number?,
    scale: number?,
    gps_slot: number?,
    gps_color: number?,
    gps_flags: number?,
}

export type GpsRouteOpts = {
    color: number?,
    flags: number?,
    entity: string?,
}

export type ZoneWatchObject = {
    x: number,
    y: number,
    z: number,
    enter_radius: number,
    exit_radius: number,
    use_2d: boolean,
    max_dz: number?,
    update: (self: ZoneWatchObject, px: number, py: number, pz: number) -> ZoneState,
    is_inside: (self: ZoneWatchObject) -> boolean,
    distance: (self: ZoneWatchObject, px: number, py: number, pz: number) -> number,
    set_center: (self: ZoneWatchObject, x: number, y: number, z: number) -> (),
    reset: (self: ZoneWatchObject) -> (),
}

-- Optional test/host hooks for deterministic offline testing without live game natives.
WorldNav.hooks = {
    player_coords = nil :: (() -> (boolean, number, number, number))?,
    ground_z = nil :: ((x: number, y: number, probe_z: number) -> (boolean, number))?,
    approx_height = nil :: ((x: number, y: number) -> (boolean, number))?,
    add_coord_blip = nil :: ((style: number, x: number, y: number, z: number) -> number?)?,
    add_entity_blip = nil :: ((style: number, entity: string) -> number?)?,
    add_radius_blip = nil :: ((style: number, x: number, y: number, z: number, radius: number) -> number?)?,
    remove_blip = nil :: ((id: number) -> boolean)?,
    blip_exists = nil :: ((id: number) -> boolean)?,
    set_waypoint = nil :: ((x: number, y: number, z: number, flags: number) -> boolean)?,
    clear_waypoint = nil :: (() -> boolean)?,
    start_gps_route = nil :: ((slot: number, color: number, flags: number, x: number, y: number, z: number, entity: string) -> boolean)?,
    stop_gps_route = nil :: ((slot: number) -> boolean)?,
}

local function is_finite(v: unknown): boolean
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function is_valid_handle(h: unknown): boolean
    return type(h) == "string" and #(h :: string) == 16 and h ~= ZERO_HANDLE
end

local function native_ready(): boolean
    return type(vise) == "table"
        and type(vise.native) == "table"
        and type(vise.native.available) == "function"
        and vise.native.available() == true
end

local function has_native(name: string): boolean
    if not native_ready() then
        return false
    end
    if type(vise.native.resolve) ~= "function" then
        return true
    end
    local ok, addr = pcall(vise.native.resolve, name)
    return ok and addr ~= nil
end

-- ============================================================================
-- 1. Pure Math, Distance & GTA VI Radian Heading Helpers
-- ============================================================================

-- 2D horizontal (XY plane) Euclidean distance.
function WorldNav.dist2d(ax: number, ay: number, bx: number, by: number): number
    local dx = bx - ax
    local dy = by - ay
    return math.sqrt(dx * dx + dy * dy)
end

-- 3D Euclidean distance.
function WorldNav.dist3d(ax: number, ay: number, az: number, bx: number, by: number, bz: number): number
    local dx = bx - ax
    local dy = by - ay
    local dz = bz - az
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Normalizes an angle in radians into [0, 2*pi).
function WorldNav.normalize_heading(rad: number): number
    if not is_finite(rad) then
        return 0.0
    end
    local wrapped = rad % TWO_PI
    if wrapped < 0.0 then
        wrapped += TWO_PI
    end
    return wrapped
end

-- Shortest signed angular delta from `from_rad` to `to_rad` in (-pi, pi].
function WorldNav.angle_delta(from_rad: number, to_rad: number): number
    local diff = (to_rad - from_rad) % TWO_PI
    if diff > math.pi then
        diff -= TWO_PI
    elseif diff < -math.pi then
        diff += TWO_PI
    end
    return diff
end

-- Computes GTA VI heading in RADIANS [0, 2*pi) facing from (ax, ay) toward (bx, by).
-- Convention: 0 = North (+Y), +pi/2 = West (-X), pi = South (-Y), 3*pi/2 = East (+X).
function WorldNav.heading_between(ax: number, ay: number, bx: number, by: number): number
    local dx = bx - ax
    local dy = by - ay
    if dx == 0.0 and dy == 0.0 then
        return 0.0
    end
    return WorldNav.normalize_heading(math.atan2(-dx, dy))
end

-- Offsets a world position along a GTA VI radian heading.
-- `forward` moves ahead (-sin(h), +cos(h)), `right` moves right (+cos(h), +sin(h)), `up` adds to Z.
function WorldNav.offset_from_heading(
    x: number,
    y: number,
    z: number,
    heading_rad: number,
    forward: number,
    right: number?,
    up: number?
): (number, number, number)
    local r = right or 0.0
    local u = up or 0.0
    local s = math.sin(heading_rad)
    local c = math.cos(heading_rad)
    local nx = x - s * forward + c * r
    local ny = y + c * forward + s * r
    local nz = z + u
    return nx, ny, nz
end

-- Returns true if (ax, ay, az) is within `radius` of (bx, by, bz).
-- Defaults to 3D distance when `use_2d ~= true`; pass `use_2d = true` for horizontal-only checks.
function WorldNav.is_within(
    ax: number,
    ay: number,
    az: number,
    bx: number,
    by: number,
    bz: number,
    radius: number,
    use_2d: boolean?
): boolean
    if not is_finite(radius) or radius < 0.0 then
        return false
    end
    local dx = bx - ax
    local dy = by - ay
    if use_2d == true then
        return (dx * dx + dy * dy) <= (radius * radius)
    end
    local dz = bz - az
    return (dx * dx + dy * dy + dz * dz) <= (radius * radius)
end

-- Queries the local player's world coordinates inside `vise.on_tick` -> (ok, x, y, z).
function WorldNav.player_coords(): (boolean, number, number, number)
    if WorldNav.hooks.player_coords ~= nil then
        local ok, valid, x, y, z = pcall(WorldNav.hooks.player_coords)
        if ok and valid == true and is_finite(x) and is_finite(y) and is_finite(z) then
            return true, x, y, z
        end
        return false, 0.0, 0.0, 0.0
    end
    if not native_ready() then
        return false, 0.0, 0.0, 0.0
    end
    local ok_p, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if not ok_p or not is_valid_handle(ped) then
        return false, 0.0, 0.0, 0.0
    end
    local ok_c, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not ok_c or not is_finite(x) or not is_finite(y) or not is_finite(z) then
        return false, 0.0, 0.0, 0.0
    end
    return true, x, y, z
end

-- ============================================================================
-- 2. Hysteresis Zone Watcher (`ZoneWatch`)
-- ============================================================================

local ZoneWatch = {}
ZoneWatch.__index = ZoneWatch
WorldNav.ZoneWatch = ZoneWatch

-- Creates a hysteresis zone watcher so arrival/departure events never flicker at the boundary.
-- `exit_radius` is automatically clamped to >= `enter_radius` (defaults to enter * 1.25 + 1.5m).
function ZoneWatch.new(
    x: number,
    y: number,
    z: number,
    enter_radius: number,
    exit_radius: number?,
    opts: ZoneWatchOpts?
): ZoneWatchObject
    local er = if is_finite(enter_radius) and enter_radius > 0.0 then enter_radius else 1.0
    local default_exit = math.max(er * 1.25, er + 1.5)
    local xr = if exit_radius ~= nil and is_finite(exit_radius) then math.max(exit_radius, er) else default_exit
    local o = opts or {}
    local max_dz: number? = if o.max_dz ~= nil and is_finite(o.max_dz) and (o.max_dz :: number) > 0.0
        then o.max_dz
        else nil

    local self: any = setmetatable({
        x = x,
        y = y,
        z = z,
        enter_radius = er,
        exit_radius = xr,
        use_2d = o.use_2d == true,
        max_dz = max_dz,
        _inside = false,
    }, ZoneWatch)
    return self :: ZoneWatchObject
end

function ZoneWatch:distance(px: number, py: number, pz: number): number
    if self.use_2d then
        return WorldNav.dist2d(px, py, self.x, self.y)
    end
    return WorldNav.dist3d(px, py, pz, self.x, self.y, self.z)
end

function ZoneWatch:is_inside(): boolean
    return self._inside == true
end

function ZoneWatch:set_center(x: number, y: number, z: number)
    if is_finite(x) and is_finite(y) and is_finite(z) then
        self.x = x
        self.y = y
        self.z = z
    end
end

function ZoneWatch:reset()
    self._inside = false
end

-- Evaluates position against the hysteresis boundary -> "entered" | "inside" | "exited" | "outside".
function ZoneWatch:update(px: number, py: number, pz: number): ZoneState
    if not (is_finite(px) and is_finite(py) and is_finite(pz)) then
        return if self._inside then "inside" else "outside"
    end
    local d = self:distance(px, py, pz)
    local dz = math.abs(pz - self.z)

    if not self._inside then
        local z_ok = self.max_dz == nil or dz <= (self.max_dz :: number)
        if d <= self.enter_radius and z_ok then
            self._inside = true
            return "entered"
        end
        return "outside"
    end

    local z_exceeded = self.max_dz ~= nil and dz > ((self.max_dz :: number) * 1.25)
    if d > self.exit_radius or z_exceeded then
        self._inside = false
        return "exited"
    end
    return "inside"
end

-- ============================================================================
-- 3. Safe Ground-Z Resolver (call inside `vise.on_tick`)
-- ============================================================================

local function probe_ground_native(x: number, y: number, probe_z: number): (boolean, number)
    if WorldNav.hooks.ground_z ~= nil then
        local ok, hit, gz = pcall(WorldNav.hooks.ground_z, x, y, probe_z)
        if ok and hit == true and is_finite(gz) and gz > MIN_VALID_Z and gz < MAX_VALID_Z then
            return true, gz
        end
        return false, 0.0
    end
    if not native_ready() then
        return false, 0.0
    end
    local out_z = buffer.create(4)
    local out_norm = buffer.create(16)
    local ok, hit = pcall(
        vise.native.call,
        "MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD",
        "v3,buf,buf->b",
        x,
        y,
        probe_z,
        out_z,
        out_norm
    )
    if ok and hit == true then
        local gz = buffer.readf32(out_z, 0)
        if is_finite(gz) and gz > MIN_VALID_Z and gz < MAX_VALID_Z then
            return true, gz
        end
    end
    return false, 0.0
end

local function probe_approx_height(x: number, y: number): (boolean, number)
    if WorldNav.hooks.approx_height ~= nil then
        local ok, hit, az = pcall(WorldNav.hooks.approx_height, x, y)
        if ok and hit == true and is_finite(az) and az > MIN_VALID_Z and az < MAX_VALID_Z then
            return true, az
        end
        return false, 0.0
    end
    if not native_ready() then
        return false, 0.0
    end
    local ok, az = pcall(vise.native.call, "PATH::GET_APPROX_HEIGHT_FOR_POINT", "f32,f32->f32", x, y)
    if ok and is_finite(az) and az > -150.0 and az < 2000.0 then
        return true, az
    end
    return false, 0.0
end

-- Resolves ground elevation at (x, y) using stepped collision probes via
-- `MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD`, falling back to
-- `PATH::GET_APPROX_HEIGHT_FOR_POINT` and finally `fallback_z` / `hint_z`.
-- Returns `(resolved_z, exact_ground_found)`.
function WorldNav.resolve_ground_z(
    x: number,
    y: number,
    hint_z: number?,
    fallback_z: number?,
    opts: GroundProbeOpts?
): (number, boolean)
    local safe_hint = if is_finite(hint_z) then hint_z :: number else 30.0
    local safe_fallback = if is_finite(fallback_z) then fallback_z :: number else safe_hint
    if not (is_finite(x) and is_finite(y)) then
        return safe_fallback, false
    end

    local o = opts or {}
    if o.request_collision ~= false and native_ready() and WorldNav.hooks.ground_z == nil then
        pcall(vise.native.call, "STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", x, y, safe_hint)
    end

    local offsets = o.probe_offsets or DEFAULT_GROUND_OFFSETS
    for _, off in ipairs(offsets) do
        if is_finite(off) then
            local hit, gz = probe_ground_native(x, y, safe_hint + off)
            if hit then
                return gz, true
            end
        end
    end

    local ceilings = o.fallback_heights or DEFAULT_GROUND_CEILINGS
    for _, h in ipairs(ceilings) do
        if is_finite(h) then
            local hit, gz = probe_ground_native(x, y, h)
            if hit then
                return gz, true
            end
        end
    end

    if o.use_approx_fallback ~= false then
        local approx_ok, az = probe_approx_height(x, y)
        if approx_ok then
            return az, false
        end
    end

    return safe_fallback, false
end

-- ============================================================================
-- 4. Tracked Waypoint, GPS Route & Objective Blip Helper (`BlipTracker`)
-- ============================================================================

local BlipTracker = {}
BlipTracker.__index = BlipTracker
WorldNav.BlipTracker = BlipTracker

local all_trackers: { any } = {}
local unload_registered = false

local function ensure_unload_hook()
    if unload_registered then
        return
    end
    if type(vise) == "table" and type(vise.on_unload) == "function" then
        local ok = pcall(vise.on_unload, function(reason: string)
            if reason == "shutdown" then
                return
            end
            for _, tracker in ipairs(all_trackers) do
                tracker:cleanup()
            end
        end)
        if ok then
            unload_registered = true
        end
    end
end

local function blip_still_exists(id: number): boolean
    if WorldNav.hooks.blip_exists ~= nil then
        local ok, alive = pcall(WorldNav.hooks.blip_exists, id)
        return ok and alive == true
    end
    if not native_ready() then
        return false
    end
    local ok_c, bx, by, bz = pcall(vise.native.call, "MAP::GET_BLIP_COORDS", "i32->v3", id)
    if ok_c and (bx ~= 0.0 or by ~= 0.0 or bz ~= 0.0) then
        return true
    end
    local ok_e, alive = pcall(vise.native.call, "MAP::DOES_BLIP_EXIST", "i32->b", id)
    return ok_e and alive == true
end

local function remove_blip_native(id: number): boolean
    if WorldNav.hooks.remove_blip ~= nil then
        local ok, removed = pcall(WorldNav.hooks.remove_blip, id)
        return ok and removed == true
    end
    if not native_ready() then
        return false
    end
    local b = buffer.create(4)
    buffer.writei32(b, 0, id)
    local ok = pcall(vise.native.call, "MAP::REMOVE_BLIP", "buf->", b)
    if not ok then
        return false
    end
    return buffer.readi32(b, 0) == 0
end

local function apply_blip_visuals(id: number, opts: BlipOpts?)
    if opts == nil or not native_ready() or WorldNav.hooks.add_coord_blip ~= nil then
        return
    end
    if opts.sprite ~= nil and is_finite(opts.sprite) then
        pcall(vise.native.call, "MAP::SET_BLIP_SPRITE", "i32,u32,b->", id, math.floor(opts.sprite), true)
    end
    -- Apply color AFTER sprite because setting a sprite resets the colour override.
    if opts.color ~= nil and is_finite(opts.color) then
        pcall(vise.native.call, "MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b", id, true, math.floor(opts.color))
    end
    if opts.scale ~= nil and is_finite(opts.scale) and (opts.scale :: number) > 0.0 then
        pcall(vise.native.call, "HUD::SET_BLIP_SCALE", "i32,f32->b", id, opts.scale)
    end
end

-- Creates a new scoped blip, waypoint, and GPS-route tracker.
function BlipTracker.new(): any
    local self: any = setmetatable({
        _blips = {} :: { [number]: boolean },
        _pending_remove = {} :: { [number]: boolean },
        _gps_slots = {} :: { [number]: boolean },
        _owns_waypoint = false,
    }, BlipTracker)
    table.insert(all_trackers, self)
    ensure_unload_hook()
    return self
end

-- Creates a tracked map blip at world coordinates (x, y, z). Returns blip handle or nil.
function BlipTracker:add_coord_blip(x: number, y: number, z: number, opts: BlipOpts?): number?
    if not (is_finite(x) and is_finite(y) and is_finite(z)) then
        return nil
    end
    local style = if opts ~= nil and is_finite(opts.style)
        then math.floor(opts.style :: number)
        else WorldNav.BLIP_STYLE_WAYPOINT

    local id: number? = nil
    if WorldNav.hooks.add_coord_blip ~= nil then
        local ok, res = pcall(WorldNav.hooks.add_coord_blip, style, x, y, z)
        if ok and type(res) == "number" and res ~= 0 then
            id = res
        end
    elseif native_ready() then
        local ok, res = pcall(vise.native.call, "MAP::BLIP_ADD_FOR_COORDS", "u32,v3->i32", style, x, y, z)
        if ok and type(res) == "number" and res ~= 0 then
            id = res
        end
    end

    if id == nil then
        return nil
    end

    apply_blip_visuals(id, opts)
    self._pending_remove[id] = nil
    self._blips[id] = true

    if opts ~= nil and opts.gps_slot ~= nil and is_finite(opts.gps_slot) then
        self:start_gps_route(math.floor(opts.gps_slot), x, y, z, {
            color = opts.gps_color or opts.color or WorldNav.COLORS.OBJECTIVE,
            flags = opts.gps_flags,
        })
    end
    return id
end

-- Creates a tracked map blip attached to a 16-byte entity handle. Returns blip handle or nil.
function BlipTracker:add_entity_blip(entity: string, opts: BlipOpts?): number?
    if not is_valid_handle(entity) then
        return nil
    end
    local style = if opts ~= nil and is_finite(opts.style)
        then math.floor(opts.style :: number)
        else WorldNav.BLIP_STYLE_WAYPOINT

    local id: number? = nil
    if WorldNav.hooks.add_entity_blip ~= nil then
        local ok, res = pcall(WorldNav.hooks.add_entity_blip, style, entity)
        if ok and type(res) == "number" and res ~= 0 then
            id = res
        end
    elseif native_ready() then
        local ok, res = pcall(
            vise.native.call,
            "MAP::BLIP_ADD_FOR_ENTITY",
            "u32,h,u32,i32,v3,b->i32",
            style,
            entity,
            0,
            0,
            0.0,
            0.0,
            0.0,
            false
        )
        if ok and type(res) == "number" and res ~= 0 then
            id = res
        end
    end

    if id == nil then
        return nil
    end

    apply_blip_visuals(id, opts)
    self._pending_remove[id] = nil
    self._blips[id] = true

    if opts ~= nil and opts.gps_slot ~= nil and is_finite(opts.gps_slot) then
        self:start_gps_route(math.floor(opts.gps_slot), 0.0, 0.0, 0.0, {
            color = opts.gps_color or opts.color or WorldNav.COLORS.OBJECTIVE,
            flags = opts.gps_flags,
            entity = entity,
        })
    end
    return id
end

-- Creates a tracked circular radius blip on the map. Returns blip handle or nil.
function BlipTracker:add_radius_blip(x: number, y: number, z: number, radius: number, opts: BlipOpts?): number?
    if not (is_finite(x) and is_finite(y) and is_finite(z) and is_finite(radius) and radius > 0.0) then
        return nil
    end
    local style = if opts ~= nil and is_finite(opts.style)
        then math.floor(opts.style :: number)
        else WorldNav.BLIP_STYLE_WAYPOINT

    local id: number? = nil
    if WorldNav.hooks.add_radius_blip ~= nil then
        local ok, res = pcall(WorldNav.hooks.add_radius_blip, style, x, y, z, radius)
        if ok and type(res) == "number" and res ~= 0 then
            id = res
        end
    elseif native_ready() then
        local ok, res = pcall(
            vise.native.call,
            "MAP::BLIP_ADD_FOR_RADIUS",
            "u32,v3,f32,b->i32",
            style,
            x,
            y,
            z,
            radius,
            false
        )
        if ok and type(res) == "number" and res ~= 0 then
            id = res
        end
    end

    if id == nil then
        return nil
    end

    apply_blip_visuals(id, opts)
    self._pending_remove[id] = nil
    self._blips[id] = true
    return id
end

-- Moves an existing blip to new world coordinates.
function BlipTracker:set_blip_coords(id: number, x: number, y: number, z: number): boolean
    if not (is_finite(id) and id ~= 0 and is_finite(x) and is_finite(y) and is_finite(z)) then
        return false
    end
    if not native_ready() then
        return false
    end
    local ok, moved = pcall(vise.native.call, "MAP::SET_BLIP_COORDS", "i32,v3->b", math.floor(id), x, y, z)
    return ok and moved == true
end

-- Removes one tracked (or external) blip cleanly; queues cross-script retries if needed.
function BlipTracker:remove_blip(id: number): boolean
    if not is_finite(id) or id == 0 then
        return false
    end
    local bid = math.floor(id)
    self._blips[bid] = nil
    if remove_blip_native(bid) then
        self._pending_remove[bid] = nil
        return true
    end
    if blip_still_exists(bid) then
        self._pending_remove[bid] = true
        return false
    end
    self._pending_remove[bid] = nil
    return true
end

-- Sets the player's map waypoint using the unpacked 1.0.2.1 ABI (`f32,f32,f32,i32->`).
function BlipTracker:set_waypoint(x: number, y: number, z: number, flags: number?): boolean
    if not (is_finite(x) and is_finite(y) and is_finite(z)) then
        return false
    end
    local fl = if is_finite(flags) then math.floor(flags :: number) else 0
    local ok = false
    if WorldNav.hooks.set_waypoint ~= nil then
        local call_ok, res = pcall(WorldNav.hooks.set_waypoint, x, y, z, fl)
        ok = call_ok and res == true
    elseif native_ready() then
        ok = pcall(vise.native.call, "HUD::_SET_NEW_WAYPOINT_AT_COORD", "f32,f32,f32,i32->", x, y, z, fl)
    end
    if ok then
        self._owns_waypoint = true
    end
    return ok
end

-- Clears the player's active map waypoint.
function BlipTracker:clear_waypoint(): boolean
    self._owns_waypoint = false
    if WorldNav.hooks.clear_waypoint ~= nil then
        local call_ok, res = pcall(WorldNav.hooks.clear_waypoint)
        return call_ok and res == true
    end
    if not native_ready() then
        return false
    end
    local ok = pcall(vise.native.call, "MAP::SET_WAYPOINT_OFF", "->")
    return ok
end

-- Starts a tracked story-style GPS route in slot 1..255 (keeps out of player waypoint slot 0).
function BlipTracker:start_gps_route(
    slot: number,
    x: number,
    y: number,
    z: number,
    opts: GpsRouteOpts?
): boolean
    if not is_finite(slot) then
        return false
    end
    local s = math.floor(slot)
    if s < 0 or s > 255 then
        return false
    end
    if not (is_finite(x) and is_finite(y) and is_finite(z)) then
        return false
    end
    local o = opts or {}
    local color = if is_finite(o.color) then math.floor(o.color :: number) else WorldNav.COLORS.OBJECTIVE
    local flags = if is_finite(o.flags) then math.floor(o.flags :: number) else 0
    local entity = if is_valid_handle(o.entity) then o.entity :: string else ZERO_HANDLE

    local started = false
    if WorldNav.hooks.start_gps_route ~= nil then
        local ok, res = pcall(WorldNav.hooks.start_gps_route, s, color, flags, x, y, z, entity)
        started = ok and res == true
    elseif has_native("VISE::_START_GPS_ROUTE") then
        local ok, dispatched = pcall(
            vise.native.call,
            "VISE::_START_GPS_ROUTE",
            "i32,u32,u32,v3,h->i32",
            s,
            color,
            flags,
            x,
            y,
            z,
            entity
        )
        started = ok and dispatched == 1
    end

    if started then
        self._gps_slots[s] = true
    end
    return started
end

-- Stops a tracked GPS route slot via `PATH::_STOP_ROUTE_IN_GPS_SLOT`.
function BlipTracker:stop_gps_route(slot: number): boolean
    if not is_finite(slot) then
        return false
    end
    local s = math.floor(slot)
    self._gps_slots[s] = nil
    if WorldNav.hooks.stop_gps_route ~= nil then
        local ok, res = pcall(WorldNav.hooks.stop_gps_route, s)
        return ok and res == true
    end
    if not native_ready() then
        return false
    end
    local ok = pcall(vise.native.call, "PATH::_STOP_ROUTE_IN_GPS_SLOT", "i32->", s)
    return ok
end

-- Retries any blips whose removal was deferred across script threads. Call inside `vise.on_tick`.
function BlipTracker:tick()
    if next(self._pending_remove) == nil then
        return
    end
    local pending: { number } = {}
    for id in pairs(self._pending_remove) do
        table.insert(pending, id)
    end
    for _, id in ipairs(pending) do
        if remove_blip_native(id) or not blip_still_exists(id) then
            self._pending_remove[id] = nil
        end
    end
end

-- Returns number of currently tracked live blips.
function BlipTracker:count(): number
    local n = 0
    for _ in pairs(self._blips) do
        n += 1
    end
    return n
end

-- Removes all tracked blips, stops all tracked GPS routes, and clears any waypoint owned by this tracker.
function BlipTracker:cleanup(): number
    local removed = 0
    local ids: { number } = {}
    for id in pairs(self._blips) do
        table.insert(ids, id)
    end
    for _, id in ipairs(ids) do
        self:remove_blip(id)
        removed += 1
    end

    local slots: { number } = {}
    for slot in pairs(self._gps_slots) do
        table.insert(slots, slot)
    end
    for _, slot in ipairs(slots) do
        self:stop_gps_route(slot)
    end

    if self._owns_waypoint then
        self:clear_waypoint()
    end
    return removed
end

-- Default shared tracker convenience wrappers --------------------------------

local default_tracker = BlipTracker.new()
WorldNav.default_blips = default_tracker

function WorldNav.add_coord_blip(x: number, y: number, z: number, opts: BlipOpts?): number?
    return default_tracker:add_coord_blip(x, y, z, opts)
end

function WorldNav.add_entity_blip(entity: string, opts: BlipOpts?): number?
    return default_tracker:add_entity_blip(entity, opts)
end

function WorldNav.add_radius_blip(x: number, y: number, z: number, radius: number, opts: BlipOpts?): number?
    return default_tracker:add_radius_blip(x, y, z, radius, opts)
end

function WorldNav.remove_blip(id: number): boolean
    return default_tracker:remove_blip(id)
end

function WorldNav.set_waypoint(x: number, y: number, z: number, flags: number?): boolean
    return default_tracker:set_waypoint(x, y, z, flags)
end

function WorldNav.clear_waypoint(): boolean
    return default_tracker:clear_waypoint()
end

function WorldNav.start_gps_route(slot: number, x: number, y: number, z: number, opts: GpsRouteOpts?): boolean
    return default_tracker:start_gps_route(slot, x, y, z, opts)
end

function WorldNav.stop_gps_route(slot: number): boolean
    return default_tracker:stop_gps_route(slot)
end

function WorldNav.tick()
    for _, tracker in ipairs(all_trackers) do
        tracker:tick()
    end
end

function WorldNav.cleanup(): number
    local total = 0
    for _, tracker in ipairs(all_trackers) do
        total += tracker:cleanup()
    end
    return total
end

return WorldNav

end)()
local npc=(function()
--!strict
-- VISE Living NPC Spawner & Behavior Director (`scripts/lib/npc_director.luau`)
--
-- Clean-room MIT helper for spawning and managing reactive ambient/mission NPCs
-- on GTA VI 1.0.2.1 (VISE C ABI 1.1):
--   * Model request / load wait / guaranteed release hygiene (`request_model`, `release_model`)
--   * Safe ped spawning via `VISE::_CREATE_PED` with ground-Z snap, visibility restore,
--     optional mission-entity claim, and reactive defaults (`block_non_temp_events = false`)
--   * Both coroutine (`spawn_ped` / `director:spawn`) and non-blocking tick-driven
--     (`director:spawn_async` + `director:tick(dt)`) spawn workflows
--   * Guarded behavior presets (`set_ambient_wander`, `set_scenario`, `set_combat_target`,
--     `set_flee_from_player`, `give_loadout`, `clear_tasks`) that fail gracefully without throwing
--   * Scoped group tracker (`Director.new()`) that cleanly deletes or releases spawned peds
--     on mission completion, abort, or `vise.on_unload`
--
-- Threading Contract:
--   * All spawn, tasking, tick, and cleanup functions call game natives and MUST be called
--     inside `vise.on_tick`.
--   * `director:count()` and `director:pending_count()` are safe to read inside `vise.ui.*`.
--
-- Quick start:
--   local NpcDirector = require("npc_director")
--   local cast = NpcDirector.Director.new()
--   cast:spawn_async({
--       model = "a_m_y_skater_01",
--       x = 120.0, y = -440.0, z = 14.0,
--       behavior = "wander",
--   }, function(ped, err)
--       if ped then
--           vise.log("Spawned living NPC!")
--       end
--   end)
--   vise.on_tick(function(dt)
--       cast:tick(dt)
--   end)

local WorldNav = nav

local NpcDirector = {}

local ZERO_HANDLE = string.rep("\0", 16)
local DEFAULT_MODEL_TIMEOUT_MS = 2500
local DEFAULT_SPAWN_TIMEOUT_MS = 3500
local DEFAULT_SEARCH_RADIUS = 8.0
local POLL_STEP_MS = 50

-- Verified GTA VI 1.0.2.1 64-bit ped model hashes (MurmurHash3_x64_128 low 64 bits).
NpcDirector.PED_MODEL_HASHES = {
    a_m_y_skater_01 = "0x4BEC7AD8E68C98D3",
    player_zero = "0xC2EF4E3028B7EF11",
    player_one = "0x0D55AC9A19F4487A",
}

-- Verified GTA VI 1.0.2.1 weapon loadout & add-reason JOAAT32 hashes.
NpcDirector.LOADOUTS = {
    POLICE_OFFICER = 0xADBC0C67, -- lo_police_officer
    REASON_LOADOUT = 0x066532DD, -- LoadOut
}

export type BehaviorPreset = "wander" | "scenario" | "combat_player" | "flee_player" | "none"

export type SpawnOpts = {
    model: string,
    x: number,
    y: number,
    z: number,
    heading: number?,
    snap_ground: boolean?,
    invincible: boolean?,
    block_non_temp_events: boolean?,
    mission_entity: boolean?,
    visible: boolean?,
    search_radius: number?,
    async_candidates: ((x: number, y: number, z: number, radius: number) -> { string })?,
    timeout_ms: number?,
    tag: string?,
    behavior: BehaviorPreset?,
    scenario: (string | number)?,
    wander_radius: number?,
    loadout: (string | number)?,
    loadout_reason: number?,
}

export type WanderOpts = {
    x: number?,
    y: number?,
    z: number?,
    radius: number?,
    min_length: number?,
    time_between_walks: number?,
    keep_blocking: boolean?,
}

export type ScenarioOpts = {
    duration_ms: number?,
    play_enter_anim: boolean?,
    keep_blocking: boolean?,
}

export type CombatOpts = {
    combat_flags: number?,
    threat_response: number?,
}

export type DirectorOpts = {
    auto_cleanup_on_unload: boolean?,
    default_cleanup_mode: ("delete" | "release")?,
    prune_dead_on_tick: boolean?,
}

-- Optional test/host hooks for deterministic offline testing without live game natives.
NpcDirector.hooks = {
    resolve_model = nil :: ((model: string) -> string)?,
    request_model = nil :: ((hash64: string) -> boolean)?,
    has_model_loaded = nil :: ((hash64: string) -> boolean)?,
    release_model = nil :: ((hash64: string) -> boolean)?,
    create_ped = nil :: ((hash64: string, x: number, y: number, z: number, heading: number) -> boolean)?,
    find_spawned_ped = nil :: ((x: number, y: number, z: number, radius: number, hash64: string) -> string?)?,
    entity_exists = nil :: ((handle: string) -> boolean)?,
    entity_dead = nil :: ((handle: string) -> boolean)?,
    delete_ped = nil :: ((handle: string) -> boolean)?,
    release_ped = nil :: ((handle: string) -> boolean)?,
    player_ped = nil :: (() -> string?)?,
}

local function is_finite(v: unknown): boolean
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function is_valid_handle(h: unknown): boolean
    return type(h) == "string" and #(h :: string) == 16 and h ~= ZERO_HANDLE
end

local function native_ready(): boolean
    return type(vise) == "table"
        and type(vise.native) == "table"
        and type(vise.native.available) == "function"
        and vise.native.available() == true
end

local function has_native(name: string): boolean
    if not native_ready() then
        return false
    end
    if type(vise.native.resolve) ~= "function" then
        return true
    end
    local ok, addr = pcall(vise.native.resolve, name)
    return ok and addr ~= nil
end

local function make_handle_buffer(handle: string): buffer
    local b = buffer.create(16)
    buffer.writestring(b, 0, handle, 16)
    return b
end

local function joaat_or_u32(val: string | number): number?
    if type(val) == "number" then
        if is_finite(val) then
            return math.floor(val)
        end
        return nil
    end
    if type(val) == "string" and #val > 0 then
        if type(vise) == "table" and type(vise.joaat) == "function" then
            local ok, h = pcall(vise.joaat, val)
            if ok and type(h) == "number" then
                return h
            end
        end
    end
    return nil
end

local function normalize_hash64(v: unknown): string?
    if type(v) == "string" then
        local s = v :: string
        if string.match(s, "^0[xX][0-9A-Fa-f]+$") ~= nil then
            return "0x" .. string.upper(string.sub(s, 3))
        end
    elseif type(v) == "number" and is_finite(v) then
        return string.format("0x%016X", math.floor(v :: number))
    end
    return nil
end

local function get_player_ped(): string?
    if NpcDirector.hooks.player_ped ~= nil then
        local ok, p = pcall(NpcDirector.hooks.player_ped)
        if ok and is_valid_handle(p) then
            return p
        end
        return nil
    end
    if not native_ready() then
        return nil
    end
    local ok, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if ok and is_valid_handle(ped) then
        return ped
    end
    return nil
end

local function entity_exists(handle: string): boolean
    if not is_valid_handle(handle) then
        return false
    end
    if NpcDirector.hooks.entity_exists ~= nil then
        local ok, ex = pcall(NpcDirector.hooks.entity_exists, handle)
        return ok and ex == true
    end
    if not native_ready() then
        return false
    end
    local ok, ex = pcall(vise.native.call, "ENTITY::DOES_ENTITY_EXIST", "h->b", handle)
    return ok and ex == true
end

local function entity_is_dead(handle: string): boolean
    if not is_valid_handle(handle) then
        return true
    end
    if NpcDirector.hooks.entity_dead ~= nil then
        local ok, dead = pcall(NpcDirector.hooks.entity_dead, handle)
        return ok and dead == true
    end
    if not native_ready() then
        return false
    end
    local ok, dead = pcall(vise.native.call, "ENTITY::IS_ENTITY_DEAD", "h->b", handle)
    return ok and dead == true
end

-- ============================================================================
-- 1. Model Hashing, Streaming Request & Release Hygiene
-- ============================================================================

-- Resolves a ped model name (e.g. "a_m_y_skater_01") or "0x..." hex string to a 64-bit hash string.
function NpcDirector.resolve_model_hash(model: string): string?
    if type(model) ~= "string" or #model == 0 then
        return nil
    end
    if NpcDirector.hooks.resolve_model ~= nil then
        local ok, h = pcall(NpcDirector.hooks.resolve_model, model)
        if ok and type(h) == "string" and #h > 0 then
            return h
        end
        return nil
    end
    local existing_hex = normalize_hash64(model)
    if existing_hex ~= nil then
        return existing_hex
    end
    local lower = string.lower(model)
    local known = (NpcDirector.PED_MODEL_HASHES :: { [string]: string })[lower]
    if known ~= nil then
        return known
    end
    if type(vise) == "table" and type(vise.mm3_64) == "function" then
        local ok, h = pcall(vise.mm3_64, lower)
        if ok and type(h) == "string" and #h > 0 then
            return normalize_hash64(h) or h
        end
    end
    return nil
end

local function has_model_loaded_hash(hash64: string): boolean
    if NpcDirector.hooks.has_model_loaded ~= nil then
        local ok, loaded = pcall(NpcDirector.hooks.has_model_loaded, hash64)
        return ok and loaded == true
    end
    if not native_ready() then
        return false
    end
    local ok, loaded = pcall(vise.native.call, "STREAMING::HAS_MODEL_LOADED", "u64->b", hash64)
    return ok and loaded == true
end

-- Requests a model into streaming memory and optionally waits (when `WAIT` is available
-- inside a tick coroutine) up to `timeout_ms`. Returns `(loaded, hash64_or_err)`.
function NpcDirector.request_model(model: string, timeout_ms: number?): (boolean, string)
    local hash64 = NpcDirector.resolve_model_hash(model)
    if hash64 == nil then
        return false, "could not resolve 64-bit model hash for '" .. tostring(model) .. "'"
    end

    if NpcDirector.hooks.request_model ~= nil then
        local ok, accepted = pcall(NpcDirector.hooks.request_model, hash64)
        if not ok or accepted ~= true then
            return false, "model request rejected"
        end
        return has_model_loaded_hash(hash64), hash64
    end

    if not native_ready() then
        return false, "natives unavailable"
    end

    local ok_valid, valid = pcall(vise.native.call, "STREAMING::IS_MODEL_VALID", "u64->b", hash64)
    if ok_valid and valid == false then
        return false, "invalid model hash " .. hash64
    end

    pcall(vise.native.call, "STREAMING::REQUEST_MODEL", "u64->", hash64)
    if has_model_loaded_hash(hash64) then
        return true, hash64
    end

    local limit = if is_finite(timeout_ms) then math.max(0.0, timeout_ms :: number) else DEFAULT_MODEL_TIMEOUT_MS
    local waited = 0.0
    if limit > 0.0 and type(WAIT) == "function" then
        while waited < limit do
            local ok_w = pcall(WAIT, POLL_STEP_MS)
            if not ok_w then
                break
            end
            waited += POLL_STEP_MS
            if has_model_loaded_hash(hash64) then
                return true, hash64
            end
        end
    end

    return has_model_loaded_hash(hash64), hash64
end

-- Releases a model's script streaming reference via `STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED`.
function NpcDirector.release_model(model_or_hash: string): boolean
    local hash64 = NpcDirector.resolve_model_hash(model_or_hash)
    if hash64 == nil then
        return false
    end
    if NpcDirector.hooks.release_model ~= nil then
        local ok, res = pcall(NpcDirector.hooks.release_model, hash64)
        return ok and res == true
    end
    if not native_ready() then
        return false
    end
    local ok = pcall(vise.native.call, "STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", hash64)
    return ok
end

-- ============================================================================
-- 2. Behavior Presets & Ped Configuration (all guarded, never throw)
-- ============================================================================

-- Clears ped tasks (`immediate = true` uses `CLEAR_PED_TASKS_IMMEDIATELY`).
function NpcDirector.clear_tasks(ped: string, immediate: boolean?): boolean
    if not entity_exists(ped) or not native_ready() then
        return false
    end
    if immediate == true then
        local ok = pcall(vise.native.call, "TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", ped, false, false)
        return ok
    end
    local ok = pcall(vise.native.call, "TASK::CLEAR_PED_TASKS", "h,b->", ped, true)
    return ok
end

-- Assigns natural ambient wandering (either in an area or standard city wander).
-- Leaves the ped reactive to world events unless `opts.keep_blocking == true`.
function NpcDirector.set_ambient_wander(ped: string, opts: WanderOpts?): boolean
    if not entity_exists(ped) or not native_ready() then
        return false
    end
    local o = opts or {}
    if o.keep_blocking ~= true then
        pcall(vise.native.call, "PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, false)
    end
    if is_finite(o.x) and is_finite(o.y) and is_finite(o.z) and is_finite(o.radius) and (o.radius :: number) > 0.0 then
        local min_len = if is_finite(o.min_length) then o.min_length :: number else 2.0
        local pause_s = if is_finite(o.time_between_walks) then o.time_between_walks :: number else 4.0
        local ok = pcall(
            vise.native.call,
            "TASK::TASK_WANDER_IN_AREA",
            "h,v3,f32,f32,f32,b->",
            ped,
            o.x :: number,
            o.y :: number,
            o.z :: number,
            o.radius :: number,
            min_len,
            pause_s,
            false
        )
        return ok
    end
    local speed_or_heading = if is_finite(o.radius) then o.radius :: number else 10.0
    local ok = pcall(vise.native.call, "TASK::TASK_WANDER_STANDARD", "h,f32,i32->", ped, speed_or_heading, 0)
    return ok
end

-- Starts an in-place scenario using the binary-verified 1.0.2.1 hash native
-- `TASK::TASK_START_SCENARIO_IN_PLACE_HASH` (never the unstable legacy 9-cell variant).
function NpcDirector.set_scenario(ped: string, scenario: string | number, opts: ScenarioOpts?): boolean
    if not entity_exists(ped) or not native_ready() then
        return false
    end
    local hash = joaat_or_u32(scenario)
    if hash == nil or hash == 0 then
        return false
    end
    local o = opts or {}
    if o.keep_blocking ~= true then
        pcall(vise.native.call, "PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, false)
    end
    local duration = if is_finite(o.duration_ms) then math.floor(o.duration_ms :: number) else -1
    local enter_anim = o.play_enter_anim ~= false
    local ok = pcall(
        vise.native.call,
        "TASK::TASK_START_SCENARIO_IN_PLACE_HASH",
        "h,u32,i32,b,u32,f32,b->",
        ped,
        hash,
        duration,
        enter_anim,
        0,
        0.0,
        false
    )
    return ok
end

-- Orders `ped` into combat against `target_ped` via `TASK::TASK_COMBAT_PED`.
function NpcDirector.set_combat_target(ped: string, target_ped: string, opts: CombatOpts?): boolean
    if not entity_exists(ped) or not entity_exists(target_ped) or not native_ready() then
        return false
    end
    local o = opts or {}
    local flags = if is_finite(o.combat_flags) then math.floor(o.combat_flags :: number) else 0
    local response = if is_finite(o.threat_response) then math.floor(o.threat_response :: number) else 16
    local ok = pcall(
        vise.native.call,
        "TASK::TASK_COMBAT_PED",
        "h,h,u32,i32,i32,i32->",
        ped,
        target_ped,
        flags,
        response,
        0,
        0
    )
    return ok
end

-- Orders `ped` to flee from the local player (or an explicit `threat_ped`) via
-- the verified 1.0.2.1 `TASK::TASK_FLEE_PED` (`h,h,i32,u64->`) ABI.
function NpcDirector.set_flee_from_player(ped: string, threat_ped: string?, style_flags: number?): boolean
    if not entity_exists(ped) or not native_ready() then
        return false
    end
    local threat = if is_valid_handle(threat_ped) then threat_ped :: string else get_player_ped()
    if threat == nil or not entity_exists(threat) then
        return false
    end
    local flags = if is_finite(style_flags) then math.floor(style_flags :: number) else 0
    local ok = pcall(
        vise.native.call,
        "TASK::TASK_FLEE_PED",
        "h,h,i32,u64->",
        ped,
        threat,
        flags,
        "0x0000000000000000"
    )
    return ok
end

-- Grants a verified GTA VI 1.0.2.1 weapon collection loadout via
-- `WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED` (`h,u32,u32->`).
function NpcDirector.give_loadout(
    ped: string,
    loadout: string | number,
    reason_hash: number?
): boolean
    if not entity_exists(ped) or not native_ready() then
        return false
    end
    local loadout_hash = joaat_or_u32(loadout)
    if loadout_hash == nil or loadout_hash == 0 then
        return false
    end
    local reason = if is_finite(reason_hash)
        then math.floor(reason_hash :: number)
        else NpcDirector.LOADOUTS.REASON_LOADOUT
    local ok = pcall(
        vise.native.call,
        "WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED",
        "h,u32,u32->",
        ped,
        loadout_hash,
        reason
    )
    return ok
end

-- Applies post-spawn hygiene (visibility, mission claim, ground snap, reactivity, preset).
local function configure_spawned_ped(ped: string, opts: SpawnOpts)
    if not native_ready() then
        return
    end
    -- GTA VI 1.0.2.1 async-spawned peds can arrive hidden; make visible by default.
    if opts.visible ~= false then
        pcall(vise.native.call, "ENTITY::SET_ENTITY_VISIBLE", "h,b->", ped, true)
        pcall(vise.native.call, "ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", ped, 255, false)
    end
    if opts.mission_entity ~= false then
        pcall(vise.native.call, "ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", ped, true, true)
    end
    if opts.snap_ground ~= false then
        pcall(vise.native.call, "ENTITY::PLACE_ENTITY_ON_GROUND_PROPERLY", "h,b->b", ped, false)
    end
    if opts.invincible == true then
        pcall(vise.native.call, "ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, true)
    end
    -- Default to a reactive living ped (`false`), NOT a frozen statue.
    local block_events = opts.block_non_temp_events == true
    pcall(vise.native.call, "PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, block_events)

    if opts.loadout ~= nil then
        NpcDirector.give_loadout(ped, opts.loadout, opts.loadout_reason)
    end

    local preset = opts.behavior
    if preset == "wander" then
        NpcDirector.set_ambient_wander(ped, {
            x = opts.x,
            y = opts.y,
            z = opts.z,
            radius = opts.wander_radius,
            keep_blocking = block_events,
        })
    elseif preset == "scenario" and opts.scenario ~= nil then
        NpcDirector.set_scenario(ped, opts.scenario, { keep_blocking = block_events })
    elseif preset == "combat_player" then
        local player = get_player_ped()
        if player ~= nil then
            NpcDirector.set_combat_target(ped, player)
        end
    elseif preset == "flee_player" then
        NpcDirector.set_flee_from_player(ped)
    end
end

-- ============================================================================
-- 3. Ped Spawning (`spawn_ped`) & Async Poll Helper
-- ============================================================================

local function find_matching_ped(
    x: number,
    y: number,
    z: number,
    radius: number,
    target_hash64: string,
    exclude: { [string]: boolean }?
): string?
    if NpcDirector.hooks.find_spawned_ped ~= nil then
        local ok, ped = pcall(NpcDirector.hooks.find_spawned_ped, x, y, z, radius, target_hash64)
        if ok and is_valid_handle(ped) then
            local h = ped :: string
            if exclude == nil or not exclude[h] then
                return h
            end
        end
        return nil
    end

    if not native_ready() then
        return nil
    end

    local out_ped = buffer.create(16)
    local ok, found = pcall(
        vise.native.call,
        "PED::GET_CLOSEST_PED",
        "v3,f32,b,b,buf,b,b,b,b->b",
        x,
        y,
        z,
        radius,
        true,
        true,
        out_ped,
        false,
        false,
        false,
        false
    )
    if not ok or found ~= true then
        return nil
    end

    local candidate = buffer.readstring(out_ped, 0, 16)
    if not is_valid_handle(candidate) then
        return nil
    end
    local player = get_player_ped()
    if player ~= nil and candidate == player then
        return nil
    end
    if exclude ~= nil and exclude[candidate] then
        return nil
    end

    local ok_m, ent_model = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", candidate)
    if ok_m then
        local norm = normalize_hash64(ent_model)
        if norm ~= nil and norm == target_hash64 then
            return candidate
        end
    end
    return nil
end

local function queue_ped_create(
    hash64: string,
    x: number,
    y: number,
    z: number,
    heading_rad: number
): (boolean, string?)
    if NpcDirector.hooks.create_ped ~= nil then
        local ok, accepted = pcall(NpcDirector.hooks.create_ped, hash64, x, y, z, heading_rad)
        if ok and accepted == true then
            return true, nil
        end
        return false, "create_ped hook rejected spawn"
    end
    if not native_ready() then
        return false, "natives unavailable"
    end
    if not has_native("VISE::_CREATE_PED") then
        return false, "VISE::_CREATE_PED unavailable on this build"
    end
    local ok, accepted = pcall(
        vise.native.call,
        "VISE::_CREATE_PED",
        "u64,v3,f32->i32",
        hash64,
        x,
        y,
        z,
        heading_rad
    )
    if ok and accepted == 1 then
        return true, nil
    end
    return false, "VISE::_CREATE_PED did not accept spawn request"
end

-- Spawns a living ped with full model request/wait/release hygiene and ground-Z snap.
-- Note: uses `WAIT()` to poll `VISE::_CREATE_PED` arrival; call from a `vise.on_tick`
-- coroutine, or use `Director:spawn_async()` for non-blocking tick polling.
-- Returns `(ped_handle, nil)` on success, or `(nil, err_reason)` on failure.
function NpcDirector.spawn_ped(opts: SpawnOpts, exclude: { [string]: boolean }?): (string?, string?)
    if type(opts) ~= "table" or type(opts.model) ~= "string" or #opts.model == 0 then
        return nil, "spawn_ped requires opts.model"
    end
    if not (is_finite(opts.x) and is_finite(opts.y) and is_finite(opts.z)) then
        return nil, "spawn_ped requires finite x, y, z coordinates"
    end

    local loaded, hash_or_err = NpcDirector.request_model(opts.model, opts.timeout_ms)
    if not loaded then
        if normalize_hash64(hash_or_err) ~= nil then
            NpcDirector.release_model(hash_or_err)
            return nil, "model did not finish loading: " .. hash_or_err
        end
        return nil, hash_or_err
    end
    local hash64 = hash_or_err

    local spawn_z = opts.z
    if opts.snap_ground ~= false then
        local gz = WorldNav.resolve_ground_z(opts.x, opts.y, opts.z, opts.z)
        spawn_z = gz
    end
    local heading = if is_finite(opts.heading) then opts.heading :: number else 0.0
    local radius = if is_finite(opts.search_radius) and (opts.search_radius :: number) > 0.0
        then opts.search_radius :: number
        else DEFAULT_SEARCH_RADIUS

    local queued, queue_err = queue_ped_create(hash64, opts.x, opts.y, spawn_z, heading)
    if not queued then
        NpcDirector.release_model(hash64)
        return nil, queue_err or "ped spawn failed"
    end

    local ped = find_matching_ped(opts.x, opts.y, spawn_z, radius, hash64, exclude)
    local timeout = if is_finite(opts.timeout_ms)
        then math.max(0.0, opts.timeout_ms :: number)
        else DEFAULT_SPAWN_TIMEOUT_MS
    local waited = 0.0
    if ped == nil and timeout > 0.0 and type(WAIT) == "function" then
        while waited < timeout do
            local ok_w = pcall(WAIT, POLL_STEP_MS)
            if not ok_w then
                break
            end
            waited += POLL_STEP_MS
            ped = find_matching_ped(opts.x, opts.y, spawn_z, radius, hash64, exclude)
            if ped ~= nil then
                break
            end
        end
    end

    -- Always release the streaming model reference once spawn resolves or times out.
    NpcDirector.release_model(hash64)

    if ped == nil then
        return nil, "spawned ped did not arrive before timeout"
    end

    configure_spawned_ped(ped, opts)
    return ped, nil
end

-- ============================================================================
-- 4. Scoped Group & Lifecycle Director (`Director`)
-- ============================================================================

local function delete_ped_native(handle: string): boolean
    if not is_valid_handle(handle) then
        return false
    end
    if NpcDirector.hooks.delete_ped ~= nil then
        local ok, res = pcall(NpcDirector.hooks.delete_ped, handle)
        return ok and res == true
    end
    if not native_ready() then
        return false
    end
    if not entity_exists(handle) then
        return true
    end
    pcall(vise.native.call, "ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", handle, true, true)
    local b = make_handle_buffer(handle)
    local ok = pcall(vise.native.call, "PED::DELETE_PED", "buf->", b)
    if not ok then
        local b2 = make_handle_buffer(handle)
        ok = pcall(vise.native.call, "ENTITY::DELETE_ENTITY", "buf->", b2)
    end
    return ok
end

local function release_ped_native(handle: string): boolean
    if not is_valid_handle(handle) then
        return false
    end
    if NpcDirector.hooks.release_ped ~= nil then
        local ok, res = pcall(NpcDirector.hooks.release_ped, handle)
        return ok and res == true
    end
    if not native_ready() then
        return false
    end
    if not entity_exists(handle) then
        return true
    end
    local b = make_handle_buffer(handle)
    local ok = pcall(vise.native.call, "ENTITY::SET_PED_AS_NO_LONGER_NEEDED", "buf->", b)
    if not ok then
        local b2 = make_handle_buffer(handle)
        ok = pcall(vise.native.call, "ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", b2)
    end
    return ok
end

type TrackedPed = {
    handle: string,
    tag: string?,
}

type PendingSpawn = {
    id: number,
    opts: SpawnOpts,
    hash64: string,
    spawn_z: number,
    heading: number,
    radius: number,
    stage: "request_model" | "wait_ped",
    elapsed_ms: number,
    timeout_ms: number,
    on_ready: ((ped: string?, err: string?) -> ())?,
    before: { [string]: boolean }?,
    next_scan: number?,
}

local Director = {}
Director.__index = Director
NpcDirector.Director = Director

local all_directors: { any } = {}
local unload_registered = false

local function ensure_unload_hook()
    if unload_registered then
        return
    end
    if type(vise) == "table" and type(vise.on_unload) == "function" then
        local ok = pcall(vise.on_unload, function(reason: string)
            if reason == "shutdown" then
                return
            end
            for _, dir in ipairs(all_directors) do
                if dir._auto_cleanup_on_unload then
                    dir:cleanup(dir._default_cleanup_mode)
                end
            end
        end)
        if ok then
            unload_registered = true
        end
    end
end

-- Creates a scoped NPC group director for a mission, encounter, or ambient cluster.
function Director.new(opts: DirectorOpts?): any
    local o = opts or {}
    local self: any = setmetatable({
        _peds = {} :: { [string]: TrackedPed },
        _pending = {} :: { PendingSpawn },
        _next_req_id = 1,
        _cleanups = 0, -- counts cleanup() calls, so tick() sees one made from a callback
        _auto_cleanup_on_unload = o.auto_cleanup_on_unload ~= false,
        _default_cleanup_mode = (o.default_cleanup_mode or "delete") :: "delete" | "release",
        _prune_dead_on_tick = o.prune_dead_on_tick == true,
    }, Director)
    table.insert(all_directors, self)
    if self._auto_cleanup_on_unload then
        ensure_unload_hook()
    end
    return self
end

function Director:_exclude_map(): { [string]: boolean }
    local map: { [string]: boolean } = {}
    for handle in pairs(self._peds) do
        map[handle] = true
    end
    return map
end

-- Tracks an externally spawned ped handle inside this director.
function Director:track(ped: string, tag: string?): boolean
    if not is_valid_handle(ped) then
        return false
    end
    self._peds[ped] = { handle = ped, tag = tag }
    return true
end

function Director:untrack(ped: string): boolean
    if self._peds[ped] == nil then
        return false
    end
    self._peds[ped] = nil
    return true
end

-- Coroutine-based spawn (uses `WAIT()` while streaming/resolving) and auto-tracks the ped.
function Director:spawn(opts: SpawnOpts): (string?, string?)
    local ped, err = NpcDirector.spawn_ped(opts, self:_exclude_map())
    if ped ~= nil then
        self:track(ped, opts.tag)
    end
    return ped, err
end

-- Queues a non-blocking ped spawn resolved incrementally by `director:tick(dt)`.
-- Returns a request ID (> 0), or 0 if options/model hash are invalid.
function Director:spawn_async(opts: SpawnOpts, on_ready: ((ped: string?, err: string?) -> ())?): number
    if type(opts) ~= "table" or type(opts.model) ~= "string" or #opts.model == 0 then
        if on_ready ~= nil then
            pcall(on_ready, nil, "spawn_async requires opts.model")
        end
        return 0
    end
    if not (is_finite(opts.x) and is_finite(opts.y) and is_finite(opts.z)) then
        if on_ready ~= nil then
            pcall(on_ready, nil, "spawn_async requires finite x, y, z")
        end
        return 0
    end
    local hash64 = NpcDirector.resolve_model_hash(opts.model)
    if hash64 == nil then
        if on_ready ~= nil then
            pcall(on_ready, nil, "could not resolve 64-bit model hash")
        end
        return 0
    end

    local spawn_z = opts.z
    if opts.snap_ground ~= false then
        local gz = WorldNav.resolve_ground_z(opts.x, opts.y, opts.z, opts.z)
        spawn_z = gz
    end
    local heading = if is_finite(opts.heading) then opts.heading :: number else 0.0
    local radius = if is_finite(opts.search_radius) and (opts.search_radius :: number) > 0.0
        then opts.search_radius :: number
        else DEFAULT_SEARCH_RADIUS
    local timeout = if is_finite(opts.timeout_ms) and (opts.timeout_ms :: number) > 0.0
        then opts.timeout_ms :: number
        else DEFAULT_SPAWN_TIMEOUT_MS

    -- Kick off model streaming immediately.
    if NpcDirector.hooks.request_model ~= nil then
        pcall(NpcDirector.hooks.request_model, hash64)
    elseif native_ready() then
        pcall(vise.native.call, "STREAMING::REQUEST_MODEL", "u64->", hash64)
    end

    local req_id = self._next_req_id
    self._next_req_id += 1
    local req: PendingSpawn = {
        id = req_id,
        opts = opts,
        hash64 = hash64,
        spawn_z = spawn_z,
        heading = heading,
        radius = radius,
        stage = "request_model",
        elapsed_ms = 0.0,
        timeout_ms = timeout,
        on_ready = on_ready,
    }
    table.insert(self._pending, req)
    return req_id
end

-- Advances pending async spawns and prunes despawned/dead tracked peds. Call inside `vise.on_tick`.
function Director:tick(dt_seconds: number?)
    local d_sec = if is_finite(dt_seconds) and (dt_seconds :: number) > 0.0
        then math.min(dt_seconds :: number, 0.5)
        else (1.0 / 30.0)
    local dt_ms = d_sec * 1000.0

    -- 1. Advance non-blocking spawns. The list is taken out first: an on_ready callback may
    -- queue new spawns (they go in the fresh list) or call cleanup(), which cancels every
    -- spawn still pending, including the ones this loop has not finished.
    if #self._pending > 0 then
        local pending = self._pending :: { PendingSpawn }
        self._pending = {}
        local cleanups = self._cleanups
        local keep: { PendingSpawn } = {}
        for _, req in ipairs(pending) do
            req.elapsed_ms += dt_ms
            if self._cleanups ~= cleanups then
                table.insert(keep, req) -- cancelled below
            elseif req.stage == "request_model" then
                if has_model_loaded_hash(req.hash64) then
                    local candidates = req.opts.async_candidates
                    if candidates then
                        req.before = {}
                        for _, ped in ipairs(candidates(req.opts.x, req.opts.y, req.spawn_z, req.radius)) do
                            req.before[ped] = true
                        end
                    end
                    local queued, qerr = queue_ped_create(
                        req.hash64,
                        req.opts.x,
                        req.opts.y,
                        req.spawn_z,
                        req.heading
                    )
                    if queued then
                        req.stage = "wait_ped"
                        req.elapsed_ms = 0
                        table.insert(keep, req)
                    else
                        NpcDirector.release_model(req.hash64)
                        if req.on_ready ~= nil then
                            pcall(req.on_ready, nil, qerr or "ped create rejected")
                        end
                    end
                elseif req.elapsed_ms >= req.timeout_ms then
                    NpcDirector.release_model(req.hash64)
                    if req.on_ready ~= nil then
                        pcall(req.on_ready, nil, "model streaming timed out")
                    end
                else
                    table.insert(keep, req)
                end
            else
                local ped: string? = nil
                local candidates = req.opts.async_candidates
                if candidates then
                    if req.elapsed_ms >= (req.next_scan or 0) then
                        req.next_scan = req.elapsed_ms + 240
                        local excluded = self:_exclude_map()
                        for _, candidate in ipairs(candidates(req.opts.x, req.opts.y, req.spawn_z, req.radius)) do
                            if not excluded[candidate] and not (req.before and req.before[candidate]) then
                                local ok, model = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", candidate)
                                if ok and normalize_hash64(model) == req.hash64 then
                                    ped = candidate
                                    break
                                end
                            end
                        end
                    end
                else
                    ped = find_matching_ped(
                        req.opts.x, req.opts.y, req.spawn_z, req.radius, req.hash64, self:_exclude_map()
                    )
                end
                if ped ~= nil then
                    NpcDirector.release_model(req.hash64)
                    configure_spawned_ped(ped, req.opts)
                    self:track(ped, req.opts.tag)
                    if req.on_ready ~= nil then
                        pcall(req.on_ready, ped, nil)
                    end
                elseif req.elapsed_ms >= req.timeout_ms then
                    NpcDirector.release_model(req.hash64)
                    if req.on_ready ~= nil then
                        pcall(req.on_ready, nil, "spawned ped did not arrive before timeout")
                    end
                else
                    table.insert(keep, req)
                end
            end
        end
        if self._cleanups ~= cleanups then
            for _, req in ipairs(keep) do
                NpcDirector.release_model(req.hash64)
            end
        else
            for _, req in ipairs(self._pending :: { PendingSpawn }) do
                table.insert(keep, req)
            end
            self._pending = keep
        end
    end

    -- 2. Prune vanished (or optionally dead) tracked peds.
    local stale: { string } = {}
    for handle in pairs(self._peds) do
        if not entity_exists(handle) then
            table.insert(stale, handle)
        elseif self._prune_dead_on_tick and entity_is_dead(handle) then
            table.insert(stale, handle)
        end
    end
    for _, handle in ipairs(stale) do
        self._peds[handle] = nil
    end
end

-- Returns tracked ped handles (optionally filtered by `tag`).
function Director:peds(tag: string?): { string }
    local out: { string } = {}
    for handle, rec in pairs(self._peds :: { [string]: TrackedPed }) do
        if tag == nil or rec.tag == tag then
            table.insert(out, handle)
        end
    end
    return out
end

function Director:count(): number
    local n = 0
    for _ in pairs(self._peds) do
        n += 1
    end
    return n
end

function Director:pending_count(): number
    return #self._pending
end

-- Releases one ped back to the game's ambient population manager.
function Director:release(ped: string): boolean
    self._peds[ped] = nil
    return release_ped_native(ped)
end

-- Deletes one ped cleanly (claiming mission-entity ownership first to avoid ambient delete hazards).
function Director:delete(ped: string): boolean
    self._peds[ped] = nil
    return delete_ped_native(ped)
end

-- Releases all tracked peds back to world control and cancels pending async spawns.
function Director:release_all(): number
    return self:cleanup("release")
end

-- Cleans up all tracked peds ("delete" by default, or "release" to hand back to ambient world)
-- and releases any in-flight model streaming references.
function Director:cleanup(mode: ("delete" | "release")?): number
    local action = mode or self._default_cleanup_mode
    self._cleanups += 1
    local pending = self._pending :: { PendingSpawn }
    self._pending = {}
    for _, req in ipairs(pending) do
        NpcDirector.release_model(req.hash64)
    end

    local handles: { string } = {}
    for handle in pairs(self._peds) do
        table.insert(handles, handle)
    end
    self._peds = {}

    for _, handle in ipairs(handles) do
        if action == "release" then
            release_ped_native(handle)
        else
            delete_ped_native(handle)
        end
    end
    return #handles
end

return NpcDirector

end)()
local input=(function()
--!strict
-- VISE UI kit: input (`scripts/lib/ui_kit_input.luau`)
--
-- Turns the keyboard and the controller into menu actions, with key repeat on
-- held directions, and tells which device was used last so button hints can
-- show the right names. Sources, in order:
--   1. the game's own control actions (any controller the game reads,
--      PlayStation pads included), when this build's natives are known;
--   2. VISE's XInput pad read (vise.input.pad_*);
--   3. the keyboard (vise.input.is_down).
--
-- Actions: up, down, left, right, accept, back, alt, extra, tab_left,
-- tab_right. Input.poll(dt) once per tick; Input.pressed(action) is true on
-- the tick an action is pressed and on each repeat while it is held.

local Input = {}

local KEYS: { [string]: { string } } = {
    up = { "UP" },
    down = { "DOWN" },
    left = { "LEFT" },
    right = { "RIGHT" },
    accept = { "RETURN" },
    back = { "BACK" },
    alt = { "SPACE" },
    extra = { "F" },
    tab_left = { "Q" },
    tab_right = { "E" },
}

local PAD: { [string]: { string } } = {
    up = { "DPAD_UP" },
    down = { "DPAD_DOWN" },
    left = { "DPAD_LEFT" },
    right = { "DPAD_RIGHT" },
    accept = { "A" },
    back = { "B" },
    alt = { "X" },
    extra = { "Y" },
    tab_left = { "LB" },
    tab_right = { "RB" },
}

-- Names for button hints.
local PAD_NAMES = {
    accept = "A", back = "B", alt = "X", extra = "Y", tab_left = "LB", tab_right = "RB",
    up = "D-pad", down = "D-pad", left = "D-pad", right = "D-pad",
}
local KEY_NAMES = {
    accept = "Enter", back = "Backspace", alt = "Space", extra = "F", tab_left = "Q", tab_right = "E",
    up = "Arrows", down = "Arrows", left = "Arrows", right = "Arrows",
}

-- The game's own control reads. Each entry: a function returning true while
-- the action is held (or nil when unknown). Filled in by Input.use_game_controls.
local game_held: { [string]: () -> boolean } = {}
local game_block: (() -> ())? = nil

local REPEAT_FIRST = 0.38
local REPEAT_NEXT = 0.085
local REPEAT_FAST = 0.045
local FAST_AFTER = 1.6
local REPEATS = { up = true, down = true, left = true, right = true }
local ACTIONS = { "up", "down", "left", "right", "accept", "back", "alt", "extra", "tab_left", "tab_right" }

local state = {
    held = {} :: { [string]: number }, -- seconds held
    next_repeat = {} :: { [string]: number },
    pressed = {} :: { [string]: boolean },
    device = "keyboard",
    stick_dir = nil :: string?,
    keyboard_on = true,
    test = nil :: { [string]: boolean }?,
}
Input.state = state

local function call(f: any, ...): any
    local ok, v = pcall(f, ...)
    return if ok then v else nil
end

local function keyboard_held(action: string): boolean
    if not state.keyboard_on or not (vise and vise.input and vise.input.is_down) then
        return false
    end
    for _, k in ipairs(KEYS[action]) do
        if call(vise.input.is_down, k) == true then
            return true
        end
    end
    return false
end

local function pad_held(action: string): boolean
    if not (vise and vise.input and vise.input.pad_is_down) then
        return false
    end
    for _, b in ipairs(PAD[action]) do
        if call(vise.input.pad_is_down, b) == true then
            return true
        end
    end
    if vise.input.pad_axis and (action == "up" or action == "down" or action == "left" or action == "right") then
        local ly = call(vise.input.pad_axis, "LY") or 0
        local lx = call(vise.input.pad_axis, "LX") or 0
        if action == "up" and ly > 0.6 then
            return true
        elseif action == "down" and ly < -0.6 then
            return true
        elseif action == "left" and lx < -0.6 then
            return true
        elseif action == "right" and lx > 0.6 then
            return true
        end
    end
    return false
end

-- Lets the kit read the game's own controls: `held` maps action names to
-- functions that answer whether that control is held this frame, and `block`
-- (optional) stops the game acting on the menu's controls for this frame.
function Input.use_game_controls(held: { [string]: () -> boolean }, block: (() -> ())?)
    game_held = held
    game_block = block
end

-- Call every tick while a menu has focus so the game does not also act on the
-- presses (the character does not walk, the phone does not open).
function Input.block_game()
    if game_block ~= nil then
        pcall(game_block)
    end
end

-- Test hook: a table of held actions replaces every real source.
function Input.set_test(held: { [string]: boolean }?)
    state.test = held
end

-- Keyboard reads can be switched off (a mod that uses the arrows itself).
function Input.keyboard(on: boolean)
    state.keyboard_on = on
end

-- After a key, the keyboard-to-pad mapper's pad press can outlast the key by a
-- tick: pad reads that soon after a key do not switch the hints to the pad.
local KEY_GRACE = 0.3
local since_key = math.huge

function Input.poll(dt: number)
    table.clear(state.pressed)
    since_key += dt
    local key_now = false
    for _, action in ipairs(ACTIONS) do
        local down = false
        local device: string? = nil
        if state.test ~= nil then
            down = state.test[action] == true
            device = if down then state.device else nil
        else
            -- Keyboard first: the keyboard-to-pad mapper also presses the pad
            -- buttons (and so the game's actions) for mapped keys.
            local g = game_held[action]
            if keyboard_held(action) then
                down, device = true, "keyboard"
                key_now = true
            elseif g ~= nil and call(g) == true then
                down, device = true, if since_key < KEY_GRACE then nil else "pad"
            elseif pad_held(action) then
                down, device = true, if since_key < KEY_GRACE then nil else "pad"
            end
        end
        if down then
            if device ~= nil then
                state.device = device
            end
            local t = state.held[action]
            if t == nil then
                state.held[action] = 0
                state.pressed[action] = true
                state.next_repeat[action] = REPEAT_FIRST
            else
                t += dt
                state.held[action] = t
                if REPEATS[action] and t >= state.next_repeat[action] then
                    state.pressed[action] = true
                    state.next_repeat[action] = t + (if t > FAST_AFTER then REPEAT_FAST else REPEAT_NEXT)
                end
            end
        else
            state.held[action] = nil
            state.next_repeat[action] = nil
        end
    end
    if key_now then
        since_key = 0
    end
end

-- Takes what is held now as already pressed (a menu that just opened must not
-- see the press that opened it).
function Input.settle()
    Input.poll(0)
    table.clear(state.pressed)
    -- nor repeat a direction still held from the screen before (the stick that
    -- pointed at a wheel's choice): it acts again once let go
    for action in pairs(state.held) do
        state.next_repeat[action] = math.huge
    end
end

function Input.pressed(action: string): boolean
    return state.pressed[action] == true
end

function Input.held(action: string): boolean
    return state.held[action] ~= nil
end

-- Swallows an action's press for this tick (a parent widget used it).
function Input.consume(action: string)
    state.pressed[action] = nil
end

-- "pad" or "keyboard": the device of the last press.
function Input.device(): string
    return state.device
end

function Input.set_device(d: string)
    state.device = d
end

-- The button name for an action on the last used device.
function Input.name(action: string): string
    if state.device == "pad" then
        return PAD_NAMES[action] or action
    end
    return KEY_NAMES[action] or action
end

-- Change the keys or pad buttons of an action, e.g. Input.bind("accept", { "RETURN", "SPACE" }).
function Input.bind(action: string, keys: { string }?, pad: { string }?, key_name: string?, pad_name: string?)
    if keys ~= nil then
        KEYS[action] = keys
    end
    if pad ~= nil then
        PAD[action] = pad
    end
    if key_name ~= nil then
        KEY_NAMES[action] = key_name
    end
    if pad_name ~= nil then
        PAD_NAMES[action] = pad_name
    end
    if KEYS[action] == nil then
        KEYS[action] = {}
    end
    if PAD[action] == nil then
        PAD[action] = {}
    end
    if table.find(ACTIONS, action) == nil then
        table.insert(ACTIONS, action)
    end
end

-- A key or pad combo that toggles something (opening a menu): true once per press.
local toggles: { [string]: boolean } = {}
function Input.combo(id: string, key: string?, pad: { string }?): boolean
    local down = false
    if key ~= nil and state.keyboard_on and vise and vise.input and vise.input.is_down then
        down = call(vise.input.is_down, key) == true
        if down then
            state.device = "keyboard"
        end
    end
    if not down and pad ~= nil and #pad > 0 then
        local all = true
        for _, b in ipairs(pad) do
            local g = game_held["raw:" .. b]
            local held = (g ~= nil and call(g) == true)
                or (vise and vise.input and vise.input.pad_is_down and call(vise.input.pad_is_down, b) == true)
            if not held then
                all = false
                break
            end
        end
        if all then
            down = true
            state.device = "pad"
        end
    end
    if state.test ~= nil then
        down = state.test["combo:" .. id] == true
    end
    local was = toggles[id] == true
    toggles[id] = down
    return down and not was
end

return Input

end)()
local gameKit=(function()
--!strict
-- VISE UI kit: the game's side (`scripts/lib/ui_kit_game.luau`)
--
-- What the kit needs from the game, for build 1.0.2.1: menu buttons read through
-- the game's own control actions (so any pad the game reads works, PlayStation
-- pads included, not only the XInput pads vise.input sees), gameplay controls
-- switched off while a menu is open, the screen size, and world-to-screen for
-- pinned labels. ui_kit installs it on the first tick with natives; nothing
-- here is needed offline. Every native below was traced before its first call.

local Input = input

local G = {}

-- Each menu action is read from three action families (GAME_MENU_*,
-- SCRIPT_PAD_*, FRONTEND_*): which ones the game keeps mapped outside its own
-- menus differs, and reading one that is unmapped costs nothing.
local READ: { [string]: { number } } = {
    up = { 0x911CB09E, 0x0DC15ADD, 0x6319DB71 },
    down = { 0x4403F97F, 0xB1DA5574, 0x05CA7C52 },
    left = { 0xAD7FCC5B, 0x1AF81D9E, 0xA65EBAB4 },
    right = { 0x65F9EC5B, 0x82A9B758, 0xDEB34313 },
    accept = { 0x43DBF61F, 0x37933367, 0xC7B5340A },
    back = { 0x308588E6, 0x22A3B800, 0x156F7119 },
    alt = { 0xFBD7B3E6, 0xA4DB0458, 0x6DB8C62F },
    extra = { 0xD596CFB0, 0x771D6E13, 0x7C0162C0 },
    tab_left = { 0xCBD5B26E, 0xE624C062, 0xE885EF16 },
    tab_right = { 0x110AD1D2, 0x91E9231C, 0x17BEC168 },
}
local FAMILY = { "game menu", "script pad", "frontend" }
local RAW: { [string]: string } = {
    DPAD_UP = "up", DPAD_DOWN = "down", DPAD_LEFT = "left", DPAD_RIGHT = "right",
    A = "accept", B = "back", X = "alt", Y = "extra", LB = "tab_left", RB = "tab_right",
}

-- Gameplay actions switched off on pad 0 each tick while a menu is open (and
-- until the menu's buttons are let go after it closes). Never one the kit reads.
local BLOCK: { number } = {
    0x4CF871D0, -- phone
    0x0F39B3D4, -- radar mode
    0x972F8D1E, -- character wheel
    0xE8342FF2, -- multiplayer info
    0x580C4473, -- HUD special
    0xF1301666, -- vehicle headlight
    0xAC4BD4F1, -- wheel menu
    0xD9D0E1C0, -- jump
    0x8FFC75D6, -- sprint
    0xCEFD9220, -- enter vehicle
    0x07CE1E61, -- attack
    0xF84FA74F, -- aim
    0xB2F377E8, -- melee
    0xE30CD707, -- reload
    0xDE794E3E, -- cover
    0xDB096B85, -- duck
    0x06052D11, -- dive
    0x7DCA9C75, -- talk
    0xB73BCA77, -- context
    0xF19BE385, -- context secondary
    0x9469BE68, -- draw weapon
    0xCEE12B50, -- special ability
    0xD0842EDF, -- next weapon
    0xF78D7337, -- previous weapon
    0x7F8D09B8, -- next camera
    0x9959A6F0, -- look behind
    0xF8982F00, -- lock-on
    0xF63A17F9, 0x26A18F47, 0x09A92B8B, -- lock-on options
    0xF6BB7378, 0x424BD2D2, -- interact
    0xFEFAB9B4, -- vehicle exit
    0x63A0D258, -- horn
    0x65D24C98, -- handbrake
    0x22E0F7E7, 0x9785CE13, -- radio
    0x889A626F, -- vehicle weapon
    0x4D8FB4C1, 0xFDA83190, -- move
}

local call = vise.native.call
local tick_id = 0
local cache: { [number]: boolean } = {}
local cache_tick = -1
local seen: { [number]: boolean } = {}
local busy_ref: (() -> boolean)? = nil

local function pressed(hash: number, family: number, action: string): boolean
    if cache_tick ~= tick_id then
        table.clear(cache)
        cache_tick = tick_id
    end
    local v = cache[hash]
    if v == nil then
        local ok, r = pcall(call, "PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, hash)
        v = ok and r == true
        cache[hash] = v
        if v and not seen[hash] then
            -- quiet live data: which families fire, in and out of menus
            seen[hash] = true
            vise.log(string.format("ui_kit: game action %s (%s) fires, menu open: %s", action,
                FAMILY[family], tostring(busy_ref ~= nil and busy_ref())))
        end
    end
    return v
end

local function held_fn(action: string): () -> boolean
    local list = READ[action]
    return function()
        for i, h in ipairs(list) do
            if pressed(h, i, action) then
                return true
            end
        end
        return false
    end
end

local function block()
    for _, h in ipairs(BLOCK) do
        pcall(call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, false)
    end
end

-- The game's own pause look over the world (HUD_PauseMenu in the game's
-- TC_mods_APFX.xml: the effect its pause menu plays), on or off. Played and
-- stopped as the game's scripts do, after asking whether it plays (handlers
-- 0x03C0FC80 / 0x03C17370 / 0x03C0D5F0: a locked call into the effect queue,
-- no script-thread lookups). Returns whether the game took the call.
local PAUSE_LOOK = 0xF4089660 -- joaat("HUD_PauseMenu")
local look_on = false
local said_look: { [string]: boolean } = {}
function G.blur(on: boolean): boolean
    local ok, playing = pcall(call, "GRAPHICS::_IS_ANIMPOSTFX_STACKHASH_PLAYING", "u32->b", PAUSE_LOOK)
    if ok and (playing == true) ~= on then
        ok = pcall(call, if on then "GRAPHICS::_PLAY_ANIMPOSTFX_STACKHASH" else "GRAPHICS::_STOP_ANIMPOSTFX_STACKHASH",
            "u32->", PAUSE_LOOK)
    end
    look_on = on and ok
    local key = tostring(on) .. tostring(ok)
    if not said_look[key] then
        said_look[key] = true
        vise.log(string.format("ui_kit: pause look %s: %s (was playing: %s)", if on then "on" else "off",
            if ok then "ok" else "failed", tostring(playing)))
    end
    return ok
end

-- The screen size in pixels.
function G.screen(): (number?, number?)
    local bw, bh = buffer.create(8), buffer.create(8)
    local ok = pcall(call, "GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION", "buf,buf->", bw, bh)
    if not ok then
        return nil, nil
    end
    local w, h = buffer.readi32(bw, 0), buffer.readi32(bh, 0)
    if w < 320 or h < 200 or w > 16384 or h > 16384 then
        return nil, nil
    end
    return w, h
end

-- A world point to 0..1 screen coordinates, or nil off screen.
function G.world_to_screen(x: number, y: number, z: number): (number?, number?)
    local bx, by = buffer.create(8), buffer.create(8)
    local ok, on = pcall(call, "GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", x, y, z, bx, by)
    if not ok or on ~= true then
        return nil, nil
    end
    return buffer.readf32(bx, 0), buffer.readf32(by, 0)
end

function G.entity_pos(handle: any): (number?, number?, number?)
    local ok, x, y, z = pcall(call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", handle, true)
    if not ok or type(x) ~= "number" then
        return nil, nil, nil
    end
    return x, y, z
end

-- Where the player's character stands (for labels' distances).
function G.player_pos(): (number?, number?, number?)
    local ok, ped = pcall(call, "PLAYER::PLAYER_PED_ID", "->h")
    if not ok or ped == nil then
        return nil, nil, nil
    end
    return G.entity_pos(ped)
end

-- Hooks the kit up to the game. `busy` answers whether a menu has the controls.
function G.install(ui: any)
    busy_ref = ui.busy
    local held: { [string]: () -> boolean } = {}
    for action in pairs(READ) do
        held[action] = held_fn(action)
    end
    for button, action in pairs(RAW) do
        held["raw:" .. button] = held[action]
    end
    Input.use_game_controls(held, block)
    ui.hooks.screen = G.screen
    ui.hooks.world_to_screen = G.world_to_screen
    ui.hooks.entity_pos = G.entity_pos
    ui.hooks.player_pos = G.player_pos
    if ui.hooks.blur == nil then -- a script (or test) may bring its own
        ui.hooks.blur = G.blur
        -- the kit that took the controls owns the look now: unloading this one
        -- must not stop it
        ui.hooks.blur_handoff = function()
            look_on = false
        end
    end
    -- no front-end sound ids are known for this build: ui.hooks.sound stays unset
    if vise.on_unload ~= nil then
        pcall(vise.on_unload, function(reason: string)
            if reason ~= "shutdown" and look_on then
                pcall(call, "GRAPHICS::_STOP_ANIMPOSTFX_STACKHASH", "u32->", PAUSE_LOOK)
            end
        end)
    end
end

-- Call once per tick before reading (reads are cached for one tick).
function G.next_tick()
    tick_id += 1
end

return G

end)()
return nav,npc,input,gameKit end
-- Native boundary test. The real VISE director and navigation library use an in-memory world.
local cfg=table.clone(Settings)
cfg.startupSeconds=0 -- Existing scenarios assume immediate free roam. See startup.luau.
cfg.arrivalQuiet=0 -- These fixtures teleport to stage encounters. See encounters54.luau for travel pacing.
cfg.hunts=false -- Original operation campaign regression harness. hunt5 uses release settings.
cfg.firstText=0.2
cfg.wars=false
cfg.encounters=false
local S=Systems(World,cfg)
local w=S.new(645)
local store=w
local otherKeys={}
local loadNumber,loadedSlot,slotReplies=1,"SARC0015",true
local extraSlots={}
local target
local tick,render,unload,logs,key
local time,game,bank,ids,mission=0,20000,1000,2,false
local p=string.rep("a",16)
local site=World.sites[3]
if not w.job then
    w.options={discovered=true}
    S.discover(w,3)
    S.offer(w,site.x,site.y)
    w.options=nil w.seenSites=nil
end
local player={x=site.x+500,y=site.y,z=site.z}
local entities={[p]=player}
local markers,credits,tasked=0,0,0
local routes,pinX,pinY=0,nil,nil
local gpsCalls,selectedIcon,custom,indoors,refuseGPS=0,nil,false,false,false
local clears,refuseClear=0,false
local gps={player=1,line=true,started=0,stopped=0}
local blocks,paused,held,repeated=0,0,nil,false
local controls,exclusive,badPad={},{},nil
local prompts={}
-- Game actions are independent of VISE's controller and keyboard state.
local gameButtons,gameAxes={},{}
local focus,visible,meter=false,true,100
local pausedGame,frontEnd,realTime,screenX=false,false,0,.55
local listeners,result={},nil
local padWatch=false
local function emit(name,q)
    if name=="inperpetuity.pad.watch" then padWatch=q.active return 0 end
    if name=="inperpetuity.slots.query" then
        if slotReplies then listeners["inperpetuity.slots.current"]({generation=loadNumber,slot=loadedSlot}) end
        return 1
    end
    if name=="inperpetuity.bank.ping" then listeners["inperpetuity.bank.ready"]({version=1}) return 0 end
    local ledger=if loadedSlot=="SARC0015" then store else extraSlots[loadedSlot..".campaign"]
    assert(name=="inperpetuity.bank.request" and ledger.transfer.id==q.id and ledger.transfer.amount==q.amount)
    assert(not result and q.id>0)
    local n=math.min(2000000-bank,q.amount)
    result={id=q.id,status=if n==0 then "full" else "paid",amount=n,before=bank,after=bank+n}
    bank+=n
    if n>0 then credits+=1 end
    return 0 -- VISE only counts Luau listeners
end
local labelNames,blips,styles,looks={},{},{},{}
local labelSeq=100
local function findMarker(s)
    for id,blip in pairs(blips) do
        if blip.text and blip.text:find(s,1,true) then return blip,id end
    end
    return nil
end
local function countMarkers()
    local n=0
    for _ in pairs(blips) do n+=1 end
    return n
end
local direct=0
local walkers=0
local function native(name,sig,...)
    local a,b,c,d,e,f,g=...
    local h=entities[a]
    if name=="0x6A8DA5B50C5DE432" or name=="0xACD84A9C13C36472" then
        local button=name=="0x6A8DA5B50C5DE432"
        if sig~=(if button then "i32,u32->b" else "i32,u32->f32")
            or select("#",...)~=2 or a~=0 or type(b)~="number" then
            badPad=name return
        end
        if controls[b] or prompts[b] or exclusive[b] then return if button then false else 0 end
        return if button then gameButtons[b]==true else gameAxes[b] or 0
    end
    if name=="PAD::DISABLE_CONTROL_ACTION" then
        if sig~="i32,u32,b->" or select("#",...)~=3 or (a~=0 and a~=2) or type(b)~="number" or c~=true then
            badPad=name return
        end
        if a==2 then prompts[b]=true else controls[b]=true end
        blocks+=1
        return
    end
    if name=="PAD::SET_INPUT_EXCLUSIVE" then
        if sig~="i32,u32->" or select("#",...)~=2 or a~=0 or type(b)~="number" then
            badPad=name return
        end
        exclusive[b]=true
        return
    end
    if name=="CAMERA::IS_GAMEPLAY_CAM_RENDERING" or name=="PLAYER::IS_PLAYER_CONTROL_ON" then return true end
    if name=="PED::IS_PED_READY_TO_RENDER" then return h~=nil and not h.unready end
    if name=="MISC::SET_GAME_PAUSED" or name=="PLAYER::SET_PLAYER_CONTROL" then paused+=1 end
    if name=="PATH::GET_SAFE_COORD_FOR_PED" then
        buffer.writef32(e,0,a) buffer.writef32(e,4,b) buffer.writef32(e,8,c) return true
    end
    if name=="TASK::TASK_GO_TO_ENTITY" then
        walkers+=1
        h.x,h.y=entities[b].x+1,entities[b].y+1
        return
    end
    if name=="MISC::GET_GAME_TIMER" then return time end
    if name=="MISC::_GET_PAUSE_STATE_FLAGS" then return pausedGame end
    if name=="GRAPHICS::_IS_ANIMPOSTFX_STACKHASH_PLAYING" then return frontEnd end
    if name=="PLAYER::PLAYER_PED_ID" then return p end
    if name=="PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY" then
        if target then buffer.writestring(b,0,target,16) return true end
        return false
    end
    if name=="ENTITY::IS_ENTITY_A_PED" then return h~=nil and not h.object end
    if name=="ENTITY::IS_ENTITY_IN_AIR" then return h.air==true end
    if name=="PED::IS_PED_RAGDOLL" then return h.ragdoll==true end
    if name=="PED::IS_PED_INCAPACITATED" then return h and h.down==true end
    if name=="TASK::IS_PED_GETTING_UP" then return h.rising==true end
    if name=="TASK::IS_PED_IN_WRITHE" then return h.writhe==true end
    if name=="PED::IS_PED_IN_COMBAT" then return h.fighting==true end
    if name=="ENTITY::GET_ENTITY_HEADING" then return 0 end
    if name=="PED::GET_PED_BONE_INDEX" then
        assert(b<=2147483647 and b>=-2147483648)
        return if h and h.pose and h.pose[b] then b%4096 else -1
    end
    if name=="PED::GET_PED_BONE_COORDS" and h and h.pose and h.pose[b] then
        local v=h.pose[b]
        return h.x+v[1],h.y-v[3],h.z+v[2]
    end
    if name=="MISC::_GET_NUMBER_OF_BULLETS_IMPACTED_ENTITY" then return h.impacts or 0 end
    if name=="ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY" then
        if h.emptySource then return string.rep("\0",16) end
        return h.source or h.hurt
    end
    if name=="PED::GET_PED_CAUSE_OF_DEATH" then return h.cause or 0 end
    if name=="WEAPON::GET_CURRENT_PED_WEAPON" then
        assert(sig=="h,buf,i32,b->b" and a==p and c==0 and d==false)
        if not h.equipped then return false end
        buffer.writeu32(b,0,h.equipped)
        return true
    end
    if name=="PED::_IS_PED_INTIMIDATED" then return h and h.intimidated==true end
    if name=="PED::GET_PED_LAST_DAMAGE_BONE" then
        if not h.bone then return false end
        buffer.writeu32(b,0,h.bone)
        return true
    end
    if name=="PED::GET_RELATIONSHIP_BETWEEN_PEDS" then
        if b==p and h then return h.disposition end
        return nil
    end
    if name=="PED::IS_PED_HUMAN" then return not h.animal end
    if name=="PED::IS_PED_MALE" then return not World.womanModel(h.model) end
    if name=="PED::_IS_PED_A_COP" then
        assert(sig=="h->b" and not h.animal)
        h.copChecks=(h.copChecks or 0)+1
        return h.cop==true
    end
    if name=="PED::_GET_IS_PED_SAYING_HELLO_TO_PED" then return h.hello end
    if name=="PED::_GET_IS_PED_INSULTING_PED" then return h.insult end
    if name=="ENTITY::DOES_ENTITY_EXIST" then return h~=nil end
    if name=="ENTITY::IS_ENTITY_DEAD" then return h.dead==true end
    if name=="ENTITY::GET_ENTITY_COORDS" then return h.x,h.y,h.z end
    if name=="CLOCK::_GET_SECONDS_SINCE_BASE_YEAR" then return game end
    if name=="CLOCK::GET_CLOCK_HOURS" then return 16 end
    if name=="VISE::_ADD_CASH" then direct+=1 return -1 end
    if name=="PLAYER::_GET_PLAYER_SPECIAL_ABILITY_METER" then return meter end
    if name=="PLAYER::IS_SPECIAL_ABILITY_ACTIVE" then return focus end
    if name=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return visible and a==p end
    if name=="GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD" then
        if not screenX then return false end
        buffer.writef32(d,0,screenX) buffer.writef32(e,0,.49)
        return true
    end
    if name=="INTERIOR::GET_INTERIOR_AT_COORDS" then return if indoors then 45 else 0 end
    if name=="MAP::DOES_BLIP_EXIST" then return blips[a]~=nil end
    if name=="MAP::IS_WAYPOINT_ACTIVE" then return custom end
    if name=="PLAYER::GET_PLAYER_INDEX" then assert(sig=="->i32") return gps.player end
    if name=="MAP::_GET_WAYPOINT_COORDS" then return gps.wx or -10000,gps.wy or -10000,0 end
    if name=="PATH::GET_GPS_BLIP_ROUTE_FOUND" then return gps.line end
    if name=="PATH::_HAS_ROUTE_IN_GPS_SLOT" then return gps.occupied==true end
    if name=="PATH::_IS_PENDING_ROUTE_IN_GPS_SLOT" then return gps.pending==true end
    if name=="VISE::_START_GPS_ROUTE" then
        gps.started+=1
        assert(sig=="i32,u32,u32,v3,h->i32" and a==2 and not gps.occupied and not gps.pending)
        assert(b==0x0490DEB3 and c==0 and type(select(7,...))=="string")
        gps.x,gps.y,gps.z,gps.entity=d,e,f,select(7,...)
        gps.occupied=true
        return 1
    end
    if name=="PATH::_STOP_ROUTE_IN_GPS_SLOT" then
        gps.stopped+=1
        assert(gps.occupied and a==2 and sig=="i32->")
        gps.occupied=false
        return
    end
    if name=="MAP::SET_WAYPOINT_OFF" then
        assert(sig=="->" and select("#",...)==0)
        if refuseClear then error("Cannot clear route") end
        custom=false selectedIcon=nil clears+=1
        return
    end
    if name=="MAP::_IS_STORED_ROUTE_TO_BLIP" then return a==gps.player and selectedIcon==b end
    if name=="MAP::_PLAYER_ADD_ROUTE_TO_BLIP" then
        if refuseGPS then error("Simulated unavailable native") end
        assert(not custom and sig=="i32,i32->" and a==gps.player and blips[b] and blips[b].text)
        selectedIcon=if gps.unstored then nil else b
        gpsCalls+=1
        return
    end
    if name:find("GPS_ROUTE") or name:find("ROUTE_IN_GPS_SLOT") or name:find("WAYPOINT") or name:find("ADD_ROUTE_TO_COORD") then
        routes+=1
        return 0
    end
    if name=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then buffer.writef32(d,0,site.z) return true end
    if name=="ENTITY::GET_ENTITY_FORWARD_VECTOR" then return 0,1,0 end
    if name=="STREAMING::HAS_MODEL_LOADED" then return true end
    if name=="VISE::_CREATE_PED" then
        ids+=1
        entities[string.format("%016d",ids)]={x=b,y=c,z=d,model=a}
        return 1
    end
    if name=="PED::GET_CLOSEST_PED" then
        local who
        for id,row in pairs(entities) do
            if id~=p and math.sqrt((row.x-a)^2+(row.y-b)^2)<d then who=id break end
        end
        if who then buffer.writestring(g,0,who,16) end
        return who~=nil
    end
    if name=="ENTITY::GET_ENTITY_MODEL" then return h.model end
    if name=="PED::DELETE_PED" then entities[buffer.readstring(a,0,16)]=nil return end
    if name=="ENTITY::SET_PED_AS_NO_LONGER_NEEDED" then
        -- Model immediate engine collection after ownership is handed back.
        entities[buffer.readstring(a,0,16)]=nil
        return
    end
    if name=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return 777 end
    if name=="PED::SET_PED_RELATIONSHIP_GROUP_HASH" then h.team=b return end
    if name=="TASK::TASK_COMBAT_PED" then tasked+=1 return end
    if name=="ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY" then return h.hurt==b end
    if name=="PED::GET_PED_SOURCE_OF_DEATH" then return h.hurt end
    if name=="PLAYER::GET_PLAYER_WANTED_LEVEL" then return 0 end
    if name=="MAP::BLIP_ADD_FOR_COORDS" then
        assert(a~=0x85C4987B,"base waypoint would replace the operation icon")
        markers+=1
        blips[markers]={style=a,x=b,y=c,z=d}
        return markers
    end
    if name=="MAP::_BLIP_SET_TEXT_BY_HASH" then blips[a].text=assert(labelNames[b]) return end
    if name=="MAP::SET_BLIP_COORDS" then blips[a].x=b blips[a].y=c blips[a].z=d return true end
    if name=="MAP::REMOVE_BLIP" then blips[buffer.readi32(a,0)]=nil buffer.writei32(a,0,0) return end
    if name=="MAP::GET_BLIP_COORDS" then
        local row=blips[a]
        if row then return row.x,row.y,row.z end
        return 0,0,0
    end
    if name:find("MAP::BLIP_ADD") then markers+=1 return markers end
    return false
end
local drawn={}
local sw,sh=1280,720
local function bounds(x,y,width,height)
    assert(x>=-1 and y>=-1 and x+width<=sw+1 and y+height<=sh+1,"outside viewport")
end
local function measure(s,id)
    local px=id or 13
    return #s*px*.49,px
end
local fake={
    perf={now_ms=function() return realTime end},
    storage={get=function(k)
        local key=k:match("^SARC0015%.(.+)$")
        if not key then return extraSlots[k] end
        return if key==cfg.saveKey then store else otherKeys[key]
    end,set=function(k,v)
        local key=k:match("^SARC0015%.(.+)$")
        if not key then extraSlots[k]=v
        elseif key==cfg.saveKey then store=v else otherKeys[key]=v end
        return true
    end},
    native={resolve=function() return 1 end,call=native,available=function() return true end},
    ui={on_hud=function(fn)render=fn end,viewport_size=function() return sw,sh end,
        load_font=function(path,size) return size end,
        draw_rect=bounds,draw_line=function(x,y,u,v) bounds(x,y,0,0) bounds(u,v,0,0) end,
        measure_text=measure,draw_text=function(x,y,s,r,g,b,a,id)
            bounds(x,y,measure(s,id))
            table.insert(drawn,s)
        end},
    events={on=function(name,f) listeners[name]=f return 1 end,emit=emit},
    gameui={
        save_get=function() return loadNumber,nil end,
        text_key=function(s) labelSeq+=1 labelNames[labelSeq]=s return labelSeq end,
        text_key_release=function(i) labelNames[i]=nil return true end,
        map={style_add=function(name,v)
            assert(v.parent and v.sprite and v.sprite_color)
            looks[name]=v
            if not styles[name] then styles[name]=v.sprite_color end
            return styles[name]
        end},
        mission_flag=function()return mission end},
    on_tick=function(fn)tick=fn end,on_unload=function(fn)unload=fn end,
    input={just_pressed=function(k)return k==key end,is_down=function(k)return k==held end,
        pad_is_down=function(k)return k==held end,pad_just_pressed=function(k)return k==key end},
    log=function(s) logs=s end}
local nav,npc,input,gameKit=getLibs(fake)
Start(fake,World,cfg,S,Interface,nav,npc,input,gameKit)
local function advance(n,k)
    key=k
    for _=1,n do
        if not repeated then time+=125 end
        if result then local msg=result result=nil listeners["inperpetuity.bank.result"](msg) end
        table.clear(controls)
        table.clear(prompts)
        table.clear(exclusive)
        tick(0.125)
        assert(not badPad,"Unexpected PAD arguments for "..tostring(badPad))
        drawn={}
        render()
        key=nil
        assert(not table.find(drawn,"Perpetuity paused"),tostring(logs))
    end
end
local function sees(label)
    if label:find("Takeover ",1,true)==1 then
        assert(table.concat(drawn," "):gsub("%s+"," "):find(label:gsub("%s+"," "),1,true),label)
        return
    end
    assert(table.find(drawn,label),label.." missing: "..table.concat(drawn," / "))
end
local function checkCredit(amount)
    assert(w.receipt and w.receipt.amount==amount)
    local before=bank
    advance(1,cfg.key)
    local text=table.concat(drawn," ")
    assert(text:find("Last credit",1,true) and text:find("$"..amount,1,true),text)
    advance(1,"Q") sees("Operation icons") sees("Last credit")
    advance(1,"Q") sees("Open News")
    advance(1,"DOWN")
    text=table.concat(drawn," ")
    assert(not text:find("Last credit",1,true) and not text:find("EARNINGS",1,true) and not table.find(drawn,"BuckMe"))
    advance(1,"BACKSPACE")
    assert(bank==before and not table.find(drawn,"Options"))
end
local function checkCapture()
    for _,h in ipairs({0xD9D0E1C0,0x8FFC75D6,0xCEFD9220,0xDD833287,0x72C288E6,0xB73BCA77,0xFEFAB9B4}) do
        assert(controls[h] and prompts[h],string.format("Button leaked on gameplay or frontend %08X",h))
    end
    for _,h in ipairs({0x080B8809,0xAC4BD4F1,0xD0842EDF,0xF78D7337,0x9469BE68}) do
        assert(prompts[h] and controls[h] and exclusive[h],"Selection action not captured")
    end
    -- Both movement axes, arrow keys, camera, driving, context and HUD.
    for _,h in ipairs({0x4D8FB4C1,0xFDA83190,0x8FD015D8,0x7065027D,0xA987235F,0xD2047988,
            0x5B9FD4E2,0x6E1F639B,0x3BD38D43,0x5181713D,0x3B24C470,0x4CF871D0}) do
        assert(controls[h],string.format("Unblocked gameplay action %08X",h))
    end
    for _,h in ipairs({0x43DBF61F,0x308588E6,0xB1DA5574,0x37933367,0x8CFFE0A1,0x91E9231C,0x89EA3FA5,
            0x4403F97F,0xD04E9FE2,0xAD7FCC5B,0x65F9EC5B,0xE624C062,0x22A3B800,0x1F8EEF84,0x5418D8AB,
            0x911CB09E,0xCBD5B26E,0x110AD1D2,0x6319DB71,0x05CA7C52,0xA65EBAB4,0xDEB34313,
            0xC7B5340A,0x156F7119,0xE885EF16,0x17BEC168,0xFBD7B3E6,0x771D6E13,0x8CC9CD42}) do
        assert(not controls[h] and not prompts[h] and not exclusive[h],string.format("Blocked menu input %08X",h))
    end
    assert(paused==0)
end
local function checkRelease()
    checkCapture()
    for _=1,3 do advance(1) checkCapture() end
    held=nil advance(1)
    local count=blocks
    advance(2)
    assert(blocks==count and not next(prompts) and not next(exclusive) and not table.find(drawn,"Options"))
end
local hook
fake.spawn={on_ped=function(f) hook=f return 1 end}
advance(4)
local function civilians(x,y,z)
    for n=0,7 do
        assert(not hook({source="game_hook",x=x+32+n*4,y=y,z=z,model="0xFD8BE3600D59CC8B"}))
    end
end
assert(hook and w.job and w.job.site==(if cfg.hunts then 0 else 3))
assert(not table.find(drawn,"New message from John Dog"),"resume replayed an old offer")
-- Exercise production site setup with a working VISE population census.
local i=7
local op=World.sites[i]
local id=0x7E003FD0
local reads,orders,resets,respect=0,0,0,0
local nearby={}
local prior=fake.native.call
fake.story={}
local foe=string.rep("r",16)
local attacker={x=op.x+4,y=op.y+2,z=op.z,model="0x1234567812345678"}
fake.native.call=function(name,sig,...)
    local a,b,c,d=...
    local row=entities[a]
    if name=="ITEMSETS::CREATE_ITEMSET" then return 1 end
    if name=="ENTITY::_GET_ENTITIES_NEAR_POINT" then
        nearby={}
        for h,e in pairs(entities) do
            if (e.x-a)^2+(e.y-b)^2+(e.z-c)^2<=d*d then table.insert(nearby,h) end
        end
        return #nearby
    end
    if name=="ITEMSETS::GET_ITEMSET_SIZE" then return #nearby end
    if name=="ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET" then return a+1 end
    if name=="MISC::_GET_PED_FROM_INDEXED_ITEM" then return nearby[a] end
    if name=="PED::_IS_REGISTERED_RELATIONSHIP_GROUP" then return false end
    if name=="PED::ADD_RELATIONSHIP_GROUP" then buffer.writeu32(b,0,a) return true end
    if name=="PED::SET_RELATIONSHIP_BETWEEN_GROUPS" then
        assert(b==id and (c==id or c==777) and a==1)
        if c==777 then respect+=1 end
        return
    end
    if name=="PED::GET_RELATIONSHIP_BETWEEN_PEDS" then
        assert(b==p)
        return if row.team==id then 1 else 3
    end
    if name=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return row.team or 777 end
    if name=="PED::GET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH" then return row.base or 777 end
    if name=="PED::SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH" then row.base=b return end
    if name=="PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS" then row.posted=b return end
    if name=="PED::_GET_BLOCKING_OF_NON_TEMPORARY_EVENTS" then return row.posted==true end
    if name=="PED::IS_PED_A_PLAYER" then return a==p end
    if name=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return false end
    if name=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return true end
    if name=="PED::GET_CURRENT_TARGET_FOR_PED" or name=="PED::GET_MELEE_TARGET_FOR_PED" then
        if row and row.team==id then reads+=1 end
        if a==foe then return attacker.target end
    end
    if name=="TASK::TASK_COMBAT_PED" then
        assert(row.team==id and row.posted and b==foe,"crew order escaped its scope")
        orders+=1
    end
    if name=="MISC::_SET_RECOVERY_TIME_OF_COMPOUND" or name=="MISC::_SET_SCHEDULED_RESET_TIME_OF_COMPOUND" then resets+=1 end
    return prior(name,sig,...)
end
assert(S.change(w,i,"Crew",w.bases[i].head.uid,"Takeover"))
game+=86400 advance(6)
player.x,player.y,player.z=op.x+2,op.y,op.z
advance(100)
local n=0
for h,r in pairs(entities) do
    if r.team==id then n+=1 assert(r.posted and r.base==id and h~=p) end
end
assert(respect==1 and n==5,"expected five private staff, got "..n.." / "..tostring(logs))
assert(reads==0 and resets==0 and orders==0)
entities[foe]=attacker
attacker.target=p attacker.fighting=true
advance(15)
assert(orders>0 and reads==0,"defenders must respond without polling themselves: "..orders.." / "..reads)
print("Private guards, passive arrival, dedicated group, no target polling, active defense passed")
entities[foe]=nil advance(30)
-- Re-enter in quiet mode. A raid on an already-loaded quiet home must
-- immediately bring the defense back, even if the option remains on.
player.x=15000 player.y=15000 advance(10)
local before=ids
w.options.sbEmpty=true
player.x,player.y,player.z=op.x+2,op.y,op.z
advance(100)
assert(ids==before,"new guards on a quiet arrival")
local raidOrders=0
local previous=fake.native.call
fake.native.call=function(name,sig,...)
    local a,b=...
    if name=="TASK::TASK_COMBAT_PED" then
        local actor=entities[a]
        if actor.team==id then
            assert(b~=p and entities[b] and entities[b].team~=id and actor.posted,"friendly target in raid")
            raidOrders+=1
        end
        return
    end
    return previous(name,sig,...)
end
local war={site=i,uid=w.bases[i].head.uid,attacker="Kingfishers",ends=w.t+120,defeated=0,lost=0}
w.war=war
advance(140)
assert(ids>before and raidOrders>0 and reads==0,"raid defense: "..raidOrders.." orders / "..reads.." polls / "..(ids-before).." arrivals")
print("Live wave order scope passed")

-- While they have an assigned enemy, a home guard must still drop a new
-- scripted aim at the player. Leave the actual raid combat order in place.
do
    local liveCall=fake.native.call
    local threatened,removals,interrupted={},0,false
    local total=0
    for h,r in pairs(entities) do
        if r.team==id and r.posted then threatened[h]=true total+=1 end
    end
    fake.native.call=function(name,sig,...)
        local a,b=...
        if threatened[a] then
            if name=="PED::_IS_PED_TARGETTING_ENTITY" then return b==p end
            if name=="PED::IS_PED_IN_COMBAT" then return b~=p end
            if name=="PED::_REMOVE_TARGET" and b==p then
                threatened[a]=nil removals+=1 return
            end
        end
        if name=="TASK::CLEAR_PED_TASKS_IMMEDIATELY" and entities[a] and entities[a].team==id then interrupted=true end
        return liveCall(name,sig,...)
    end
    advance(4)
    assert(total>0 and removals==total and not interrupted,"player still targeted during active defense")
    fake.native.call=liveCall
end

-- Slator Towing. Scripted chop-shop guards often exist before the population hook.
w.war=nil
player.x+=400 advance(12)
local garage=World.sites[11]
assert(garage.label=="Slator Towing Inc" and garage.owner=="Independent")
do
    local prior,leader=ids,w.bases[11].head.uid
    w.options.sbEmpty=true
    player.x,player.y,player.z=garage.x,garage.y,garage.z
    advance(70)
    assert(prior==ids and leader==w.bases[11].head.uid and not w.claim,"empty rival visit")
    player.x=15000 player.y=15000 advance(12)
    w.options.sbEmpty=nil
end
assert(S.change(w,11,"Crew",w.bases[11].head.uid,"Takeover"))
game+=86400 advance(6)
local head=w.bases[11].head
local teamName="Da Gang"
w.crewName=teamName World.groups.Crew.label=teamName w.options.names=3 w.options.nameRange=40
local crewSize=#S.crew.list(w)
local members={}
local function resident(n,dx,dy,dz,group,model)
    local h=string.format("%016d",600+n)
    entities[h]={x=garage.x+dx,y=garage.y+dy,z=garage.z+dz,
        team=group,base=group,model=model or "0x24EBDE8C8D81E063",legacy=true}
    return h
end
local guard=0xB85C6736
for k,q in ipairs({{-4.7,-2.9,-1.2},{-17.3,10,-.9},{5.4,-10.6,-1.6},{-24.3,6.5,-1.2}}) do
    members[k]=resident(k,q[1],q[2],q[3],guard,if k==4 then "0x0E84B9588F32D6CF" else nil)
end
local shopper=resident(5,-4.7,-2.9,-1.2,guard,"0xFD8BE3600D59CC8B")
local rival=resident(6,-4.7,-2.9,-1.2,0x35ABD691)
local upstairs=resident(7,-4.7,-2.9,4.2,guard)
local cop=resident(8,-4.7,-2.9,-1.2,guard)
entities[cop].cop=true
local named=resident(9,-4.7,-2.9,-1.2,guard)
local tags,draw={},Interface.draw
Interface.draw=function(ui,v,angle)
    table.clear(tags)
    for _,tag in ipairs(v.tags or {}) do tags[tag.h]=tag end
    draw(ui,v,angle)
end
local delayed,removes,scope=nil,0,fake.native.call
fake.native.call=function(name,sig,...)
    local a,b=...
    local row=entities[a]
    if name=="PLAYER::_GET_DISCOVERABLE_NAME_STRING_FOR_ENTITY" and a==named then return "Existing Person" end
    if name=="VISE::_CREATE_PED" then
        local answer=scope(name,sig,...)
        if not delayed then delayed=string.format("%016d",ids) entities[delayed].created=w.t end
        return answer
    end
    if name=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then
        if a==delayed and w.t-row.created<5.25 then return nil end
        return row.legacy==true
    elseif name=="PED::_IS_PED_TARGETTING_ENTITY" then return row.target==b
    elseif name=="PED::_REMOVE_TARGET" and row.legacy then
        assert(a==members[1] and b==p)
        row.target=nil removes+=1 return
    elseif name=="TASK::TASK_COMBAT_PED" and row.legacy then error("scripted resident was commanded") end
    return scope(name,sig,...)
end
player.x,player.y,player.z=garage.x+2,garage.y,garage.z
advance(20)
local function verifyMembers()
    local seen={}
    for k,h in ipairs(members) do
        local r=entities[h]
        assert(r.team==id and r.base==id and r.posted,"unrecognized Slator post "..k)
        local t=tags[h]
        assert(t and t.owner=="Crew" and t.info==teamName.." / Member" and t.disposition=="Respects you","wrong affiliation "..k)
        assert(not seen[t.uid] and t.uid~=head.uid)
        seen[t.uid]=true
    end
    for _,h in ipairs({shopper,rival,upstairs,cop,named}) do
        assert(entities[h].team~=id and not entities[h].posted and (not tags[h] or tags[h].owner~="Crew"))
    end
end
verifyMembers()
local reset=entities[members[1]]
reset.team=guard reset.base=guard reset.target=p reset.posted=false
advance(8)
verifyMembers()
assert(removes==1)
advance(72)
assert(delayed and entities[delayed].team==id and tags[delayed] and tags[delayed].uid==head.uid,"late foreman lost")
assert(#S.crew.list(w)==crewSize and w.bases[11].head==head)
for _,veteran in ipairs(w.bases[11].vets or {}) do
    for _,h in ipairs(members) do assert(veteran.uid~=tags[h].uid,"resident became a permanent hire") end
end
-- Visit a live staffed shop without a prop provider. Only the actual
-- assigned foreman can host. A visitor cannot spend site funds.
do
    local old,interface=fake.native.call,Interface.draw
    local px,py,pz=player.x,player.y,player.z
    local f=w.families.Crew
    local cash,reason,change=f.funds,f.reason,f.change
    local b=w.bases[11]
    local view
    local cast=entities[delayed]
    local wanted,scenario,coffee,eating,added=false,false,0,0,0
    local useUntil=0
    fake.native.call=function(name,sig,...)
        local actor,item=...
        if name=="PLAYER::GET_PLAYER_WANTED_LEVEL" then return if wanted then 2 else 0 end
        if name=="PED::COUNT_PEDS_IN_COMBAT_WITH_TARGET_WITHIN_RADIUS" then return 0 end
        if actor==p then
            if name=="PED::IS_PED_ON_FOOT" then return true end
            if name=="PED::IS_PED_SHOOTING" or name=="PED::IS_PED_IN_MELEE_COMBAT" then return false end
            if name=="TASK::IS_PED_ACTIVE_IN_SCENARIO" or name=="PED::IS_PED_USING_ANY_SCENARIO" then return scenario and w.t<useUntil end
            if name=="TASK::TASK_START_SCENARIO_IN_PLACE_HASH" then
                assert(item==0x68AA60CB or item==0xA399EA23 or item==0xCFA764BC)
                scenario=item useUntil=w.t+9 return
            end
            if name=="PED::CHANGE_PED_STAMINA" then coffee+=1 return true end
            if name=="PED::GET_PED_MAX_HEALTH" then return 200 end
            if name=="ENTITY::GET_ENTITY_HEALTH" then return 110 end
            if name=="ENTITY::SET_ENTITY_HEALTH" then eating+=1 return end
        end
        if name=="CLOCK::ADD_TO_CLOCK_TIME" then added+=actor return end
        return old(name,sig,...)
    end
    Interface.draw=function(ui,v,a) view=v interface(ui,v,a) end
    player.x,player.y,player.z=cast.x+1,cast.y,cast.z
    local function tap(k) advance(1,k) advance(1) end
    f.funds=10000
    wanted=true advance(6) assert(not view.homeHint)
    wanted=false advance(12)
    assert(view.homeHint and view.homeHint.key=="manager","no manager: "..table.concat(drawn,"|"))
    tap("H")
    local home=view.talk
    assert(home and home.house and home.i==11 and home.uid==b.head.uid)
    assert(home.manager==S.displayName(b.head))
    tap("DOWN") tap("ENTER")
    assert(home.confirm and not b.watchDog and f.funds==10000)
    tap("RIGHT")
    assert(not home.confirm and home.dog==2)
    tap("ENTER") tap("ENTER")
    assert(b.watchDog=="0x93E7B25792C942F7" and b.watchName=="Pepper" and f.funds==8200)
    tap("ENTER") assert(f.funds==8200)
    tap("RIGHT") tap("ENTER") assert(home.confirm and b.watchName=="Pepper" and f.funds==8200)
    tap("LEFT") assert(not home.confirm)
    tap("DOWN") tap("ENTER") assert(home.edit and home.edit.text=="Pepper")
    tap("ENTER") tap("DOWN") tap("DOWN") tap("DOWN") tap("DOWN")
    tap("LEFT") tap("ENTER")
    assert(b.watchName=="PepperQ" and not home.edit)
    tap("UP") tap("UP") assert(home.row==1)
    tap(if home.target==2 then "RIGHT" else "LEFT") tap("ENTER") if home.confirm then tap("ENTER") end assert(b.postCount==home.posts,tostring(b.postCount).." "..tostring(home.posts).." "..tostring(home.msg).." "..tostring(home.target))
    for i=1,4 do tap("DOWN") end
    assert(home.row==5)
    tap("ENTER") assert(not view.talk and scenario==0x68AA60CB)
    advance(32)
    assert(coffee==1 and eating==0 and added==0)
    advance(46)
    tap("H") assert(view.talk)
    for i=1,5 do tap("DOWN") end
    tap("ENTER") assert(scenario==0xA399EA23)
    wanted=true advance(36) assert(eating==0)
    wanted=false advance(48)
    tap("H") assert(view.talk)
    wanted=true advance(2) assert(not view.talk)
    wanted=false advance(6) tap("H") assert(view.talk)
    for i=1,5 do tap("DOWN") end
    tap("ENTER") advance(30)
    assert(eating==1)
    advance(54)
    tap("H") assert(view.talk)
    tap("DOWN") tap("DOWN") tap("DOWN") tap("LEFT")
    tap("ENTER") assert(view.talk and view.talk.confirm=="sleep" and added==0)
    tap("ENTER") assert(not view.talk and scenario==0xCFA764BC)
    advance(66) assert(added==5 and coffee==1 and eating==1)
    advance(12) assert(added==5)
    player.x,player.y,player.z=px,py,pz
    b.watchDog,b.watchName,b.postCount,b.paidPosts=nil,nil,nil,nil
    f.funds,f.reason,f.change=cash,reason,change
    Interface.draw=interface fake.native.call=old
    advance(10)
    print("PASS home shift, guarded payment, dog rename, drink, interruption and safe release")
end
-- A visitor is free to pass the mechanic or look at him. Only a real
-- assault should bring the sentries running. The staff never fight.
do
    local prev=fake.native.call
    local hit,glance=0,true
    fake.native.call=function(name,sig,...)
        local a,b=...
        if a==foe then
            if name=="PED::GET_MELEE_TARGET_FOR_PED" then return nil end
            if name=="PED::_IS_PED_TARGETTING_ENTITY" or name=="PED::IS_PED_IN_COMBAT" then
                return not glance and attacker.target==b
            end
        end
        if name=="TASK::TASK_COMBAT_PED" and entities[a].team==id then
            assert(b==foe and not entities[a].legacy,"resident received an order or friendly was targeted")
            hit+=1
        end
        return prev(name,sig,...)
    end
    entities[foe]=attacker
    attacker.x,attacker.y,attacker.z=garage.x+3,garage.y,garage.z
    attacker.target=members[2] attacker.fighting=false
    advance(18)
    assert(hit==0,"a look at a member is harmless")
    attacker.target=shopper attacker.fighting=true glance=false
    advance(18)
    assert(hit==0,"an unrelated scuffle is not an attack on crew")
    attacker.target=members[2] attacker.animal=true
    advance(18)
    assert(hit==0,"wildlife cannot be a gunfight target")
    attacker.animal=false
    advance(24)
    assert(hit>0,"sentries ignored a confirmed assault on a member at work")
    entities[foe]=nil attacker.target=nil advance(25)
    fake.native.call=prev
    print("PASS working members protected, passing visitors, bystanders, wildlife, no staff orders")
end
-- A confirmed compound dog uses the independent post group too. The
-- animal can protect the site, but its old handler cannot sic it on you.
local dogHandle=resident(10,6.6,-4.5,-2.5,guard,"0x3CD15BC7AE86F886")
local dog=entities[dogHandle]
dog.animal=true dog.warning=.4
do
    local prev=fake.native.call
    local soft,bites=0,0
    local posts,cover,overlap,scan=0,0,0,nil
    fake.native.call=function(name,sig,...)
        local a,b=...
        if name=="PED::GET_CLOSEST_PED" and select(4,...)==45 then
            posts+=1 scan=time
        elseif name=="ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY" and a==p then
            cover+=1
            if scan==time then overlap+=1 end
        end
        if a==dogHandle then
            if name=="PED::GET_CURRENT_TARGET_FOR_PED" then return dog.target
            elseif name=="PED::GET_MELEE_TARGET_FOR_PED" then return dog.melee
            elseif name=="PED::IS_PED_IN_COMBAT" then return dog.target==b
            elseif name=="PLAYER::_GET_SUSPICION_LEVEL_OF_PED" then return dog.warning or 0
            elseif name=="PED::_REMOVE_TARGET" then
                assert(b==p or b==members[1],"dog was diverted from an intruder")
                return
            elseif name=="TASK::CLEAR_PED_TASKS" then
                assert(dog.posted and not dog.target and not dog.melee)
                soft+=1 return
            elseif name=="TASK::CLEAR_PED_TASKS_IMMEDIATELY" then
                assert(dog.melee==p or dog.target==members[1],"wrong canine interruption")
                bites+=1 dog.melee=nil dog.target=nil return
            elseif name=="TASK::TASK_COMBAT_PED" then error("dog given sentry orders") end
        end
        return prev(name,sig,...)
    end
    advance(40)
    -- At an 8 Hz simulation step, the 220 ms post sweep and 250 ms
    -- defense census can otherwise lock to the same frame indefinitely.
    assert(posts>=19 and cover>=19 and overlap<=1,"Slator post and defense scans synchronized or starved")
    print("PASS Slator scans / posts, defense, simultaneous",posts,cover,overlap)
    assert(dog.team==id and dog.base==id and dog.posted,"missed the home kennel")
    assert(soft==1 and bites==0,"warning failed to blend out once")
    dog.warning=nil dog.melee=p
    advance(8)
    assert(not dog.melee and bites==1 and dog.team==id,"compound dog attacked the owner")
    dog.target=members[1]
    advance(8)
    assert(not dog.target and bites==2,"compound dog attacked a member")
    dog.target=foe
    advance(12)
    assert(dog.target==foe and not dog.posted and dog.team==id,"interrupted an animal defending home")
    dog.target=nil advance(12)
    assert(dog.posted and dog.team==id and soft==1 and bites==2,"dog failed to settle after fighting")
    fake.native.call=prev
end
player.x+=310 advance(10)
assert(dog.team==guard and dog.base==guard and not dog.posted,"dog affinity leaked on exit")
print("PASS station dog warning, bite interception, member safety, natural defense and exit")
for _,h in ipairs(members) do
    assert(entities[h].team==guard and entities[h].base==guard and not entities[h].posted,"borrowed staff state leaked")
end
print("PASS Slator Towing, four local members, reset and aim override, late foreman, civilians, rival, police, floor, name, cleanup")

-- Offensive raid on a closed apartment block. The inner 35 metres are
-- sealed. The first legal approach lies outside the old search radius.
local apartment=World.sites[8]
assert(apartment.label=="Parlor Apartments" and apartment.owner=="S4S")
local attack={site=8,uid=w.bases[8].head.uid,attacker="Crew",ends=w.t+120,defeated=0,lost=0}
local allowed,arrivals,assaults=false,0,0
local raidScope=fake.native.call
fake.native.call=function(name,sig,...)
    local a,b,c,d=...
    local function outside(x,y) return (x-apartment.x)^2+(y-apartment.y)^2>35^2 end
    if name=="INTERIOR::GET_INTERIOR_AT_COORDS" then
        return if allowed and outside(a,b) then 0 else 45
    elseif name=="VISE::_CREATE_PED" then
        assert(allowed and outside(b,c),"placed a raider in sealed apartments")
        arrivals+=1
    elseif name=="TASK::TASK_COMBAT_PED" then
        local actor=entities[a]
        if actor.team==id then
            assert(b~=p and entities[b].team~=id and actor.posted,"offensive friendly fire")
            assaults+=1
        end
        return
    end
    return raidScope(name,sig,...)
end
w.war=attack
player.x,player.y,player.z=apartment.x-12,apartment.y,apartment.z
advance(46)
assert(w.war==attack and attack.released==4 and arrivals==0 and not attack.leaderDown)
allowed=true
advance(120)
local live=0
for _,r in pairs(entities) do if r.team==id and r.posted then live+=1 end end
assert(w.war==attack and live==4 and assaults>0 and arrivals==9,
    "Parlor deployment / "..live.." crew / "..assaults.." commands / "..arrivals.." arrivals / "..tostring(logs))
print("PASS Parlor Apartments, blocked entry, four committed attackers, five defenders, exterior arrival, no friendly orders")

-- After takeover the shell is still locked. A successful exterior raid
-- must not be followed by a permanently empty home on the same block.
do
    w.war=nil w.job=nil w.offerAt=1e8 w.warAt=1e8
    player.x=15000 player.y=15000 advance(6)
    for h in pairs(entities) do if h~=p then entities[h]=nil end end
    local b=w.bases[8]
    assert(S.change(w,8,"Crew",b.head.uid,"Takeover") and b.vacantUntil)
    local function visit()
        player.x,player.y,player.z=apartment.x-38,apartment.y,apartment.z
        advance(6)
    end
    local function staffed()
        local count=0
        for h,r in pairs(entities) do
            if h~=p and r.team==id then
                local distance=(r.x-apartment.x)^2+(r.y-apartment.y)^2
                assert(r.base==id and r.posted and distance>35^2 and distance<=52^2,"unsafe apartment arrival")
                count+=1
            end
        end
        assert(count==5,"closed apartment block needs a foreman and four posts, got "..count)
    end
    allowed=false visit()
    assert(b.owner=="Vacant")
    game+=86400 advance(70)
    b=w.bases[8]
    assert(b.owner=="Crew" and not b.vacantUntil and arrivals==9,"staff bypassed locked shell")
    local uid=b.head.uid
    allowed=true advance(120) staffed()
    player.x=15000 player.y=15000 advance(8)
    for h,r in pairs(entities) do assert(h==p or r.team~=id,"staff leaked after exit") end
    visit() advance(120) staffed()
    assert(b.head.uid==uid and arrivals==19,"owner changed or duplicate arrival on return")
    print("PASS Parlor Apartments, handoff while shut, exterior crew, clean return with same foreman")
end

-- The station path requires a working VISE population index. Exercise
-- every active compound through the real handoff, exit and reload paths.
do
    w.war=nil w.job=nil w.offerAt=1e8 w.warAt=1e8
    player.x=15000 player.y=15000 advance(6)
    for h in pairs(entities) do if h~=p then entities[h]=nil end end
    local posts=require("../src/residents")
    local groups={Kingfishers=0x0072A73D,S4S=0x35ABD691,Guardia=0x2B2C5C38,
        M7=0x618CAA60,Polilla=0x6548CAB1,PTT=0x701A77A4,FinalChapter=0x8C74960F,Kolt=0xCC7D7358,Independent=0xB85C6736}
    local h=string.rep("g",16)
    local resident,wrong,aims,checks,seen=nil,false,0,0,0
    fake.native.call=function(name,sig,...)
        local a,b,c,d,_,_,out=...
        local row=entities[a]
        if name=="PED::GET_CLOSEST_PED" and resident and (resident.x-a)^2+(resident.y-b)^2+(resident.z-c)^2<=d^2 then
            buffer.writestring(out,0,h,16) return true
        elseif name=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return a==h
        elseif name=="PED::_IS_PED_TARGETTING_ENTITY" then
            if a==h then checks+=1 end
            return row.target==b
        elseif name=="PED::IS_PED_IN_COMBAT" then return row.target==b
        elseif name=="PED::_REMOVE_TARGET" then
            if b~=p then wrong=true end
            if a==h then aims+=1 end
            row.target=nil return
        elseif name=="PED::GET_PED_CONFIG_FLAG" and b==33 then return row.canAttack==true
        elseif name=="PED::SET_PED_CONFIG_FLAG" and b==33 then row.canAttack=c return
        elseif name=="TASK::TASK_COMBAT_PED" then
            if a==h or row.team==id and (b==p or b==h or entities[b].team==id) then wrong=true end
            return
        end
        return scope(name,sig,...)
    end
    for k,place in ipairs(World.sites) do
        if place.retired then continue end
        local base=w.bases[k]
        if base.owner~="Crew" then
            assert(S.change(w,k,"Crew",base.head.uid,"Takeover"),place.label)
            assert(base.owner=="Vacant" and base.vacantUntil)
        end
    end
    -- Remain on the property across a handoff. A vacant site does not
    -- employ the former owner's guard. He becomes friendly after transfer.
    local first=World.sites[1]
    local original,point=next(posts[1])
    local oldGroup=groups[first.owner]
    player.x,player.y,player.z=first.x,first.y,first.z
    resident={model=original,x=first.x+point[1]/10,y=first.y+point[2]/10,z=first.z+point[3]/10,
        team=oldGroup,base=oldGroup,canAttack=true,target=p}
    entities[h]=resident
    advance(10)
    assert(w.bases[1].owner=="Vacant" and resident.team==oldGroup and not resident.posted)
    game+=86400 advance(14)
    assert(w.bases[1].owner=="Crew" and resident.team==id and resident.posted and not resident.target)
    player.x=15000 player.y=15000 advance(5)
    assert(resident.team==oldGroup and not resident.posted)
    entities[h]=nil resident=nil
    for k,place in ipairs(World.sites) do
        if place.retired then continue end
        local base=w.bases[k]
        assert(base.owner=="Crew" and not base.vacantUntil,place.label)
        local model,offset=next(posts[k])
        local team=groups[place.owner]
        local function arrive()
            player.x,player.y,player.z=place.x,place.y,place.z
            resident={model=model,x=place.x+offset[1]/10,y=place.y+offset[2]/10,z=place.z+offset[3]/10,
                team=team,base=team,canAttack=true,target=p}
            entities[h]=resident
        end
        local function protected(stage)
            assert(resident.team==id and resident.base==id and resident.posted and not resident.canAttack
                and not resident.target and not wrong,place.label.." / "..stage.." / "..tostring(logs))
        end
        local function depart()
            player.x=15000 player.y=15000 advance(5)
            assert(entities[h]==resident and resident.team==team and resident.base==team
                and not resident.posted and resident.canAttack,place.label.." / cleanup")
            entities[h]=nil resident=nil
        end
        arrive() advance(16) protected("arrival")
        local before=checks
        advance(if k==1 then 800 else 32)
        protected("stay")
        assert(checks-before<=(if k==1 then 252 else 11),"excessive targeting queries")
        resident.team=team resident.base=team resident.posted=false resident.target=p resident.canAttack=true
        advance(6) protected("compound reset")
        depart()
        player.x,player.y,player.z=place.x,place.y,place.z
        advance(10)
        arrive() advance(12) protected("late arrival on revisit")
        depart()
        w.war={site=k,uid=base.head.uid,attacker=place.owner,ends=w.t+120,lost=0,defeated=0}
        arrive()
        local rival=string.rep("v",16)
        entities[rival]=table.clone(resident) -- identical uniform, not scripted site staff
        advance(18) protected("original owner raid")
        assert(entities[rival].team==team and not entities[rival].posted,place.label.." / claimed attacking side")
        entities[rival]=nil
        depart() w.war=nil
        seen+=1
    end
    assert(seen==38 and aims>=seen*4 and not wrong)
    print("PASS 38 owned sites under independent staffing, long stay, guard resets, exits, returns and original owner raids")
end
-- The field animal has a separate director. The customer's named animal,
-- even the same breed on the property, is never recruited or dismissed.
do
    local b=w.bases[11]
    local breed="0x3CD15BC7AE86F886"
    b.watchDog=breed b.watchName="Maple" b.postCount=5
    local furniture=0
    local pet,spoken,orders,walks,bad,settled,spawns=nil,0,0,0,false,0,0
    local customer=resident(30,6.6,-4.5,-2.5,guard,breed)
    entities[customer].scripted=true entities[customer].animal=true
    local function ownedCount()
        local n=0
        for h,r in pairs(entities) do if r.team==id and not r.animal then n+=1 end end
        return n
    end
    fake.native.call=function(name,sig,...)
        local a,c=...
        local row=entities[a]
        if name=="STREAMING::IS_MODEL_VALID" and a=="0x95758A55E86A7159" then furniture+=1 end
        if name=="VISE::_CREATE_PED" then
            local answer=scope(name,sig,...)
            local h=string.format("%016d",ids)
            if a:upper()==breed:upper() then
                pet=h entities[h].animal=true spawns+=1
            end
            return answer
        elseif name=="ENTITY::SET_ENTITY_AS_MISSION_ENTITY" and row then row.scripted=true return
        elseif name=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return row and row.scripted==true
        elseif name=="PLAYER::_GET_DISCOVERABLE_NAME_STRING_FOR_ENTITY" and a==customer then return "Buddy"
        elseif name=="TASK::TASK_WANDER_IN_AREA" and a==pet then walks+=1 return
        elseif name=="PED::REGISTER_TARGET" then
            if a~=pet or c==p or not entities[c] or entities[c].team==id or c==customer then bad=true end
            orders+=1 row.target=c return
        elseif name=="PED::_REMOVE_TARGET" and a==pet then
            if c==p then settled+=1 end
            row.target=nil row.melee=nil return
        elseif name=="PED::GET_CURRENT_TARGET_FOR_PED" and a==pet then return row.target
        elseif name=="PED::GET_MELEE_TARGET_FOR_PED" and a==pet then return row.melee
        elseif name=="TASK::TASK_COMBAT_PED" then
            if a==pet or c==p and row.team==id or a==customer then bad=true end
            return
        elseif name=="AUDIO::PLAY_PED_AMBIENT_SPEECH_NATIVE" then
            if row.team~=id or a==pet or a==p or a==customer or sig~="h,buf->b" then bad=true end
            spoken+=1 return true
        elseif name:sub(1,7)=="AUDIO::" or name=="PED::IS_PED_IN_MELEE_COMBAT" or name=="PED::IS_PED_IN_ANY_VEHICLE"
            or name=="PED::IS_PED_SHOOTING" or name=="PED::IS_PED_RESPONDING_TO_THREAT" or name=="PED::IS_PED_FLEEING"
            or name=="PED::IS_PED_RAGDOLL" or name=="PED::_IS_PED_TARGETTING_ENTITY" then return false end
        return scope(name,sig,...)
    end
    -- Empty sites leave the customer's pet, the payroll and the guard roster intact.
    local leader=b.head.uid
    w.options.sbEmpty=true
    player.x,player.y,player.z=garage.x+1,garage.y,garage.z
    advance(132)
    assert(ownedCount()==0 and spawns==0 and entities[customer].team==guard,"quiet visit staffed the garage")
    assert(b.watchDog==breed and b.postCount==5 and b.head.uid==leader,"quiet visit changed assignments")
    assert(furniture>0,"quiet visit skipped home fixtures")
    player.x=15000 player.y=15000 advance(8)
    w.options.sbEmpty=nil
    player.x,player.y,player.z=garage.x+1,garage.y,garage.z
    advance(132)
    assert(pet and entities[pet] and entities[pet].team==id and walks==1 and spawns==1,"paid arrival "..tostring(pet).." / "..walks.." / "..tostring(logs))
    assert(entities[customer].team==guard and ownedCount()==6,"lost a guard slot or borrowed a pet")
    assert(tags[pet] and tags[pet].name=="Maple" and tags[pet].owner=="Crew" and tags[pet].info==teamName.." / Guard dog","missing paid dog label")
    b.watchName="Pepper"
    advance(8)
    assert(tags[pet].name=="Pepper" and spawns==1,"a rename respawned the dog")
    entities[pet].melee=p
    advance(6)
    assert(settled==1 and not bad,"paid dog failed to recognize owner")
    for h,r in pairs(entities) do
        if r.team==id and not r.animal then player.x,player.y,player.z=r.x+3,r.y,r.z break end
    end
    advance(24)
    assert(spoken==1,"missing or repeated voice from the active homecoming hook: "..spoken)
    w.war={site=11,uid=b.head.uid,attacker="Kingfishers",ends=w.t+120,lost=0,defeated=0}
    advance(52)
    assert(w.war.posts==6,"lost custom post target")
    local animal=entities[pet]
    for h,r in pairs(entities) do
        if h~=p and h~=customer and r.team~=id and not r.animal then
            r.x,r.y,r.z=animal.x+8,animal.y,animal.z
        end
    end
    advance(18)
    assert(not bad and orders>=1 and orders<4,"missing or repeated wave response: "..orders)
    w.war=nil
    advance(10)
    assert(walks>=2 and not bad and spoken==1,"pet never stood down")
    player.x=15000 player.y=15000 advance(8)
    assert(not entities[pet] and entities[customer].team==guard,"unload mishandled a pet")
    b.postCount=2
    player.x,player.y,player.z=garage.x+1,garage.y,garage.z
    advance(126)
    assert(ownedCount()==3 and spawns==2 and tags[pet] and tags[pet].name=="Pepper","next visit did not follow saved staffing or dog choice")
    player.x=15000 player.y=15000 advance(8)
    assert(not entities[pet] and entities[customer] and not bad)
    for i,hash in ipairs({"0x93E7B25792C942F7","0x72FA12A8666EFEF6","0x1CFE14F55D98CE23","0x757D29DD008C9A10"}) do
        breed=hash b.watchDog=hash b.watchName="Nix "..i
        player.x,player.y,player.z=garage.x+1,garage.y,garage.z
        advance(126)
        assert(ownedCount()==3 and spawns==i+2 and tags[pet] and tags[pet].name==b.watchName and entities[pet].model:upper()==hash:upper(),"missing breed "..hash)
        if i==4 then
            -- GTA may recycle a stale dog handle for a native mission animal.
            local old=entities[pet]
            entities[pet]={x=old.x,y=old.y,z=old.z,model="0x3CD15BC7AE86F886",animal=true,scripted=true,team=guard,base=guard}
            advance(6)
        end
        player.x=15000 player.y=15000 advance(8)
        assert(entities[customer] and not bad)
        if i==4 then assert(entities[pet] and entities[pet].team==guard,"recycled animal touched")
        else assert(not entities[pet],"owned pet left behind") end
    end
    print("PASS 5 guard dog breeds, natural voice, rename, safety, hostile wave, patrol, borrowed and recycled pet protection, visits, guard count")
end
