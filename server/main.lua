-- vanta-recyclejob server. It decides everything that gives items or money: clients only ask. The server
-- picks which pile you fetch a package from, times picking it up and unpacking it, checks you're standing
-- where you should be, rolls the materials, keeps the stock, and buys materials back at its own prices.

Core = exports['vanta-core']:GetCoreObject()

local INV = 'vanta-inventory'
local state = {}   -- [src] = { onDuty, target, carrying, pending = { kind, startedAt, duration } }
local hourly = {}  -- [citizenid] = { ms, ms, ... } deliveries in the last hour
local lastSell = {} -- [src] = ms
local stock = {}   -- materials left in the warehouse (Config.LimitedMaterials)
for item, amount in pairs(Config.Stock or {}) do stock[item] = amount end

local R = {}
Recycle = R -- for the tests

local function now() return GetGameTimer() end

local function S(src)
    state[src] = state[src] or {}
    return state[src]
end

local function notify(src, key, kind, subs)
    Core.Functions.Notify(src, Lang:t(key, subs), kind or 'primary')
end

--- Is the player's ped within `reach` metres of a config location?
local function near(src, coords, reach)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - vector3(coords.x, coords.y, coords.z)) <= reach
end

local function citizenid(src)
    local Player = Core.Functions.GetPlayer(src)
    return Player and Player.PlayerData.citizenid, Player
end

-- ── Inventory ──────────────────────────────────────────────────────────────

local function inv()
    if GetResourceState(INV) ~= 'started' then return nil end
    return exports[INV]
end

local function itemBox(src, item, kind, amount)
    TriggerClientEvent('vanta-inventory:client:ItemBox', src, Core.Shared.Items[item], kind, amount)
end

--- How many of an item the player carries (all slots).
function R.Count(src, item)
    local i = inv()
    if not i or not i:HasItem(src, item, 1) then return 0 end
    return tonumber(i:GetItemCount(src, item)) or 0
end

--- Gives an item. False when the pockets are full (or there's no inventory).
function R.Give(src, item, amount)
    local i = inv()
    if not i or amount < 1 then return false end
    if not i:AddItem(src, item, amount, false, false, 'vanta-recyclejob') then return false end
    itemBox(src, item, 'add', amount)
    return true
end

--- Takes up to `amount` of an item, slot by slot (vanta-inventory's RemoveItem works on one slot).
--- Returns how many were actually taken.
function R.Take(src, item, amount)
    local i = inv()
    if not i or not i:HasItem(src, item, 1) then return 0 end
    local taken = 0
    for _, slot in ipairs(i:GetItemsByName(src, item) or {}) do
        if taken >= amount then break end
        local n = math.min(amount - taken, slot.amount or 0)
        if n > 0 and i:RemoveItem(src, item, n, slot.slot, 'vanta-recyclejob:sell') then taken = taken + n end
    end
    if taken > 0 then itemBox(src, item, 'remove', taken) end
    return taken
end

-- ── Hourly limit ───────────────────────────────────────────────────────────

local function deliveriesThisHour(cid)
    local list, t, kept = hourly[cid] or {}, now(), {}
    for _, at in ipairs(list) do
        if t - at < 3600000 then kept[#kept + 1] = at end
    end
    hourly[cid] = kept
    return #kept
end

local function overLimit(src)
    local cid = citizenid(src)
    if not cid then return true end
    if deliveriesThisHour(cid) >= Config.MaxPackagesPerHour then
        notify(src, 'error.hourly_limit', 'error')
        return true
    end
    return false
end

-- ── The warehouse ──────────────────────────────────────────────────────────

-- The door: the server checks you're at it and sends you to the other side.
RegisterNetEvent('vanta-recyclejob:server:Enter', function()
    local src = source
    if not Core.Functions.GetPlayer(src) or not near(src, Config.OutsideLocation, Config.Reach.door) then return end
    TriggerClientEvent('vanta-recyclejob:client:Teleport', src, Config.InsideLocation)
end)

function R.ClockOut(src)
    local s = S(src)
    s.onDuty, s.target, s.carrying, s.pending = false, nil, false, nil
    TriggerClientEvent('vanta-recyclejob:client:State', src, { onDuty = false })
end

RegisterNetEvent('vanta-recyclejob:server:Exit', function()
    local src = source
    if not near(src, Config.InsideLocation, Config.Reach.door) then return end
    if S(src).onDuty then R.ClockOut(src) end
    TriggerClientEvent('vanta-recyclejob:client:Teleport', src, vector4(Config.OutsideLocation.x, Config.OutsideLocation.y, Config.OutsideLocation.z + 1.0, Config.OutsideLocation.w))
end)

--- Picks the next pile (never the same one twice in a row) and tells the client.
function R.NextPackage(src)
    local s = S(src)
    local count = #Config.PickupLocations
    local pick = math.random(1, count)
    if count > 1 and pick == s.lastTarget then pick = pick % count + 1 end
    s.target, s.lastTarget = pick, pick
    TriggerClientEvent('vanta-recyclejob:client:State', src, { onDuty = true, target = pick, carrying = false })
end

function R.ToggleDuty(src)
    if not Core.Functions.GetPlayer(src) or not near(src, Config.DutyLocation, Config.Reach.duty) then return end
    local s = S(src)
    if s.onDuty then
        R.ClockOut(src)
        notify(src, 'text.clock_out', 'success')
    else
        s.onDuty, s.carrying, s.pending = true, false, nil
        R.NextPackage(src)
        notify(src, 'text.clock_in', 'success')
    end
end

RegisterNetEvent('vanta-recyclejob:server:ToggleDuty', function() R.ToggleDuty(source) end)

-- ── Timed actions: start, then finish after the server's time has passed ───

local ACTIONS = {}

-- Picking a package up from the pile the server chose
ACTIONS.pickup = {
    start = function(src, s)
        if not s.onDuty or s.carrying or not s.target then return nil end
        if not near(src, Config.PickupLocations[s.target], Config.Reach.package) then return nil end
        if overLimit(src) then return nil end
        return math.random(Config.PickupTime[1], Config.PickupTime[2])
    end,
    finish = function(src, s)
        if not s.onDuty or not s.target or not near(src, Config.PickupLocations[s.target], Config.Reach.package) then return false end
        s.carrying, s.target = true, nil
        TriggerClientEvent('vanta-recyclejob:client:State', src, { onDuty = true, carrying = true })
        return true
    end,
}

-- Unpacking it at the drop-off: this is where the materials come from
ACTIONS.deliver = {
    start = function(src, s)
        if not s.onDuty or not s.carrying or not near(src, Config.DropLocation, Config.Reach.drop) then return nil end
        return Config.DeliveryTime
    end,
    finish = function(src, s)
        if not s.onDuty or not s.carrying or not near(src, Config.DropLocation, Config.Reach.drop) then return false end
        s.carrying = false
        if overLimit(src) then
            R.ClockOut(src)
            return false
        end
        local cid = citizenid(src)
        hourly[cid][#hourly[cid] + 1] = now()
        R.Reward(src)
        R.NextPackage(src)
        return true
    end,
}

--- Starts a timed action. Returns the duration in ms, or nil if it isn't allowed.
function R.Start(src, kind)
    local action = ACTIONS[kind]
    if not action or not Core.Functions.GetPlayer(src) then return nil end
    local s = S(src)
    if s.pending and now() - s.pending.startedAt < s.pending.duration + 15000 then return nil end
    local duration = action.start(src, s)
    if not duration then return nil end
    s.pending = { kind = kind, startedAt = now(), duration = duration }
    return duration
end

--- Finishes it: only the action that was started, and only after its time has passed.
function R.Finish(src, kind)
    local s = S(src)
    local p = s.pending
    s.pending = nil
    if not p or p.kind ~= kind then return false end
    if now() - p.startedAt < p.duration - 300 then return false end -- too soon: the client skipped the wait
    return ACTIONS[kind].finish(src, s)
end

Core.Functions.CreateCallback('vanta-recyclejob:server:Start', function(source, cb, kind)
    cb(R.Start(source, kind))
end)

Core.Functions.CreateCallback('vanta-recyclejob:server:Finish', function(source, cb, kind)
    cb(R.Finish(source, kind))
end)

RegisterNetEvent('vanta-recyclejob:server:Cancel', function()
    S(source).pending = nil
end)

-- ── Rewards (all rolled here, from config) ─────────────────────────────────

function R.Reward(src)
    local rewards = Config.Rewards
    local rolls = math.random(rewards.rolls[1], rewards.rolls[2])
    for _ = 1, rolls do
        local material = rewards.materials[math.random(1, #rewards.materials)]
        local amount = math.random(material.min, material.max)
        if Config.LimitedMaterials then amount = math.min(amount, stock[material.item] or 0) end
        if amount < 1 then
            notify(src, 'error.out_of_stock', 'error', { item = Core.Shared.Items[material.item] and Core.Shared.Items[material.item].label or material.item })
        elseif R.Give(src, material.item, amount) then
            if Config.LimitedMaterials then stock[material.item] = stock[material.item] - amount end
        else
            notify(src, 'error.pockets_full', 'error')
            return
        end
    end
    if rewards.lucky and math.random(1, 100) <= rewards.lucky.chance then
        R.Give(src, rewards.lucky.item, 1)
    end
end

function R.Stock(item) return stock[item] end
R.stock = stock -- for the tests

-- ── Selling materials ──────────────────────────────────────────────────────

local function sortedPrices()
    local names = {}
    for item in pairs(Config.Prices) do names[#names + 1] = item end
    table.sort(names)
    return names
end

--- What this player can sell at the counter: { { name, label, image, price, count } }, or nil when they
--- aren't at the counter.
function R.PriceList(src)
    if not Config.SellMaterials or not near(src, Config.SellPed, Config.Reach.sell) then return nil end
    local list = {}
    for _, item in ipairs(sortedPrices()) do
        local count = R.Count(src, item)
        if count > 0 then
            local data = Core.Shared.Items[item] or {}
            list[#list + 1] = { name = item, label = data.label or item, image = data.image, price = Config.Prices[item], count = count }
        end
    end
    return list
end

--- Sells `amount` of an item (or all of it, if they carry less). The price is the server's.
function R.Sell(src, item, amount)
    local t = now()
    if lastSell[src] and t - lastSell[src] < 500 then return nil end
    lastSell[src] = t
    local _, Player = citizenid(src)
    if not Player or not Config.SellMaterials then return nil end
    if type(item) ~= 'string' or not Config.Prices[item] then return nil end
    amount = tonumber(amount)
    if not amount or amount ~= math.floor(amount) or amount < 1 or amount > 100000 then return nil end -- whole numbers only (NaN fails too)
    if not near(src, Config.SellPed, Config.Reach.sell) then
        notify(src, 'error.too_far_to_sell', 'error')
        return nil
    end
    local has = R.Count(src, item)
    if has < 1 then
        notify(src, 'error.nothing_to_sell', 'error')
        return R.PriceList(src)
    end
    local sold = R.Take(src, item, math.min(amount, has))
    if sold < 1 then return R.PriceList(src) end
    local price = Config.Prices[item] * sold
    Player.Functions.AddMoney('cash', price, 'vanta-recyclejob:sell')
    if Config.LimitedMaterials then stock[item] = (stock[item] or 0) + sold end
    local label = Core.Shared.Items[item] and Core.Shared.Items[item].label or item
    notify(src, 'success.sold', 'success', { amount = sold, item = label, price = price })
    return R.PriceList(src)
end

Core.Functions.CreateCallback('vanta-recyclejob:server:PriceList', function(source, cb)
    cb(R.PriceList(source) or false)
end)

Core.Functions.CreateCallback('vanta-recyclejob:server:Sell', function(source, cb, item, amount)
    cb(R.Sell(source, item, amount) or false)
end)

-- The old qb-recyclejob sell event, through the same checks
RegisterNetEvent('qb-recyclejob:server:sellItem', function(item, amount)
    R.Sell(source, item, amount)
end)

AddEventHandler('playerDropped', function()
    state[source], lastSell[source] = nil, nil
end)
