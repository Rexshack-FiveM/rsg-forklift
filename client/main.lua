-- The forklift job: the door, going in and out, the forklift and the belt. The crates are in client/room.lua. The server decides what counts.
local player = GetResourceState('rsg-core') == 'started' and exports['rsg-core']:GetPlayerData() or nil
local state              -- the shift as the server sees it, or nil
local inside = false     -- the room is built
local moving, sending = false, false
local zones, panelOn = {}, false
local cam                -- the camera on the forks

AddEventHandler('rsg-core:client:dataChanged', function(data) player = data end)

local function notify(key, kind) exports['rsg-core']:Notify({ description = L(key), type = kind, icon = 'briefcase' }) end

local function help(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, true, -1)
end

local function hired() return player ~= nil and type(player.jobs) == 'table' and player.jobs[Config.Job] ~= nil end
local function working() return player ~= nil and player.job ~= nil and player.job.name == Config.Job end

local function call(name, ...)
    local res = Callback.await(name, ...)
    if not res or not res.ok then notify(res and res.err or 'err_generic', 'error') return end
    return res
end

local function forklift()
    if state and state.forklift and NetworkDoesNetworkIdExist(state.forklift) then
        local veh = NetworkGetEntityFromNetworkId(state.forklift)
        if veh ~= 0 and DoesEntityExist(veh) then return veh end
    end
end
local function driving(veh) return veh ~= nil and GetPedInVehicleSeat(veh, -1) == PlayerPedId() end

---------------------------------------------------------------- panel
local function panel()
    if not state or not inside or IsPauseMenuActive() then
        if panelOn then SendNUIMessage({ action = 'hide' }) panelOn = false end
        return
    end
    panelOn = true
    local list, n = R.loaded()
    local belt, first, same = {}, nil, true
    for i = 1, Config.PerVan do
        local c = R.crates[list[i]]
        belt[i] = c and L('goods_' .. c.name) or ''
        if c and first and first ~= c.goods then same = false end
        first = first or c and c.goods
    end
    local near = R.nearest(GetEntityCoords(PlayerPedId()), 4.0)
    local status = R.running and 'stage_running' or n >= Config.PerVan and 'stage_send' or 'stage_load'
    SendNUIMessage({ action = 'panel', position = Config.PanelPosition, van = math.min(state.van + 1, state.vans), vans = state.vans, belt = belt,
        mix = n > 1 and (same and 'same' or 'mixed') or '', near = near and L('goods_' .. near.name) or '', done = state.done, total = state.total,
        text = { title = L('panel_title'), status = L(status), van = L('panel_van'), empty = L('panel_empty'), same = L('panel_same'), mixed = L('panel_mixed'),
            near = L('panel_near'), done = L('panel_done'), total = L('panel_total') } })
end

---------------------------------------------------------------- in and out
local function fade(out)
    if out then DoScreenFadeOut(400) else DoScreenFadeIn(600) end
    local limit = GetGameTimer() + 1500
    while not (out and IsScreenFadedOut() or not out and IsScreenFadedIn()) and GetGameTimer() < limit do Wait(0) end
end

-- Moves the player and waits until the floor is there, so nobody falls through the map.
local function put(x, y, z, heading, interior)
    local ped = PlayerPedId()
    if not IsEntityDead(ped) then ClearPedTasksImmediately(ped) end
    FreezeEntityPosition(ped, true)
    RequestCollisionAtCoord(x, y, z)
    SetEntityCoordsNoOffset(ped, x, y, z, false, false, false)
    SetEntityHeading(ped, heading)
    SetGameplayCamRelativeHeading(0.0)
    local limit, ready = GetGameTimer() + 8000, false
    while not ready and GetGameTimer() < limit do
        local id = interior and GetInteriorAtCoords(x, y, z) or 0
        ready = (not interior or id ~= 0 and IsInteriorReady(id)) and HasCollisionLoadedAroundEntity(ped) and true or false
        if not ready then
            RequestCollisionAtCoord(x, y, z)
            Wait(50)
        end
    end
    FreezeEntityPosition(ped, false)
    return ready
end

local function forkCam(on)
    if on and not cam then
        local veh = forklift()
        local bone = veh and GetEntityBoneIndexByName(veh, 'forks') or -1
        if bone == -1 then return end
        cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        AttachCamToVehicleBone(cam, veh, bone, true, 0.0, 0.0, 0.0, 0.0, 0.125, -0.045, true)
        SetCamFov(cam, 60.0)
        RenderScriptCams(true, false, 0, true, false)
    elseif not on and cam then
        RenderScriptCams(false, false, 0, true, false)
        DestroyCam(cam, false)
        cam = nil
    end
end

---------------------------------------------------------------- the belt
local function atBelt() return #(GetEntityCoords(PlayerPedId()) - Config.Room.belt.xyz) <= Config.BeltDistance end
local function full() local _, n = R.loaded() return n >= Config.PerVan end

local function canSend() return state ~= nil and inside and not sending and not R.running and full() and atBelt() end

local function send()
    if not canSend() then return end
    sending = true
    local s, ids = state, {}
    for _, id in pairs((R.loaded())) do ids[#ids + 1] = id end
    local res = call('send', s.set, ids)
    if res and res.shift and state == s then
        state = res.shift
        R.run()
        if state == res.shift and state.set ~= s.set then
            notify('new_set', 'info')
            if not R.fill(state.crates) then notify('err_model', 'error') end
        end
    end
    sending = false
end

local function stop()
    if state and not moving and not sending then call('stop') end
end

local function drawArrows()
    -- Arrows above the crates that go with the first one on the belt.
    local goods
    for _, id in pairs((R.loaded())) do goods = goods or R.crates[id].goods end
    if not goods or full() then return end
    for _, c in pairs(R.crates) do
        if c.goods == goods and not c.slot and c.ent then
            local p = GetEntityCoords(c.ent)
            DrawMarker(2, p.x, p.y, p.z + 1.9, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.4, 0.4, 0.4, 45, 212, 191, 200, true, true, 2, false, nil, nil, false)
        end
    end
end

local function shiftLoop()
    local nextSlow, nextPanel, tipped, hint = 0, 0, 0, GetGameTimer() + 15000
    while inside and state do
        local now, veh = GetGameTimer(), forklift()
        local drives = driving(veh)
        if drives then
            DisableControlAction(0, 80, true) -- the cinematic camera key switches the camera on the forks
            if IsDisabledControlJustPressed(0, 80) then forkCam(not cam) end
        elseif cam then forkCam(false) end
        drawArrows()
        local b = Config.Room.belt
        if not full() then DrawMarker(2, b.x, b.y - 0.75, b.z + 3.0, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.6, 0.6, 0.6, 251, 146, 60, 200, true, true, 2, false, nil, nil, false) end
        if canSend() then
            help(L('help_send'))
            if IsControlJustPressed(0, 38) then CreateThread(send) end
        elseif drives and now < hint then help(L('help_forks'))
        elseif not drives then hint = now + 15000 end
        if now >= nextSlow then
            nextSlow = now + 250
            if R.snap() then panel() end
        end
        if now >= nextPanel then
            nextPanel = now + 1000
            R.rescue(false)
            panel()
            -- A forklift on its side is put back on its wheels.
            if veh and not IsVehicleOnAllWheels(veh) and not IsEntityUpright(veh, 60.0) then
                tipped = tipped + 1
                if tipped > 4 then SetVehicleOnGroundProperly(veh) tipped = 0 end
            else tipped = 0 end
        end
        Wait(0)
    end
end

---------------------------------------------------------------- targets
local function useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end
local function removeZone(name)
    if zones[name] and GetResourceState('rsg-target') == 'started' then exports['rsg-target']:removeZone(zones[name]) end
    zones[name] = nil
end

local function hire() call('hire') end
local function start() if not state and not moving then call('start') end end

local function doorZone()
    if not useTarget() or zones.door then return end
    local dist = Config.CounterDistance
    zones.door = exports['rsg-target']:addSphereZone({ coords = Config.Door.xyz + vector3(0.0, 0.0, 1.0), radius = 1.5, name = 'rsg-forklift:door', options = {
        { name = 'forklift_hire', label = L('target_hire'), icon = 'fa-solid fa-briefcase', distance = dist, canInteract = function() return Config.OpenHiring and not hired() end, onSelect = hire },
        { name = 'forklift_start', label = L('target_start'), icon = 'fa-solid fa-warehouse', distance = dist, canInteract = function() return hired() and not state end, onSelect = start },
    } })
end
local function beltZone()
    if not useTarget() or zones.belt then return end
    local b, dist = Config.Room.belt, Config.BeltDistance
    zones.belt = exports['rsg-target']:addSphereZone({ coords = vector3(b.x, b.y, b.z + 1.0), radius = 2.5, name = 'rsg-forklift:belt', options = {
        { name = 'forklift_send', label = L('target_send'), icon = 'fa-solid fa-play', distance = dist, canInteract = canSend, onSelect = function() CreateThread(send) end },
        { name = 'forklift_reset', label = L('target_reset'), icon = 'fa-solid fa-rotate-left', distance = dist, canInteract = function() return inside and not R.running end, onSelect = function() R.rescue(true) end },
        { name = 'forklift_stop', label = L('target_stop'), icon = 'fa-solid fa-flag-checkered', distance = dist, canInteract = function() return state ~= nil end, onSelect = stop },
    } })
end
AddEventHandler('onClientResourceStart', function(res)
    if res ~= 'rsg-target' then return end
    zones = {}
    doorZone()
    if inside then beltZone() end
end)

---------------------------------------------------------------- server messages
local function tidy()
    inside, state = false, nil
    forkCam(false)
    removeZone('belt')
    R.clear()
    panel()
end

RegisterNetEvent('rsg-forklift:client:enter', function(s)
    state, moving = s, true
    local c = Config.Room.centre
    fade(true)
    if not IsIplActive(Config.Room.ipl) then RequestIpl(Config.Room.ipl) end
    local ready = state == s and put(c.x, c.y, c.z + 1.0, 270.0, true)
    local ok = ready and R.build()
    if ok and state == s then
        local res = Callback.await('ready', R.findBay())
        if state == s and res and res.shift then
            state = res.shift
            s = state
            ok = R.fill(s.crates)
        else
            ok = false
        end
    end
    if state ~= s then moving = false return end -- the shift ended meanwhile; that message moved the player
    if not ok then
        notify('err_model', 'error')
        moving = false
        return call('stop')
    end
    inside, moving = true, false
    beltZone()
    panel()
    notify('shift_started', 'info')
    fade(false)
    shiftLoop()
end)

RegisterNetEvent('rsg-forklift:client:forklift', function(net)
    if state then state.forklift = net end
end)

-- outside: bring the player to the door. Otherwise they are somewhere else already.
RegisterNetEvent('rsg-forklift:client:ended', function(outside)
    local ped, veh, dark = PlayerPedId(), forklift(), moving
    if outside then
        fade(true)
        if veh and IsPedInVehicle(ped, veh, false) and not IsEntityDead(ped) then ClearPedTasksImmediately(ped) end
    end
    tidy()
    if outside then
        moving = true
        local d = Config.Door
        put(d.x, d.y, d.z + 1.0, d.w, false)
        moving = false
    end
    if outside or dark then fade(false) end -- dark: the player was on the way in
end)

---------------------------------------------------------------- engine
-- The forklift is made by the server and the game does not always start its engine by itself, so it is started here.
CreateThread(function()
    local tries = 0
    while true do
        local wait, veh = 700, inside and forklift() or nil
        if driving(veh) then
            wait = 200
            if GetIsVehicleEngineRunning(veh) then tries = 15
            elseif tries < 15 or IsControlPressed(0, 71) then -- 71: accelerate
                tries = tries + 1
                SetVehicleNeedsToBeHotwired(veh, false)
                SetVehicleUndriveable(veh, false)
                SetVehicleEngineOn(veh, true, false, false)
            end
        else tries = 0 end
        Wait(wait)
    end
end)

---------------------------------------------------------------- the door
CreateThread(function()
    local d = Config.Door
    if Config.Blip then
        local b = AddBlipForCoord(d.x, d.y, d.z)
        SetBlipSprite(b, Config.Blip.sprite)
        SetBlipColour(b, Config.Blip.colour)
        SetBlipScale(b, Config.Blip.scale)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(L('blip_door'))
        EndTextCommandSetBlipName(b)
    end
    local tries = 0
    while Config.UseTarget and GetResourceState('rsg-target') ~= 'started' and tries < 100 do Wait(100) tries = tries + 1 end
    doorZone()
    while true do
        local wait, ped = 1000, PlayerPedId()
        if not state and not moving then
            local gap = #(GetEntityCoords(ped) - d.xyz)
            if gap < 20.0 then
                wait = 0
                DrawMarker(1, d.x, d.y, d.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.3, 251, 146, 60, 130, false, false, 2, false, nil, nil, false)
                if not useTarget() and gap < Config.CounterDistance and not IsPedInAnyVehicle(ped, false) then
                    help(L(working() and 'prompt_start' or hired() and 'err_switch' or 'prompt_hire'))
                    if IsControlJustPressed(0, 38) then if hired() then start() else hire() end end
                end
            end
        end
        Wait(wait)
    end
end)

if Config.Command then
    RegisterCommand(Config.Command, function() if state then stop() else start() end end, false)
end

exports('IsOnShift', function() return state ~= nil end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    local was = state ~= nil
    removeZone('door')
    tidy()
    if not was then return end
    local ped, d = PlayerPedId(), Config.Door
    FreezeEntityPosition(ped, false)
    SetEntityCoordsNoOffset(ped, d.x, d.y, d.z + 1.0, false, false, false)
    DoScreenFadeIn(0)
end)
