Config = {}

-- Target (vanta-target) is used when it's installed; set `setr UseTarget false` for [E] prompts instead.
Config.UseTarget = GetConvar('UseTarget', 'true') ~= 'false' and GetResourceState('vanta-target') ~= 'missing'

-- ── Places ─────────────────────────────────────────────────────────────────
Config.OutsideLocation = vector4(55.55, 6472.18, 31.43, 44.0)      -- the door outside (Paleto Bay)
Config.InsideLocation = vector4(1073.0, -3102.49, -39.0, 266.61)   -- where you stand inside the warehouse
Config.DutyLocation = vector4(1048.7, -3100.62, -38.2, 88.02)      -- clock in / out
Config.DropLocation = vector4(1048.224, -3097.071, -38.999, 274.81) -- hand packages in here
Config.SellPed = vector4(1049.84, -3094.08, -40.0, 178.84)          -- buys materials
Config.SellPedModel = 's_m_m_dockwork_01'

-- How close (metres) the server wants you to be. A little more than the prompt range, for lag.
Config.Reach = {
    door = 4.0,
    duty = 4.0,
    package = 4.0,
    drop = 4.0,
    sell = 4.0,
}

-- ── Packages ───────────────────────────────────────────────────────────────
Config.DrawPackageLocationBlip = true -- outline the pile you should pick from
Config.PickupTime = { 4000, 6000 }    -- ms, the server picks a time in this range
Config.DeliveryTime = 5000            -- ms to unpack a package at the drop-off
Config.MaxPackagesPerHour = 120       -- per character; a full loop takes ~20 s, so this is generous
Config.PickupBoxModel = 'prop_cs_cardbox_01'

-- What a package gives (all rolled on the server)
Config.Rewards = {
    rolls = { 1, 5 },             -- how many materials come out of one package
    materials = {
        { item = 'metalscrap', min = 1, max = 5 },
        { item = 'plastic', min = 1, max = 5 },
        { item = 'copper', min = 1, max = 5 },
        { item = 'rubber', min = 1, max = 5 },
        { item = 'iron', min = 1, max = 5 },
        { item = 'aluminum', min = 1, max = 5 },
        { item = 'steel', min = 1, max = 5 },
        { item = 'glass', min = 1, max = 5 },
    },
    lucky = { item = 'cryptostick', chance = 20 }, -- percent
}

-- ── Selling materials ──────────────────────────────────────────────────────
Config.SellMaterials = true   -- the dock worker buys materials back
Config.Prices = {             -- cash per item
    metalscrap = 2,
    plastic = 2,
    copper = 2,
    rubber = 2,
    iron = 2,
    aluminum = 2,
    steel = 2,
    glass = 2,
}

-- Limited stock: the warehouse starts with this much of each material (it resets on restart). Packages take
-- from it and selling puts it back, so materials can't be farmed endlessly while nobody sells.
Config.LimitedMaterials = true
Config.Stock = {
    metalscrap = 3000,
    plastic = 3000,
    copper = 3000,
    rubber = 3000,
    iron = 3000,
    aluminum = 3000,
    steel = 3000,
    glass = 3000,
}

-- ── Warehouse piles (the client spawns them; the server only uses the coords) ─
Config.WarehouseObjects = {
    'prop_boxpile_05a', 'prop_boxpile_04a', 'prop_boxpile_06b', 'prop_boxpile_02c',
    'prop_boxpile_02b', 'prop_boxpile_01a', 'prop_boxpile_08a',
}

Config.PickupLocations = {
    vector4(1067.68, -3095.57, -39.9, 342.39),
    vector4(1065.20, -3095.57, -39.9, 342.39),
    vector4(1062.73, -3095.57, -39.9, 342.39),
    vector4(1060.37, -3095.57, -39.9, 342.39),
    vector4(1057.95, -3095.57, -39.9, 342.39),
    vector4(1055.58, -3095.57, -39.9, 342.39),
    vector4(1053.09, -3095.57, -39.9, 342.39),
    vector4(1053.07, -3102.62, -39.9, 342.39),
    vector4(1055.49, -3102.62, -39.9, 342.39),
    vector4(1057.93, -3102.62, -39.9, 342.39),
    vector4(1060.19, -3102.62, -39.9, 342.39),
    vector4(1062.71, -3102.62, -39.9, 342.39),
    vector4(1065.19, -3102.62, -39.9, 342.39),
    vector4(1067.46, -3102.62, -39.9, 342.39),
    vector4(1067.69, -3109.71, -39.9, 342.39),
    vector4(1065.13, -3109.71, -39.9, 342.39),
    vector4(1062.70, -3109.71, -39.9, 342.39),
    vector4(1060.24, -3109.71, -39.9, 342.39),
    vector4(1057.76, -3109.71, -39.9, 342.39),
    vector4(1055.52, -3109.71, -39.9, 342.39),
    vector4(1053.16, -3109.71, -39.9, 342.39),
}
