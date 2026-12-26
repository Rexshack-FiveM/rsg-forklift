-- The warehouse on the worker's own screen: free floor, crates and the conveyor belt. Nothing here is networked. Shared as table R.
R = { crates = {}, belt = nil, running = false } -- crates: [number] = { goods, name, ent, home, slot }
local C, B = Config.Room.centre, Config.Room.belt
local spots = {}   -- free places on the floor
local waiting = {} -- crates without a place yet; they come in when others have left
local token = 0    -- goes up when the room is cleared; work that still waits for a model sees it and stops

local BELT_ANIM, BELT_DICT = Config.BeltModel, 'm25_2_prop_m25_2_crates_01'
local SOUNDS, BANK = 'DLC_25-2_Forklift_Job_Sounds', 'DLC_25-2/DLC_25-2_Forklift_Job'
local SLOTS = { -2.75, -0.75, 1.25 } -- places on the belt, in metres along it; from the game's script
local TOP = 0.87                     -- height of the belt

local function wait(request, loaded, name)
    local limit = GetGameTimer() + 6000
    request(name)
    while not loaded(name) and GetGameTimer() < limit do Wait(10) end
    return loaded(name)
end
function R.model(name)
    local hash = joaat(name)
    return IsModelInCdimage(hash) and wait(RequestModel, HasModelLoaded, hash) and hash or nil
end

---------------------------------------------------------------- free floor
local function ray(a, b, flags)
    local _, hit, at = GetShapeTestResult(StartExpensiveSynchronousShapeTestLosProbe(a.x, a.y, a.z, b.x, b.y, b.z, flags, PlayerPedId(), 7))
    return hit and hit ~= 0, at
end

-- Free means: the floor is there on five points of the place, nothing stands on it, and it is not behind a wall seen from the middle of the room.
local function isFree(x, y)
    for _, o in ipairs({ { 0, 0 }, { 0.9, 0.9 }, { -0.9, 0.9 }, { 0.9, -0.9 }, { -0.9, -0.9 } }) do
        local hit, at = ray(vector3(x + o[1], y + o[2], C.z + 2.4), vector3(x + o[1], y + o[2], C.z - 0.6), 1 + 2 + 16)
        if not hit or math.abs(at.z - C.z) > 0.12 then return false end
    end
    return not ray(vector3(C.x, C.y, C.z + 1.0), vector3(x, y, C.z + 1.0), 1 + 16)
end

local function atBelt(x, y) return math.abs(x - B.x) < 5.0 and math.abs(y - B.y) < 6.5 end

local function search()
    spots = {}
    local size, n = Config.Room.size, 0
    for i = -math.floor(size.x / 3.2), math.floor(size.x / 3.2) do
        for j = -math.floor(size.y / 3.2), math.floor(size.y / 3.2) do
            local x, y = C.x + i * 3.2, C.y + j * 3.2
            if (i ~= 0 or j ~= 0) and not atBelt(x, y) and isFree(x, y) then spots[#spots + 1] = vector3(x, y, C.z) end
            n = n + 1
            if n % 15 == 0 then Wait(0) end
        end
    end
end

-- Finds the free floor and takes the place nearest to the middle for the forklift. Looks towards the belt.
function R.findBay()
    search()
    local best, gap
    for i, p in ipairs(spots) do
        local d = #(p - C)
        if not gap or d < gap then best, gap = i, d end
    end
    local at = best and table.remove(spots, best) or vector3(C.x - 3.0, C.y, C.z)
    return at.x, at.y, GetHeadingFromVector_2d(B.x - at.x, B.y - at.y)
end

local function taken(p)
    for _, c in pairs(R.crates) do
        if c.ent and #(GetEntityCoords(c.ent) - p) < 2.2 then return true end
    end
    return IsAnyVehicleNearPoint(p.x, p.y, p.z, 2.6) and true or false
end
local function freeSpot()
    local list = {}
    for _, p in ipairs(spots) do if not taken(p) then list[#list + 1] = p end end
    if #list > 0 then return list[math.random(#list)] end
end

---------------------------------------------------------------- crates
local function settle(c, p)
    -- Turned so that the forks can come from the middle of the room.
    local turn = math.abs(p.y - C.y) >= math.abs(p.x - C.x) and 0.0 or 90.0
    c.home, c.lost = p, nil
    SetEntityCoordsNoOffset(c.ent, p.x, p.y, p.z + 0.6, false, false, false)
    SetEntityRotation(c.ent, 0.0, 0.0, turn + Config.CrateTurn, 2, true)
    SetEntityVelocity(c.ent, 0.0, 0.0, 0.0)
    PlaceObjectOnGroundProperly(c.ent)
    ActivatePhysics(c.ent)
end

local function drop(id)
    local c = R.crates[id]
    R.crates[id] = nil
    if c and c.ent and DoesEntityExist(c.ent) then DeleteEntity(c.ent) end
end

-- Puts crates that wait on the free places.
local function bringIn()
    local mine = token
    while #waiting > 0 do
        local p = freeSpot()
        if not p then return end
        local w = table.remove(waiting, 1)
        local hash = R.model(w.model)
        if mine ~= token then return end
        local ent = hash and CreateObjectNoOffset(hash, p.x, p.y, p.z + 0.6, false, false, true) or 0
        if ent == 0 then print(('[rsg-forklift] model %s did not load'):format(w.model)) return false end
        SetModelAsNoLongerNeeded(hash)
        SetEntityInvincible(ent, true)
        SetDisableFragDamage(ent, true)
        SetEntityDynamic(ent, true)
        R.crates[w.id] = { ent = ent, goods = w.goods, name = w.name }
        settle(R.crates[w.id], p)
    end
end

-- list: { goods, model } for every crate. Returns false when a model is missing in this game build.
function R.fill(list)
    for id in pairs(R.crates) do drop(id) end
    waiting = {}
    for id, c in ipairs(list) do -- one kind after the other, so a full van is always possible when there is little room
        local goods = Config.Goods[c[1]]
        waiting[id] = { id = id, goods = c[1], name = goods.name, model = goods.models[c[2]] }
    end
    return bringIn() ~= false
end

function R.nearest(pos, dist)
    local best, gap
    for id, c in pairs(R.crates) do
        local d = not c.slot and c.ent and #(GetEntityCoords(c.ent) - pos)
        if d and d < (gap or dist) then best, gap = id, d end
    end
    return best and R.crates[best]
end

---------------------------------------------------------------- the belt
function R.build()
    R.clear()
    local mine, hash = token, R.model(Config.BeltModel)
    if not hash or mine ~= token then return false end
    R.belt = CreateObjectNoOffset(hash, B.x, B.y, B.z, false, false, false)
    SetModelAsNoLongerNeeded(hash)
    if R.belt == 0 then R.belt = nil return false end
    SetEntityHeading(R.belt, B.w)
    FreezeEntityPosition(R.belt, true)
    if DoesAnimDictExist(BELT_DICT) and wait(RequestAnimDict, HasAnimDictLoaded, BELT_DICT) and mine == token then
        PlayEntityAnim(R.belt, BELT_ANIM, BELT_DICT, 8.0, true, true, false, 0.0, 0)
        SetEntityAnimSpeed(R.belt, BELT_DICT, BELT_ANIM, 0.0)
    end
    RequestScriptAudioBank(BANK, false)
    return mine == token
end

-- The crates on the belt by place, and how many there are.
function R.loaded()
    local list, n = {}, 0
    for id, c in pairs(R.crates) do if c.slot then list[c.slot] = id n = n + 1 end end
    return list, n
end

local function freeSlot(y)
    local list, best, gap = R.loaded(), nil, nil
    for i = 1, Config.PerVan do
        local d = math.abs(SLOTS[i] - y)
        if not list[i] and (not gap or d < gap) then best, gap = i, d end
    end
    return best
end

-- A crate that touches the belt slides to the nearest free place. Returns true when one did.
function R.snap()
    if not R.belt or R.running then return false end
    for _, c in pairs(R.crates) do
        if not c.slot and c.ent then
            local o = GetOffsetFromEntityGivenWorldCoords(R.belt, GetEntityCoords(c.ent))
            if math.abs(o.x) < 1.5 and o.y > -4.25 and o.y < 2.75 and o.z > 0.4 and o.z < TOP + 0.5
                and (IsEntityTouchingEntity(c.ent, R.belt) or o.z < TOP + 0.12) then
                local slot = freeSlot(o.y)
                if slot then
                    c.slot, c.lost = slot, nil
                    local p = GetOffsetFromEntityInWorldCoords(R.belt, 0.0, SLOTS[slot], TOP)
                    SetEntityCollision(c.ent, false, false) -- or the forks would be stuck under it
                    FreezeEntityPosition(c.ent, true)
                    SetEntityCoordsNoOffset(c.ent, p.x, p.y, p.z, false, false, false)
                    SetEntityRotation(c.ent, 0.0, 0.0, B.w, 2, true)
                    PlaySoundFrontend(-1, 'CHECKPOINT_PERFECT', 'HUD_MINI_GAME_SOUNDSET', true)
                    return true
                end
            end
        end
    end
    return false
end

-- Runs the belt until every crate on it is in the van.
function R.run()
    local mine, list = token, R.loaded()
    local sound, start = GetSoundId(), GetGameTimer()
    R.running = true
    SetEntityAnimSpeed(R.belt, BELT_DICT, BELT_ANIM, 1.0)
    PlaySoundFromEntity(sound, 'Conveyor_Running_Loop', R.belt, SOUNDS, false, 0)
    while mine == token and next(list) do
        local moved = (GetGameTimer() - start) / 1000 * 2.0
        for slot, id in pairs(list) do
            local c, y = R.crates[id], SLOTS[slot] + moved
            if not c or y > 5.0 then
                drop(id)
                list[slot] = nil
            else
                local p = GetOffsetFromEntityInWorldCoords(R.belt, 0.0, y, TOP)
                SetEntityCoordsNoOffset(c.ent, p.x, p.y, p.z, false, false, false)
            end
        end
        Wait(0)
    end
    StopSound(sound)
    ReleaseSoundId(sound)
    if mine ~= token then return end
    SetEntityAnimSpeed(R.belt, BELT_DICT, BELT_ANIM, 0.0)
    R.running = false
    bringIn()
end

---------------------------------------------------------------- crates in trouble
-- A crate that lies on its side, fell off something or left the room goes back after ten seconds. all: every loose crate goes back now.
function R.rescue(all)
    local now = GetGameTimer()
    for _, c in pairs(R.crates) do
        if c.ent and not c.slot then
            local p = GetEntityCoords(c.ent)
            local gone = p.z < C.z - 1.0 or #(p - C) > 40.0
            local wrong = gone or not IsEntityUpright(c.ent, 35.0) or (p.z > C.z + 1.6 and not IsAnyVehicleNearPoint(p.x, p.y, p.z, 4.0))
            c.lost = wrong and (c.lost or now) or nil
            if all or gone or c.lost and now - c.lost > 10000 then
                local home, own = c.home, c.ent
                c.ent = nil -- it does not stand in its own way
                local spot = not taken(home) and home or freeSpot()
                c.ent = own
                if spot then settle(c, spot) end
            end
        end
    end
end

function R.clear()
    token = token + 1
    for id in pairs(R.crates) do drop(id) end
    if R.belt and DoesEntityExist(R.belt) then DeleteEntity(R.belt) end
    R.crates, R.belt, R.running, waiting = {}, nil, false, {}
    RemoveAnimDict(BELT_DICT)
    ReleaseNamedScriptAudioBank(BANK)
end
