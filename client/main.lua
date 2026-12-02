-- vanta-recyclejob client: the warehouse door, the piles, carrying a package and the materials counter.
-- It only shows things and asks: the server says which pile is yours, how long each step takes, what
-- you get and what you're paid.

local props = {}         -- [pile index] = object
local job = { onDuty = false, target = nil, carrying = false }
local carried = nil      -- the box in your hands
local busy = false
local prompt = nil       -- the [E] zone you are standing in (no target)
local promptZones = {}   -- zones with [E] prompts

-- ── Blip ───────────────────────────────────────────────────────────────────

CreateThread(function()
    local loc = Config.OutsideLocation
    local blip = AddBlipForCoord(loc.x, loc.y, loc.z)
    SetBlipSprite(blip, 365)
    SetBlipColour(blip, 2)
    SetBlipScale(blip, 0.8)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Lang:t('text.blip'))
    EndTextCommandSetBlipName(blip)
end)

-- ── Carrying the box ───────────────────────────────────────────────────────

local function holdBox()
    if carried then return end
    local ped = PlayerPedId()
    if Util.LoadAnimDict('anim@heists@box_carry@') then
        TaskPlayAnim(ped, 'anim@heists@box_carry@', 'idle', 5.0, -1, -1, 50, 0, false, false, false)
    end
    local model = Util.LoadModel(Config.PickupBoxModel)
    if not model then return end
    local pos = GetEntityCoords(ped)
    carried = CreateObject(model, pos.x, pos.y, pos.z, true, true, true)
    AttachEntityToEntity(carried, ped, GetPedBoneIndex(ped, 57005), 0.05, 0.1, -0.3, 300.0, 250.0, 20.0, true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(model)
end

local function dropBox()
    if not carried then return end
    ClearPedTasks(PlayerPedId())
    DetachEntity(carried, true, true)
    DeleteObject(carried)
    carried = nil
end

local function outline()
    for k, obj in pairs(props) do
        SetEntityDrawOutline(obj, Config.DrawPackageLocationBlip and job.onDuty and job.target == k or false)
    end
end

-- The server tells us what we're doing
RegisterNetEvent('vanta-recyclejob:client:State', function(data)
    job.onDuty = data.onDuty == true
    job.target = data.target
    job.carrying = data.carrying == true
    if job.carrying then holdBox() else dropBox() end
    outline()
end)

RegisterNetEvent('vanta-recyclejob:client:Teleport', function(to)
    if not job.onDuty then dropBox() end
    DoScreenFadeOut(500)
    while not IsScreenFadedOut() do Wait(10) end
    local ped = PlayerPedId()
    SetEntityCoords(ped, to.x, to.y, to.z, false, false, false, false)
    SetEntityHeading(ped, to.w or 0.0)
    Wait(250)
    DoScreenFadeIn(500)
end)

-- ── Actions ────────────────────────────────────────────────────────────────

local function enter() TriggerServerEvent('vanta-recyclejob:server:Enter') end
local function exit() TriggerServerEvent('vanta-recyclejob:server:Exit') end
local function toggleDuty() TriggerServerEvent('vanta-recyclejob:server:ToggleDuty') end

--- Asks the server to start a timed step, shows the progress bar for the time it chose, then asks it to
--- finish. The server decides whether it worked.
local function timed(kind, label, before, after)
    if busy then return end
    busy = true
    local duration = Core.Functions.TriggerCallback('vanta-recyclejob:server:Start', kind)
    if not duration then
        busy = false
        return Util.Notify(Lang:t('error.cant_now'), 'error')
    end
    if before then before() end
    Util.Progress({
        name = 'recycle_' .. kind,
        label = label,
        duration = duration,
        anim = { dict = 'mp_car_bomb', clip = 'car_bomb_mechanic', flags = 16 },
        disableMovement = true,
        disableCarMovement = true,
    }, function()
        Core.Functions.TriggerCallback('vanta-recyclejob:server:Finish', kind)
        busy = false
        if after then after() end
    end, function()
        TriggerServerEvent('vanta-recyclejob:server:Cancel')
        busy = false
        if after then after() end
    end)
end

local function pickUp()
    timed('pickup', Lang:t('text.picking_up_the_package'))
end

local function handIn()
    -- the box goes on the bench while you unpack it; the server's State puts it back if you stop
    timed('deliver', Lang:t('text.unpacking_the_package'), dropBox, function()
        if job.carrying then holdBox() end
    end)
end

-- ── Materials counter (the page) ───────────────────────────────────────────

local function labels()
    return {
        title = Lang:t('ui.title'),
        subtitle = Lang:t('ui.subtitle'),
        sell = Lang:t('text.sell'),
        all = Lang:t('ui.all'),
        each = Lang:t('ui.each'),
        empty = Lang:t('error.nothing_to_sell'),
        amount = Lang:t('text.amount'),
    }
end

local function openCounter()
    local list = Core.Functions.TriggerCallback('vanta-recyclejob:server:PriceList')
    if not list then return Util.Notify(Lang:t('error.too_far_to_sell'), 'error') end
    if #list == 0 then return Util.Notify(Lang:t('error.nothing_to_sell'), 'error') end
    SetNuiFocus(true, true)
    Util.Ui('open', { items = list, labels = labels() })
end

RegisterNUICallback('sell', function(data, cb)
    if type(data) ~= 'table' then return cb({}) end
    local list = Core.Functions.TriggerCallback('vanta-recyclejob:server:Sell', data.item, data.amount)
    cb({ items = list or nil })
end)

RegisterNUICallback('close', function(_, cb)
    SetNuiFocus(false, false)
    Util.Ui('close', {})
    cb('ok')
end)

-- ── Zones: target, or [E] prompts ──────────────────────────────────────────

local function boxZone(name, loc, length, width, label, icon, action, canInteract, text)
    if Config.UseTarget then
        exports['vanta-target']:AddBoxZone(name, vector3(loc.x, loc.y, loc.z), length, width, {
            name = name, heading = loc.w or 0.0, minZ = loc.z - 1.0, maxZ = loc.z + 2.0,
        }, {
            options = { { icon = icon, label = label, action = function() CreateThread(action) end, canInteract = canInteract } },
            distance = 1.5,
        })
    else
        local zone = Zones.AddBox(loc, length, width, { heading = loc.w or 0.0, minZ = loc.z - 1.0, maxZ = loc.z + 2.0 },
            function(z) z.active = true end, function(z) z.active = false end)
        zone.prompt = { action = action, canInteract = canInteract, text = text }
        promptZones[#promptZones + 1] = zone
    end
end

-- [E] prompt loop for UseTarget = false: shows the prompt of the zone you're in while it applies
local function watchPrompts()
    CreateThread(function()
        while true do
            local current = nil
            for _, zone in ipairs(promptZones) do
                if zone.active and not busy and (not zone.prompt.canInteract or zone.prompt.canInteract()) then
                    current = zone
                    break
                end
            end
            if current ~= (prompt and prompt.zone) then
                if current then
                    prompt = { zone = current }
                    exports['vanta-core']:DrawText(current.prompt.text, 'left')
                else
                    prompt = nil
                    exports['vanta-core']:HideText()
                end
            end
            if prompt then
                if IsControlJustReleased(0, 38) then
                    exports['vanta-core']:HideText()
                    local action = prompt.zone.prompt.action
                    prompt = nil
                    CreateThread(action)
                    Wait(500)
                end
                Wait(0)
            else
                Wait(250)
            end
        end
    end)
end

local function spawnPed(model, loc)
    model = Util.LoadModel(model)
    if not model then return nil end
    local ped = CreatePed(4, model, loc.x, loc.y, loc.z, loc.w, false, false)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetModelAsNoLongerNeeded(model)
    return ped
end

CreateThread(function()
    if Config.UseTarget then while GetResourceState('vanta-target') ~= 'started' do Wait(100) end end

    -- piles of boxes (local objects: everyone sees their own)
    for k, loc in ipairs(Config.PickupLocations) do
        local model = Util.LoadModel(Config.WarehouseObjects[math.random(1, #Config.WarehouseObjects)])
        if model then
            props[k] = CreateObject(model, loc.x, loc.y, loc.z, false, true, true)
            PlaceObjectOnGroundProperly(props[k])
            FreezeEntityPosition(props[k], true)
            SetModelAsNoLongerNeeded(model)
        end
        local mine = function() return job.onDuty and job.target == k and not job.carrying and not busy end
        if Config.UseTarget and props[k] then
            exports['vanta-target']:AddTargetEntity(props[k], {
                options = { { icon = 'fas fa-box', label = Lang:t('text.get_package'), action = function() CreateThread(pickUp) end, canInteract = mine } },
                distance = 1.5,
            })
        elseif not Config.UseTarget then
            boxZone('recycle_pile_' .. k, vector4(loc.x, loc.y, loc.z, loc.w + 20.0), 4.0, 2.0, nil, nil, pickUp, mine, Lang:t('text.point_get_package'))
        end
    end

    boxZone('recycle_enter', Config.OutsideLocation, 4.0, 1.5, Lang:t('text.enter_warehouse'), 'fas fa-door-open', enter, nil, Lang:t('text.point_enter_warehouse'))
    boxZone('recycle_exit', Config.InsideLocation, 4.0, 1.5, Lang:t('text.exit_warehouse'), 'fas fa-door-open', exit, nil, Lang:t('text.point_exit_warehouse'))
    boxZone('recycle_duty', Config.DutyLocation, 2.0, 1.5, Lang:t('text.toggle_duty'), 'fas fa-clipboard', toggleDuty, nil, Lang:t('text.point_toggle_duty'))
    boxZone('recycle_drop', Config.DropLocation, 2.0, 1.5, Lang:t('text.hand_in_package'), 'fas fa-box-open', handIn,
        function() return job.carrying and not busy end, Lang:t('text.point_hand_in_package'))

    if Config.SellMaterials then
        local ped = spawnPed(Config.SellPedModel, Config.SellPed)
        if Config.UseTarget and ped then
            exports['vanta-target']:AddTargetEntity(ped, {
                options = { { icon = 'fas fa-dollar-sign', label = Lang:t('text.sell_materials'), action = function() CreateThread(openCounter) end } },
                distance = 2.0,
            })
        elseif not Config.UseTarget then
            boxZone('recycle_sell', Config.SellPed, 2.0, 1.5, nil, nil, openCounter, nil, Lang:t('text.point_sell_materials'))
        end
    end

    if not Config.UseTarget then watchPrompts() end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, obj in pairs(props) do DeleteObject(obj) end
    dropBox()
    SetNuiFocus(false, false)
end)
