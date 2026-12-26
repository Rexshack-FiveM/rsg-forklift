-- The forklift job. The server owns the shift: which crates are left, what a van pays and who is in which copy of the warehouse.
-- The crates and the belt exist only on the worker's own screen; the client says which crates went over the belt.
local core = exports['rsg-core']
local shifts = {}              -- [src] = the shift
local busy, startedAt = {}, {} -- cleared on logout: Enhanced reuses server IDs

local function fail(err) return { ok = false, err = err } end
local function notify(src, key, kind, icon, ...) core:Notify(src, { description = L(key, ...), type = kind, icon = icon or 'briefcase' }) end

local function posOf(src)
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then return GetEntityCoords(ped) end
end
local function near(src, at, dist)
    local pos = posOf(src)
    return pos ~= nil and #(pos - at) <= dist
end
local function atDoor(src) return GetPlayerRoutingBucket(src) == 0 and near(src, Config.Door.xyz, Config.CounterDistance + 3.0) end

-- Cuffed or in jail (rsg-police).
local function held(src)
    if GetResourceState('rsg-police') ~= 'started' then return false end
    local ok, yes = pcall(function() return exports['rsg-police']:IsCuffed(src) or exports['rsg-police']:IsJailed(src) end)
    return ok and yes == true
end

local function working(src)
    local job = core:GetJob(src)
    return type(job) == 'table' and job.name == Config.Job
end

local function grace(src) if GetResourceState('rsg-anticheat') == 'started' then exports['rsg-anticheat']:Grace(src, 15) end end
local function bucketOf(src) return Config.Bucket + src end

-- Honest work: reputation through rsg-reputation when it runs. In its own thread, so the job never waits for it.
local function addReputation(src, points)
    Employment.Work(src, Config.Job, points) -- counts for the weekly job report of rsg-jobcentre
    local track = Config.Reputation and Config.Reputation.track
    if not track or (points or 0) <= 0 or GetResourceState('rsg-reputation') ~= 'started' then return end
    CreateThread(function()
        local ok, err = pcall(function() exports['rsg-reputation']:Add(src, track, points, 'job_forklift') end)
        if not ok then print(('^1[rsg-forklift] reputation failed: %s^0'):format(err)) end
    end)
end

---------------------------------------------------------------- the forklift
local function remove(ent) if ent and DoesEntityExist(ent) then DeleteEntity(ent) end end

local function setFuel(veh)
    if not veh or not DoesEntityExist(veh) then return end
    Entity(veh).state:set('fuel', Config.Forklift.fuel + 0.0, true)
end

-- Makes the forklift at the free place the worker's game found. Returns true when it is there.
local function makeForklift(src, s, at)
    local veh = CreateVehicleServerSetter(joaat(Config.Forklift.model), 'automobile', at.x, at.y, at.z + 0.3, at.w)
    if veh and veh ~= 0 then SetEntityRoutingBucket(veh, bucketOf(src)) end
    local tries = 0
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and tries < 40 do Wait(50) tries = tries + 1 end
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false end
    if shifts[src] ~= s then remove(veh) return false end -- the shift ended meanwhile
    SetEntityRoutingBucket(veh, bucketOf(src))
    SetVehicleNumberPlateText(veh, Config.Forklift.plate)
    SetVehicleDoorsLocked(veh, 1)
    setFuel(veh)
    s.veh, s.net, s.bay, s.driven = veh, NetworkGetNetworkIdFromEntity(veh), at, false
    return true
end

---------------------------------------------------------------- shifts
local function newSet(s)
    s.set, s.van, s.same, s.used, s.crates = s.set + 1, 0, 0, {}, {}
    for g, goods in ipairs(Config.Goods) do
        for i = 1, Config.PerVan do s.crates[#s.crates + 1] = { g, (i - 1) % #goods.models + 1 } end
    end
end

local function view(s)
    return { set = s.set, van = s.van, vans = #Config.Goods, crates = s.crates, forklift = s.net, done = s.done, total = s.total }
end

local function restore(src)
    if GetPlayerName(src) and GetPlayerRoutingBucket(src) == bucketOf(src) then SetPlayerRoutingBucket(src, 0) end
end

-- how: nil brings the player outside; 'stay' only tidies up, for a player who is somewhere else already or gone.
local function endShift(src, reason, how)
    local s = shifts[src]
    if not s then return false end
    shifts[src] = nil
    if how == 'stay' then
        TriggerClientEvent('rsg-forklift:client:ended', src, false)
    else
        grace(src)
        TriggerClientEvent('rsg-forklift:client:ended', src, true)
        notify(src, reason, reason == 'shift_ended' and 'success' or 'warn')
        if s.done > 0 then notify(src, 'shift_summary', 'info', 'money', s.done, s.total) end
    end
    remove(s.veh)
    restore(src)
    if Config.LogShift then
        core:Log('forklift', 'shift', { src = src, title = 'Forklift shift ended', level = 'info', fields = {
            { name = 'Vans', value = tostring(s.done) }, { name = 'Earned', value = '$' .. s.total },
            { name = 'Minutes', value = tostring((os.time() - s.started) // 60) }, { name = 'End', value = reason } } })
    end
    return true
end

Callback.register('hire', function(src)
    if not core:GetPlayerData(src) then return fail('err_generic') end
    if not Config.OpenHiring then return fail('err_closed') end
    if core:IsDead(src) or not atDoor(src) then return fail('err_counter') end
    if core:HasJob(src, Config.Job) then return fail('err_switch') end
    if Employment.Apply(src, Config.Job) then return { ok = true } end -- rsg-jobcentre decides who gets the job
    if core:JobLimitReached(src, Config.Job) then return fail('err_limit') end
    if not core:SetJob(src, Config.Job, Config.Grade) then return fail('err_generic') end
    if Config.LogHire then core:Log('forklift', 'hire', { src = src, title = 'Hired as a forklift driver', level = 'info' }) end
    notify(src, 'hired', 'success')
    return { ok = true }
end)

Callback.register('start', function(src)
    if shifts[src] then return fail('err_on_shift') end
    if not core:GetPlayerData(src) or core:IsDead(src) then return fail('err_generic') end
    if not working(src) then return fail(core:HasJob(src, Config.Job) and 'err_switch' or 'err_job') end
    if not atDoor(src) or GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return fail('err_counter') end
    if held(src) then return fail('err_cuffed') end -- the way in would take them away from the police
    local now = os.time()
    if startedAt[src] and now - startedAt[src] < Config.StartCooldown then return fail('err_shift_cooldown') end
    startedAt[src] = now
    core:Save(src) -- the place to come back to after a disconnect is this side of the door
    local s = { started = now, seen = now, last = now, set = 0, done = 0, total = 0 }
    newSet(s)
    shifts[src] = s
    grace(src)
    SetRoutingBucketPopulationEnabled(bucketOf(src), false)
    SetPlayerRoutingBucket(src, bucketOf(src))
    TriggerClientEvent('rsg-forklift:client:enter', src, view(s))
    return { ok = true }
end)

-- The room has loaded on the worker's screen: x, y and heading of a free place for the forklift.
Callback.register('ready', function(src, x, y, heading)
    local s = shifts[src]
    if not s or s.veh or busy[src] or type(x) ~= 'number' or type(y) ~= 'number' or type(heading) ~= 'number' then return fail('err_generic') end
    local c, size = Config.Room.centre, Config.Room.size
    -- "not <=" also refuses NaN
    if not (math.abs(x - c.x) <= size.x and math.abs(y - c.y) <= size.y and math.abs(heading) <= 360.0) then return fail('err_generic') end
    busy[src] = true
    local ok, made = pcall(makeForklift, src, s, vector4(x + 0.0, y + 0.0, c.z, heading + 0.0))
    busy[src] = nil
    if not ok then print(('^1[rsg-forklift] forklift failed: %s^0'):format(made)) end
    if not ok or not made then
        endShift(src, 'err_generic')
        return { ok = true } -- the message was sent already
    end
    s.last = os.time()
    return { ok = true, shift = view(s) }
end)

Callback.register('stop', function(src)
    if not endShift(src, 'shift_ended') then return fail('err_no_shift') end
    return { ok = true }
end)

---------------------------------------------------------------- a van
-- ids: the numbers of the crates on the belt.
Callback.register('send', function(src, set, ids)
    local s, now = shifts[src], os.time()
    if not s or not s.veh or set ~= s.set or type(ids) ~= 'table' or #ids ~= Config.PerVan then return fail('err_generic') end
    if core:IsDead(src) or not working(src) or GetPlayerRoutingBucket(src) ~= bucketOf(src) then return fail('err_generic') end
    if not near(src, Config.Room.belt.xyz, Config.BeltDistance + 4.0) then return fail('err_belt') end
    local seen, kind, same = {}, nil, true
    for i = 1, Config.PerVan do
        local id = ids[i]
        local crate = math.type(id) == 'integer' and s.crates[id]
        if not crate or s.used[id] or seen[id] then return fail('err_generic') end
        seen[id] = true
        if kind and kind ~= crate[1] then same = false end
        kind = kind or crate[1]
    end
    if now - s.last < Config.MinSeconds then
        if GetResourceState('rsg-anticheat') == 'started' then
            exports['rsg-anticheat']:Flag(src, 'forklift_van', ('%d crates in %ds'):format(Config.PerVan, now - s.last), 4)
        end
        return fail('err_fast')
    end
    for id in pairs(seen) do s.used[id] = true end
    s.last, s.van, s.done = now, s.van + 1, s.done + 1
    if same then s.same = s.same + 1 end
    local full = s.van >= #Config.Goods
    local sum = math.floor(Economy.Price('fare', Config.Pay.van + (same and Config.Pay.same or 0) + (full and Config.Pay.bonus or 0)))
    if sum > 0 then
        if core:AddMoney(src, Config.PayTo, sum, 'job:forklift') then
            s.total = s.total + sum
            notify(src, full and 'paid_set' or same and 'paid_same' or 'paid', 'success', 'money', sum)
        else
            notify(src, 'err_generic', 'error')
        end
    end
    if full then
        local rep = Config.Reputation
        addReputation(src, (rep and rep.set or 3) + (s.same == #Config.Goods and (rep and rep.allSame or 1) or 0))
        if Config.LogRuns then
            core:Log('forklift', 'set', { src = src, title = 'Set of vans loaded', level = 'success', fields = {
                { name = 'Vans with one kind of goods', value = ('%d/%d'):format(s.same, #Config.Goods) }, { name = 'Earned this shift', value = '$' .. s.total } } })
        end
        newSet(s)
        setFuel(s.veh)
    end
    return { ok = true, shift = view(s) }
end)

---------------------------------------------------------------- once a second
local function tick(src, s, now)
    if GetPlayerRoutingBucket(src) ~= bucketOf(src) then return endShift(src, 'moved', 'stay') end
    if not working(src) then return endShift(src, 'end_job') end
    if core:IsDead(src) then return endShift(src, 'end_dead') end -- outside, where a medic can get to them
    -- Moved by staff or another script. Not in the first seconds: the server sees the player at the door until their game has moved them.
    if now - s.started > 20 and not near(src, Config.Room.centre, 60.0) then return endShift(src, 'moved', 'stay') end
    if now - s.last > Config.IdleSeconds then return endShift(src, 'end_idle') end
    if s.veh and not busy[src] then
        if DoesEntityExist(s.veh) and GetPedInVehicleSeat(s.veh, -1) ~= 0 then s.driven = true end
        -- Engine health is only trusted once somebody's game has reported it, so not before the first ride.
        if not DoesEntityExist(s.veh) or s.driven and GetVehicleEngineHealth(s.veh) <= 0 then
            busy[src] = true
            remove(s.veh)
            CreateThread(function()
                local ok, made = pcall(makeForklift, src, s, s.bay)
                busy[src] = nil
                if shifts[src] ~= s then return end
                if not ok or not made then return endShift(src, 'end_forklift') end
                notify(src, 'new_forklift', 'info')
                TriggerClientEvent('rsg-forklift:client:forklift', src, s.net)
            end)
        end
    end
end

CreateThread(function()
    while true do
        Wait(1000)
        local now, list = os.time(), {}
        for src in pairs(shifts) do list[#list + 1] = src end -- a shift can end inside tick
        for _, src in ipairs(list) do
            if shifts[src] then
                local ok, err = pcall(tick, src, shifts[src], now)
                if not ok then print(('^1[rsg-forklift] %s^0'):format(err)) end
            end
        end
    end
end)

AddEventHandler('rsg-core:server:respawned', function(src) endShift(src, 'moved', 'stay') end)
AddEventHandler('rsg-core:server:jobChanged', function(src, job)
    if shifts[src] and (not job or job.name ~= Config.Job) then endShift(src, 'end_job') end
end)

local function gone(src)
    endShift(src, 'logout', 'stay')
    busy[src], startedAt[src] = nil, nil
end
AddEventHandler('rsg-core:server:playerUnloaded', gone)
AddEventHandler('playerDropped', function() gone(source) end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src, s in pairs(shifts) do -- the client puts itself outside when its half stops
        remove(s.veh)
        grace(src)
        restore(src)
    end
end)

exports('IsOnShift', function(src) return shifts[tonumber(src)] ~= nil end)
exports('GetWorkers', function()
    local out = {}
    for src in pairs(shifts) do out[#out + 1] = src end
    return out
end)
