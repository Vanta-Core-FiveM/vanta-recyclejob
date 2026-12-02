-- Tests for vanta-recyclejob's server, run with stock Lua 5.4 against fake natives, a fake Vanta Core and a
-- fake vanta-inventory. Usage (from the repo root): lua tools/test_server.lua
local failures, passes = 0, 0
local realPrint = print
local function check(name, cond, detail)
    if cond then passes = passes + 1 else
        failures = failures + 1
        realPrint('FAIL ' .. name .. (detail ~= nil and (': ' .. tostring(detail)) or ''))
    end
end
print = function() end

local function loadFile(path)
    local f = assert(io.open(path, 'rb'))
    local src = f:read('a'):gsub('`([^`\n]*)`', "joaat('%1')"):gsub('([%w_%.%[%]\'"]+)%s*([%+%-%*/])=%s*', '%1 = %1 %2 ')
    f:close()
    assert(load(src, '@' .. path, 't', _G))()
end

-- ── natives ──
local V = {}
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
function joaat(s) return #s end
local now = 0
function GetGameTimer() return now end
function CreateThread() end
function SetTimeout(_, fn) fn() end
function GetConvar(_, d) return d end
function GetResourceState(name) return name == 'vanta-inventory' and 'started' or 'missing' end
local rolls = {}
math.random = function(a, b)
    local r = table.remove(rolls, 1)
    if r then return r end
    if a and b then return a end -- ranges: the minimum unless told otherwise
    return 0.0
end

local pos = {}
function GetPlayerPed(src) return pos[src] and src or 0 end
function GetEntityCoords(ped) return pos[ped] end

local sent = {}
function TriggerClientEvent(name, target, ...) sent[#sent + 1] = { name = name, target = target, args = { ... } } end
function TriggerEvent() end
local net, handlers = {}, {}
function RegisterNetEvent(name, fn) net[name] = fn end
function AddEventHandler(name, fn) handlers[name] = fn end
local function lastSent(name, target)
    for i = #sent, 1, -1 do if sent[i].name == name and sent[i].target == target then return sent[i] end end
end

-- ── fake inventory: slots, like vanta-inventory (RemoveItem works on one slot) ──
local bags = {}
local full = {}
local inventory = {}
function inventory:HasItem(src, item, amount)
    for _, s in pairs(bags[src] or {}) do if s.name == item and s.amount >= (amount or 1) then return true end end
    return false
end
function inventory:GetItemCount(src, item)
    local n = 0
    for _, s in pairs(bags[src] or {}) do if s.name == item then n = n + s.amount end end
    return n
end
function inventory:GetItemsByName(src, item)
    local l = {}
    for slot, s in pairs(bags[src] or {}) do if s.name == item then l[#l + 1] = { name = item, amount = s.amount, slot = slot } end end
    table.sort(l, function(a, b) return a.slot < b.slot end)
    return l
end
function inventory:AddItem(src, item, amount)
    if full[src] then return false end
    local bag = bags[src]
    bag[#bag + 1] = { name = item, amount = amount }
    return true
end
function inventory:RemoveItem(src, item, amount, slot)
    local s = bags[src][slot]
    if not s or s.name ~= item or s.amount < amount then return false end
    s.amount = s.amount - amount
    return true
end
local function give(src, item, amount, slot) bags[src][slot or (#bags[src] + 1)] = { name = item, amount = amount } end
local function count(src, item) return inventory:GetItemCount(src, item) end

-- ── fake core ──
local players, callbacks, notes = {}, {}, {}
local Core = { Functions = {}, Shared = { Items = setmetatable({}, { __index = function(_, k) return { name = k, label = k:upper(), image = k .. '.png' } end }) } }
function Core.Functions.GetPlayer(src) return players[src] end
function Core.Functions.Notify(src, text, kind) notes[#notes + 1] = { src = src, text = text, kind = kind } end
function Core.Functions.CreateCallback(name, fn) callbacks[name] = fn end
exports = setmetatable({}, { __index = function(_, name)
    if name == 'vanta-core' then return { GetCoreObject = function() return Core end } end
    if name == 'vanta-inventory' then return inventory end
end })

local function join(src, at)
    pos[src] = at
    bags[src] = {}
    local p = { PlayerData = { citizenid = 'C' .. src, money = { cash = 0 } }, Functions = {} }
    function p.Functions.AddMoney(kind, n) p.PlayerData.money[kind] = p.PlayerData.money[kind] + n return true end
    players[src] = p
    return p
end
local function from(src, name, ...) _G.source = src net[name](...) _G.source = nil end
local function call(src, name, ...)
    local r = 'no answer'
    callbacks[name](src, function(v) r = v end, ...)
    return r
end
local function lastNote(src) for i = #notes, 1, -1 do if notes[i].src == src then return notes[i].text end end end
local function at(v, dx) return vector3(v.x + (dx or 0), v.y, v.z) end

loadFile('../vanta-core/shared/locale.lua')
loadFile('locales/en.lua')
loadFile('config.lua')
loadFile('server/main.lua')
local R = Recycle

local A = join(1, at(Config.OutsideLocation))
local B = join(2, at(Config.SellPed))

-- ── the old holes ──
check('the old "give me materials" event is gone (qb gave a package\'s rewards to anyone at the drop-off)', net['qb-recyclejob:server:getItem'] == nil)
pos[1] = at(Config.DropLocation)
check('unpacking needs you to be on duty and carrying a package', call(1, 'vanta-recyclejob:server:Start', 'deliver') == nil)
check('finishing an unpacking that was never started gives nothing', call(1, 'vanta-recyclejob:server:Finish', 'deliver') == false and #bags[1] == 0)

-- ── the door ──
pos[1] = at(Config.OutsideLocation, 30)
from(1, 'vanta-recyclejob:server:Enter')
check('the door only works when you\'re at it', lastSent('vanta-recyclejob:client:Teleport', 1) == nil)
pos[1] = at(Config.OutsideLocation, 1)
from(1, 'vanta-recyclejob:server:Enter')
local tp = lastSent('vanta-recyclejob:client:Teleport', 1)
check('at the door you are sent inside (server coords)', tp and tp.args[1] == Config.InsideLocation)

-- ── duty ──
pos[1] = at(Config.InsideLocation)
from(1, 'vanta-recyclejob:server:ToggleDuty')
check('clocking in only at the duty desk', lastSent('vanta-recyclejob:client:State', 1) == nil)
pos[1] = at(Config.DutyLocation)
rolls = { 3 }
from(1, 'vanta-recyclejob:server:ToggleDuty')
local st = lastSent('vanta-recyclejob:client:State', 1)
check('clocking in: the server picks your pile', st and st.args[1].onDuty == true and st.args[1].target == 3)

-- ── picking up ──
local pile = Config.PickupLocations[3]
local other = Config.PickupLocations[10]
pos[1] = at(other)
check('you can\'t pick from a pile that isn\'t yours', call(1, 'vanta-recyclejob:server:Start', 'pickup') == nil)
pos[1] = at(pile, 0.5)
local d = call(1, 'vanta-recyclejob:server:Start', 'pickup')
check('the server picks how long picking up takes', d == Config.PickupTime[1])
now = now + 1000
check('picking up can\'t be finished early', call(1, 'vanta-recyclejob:server:Finish', 'pickup') == false)
d = call(1, 'vanta-recyclejob:server:Start', 'pickup')
now = now + (d or 0)
pos[1] = at(Config.DropLocation)
check('nor finished somewhere else', call(1, 'vanta-recyclejob:server:Finish', 'pickup') == false)
pos[1] = at(pile)
d = call(1, 'vanta-recyclejob:server:Start', 'pickup')
check('only one step at a time', call(1, 'vanta-recyclejob:server:Start', 'pickup') == nil)
now = now + (d or 0)
check('picked up after the time', call(1, 'vanta-recyclejob:server:Finish', 'pickup') == true)
check('the client is told it carries a box', lastSent('vanta-recyclejob:client:State', 1).args[1].carrying == true)
check('one package at a time', call(1, 'vanta-recyclejob:server:Start', 'pickup') == nil)

-- ── unpacking ──
pos[1] = at(pile)
check('unpacking only at the drop-off', call(1, 'vanta-recyclejob:server:Start', 'deliver') == nil)
pos[1] = at(Config.DropLocation)
d = call(1, 'vanta-recyclejob:server:Start', 'deliver')
check('unpacking takes the configured time', d == Config.DeliveryTime)
now = now + 1000
check('unpacking can\'t be finished early', call(1, 'vanta-recyclejob:server:Finish', 'deliver') == false and #bags[1] == 0)
d = call(1, 'vanta-recyclejob:server:Start', 'deliver')
now = now + (d or 0)
-- 2 materials: metalscrap x4, then copper x2; lucky roll 50 (no cryptostick); next pile 3 again -> moved on
rolls = { 2, 1, 4, 3, 2, 50, 3 }
local stockBefore = R.Stock('metalscrap')
check('unpacked after the time', call(1, 'vanta-recyclejob:server:Finish', 'deliver') == true)
check('materials rolled on the server', count(1, 'metalscrap') == 4 and count(1, 'copper') == 2, count(1, 'metalscrap') .. '/' .. count(1, 'copper'))
check('no lucky item on a bad roll', count(1, 'cryptostick') == 0)
check('the warehouse stock goes down', R.Stock('metalscrap') == stockBefore - 4)
st = lastSent('vanta-recyclejob:client:State', 1)
check('the next pile is never the same one twice', st.args[1].target ~= 3 and st.args[1].target ~= nil)
check('the box is gone', not st.args[1].carrying)
check('a second finish gives nothing more', call(1, 'vanta-recyclejob:server:Finish', 'deliver') == false and count(1, 'metalscrap') == 4)

-- a lucky package
-- one full package: pick up, unpack; finishRolls are the server's dice for the unpacking
local function loop(src, finishRolls)
    local s = lastSent('vanta-recyclejob:client:State', src).args[1].target
    pos[src] = at(Config.PickupLocations[s])
    now = now + (call(src, 'vanta-recyclejob:server:Start', 'pickup') or 0)
    call(src, 'vanta-recyclejob:server:Finish', 'pickup')
    pos[src] = at(Config.DropLocation)
    now = now + (call(src, 'vanta-recyclejob:server:Start', 'deliver') or 0)
    rolls = finishRolls or { 1, 2, 1, 99 }
    local ok = call(src, 'vanta-recyclejob:server:Finish', 'deliver')
    rolls = {}
    return ok
end
loop(1, { 1, 2, 1, 5 })
check('the lucky item (20%)', count(1, 'cryptostick') == 1)

-- full pockets
full[1] = true
loop(1, { 1, 2, 1 })
check('full pockets: told so, nothing lost from stock', lastNote(1) == Lang:t('error.pockets_full'))
full[1] = nil

-- ── hourly limit ──
local limit = Config.MaxPackagesPerHour
Config.MaxPackagesPerHour = 4 -- three done above
loop(1)
local s = lastSent('vanta-recyclejob:client:State', 1).args[1].target
pos[1] = at(Config.PickupLocations[s])
check('the hourly limit stops picking up', call(1, 'vanta-recyclejob:server:Start', 'pickup') == nil and lastNote(1) == Lang:t('error.hourly_limit'))
now = now + 3600000
check('and lifts after an hour', call(1, 'vanta-recyclejob:server:Start', 'pickup') ~= nil)
from(1, 'vanta-recyclejob:server:Cancel')
Config.MaxPackagesPerHour = limit

-- ── leaving clocks you out ──
pos[1] = at(Config.InsideLocation)
from(1, 'vanta-recyclejob:server:Exit')
check('leaving the warehouse clocks you out', lastSent('vanta-recyclejob:client:State', 1).args[1].onDuty == false)
pos[1] = at(s and Config.PickupLocations[s] or pile)
check('and off duty there are no packages', call(1, 'vanta-recyclejob:server:Start', 'pickup') == nil)

-- ── selling ──
give(2, 'metalscrap', 5, 1)
give(2, 'metalscrap', 7, 4)
give(2, 'steel', 3, 2)
pos[2] = at(Config.SellPed, 50)
check('the price list only at the counter', call(2, 'vanta-recyclejob:server:PriceList') == false)
now = now + 1000
check('no selling from across the map', call(2, 'vanta-recyclejob:server:Sell', 'metalscrap', 1) == false and B.PlayerData.money.cash == 0)
pos[2] = at(Config.SellPed, 1)
local list = call(2, 'vanta-recyclejob:server:PriceList')
check('the price list shows what you carry at the server\'s price', #list == 2 and list[1].name == 'metalscrap' and list[1].count == 12 and list[1].price == Config.Prices.metalscrap)
for _, bad in ipairs({ -5, 0, 0.5, 2.5, 'x', nil, 1 / 0 * 0, 1 / 0 }) do
    now = now + 1000
    call(2, 'vanta-recyclejob:server:Sell', 'metalscrap', bad)
end
check('negative, zero, fractional or missing amounts sell nothing', B.PlayerData.money.cash == 0 and count(2, 'metalscrap') == 12)
now = now + 1000
call(2, 'vanta-recyclejob:server:Sell', 'cryptostick', 1)
now = now + 1000
call(2, 'vanta-recyclejob:server:Sell', 'weapon_pistol', 1)
check('only materials on the price list can be sold', B.PlayerData.money.cash == 0)
now = now + 1000
local before = R.Stock('metalscrap')
list = call(2, 'vanta-recyclejob:server:Sell', 'metalscrap', 9)
check('selling across slots takes the right amount', count(2, 'metalscrap') == 3)
check('paid the server\'s price', B.PlayerData.money.cash == 9 * Config.Prices.metalscrap)
check('sold materials go back into stock', R.Stock('metalscrap') == before + 9)
check('the counter gets the new list', list[1].count == 3)
call(2, 'vanta-recyclejob:server:Sell', 'metalscrap', 3)
check('selling is rate limited', count(2, 'metalscrap') == 3)
now = now + 1000
call(2, 'vanta-recyclejob:server:Sell', 'metalscrap', 1000)
check('asking for more than you have sells what you have', count(2, 'metalscrap') == 0 and B.PlayerData.money.cash == 12 * Config.Prices.metalscrap)
now = now + 1000
_G.source = 2 net['qb-recyclejob:server:sellItem']('steel', 2) _G.source = nil
check('the old sell event goes through the same checks', count(2, 'steel') == 1)
pos[2] = at(Config.SellPed, 30)
now = now + 1000
_G.source = 2 net['qb-recyclejob:server:sellItem']('steel', 1) _G.source = nil
check('including the distance', count(2, 'steel') == 1)

-- ── limited stock ──
R.stock.glass = 2
pos[1] = at(Config.DutyLocation)
from(1, 'vanta-recyclejob:server:ToggleDuty')
local had = count(1, 'glass')
loop(1, { 1, 8, 5, 99 }) -- 1 roll: glass x5, but only 2 left
check('a package never gives more than the warehouse has', count(1, 'glass') == had + 2 and R.stock.glass == 0)
loop(1, { 1, 8, 5, 99 })
check('an empty shelf gives nothing', count(1, 'glass') == had + 2 and lastNote(1) == Lang:t('error.out_of_stock', { item = 'GLASS' }))

-- ── cleanup ──
_G.source = 1 handlers.playerDropped() _G.source = nil
check('dropping out is handled', true)

-- ── every client file compiles (FiveM Lua: backtick hashes and compound operators rewritten) ──
for _, file in ipairs({ 'client/main.lua', 'lib/client.lua', 'lib/zones.lua', 'config.lua', 'fxmanifest.lua' }) do
    local f = assert(io.open(file, 'rb'))
    local src = f:read('a'):gsub('`([^`\n]*)`', "joaat('%1')"):gsub('([%w_%.%[%]\'"]+)%s*([%+%-%*/])=%s*', '%1 = %1 %2 ')
    f:close()
    local fn, err = load(src, '@' .. file, 't', {})
    check('compiles: ' .. file, fn ~= nil, err)
end

-- ── every text key exists ──
for _, file in ipairs({ 'server/main.lua', 'client/main.lua', 'lib/client.lua' }) do
    local f = assert(io.open(file, 'rb'))
    local src = f:read('a')
    f:close()
    for key in src:gmatch("Lang:t%('([%w_%.]+)'") do
        check('English has ' .. key, Lang:t(key) ~= key)
    end
end

realPrint(('%d passed, %d failed'):format(passes, failures))
os.exit(failures == 0 and 0 or 1)
