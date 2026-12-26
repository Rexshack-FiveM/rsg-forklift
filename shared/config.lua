Config = {}

Config.Job = 'forklift'    -- job name in rsg-core Config.Jobs
Config.Grade = 0           -- grade a new worker gets
Config.OpenHiring = true   -- anyone may sign up at the door; false: only staff or a boss can give the job

Config.CounterDistance = 3.0 -- metres from the door to sign up and start a shift
Config.UseTarget = true      -- rsg-target at the door and the belt; without it a marker and the E key are used
Config.Command = 'forkliftshift' -- starts a shift at the door, ends it from anywhere in the warehouse (false for none)
Config.Blip = { sprite = 478, colour = 47, scale = 0.8 } -- blip of the door (false for none)

Config.Forklift = { model = 'forklift', plate = 'AMAIL', fuel = 100 } -- refuelled with every new set of vans

-- One set of vans takes every crate in the warehouse: the number of vans is the number of goods, with PerVan crates each.
-- name: a text goods_<name> in the locale files. models: one for each crate.
Config.PerVan = 3          -- up to 3: the belt has three places
Config.Goods = {
    { name = 'antiques', models = { 'm25_2_prop_m52_crate_m_antiques_01', 'm25_2_prop_m52_crate_m_antiques_02', 'm25_2_prop_m52_crate_m_antiques_03' } },
    { name = 'fake', models = { 'm25_2_prop_m52_crate_m_fake_01', 'm25_2_prop_m52_crate_m_fake_02', 'm25_2_prop_m52_crate_m_fake_03' } },
    { name = 'hazard', models = { 'm25_2_prop_m52_crate_m_hazard_01', 'm25_2_prop_m52_crate_m_hazard_02', 'm25_2_prop_m52_crate_m_hazard_03' } },
    { name = 'jewellery', models = { 'm25_2_prop_m52_crate_m_jewellery_01', 'm25_2_prop_m52_crate_m_jewellery_02', 'm25_2_prop_m52_crate_m_jewellery_03' } },
    { name = 'tobacco', models = { 'm25_2_prop_m52_crate_m_tobacco_01', 'm25_2_prop_m52_crate_m_tobacco_02', 'm25_2_prop_m52_crate_m_tobacco_03' } },
}
Config.CrateTurn = 0.0     -- degrees added to every crate; 90.0 when the forks only fit from the other side

-- Pay in dollars, paid with every van. rsg-economy's fare multiplier is applied on top of all of it.
Config.Pay = {
    van = 12,              -- every van
    same = 6,              -- extra when all crates in the van are the same goods
    bonus = 15,            -- extra with the last van of the set
}
Config.PayTo = 'cash'      -- 'cash' or 'bank'

-- Reputation for honest work (needs rsg-reputation; its daily limits apply). false for none; 0 switches one part off.
Config.Reputation = {
    track = 'citizen',
    set = 3,               -- all vans of a set loaded
    allSame = 1,           -- extra when every van had one kind of goods
}

Config.MinSeconds = 20     -- a van loaded faster than this is refused and reported to rsg-anticheat
Config.IdleSeconds = 600   -- no van loaded for this long: the shift ends
Config.StartCooldown = 30  -- seconds between the start of two shifts
Config.BeltDistance = 7.0  -- metres from the belt to start it

Config.PanelPosition = 'right' -- the on-screen panel: 'right', 'left', 'top-left' or 'top'

-- Discord log (rsg-core webhook channel "forklift").
Config.LogHire = true
Config.LogShift = true   -- one entry when a shift ends: vans and earnings
Config.LogRuns = false   -- one entry for every set of vans

-- The Alpha Mail warehouse. The door, the room and the belt are the places of the game's own forklift job.
Config.Door = vector4(-733.82, -2466.06, 12.95, 40.0) -- heading: where the player looks when they come out
Config.Room = {
    centre = vector3(800.65, -3000.03, -70.0), -- on the floor; the player comes in here
    ipl = 'reh_int_placement_sum2_interior_0_dlc_int_03_sum2_milo_',
    size = vector2(17.0, 13.0),                -- metres to each side of the centre that are searched for free floor
    belt = vector4(815.09, -2997.79, -70.0, 0.0),
}
Config.BeltModel = 'm25_2_prop_m52_conveyorbelt_01a'
Config.Bucket = 53000    -- every worker has their own copy of the warehouse: this number plus their server id
