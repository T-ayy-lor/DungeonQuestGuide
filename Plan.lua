-- Dungeon Quest Guide: the plan. For one dungeon, works out every step the
-- character still has to take to pick up all of its quests (each quest
-- chain's steps first: pick up, do, hand in), puts them in the quickest
-- order from where the character stands, then the dungeon's entrance.
-- Quests already finished and ready to hand in are handed in on the way.
-- No UI here, so it can be tested outside the game.
local ADDON, ns = ...

ns.ICONS = {
    pickup = "Interface\\GossipFrame\\AvailableQuestIcon",
    turnin = "Interface\\GossipFrame\\ActiveQuestIcon",
    objective = "Interface\\GossipFrame\\IncompleteQuestIcon",
    item = "Interface\\Icons\\INV_Misc_Bag_10",
    useitem = "Interface\\Icons\\INV_Misc_Note_01",
    entrance = "Interface\\Icons\\INV_Misc_Map_01",
}

local function Details(id)
    local FDJ = ns.FDJ() or {}
    local d = FDJ.QUEST_PREREQ_DETAILS and FDJ.QUEST_PREREQ_DETAILS[id]
    return type(d) == "table" and d or {}
end

local function Lower(text) return type(text) == "string" and text:lower() or "" end

-- "Ghostly Attendant, inside Hall of Thanes", "inside the dungeon"
local function SaysInside(text)
    local t = Lower(text)
    return t:find("inside", 1, true) ~= nil or t:find("in the dungeon", 1, true) ~= nil
end

-- The item that starts a quest drops inside (said so, or one of the
-- dungeon's own bosses drops it: "Looted from Edwin VanCleef").
local function DropsInside(q, data)
    local item = q.startItem
    local text = (type(item) == "table" and tostring(item[4] or "") or "") .. " " .. tostring(q.pickup or "")
    if SaysInside(text) then return true end
    local lower = text:lower()
    for _, boss in ipairs(type(data.bosses) == "table" and data.bosses or {}) do
        local name = type(boss) == "table" and boss.name
        if type(name) == "string" and #name > 3 and name ~= "Trash Drops" and lower:find(name:lower(), 1, true) then
            return true
        end
    end
    return false
end

-- Where an item that starts a quest drops: this dungeon first, then any
-- other. Its source names the dungeon ("Dropped by Dark Iron dwarves in
-- Gnomeregan") or one of its bosses ("Looted from Edwin VanCleef"), or a
-- boss's loot has it. A source that says outside, near or entrance is out in
-- the world. nil: not in a dungeon.
local function BareName(name)
    local bare = name:lower()
    return ((bare:match("^(.-):") or bare):gsub("^the ", ""))
end

local function DropsIn(id, source, name, d)
    if type(d) ~= "table" or d.questChainPage then return false end
    if source ~= "" then
        local bare = BareName(name)
        if #bare > 3 and source:find(bare, 1, true) then return true end
    end
    for _, boss in ipairs(type(d.bosses) == "table" and d.bosses or {}) do
        if type(boss) == "table" then
            local bossName = type(boss.name) == "string" and boss.name or ""
            if source ~= "" and #bossName > 3 and bossName ~= "Trash Drops" and source:find(bossName:lower(), 1, true) then
                return true
            end
            for _, loot in ipairs(type(boss.loot) == "table" and boss.loot or {}) do
                if type(loot) == "table" and loot[1] == id then return true end
            end
        end
    end
    return false
end

local function ItemDropDungeon(item, dungeon)
    local id = type(item) == "table" and item[1]
    if not id then return nil end
    local FDJ = ns.FDJ() or {}
    local db = type(FDJ.DB) == "table" and FDJ.DB or {}
    local source = Lower(item[4])
    -- "outside", "near", "the entrance": not the dungeon, unless it also drops
    -- inside ("the troggs and Shadowforge dwarves outside Uldaman (and from troggs
    -- inside)"): then it's looted in the run, not farmed before it (the user, of
    -- the Shattered Necklace, a rare drop: "unrealistic to put before dungeon")
    if (source:find("outside", 1, true) or source:find("near ", 1, true) or source:find("entrance", 1, true))
        and not source:find("inside", 1, true) then
        source = ""
    end
    if dungeon and DropsIn(id, source, dungeon, db[dungeon]) then return dungeon end
    local names = {}
    for name in pairs(db) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        if name ~= dungeon and DropsIn(id, source, name, db[name]) then return name end
    end
    return nil
end
ns.ItemDropDungeon = ItemDropDungeon

-- The dungeon a text names ("Vaelan, Lower Blackrock Spire", "enter
-- Blackrock Depths", "Slay Overlord Wyrmthalak"): this one when it names it
-- or one of its bosses, else the other one with the longest name (or boss
-- name) it contains. nil: names none.
local function Names(t, name, d)
    local longest = 0
    local bare = BareName(name)
    if #bare > 3 and t:find(bare, 1, true) then longest = #bare end
    for _, boss in ipairs(type(d) == "table" and type(d.bosses) == "table" and d.bosses or {}) do
        local bossName = type(boss) == "table" and type(boss.name) == "string" and boss.name:lower() or ""
        if #bossName > 3 and bossName ~= "trash drops" and #bossName > longest and t:find(bossName, 1, true) then
            longest = #bossName
        end
    end
    return longest
end

local function NamesDungeon(text, dungeon)
    local t = Lower(text)
    if t == "" then return nil end
    local FDJ = ns.FDJ() or {}
    local db = type(FDJ.DB) == "table" and FDJ.DB or {}
    if dungeon and Names(t, dungeon, db[dungeon]) > 0 then return dungeon end
    local best, bestLen = nil, 0
    for name, d in pairs(db) do
        if name ~= dungeon and type(d) == "table" and not d.questChainPage then
            local len = Names(t, name, d)
            if len > bestLen or (len > 0 and len == bestLen and name < best) then best, bestLen = name, len end
        end
    end
    -- for saying so: "Scarlet Monastery", not one wing picked at random
    local said = best
    -- (but "Stratholme: Living" from Stratholme: Undead)
    if best and best:find(":", 1, true) and not t:find(best:lower(), 1, true)
        and not (dungeon and BareName(dungeon) == BareName(best)) then
        said = best:match("^(.-):")
    end
    return best, said
end

-- A quest this character can ever do (faction, class, profession, race, not
-- a hidden follow-up or a repeatable).
function ns.QuestForCharacter(q)
    if type(q) ~= "table" or not q.id then return false end
    if q.repeatable or q.hideFromMainList or q.unavailable then return false end
    local faction = ns.PlayerFaction()
    if faction and (q.faction == "Alliance" or q.faction == "Horde") and q.faction ~= faction then return false end
    local FDJ = ns.FDJ() or {}
    if FDJ.IsQuestLost and ns.Try(FDJ.IsQuestLost, q) == true then return false end
    if FDJ.QuestCountsForCharacter and ns.Try(FDJ.QuestCountsForCharacter, q) == false then return false end
    return true
end

function ns.DungeonQuests(dungeon)
    local FDJ = ns.FDJ() or {}
    local data = FDJ.DB and FDJ.DB[dungeon]
    local out = {}
    for _, q in ipairs(type(data) == "table" and data.quests or {}) do
        if ns.QuestForCharacter(q) then out[#out + 1] = q end
    end
    return out
end

-- The XP a quest gives this character: the game's own figure, which depends
-- on the character's level (GetQuestLogRewardXP, once the game has the
-- quest's data: asked for here, QUEST_DATA_LOAD_RESULT says when it has it),
-- else the journal's (its fallback table, then the quest's own; taken at
-- some level, so a guess). Returns xp (nil: none known), and true when it's
-- the game's.
local xpAsked = {}
function ns.QuestXP(q)
    local id = q and q.id
    if not id then return nil end
    if type(GetQuestLogRewardXP) == "function" then
        local ok, xp = pcall(GetQuestLogRewardXP, id)
        local okCmp, more = pcall(function() return type(xp) == "number" and xp > 0 end) -- (a secret number can't be compared)
        if ok and okCmp and more then return xp, true end
    end
    if not xpAsked[id] and C_QuestLog and type(C_QuestLog.RequestLoadQuestByID) == "function" then
        xpAsked[id] = true
        ns.Try(C_QuestLog.RequestLoadQuestByID, id)
    end
    local FDJ = ns.FDJ() or {}
    local fallback = FDJ.FOREVER_QUEST_XP_FALLBACK and FDJ.FOREVER_QUEST_XP_FALLBACK[id]
    return tonumber(fallback or q.liveXPFallback), false
end

-- A dungeon's quests' XP for this character: xp = what the ones not handed in
-- yet give, xpAll = every one of them, xpDone = how many are handed in,
-- xpGuess = some figure is the journal's, not the game's, xpUnknown = quests
-- with no figure at all.
function ns.DungeonXP(name)
    local out = { xp = 0, xpAll = 0, xpDone = 0, xpGuess = false, xpUnknown = 0 }
    for _, q in ipairs(ns.DungeonQuests(name)) do
        local xp, live = ns.QuestXP(q)
        if xp then
            out.xpAll = out.xpAll + xp
            if not live then out.xpGuess = true end
        else
            out.xpUnknown = out.xpUnknown + 1
        end
        if ns.TurnedIn(q.id) then
            out.xpDone = out.xpDone + 1
        elseif xp then
            out.xp = out.xp + xp
        end
    end
    return out
end

-- For the dungeon list: the level range, every boss with its level (the
-- journal's verified boss levels; nil where it has none), the lowest and
-- highest boss level, and how many quests this character can take there.
function ns.DungeonInfo(name)
    local FDJ = ns.FDJ() or {}
    local data = FDJ.DB and FDJ.DB[name]
    if type(data) ~= "table" then return nil end
    local level = data.level ~= nil and tostring(data.level) or nil
    local low, high = (level or ""):match("^(%d+)%s*%-%s*(%d+)")
    low = tonumber(low) or tonumber((level or ""):match("^(%d+)"))
    local info = { name = name, level = level, low = low, high = tonumber(high) or low,
        icon = data.icon, location = data.location, bosses = {}, quests = #ns.DungeonQuests(name) }
    for k, v in pairs(ns.DungeonXP(name)) do info[k] = v end
    local levels = FDJ.BOSS_LEVELS or {}
    for _, boss in ipairs(type(data.bosses) == "table" and data.bosses or {}) do
        if type(boss) == "table" and type(boss.name) == "string" and boss.name ~= "Trash Drops" then
            local byDungeon = levels[boss.fdjDungeon or name]
            local text = byDungeon and byDungeon[boss.name]
            text = text ~= nil and tostring(text) or nil
            if text or boss.npcID then
                info.bosses[#info.bosses + 1] = { name = boss.name, level = text }
                for digits in (text or ""):gmatch("%d+") do
                    local n = tonumber(digits)
                    if not info.bossLow or n < info.bossLow then info.bossLow = n end
                    if not info.bossHigh or n > info.bossHigh then info.bossHigh = n end
                end
            end
        end
    end
    return info
end

------------------------------------------------------------------ places

local function StartSpot(q)
    local FDJ = ns.FDJ() or {}
    local loc = q.startMap or (FDJ.QUEST_START_MAPS and FDJ.QUEST_START_MAPS[q.id])
    if ns.ValidSpot(loc) then return loc end
    local name = ns.NpcName(q.pickup)
    local spot = name and ns.NpcSpot(name)
    if ns.ValidSpot(spot) then return spot end
    return ns.QuestieSpot(q.id, "startedBy")
end

local function TurnInSpot(q)
    local FDJ = ns.FDJ() or {}
    if ns.ValidSpot(q.turninMap) then return q.turninMap end
    if FDJ.TurnInSpotFor then
        local spot = ns.Try(FDJ.TurnInSpotFor, q)
        if ns.ValidSpot(spot) then return spot end
    end
    local name = ns.NpcName(q.turnin)
    local spot = name and ns.NpcSpot(name)
    if ns.ValidSpot(spot) then return spot end
    return ns.QuestieSpot(q.id, "finishedBy")
end
ns.StartSpot, ns.TurnInSpot = StartSpot, TurnInSpot

-- An objective that is only "go and talk to someone / bring this there" is
-- done by the hand-in itself: no step of its own.
local DELIVERY = { "speak", "talk", "report", "bring", "take ", "deliver", "return", "go to", "travel", "meet", "seek", "find " }
-- Where the objective is done: the journal's own spot, else QuestieDB's area.
local function ObjectiveSpot(questID, details)
    if ns.ValidSpot(details.objectiveMap) then return details.objectiveMap end
    return ns.QuestieAreaSpot(questID)
end
ns.ObjectiveSpot = ObjectiveSpot

-- What a "Do:" step says: the journal's own words for its spot when it has
-- them ("Magregan Deepshadow, Badlands · He carries Hammertoe's Amulet: a
-- level 38 elite, bring a group"), else the quest's objective. The objective
-- alone can mislead: Amulet of Secrets says "return it to him in Uldaman",
-- and the user took it for a step inside the dungeon; Magregan is in the
-- outer caves.
local function ObjectiveWords(det, spot)
    if spot and spot == det.objectiveMap and type(spot.detail) == "string" and spot.detail ~= "" then
        local label = type(spot.label) == "string" and spot.label:gsub(" — ", ", ") or nil
        return (label and label ~= "" and (label .. " · ") or "") .. spot.detail
    end
    return det.objective
end
ns.ObjectiveWords = ObjectiveWords

-- QuestieDB knowing where it's done settles it ("Bring 8 Gnoll Paws to..."
-- is collecting first, whatever the verb).
local function NeedsObjectiveStep(details, questID)
    if ObjectiveSpot(questID, details) then return true end
    local t = Lower(details.objective)
    if t == "" then return false end
    for _, verb in ipairs(DELIVERY) do
        if t:sub(1, #verb) == verb then return false end
    end
    return true
end

------------------------------------------------------------------ chain steps

-- The chain steps i..stop (one step, or a choice of several) are done.
local function StepsDone(q, chain, i, stop)
    local FDJ = ns.FDJ() or {}
    if FDJ.ChainStepsDone then return ns.Try(FDJ.ChainStepsDone, q, chain, i, stop) == true end
    for k = i, stop do
        local s = chain[k]
        if type(s) == "table" and s.id then
            if ns.TurnedIn(s.id) then return true end
            if s.acceptOnly and ns.InLog(s.id) then return true end
            if s.itemStep then
                local item = Details(s.id).startItem
                if type(item) == "table" and ns.ItemCount(item[1]) > 0 then return true end
            end
        end
    end
    return false
end

local function ChainOf(q)
    local FDJ = ns.FDJ() or {}
    if FDJ.PrereqChainOf then return ns.Try(FDJ.PrereqChainOf, q.id) end
    return FDJ.QUEST_PREREQ_CHAINS and FDJ.QUEST_PREREQ_CHAINS[q.id]
end

-- The chain steps that come before the quest itself (a chain can go on past it).
local function PrereqEnd(q, chain)
    local FDJ = ns.FDJ() or {}
    if FDJ.ChainPrereqEnd then
        local last = ns.Try(FDJ.ChainPrereqEnd, q, chain)
        if type(last) == "number" then return last end
    end
    for i, s in ipairs(chain) do
        if type(s) == "table" and s.id == q.id then return i - 1 end
    end
    return #chain
end

local function ChoiceEnd(chain, i)
    local FDJ = ns.FDJ() or {}
    if FDJ.ChainInChoice then
        local _, last = ns.Try(FDJ.ChainInChoice, chain, i)
        if type(last) == "number" then return last end
        return i
    end
    local s = chain[i]
    local last = i
    if type(s) == "table" and s.choice ~= nil then
        while type(chain[last + 1]) == "table" and chain[last + 1].choice == s.choice do last = last + 1 end
    end
    return last
end

------------------------------------------------------------------ building

-- What comes first, before distance counts at all: everything out in the
-- world (chain steps, the dungeon's quests picked up, finished ones handed
-- in), then the dungeon itself. Chain steps and the dungeon's own quests are
-- one lot, done in whatever order is quickest (the user: "i don't like how it
-- seperates "quest chains" and "out in the open world". just go in the
-- order that makes the most optimal sense"); a step still waits for the
-- steps before it in its own chain (t.after).
ns.TIER_OUTSIDE, ns.TIER_DUNGEON = 1, 2

local function NewTask(kind, questID, name, fields)
    local t = fields or {}
    t.kind, t.questID, t.questName = kind, questID, name
    t.tier = t.tier or ns.TIER_OUTSIDE
    t.key = kind .. ":" .. tostring(questID)
    t.icon = t.icon or ns.ICONS[kind]
    t.after = {}
    t.forQuests = {}
    return t
end

-- One chain step's tasks. When the chain can't go on before the run:
-- false, why, then after = true when it carries on once the dungeon is done
-- (a step that starts or is done inside it, an item that drops there) and
-- what to do inside for it ({ title, detail, itemID }); after = nil when it
-- waits on something else (a level, an item from another dungeon).
local function StepTasks(step, others, add, level, nextQ, dungeon)
    local function addChain(t) t.chain = true return add(t) end -- (a prerequisite: told apart, never ordered apart)
    local det = Details(step.id)
    local name = step.name or det.name or ("Quest " .. tostring(step.id))
    local faction = ns.PlayerFaction()
    local pickup = (faction == "Alliance" and det.pickupAlliance) or (faction == "Horde" and det.pickupHorde) or det.pickup
    local inLog = ns.InLog(step.id)
    local orText = (#others > 0) and ("or: " .. table.concat(others, ", ")) or nil
    local item = det.startItem
    local itemID = type(item) == "table" and item[1] or nil

    if not inLog and not (itemID and ns.ItemCount(itemID) > 0) then
        if step.startsInDungeon or det.startsInDungeon or SaysInside(pickup) then
            local where, said = NamesDungeon(pickup, dungeon)
            if where and where ~= dungeon then
                return false, ("first %s, in %s"):format(name, said)
            end
            return false, name .. " starts inside the dungeon", true,
                { title = (step.itemStep and "Get inside: " or "Pick up inside: ") .. name, detail = pickup, itemID = itemID }
        end
        local where = ItemDropDungeon(item, dungeon)
        if where == dungeon then
            local what = tostring(item[2] or name)
            return false, what .. " drops in the dungeon", true,
                { title = "Loot: " .. what, detail = tostring(item[4] or pickup or ""), itemID = itemID }
        elseif where then
            return false, ("first %s, from %s"):format(tostring(item[2] or name), where)
        end
    end
    if not inLog and tonumber(det.requires) and level < tonumber(det.requires) then
        return false, ("level %d for %s"):format(tonumber(det.requires), name)
    end
    local stepQ = { id = step.id, name = name, pickup = pickup, turnin = det.turnin, turninMap = det.turninMap,
        startMap = det.map, objectiveMap = det.objectiveMap }

    if step.itemStep then
        local item = det.startItem
        addChain(NewTask("item", step.id, name, { spot = ns.ValidSpot(det.map) and det.map or nil,
            itemID = type(item) == "table" and item[1] or nil,
            title = "Get: " .. name, detail = det.objective or pickup }))
        return true
    end

    if not inLog then
        local item = det.startItem
        if type(item) == "table" and item[1] then
            if ns.ItemCount(item[1]) > 0 then
                addChain(NewTask("useitem", step.id, name, { itemID = item[1],
                    title = "Use " .. tostring(item[2] or "the item") .. " in your bags",
                    detail = "Starts " .. name }))
            else
                addChain(NewTask("item", step.id, name, { itemID = item[1], spot = ns.ValidSpot(det.map) and det.map or nil,
                    title = "Get: " .. tostring(item[2] or name), detail = (item[4] or pickup or "") .. " (starts " .. name .. ")" }))
            end
        else
            addChain(NewTask("pickup", step.id, name, { spot = StartSpot(stepQ),
                title = "Pick up: " .. name, detail = pickup, note = orText }))
        end
        if step.acceptOnly then return true end
    end

    if not ns.Complete(step.id) then
        if det.objectiveInDungeon or step.needsDungeon then
            local where, said = NamesDungeon(det.objective, dungeon)
            if not where then where, said = NamesDungeon(det.turnin, dungeon) end
            if where and where ~= dungeon then
                return false, ("%s is done in %s"):format(name, said)
            end
            return false, name .. " is done inside the dungeon", true,
                { title = "Do inside: " .. name, detail = det.objective }
        end
        if NeedsObjectiveStep(det, step.id) then
            local spot = ObjectiveSpot(step.id, det)
            addChain(NewTask("objective", step.id, name, { spot = spot,
                title = "Do: " .. name, detail = ObjectiveWords(det, spot) }))
        end
    end
    -- handed in inside ("The Sparklematic 5200, inside Gnomeregan")
    if SaysInside(det.turnin) and not Lower(det.turnin):find("outside", 1, true) then
        local where, said = NamesDungeon(det.turnin, dungeon)
        if where and where ~= dungeon then
            return false, ("%s is handed in in %s"):format(name, said)
        end
        return false, name .. " is handed in inside the dungeon", true,
            { title = "Hand in inside: " .. name, detail = det.turnin }
    end
    local spot, detail = TurnInSpot(stepQ), det.turnin
    if not spot and not det.turnin and nextQ then
        -- No hand-in place in the data: in a chain it is nearly always
        -- whoever gives the next step.
        -- whoever gives the next step, else back where this one was taken.
        local nextSpot, from = StartSpot(nextQ), nextQ.pickup
        if not nextSpot then nextSpot, from = StartSpot(stepQ), pickup end
        if nextSpot then
            spot = {}
            for k, v in pairs(nextSpot) do spot[k] = v end
            spot.guess = true
            detail = "Probably " .. (from or nextSpot.label or "where the next step starts")
        end
    end
    addChain(NewTask("turnin", step.id, name, { spot = spot, title = "Hand in: " .. name, detail = detail }))
    return true
end

local function ChainTasks(q, add, level, dungeon)
    local chain = ChainOf(q)
    if type(chain) ~= "table" then return true end
    local last = PrereqEnd(q, chain)
    local i = 1
    while i <= last do
        local stop = math.min(ChoiceEnd(chain, i), last)
        if type(chain[i]) == "table" and chain[i].id and not StepsDone(q, chain, i, stop) then
            -- a choice: the one in the log, else the first
            local pick = i
            for k = i, stop do
                if type(chain[k]) == "table" and chain[k].id and ns.InLog(chain[k].id) then pick = k break end
            end
            local others = {}
            for k = i, stop do
                if k ~= pick and type(chain[k]) == "table" then others[#others + 1] = chain[k].name or tostring(chain[k].id) end
            end
            -- what comes after: the next chain step, else the quest itself
            local nextQ = q
            local after = chain[stop + 1]
            if stop + 1 <= last and type(after) == "table" and after.id then
                local d = Details(after.id)
                nextQ = { id = after.id, pickup = d.pickup, startMap = d.map }
            end
            local ok, why, afterRun, inside = StepTasks(chain[pick], others, add, level, nextQ, dungeon)
            if not ok then return false, why, afterRun, inside end
        end
        i = stop + 1
    end
    return true
end

------------------------------------------------------------------ ordering

-- By tier first (everything out in the world, then the dungeon); within a
-- tier, nearest next: from where the character stands, always the
-- closest task whose steps before it are done. A task with no map spot that
-- carries on the one just placed (loot the item, then use it) comes right
-- after it.
-- Place to place costs are kept for the session: they don't change with
-- where the character is, only with the flight points known (Guide.lua
-- clears them then).
ns.costCache, ns.costCount, ns.COST_KEEP = {}, 0, 6000
function ns.ClearCostCache()
    ns.costCache, ns.costCount = {}, 0
    ns.ClearFromHere()
end

-- Pick-ups and hand-ins: steps done by talking to someone.
local TALK = { pickup = true, turnin = true }
-- "A few steps away", in map widths: Menethil Harbor's quest givers are
-- within 0.05 of each other on the Wetlands map.
ns.NEARBY = 0.06
-- Someone to talk to this near where the character stands (yards), on the
-- same map (the city or zone they're in), comes
-- before anything else: in Stormwind, its pick-ups before a trip to Westfall
-- (the user: "it should route me to stormwind pickups first because they're
-- nearest"), never saved for a later visit to save a few yards overall.
ns.HERE_NEAR = 800

-- Two talking steps at the same person: the same name ("Rethiel the
-- Greenwarden, Wetlands" and "Rethiel the Greenwarden, The Green Belt,
-- Wetlands"), not far apart; or, with no name to go by, the same spot.
local function SameNpc(a, b)
    if not (a and b and TALK[a.kind] and TALK[b.kind]) then return false end
    local sa, sb = a.spot, b.spot
    local close
    if sa and sb then
        if sa.mapID ~= sb.mapID then return false end
        local dx, dy = (sa.x or 0) - (sb.x or 0), (sa.y or 0) - (sb.y or 0)
        local d = dx * dx + dy * dy
        if d > 0.03 * 0.03 then return false end
        close = d <= 0.01 * 0.01
    end
    local na, nb = ns.NpcName(a.detail), ns.NpcName(b.detail)
    if na and nb and not na:find("^probably") and not nb:find("^probably") then return na == nb end
    return close == true
end
ns.SameNpc = SameNpc

-- Nearest-next can't look ahead. From Hammertoe Grez, in the north of the
-- Badlands, Ghak Healtouch in Thelsamar (672 yards) and Prospector Ryedol in
-- the middle of the Badlands (664) are as near as each other, and the plan
-- went up to Loch Modan, back down to Ryedol, then up past Loch Modan again
-- to Ironforge (the user: "i dont understand this pathing"). So the order is
-- then improved, stop by stop (a stop: the steps one after another at one
-- place): a run of stops turned round, or one to three stops moved elsewhere,
-- whenever that makes the whole way shorter and every step still comes after
-- the ones before it in its chain. A change is proposed by a straight-line
-- guess (asks nothing) and made only when the journal's own costs agree; at
-- most ns.IMPROVE_CHECKS such checks a plan, each a few questions at most.
-- The first stops stay put when they're people to talk to where the
-- character stands, or the step the arrow is on; the dungeon
-- itself stays last.
ns.IMPROVE_CHECKS, ns.IMPROVE_GUESS, ns.IMPROVE_GAIN, ns.IMPROVE_TURN = 40, 30, 15, 6
function ns.ImproveOrder(list, keepFirst, keys, edge)
    local stops = {}
    for _, t in ipairs(list) do
        local last = stops[#stops]
        if last and not t.spot then
            last.tasks[#last.tasks + 1] = t -- (no place: goes with the step before it)
        elseif last and not last.at then
            last.tasks[#last.tasks + 1], last.at = t, t
        elseif last and keys[t] == keys[last.at] then
            last.tasks[#last.tasks + 1] = t
        else
            stops[#stops + 1] = { tasks = { t }, at = t.spot and t or nil }
        end
    end
    local n = #stops
    -- keepFirst: how many of the first steps stay where they are (true: one)
    local keepN = keepFirst == true and 1 or tonumber(keepFirst) or 0
    local fixedStops, counted = 0, 0
    for i, s in ipairs(stops) do
        if counted >= keepN then break end
        counted, fixedStops = counted + #s.tasks, i
    end
    keepFirst = fixedStops > 0
    local lo, hi = fixedStops + 1, n
    for i = 1, n do
        local s = stops[i]
        if not s.at then return list end
        for _, t in ipairs(s.tasks) do
            if (t.tier or ns.TIER_OUTSIDE) ~= ns.TIER_OUTSIDE then s.fixed = true end
        end
        if s.fixed and i - 1 < hi and i >= lo then hi = i - 1 end
    end
    if hi - lo < 1 then return list end

    local where = {} -- task key -> stop number
    local function Index()
        for i, s in ipairs(stops) do
            for _, t in ipairs(s.tasks) do where[t.key] = i end
        end
    end
    Index()
    -- does stop q need a step of a stop in [a..b] done first?
    local function Needs(q, a, b)
        for _, t in ipairs(stops[q].tasks) do
            for _, k in ipairs(t.after) do
                local i = where[k]
                if i and i >= a and i <= b and i ~= q then return true end
            end
        end
        return false
    end
    -- an edge between stops (i = 0: from where the character stands; j past
    -- the end: nowhere, 0)
    local function From(i) return i >= 1 and stops[i].at or nil end
    local function E(f, i, j)
        if j > n or j < 1 then return 0 end
        if i < 1 and keepFirst then return 0 end -- (the first stops are fixed: what leads to them never changes)
        return f(From(i), stops[j].at)
    end
    local function G(i, j) return E(edge.guess, i, j) end
    local function R(i, j) return E(edge.ask, i, j) end

    -- A change: the new order of stop numbers for [a..b].
    local checks = 0
    local function Try(a, b, order, guess)
        if not guess or guess >= -ns.IMPROVE_GUESS or checks >= ns.IMPROVE_CHECKS then return false end
        checks = checks + 1
        local old, new = 0, 0
        for i = a - 1, b do old = old + R(i, i + 1) end
        local prev = a - 1
        for _, k in ipairs(order) do
            new = new + R(prev, k)
            prev = k
        end
        new = new + R(prev, b + 1)
        if new - old >= -ns.IMPROVE_GAIN then return false end
        local moved = {}
        for x, k in ipairs(order) do moved[x] = stops[k] end
        for x = a, b do stops[x] = moved[x - a + 1] end
        Index()
        return true
    end

    local function Pass()
        for i = lo, hi - 1 do
            ns.Breathe()
            -- turn [i..j] round
            for j = i + 1, math.min(hi, i + ns.IMPROVE_TURN - 1) do
                if Needs(j, i, j - 1) then break end
                local guess
                local g1, g2, g3, g4 = G(i - 1, j), G(i, j + 1), G(i - 1, i), G(j, j + 1)
                if g1 and g2 and g3 and g4 then guess = g1 + g2 - g3 - g4 end
                local order = {}
                for k = j, i, -1 do order[#order + 1] = k end
                if Try(i, j, order, guess) then return true end
            end
            -- move [i..e] (one to three stops) to between p and p + 1
            for e = i, math.min(hi, i + 2) do
                local gOut1, gOut2, gIn = G(i - 1, i), G(e, e + 1), G(i - 1, e + 1)
                for p = lo - 1, hi do
                    if p < i - 1 or p > e then
                        local ok
                        if p < i then
                            ok = true
                            for q = i, e do if Needs(q, p + 1, i - 1) then ok = false break end end
                        else
                            ok = true
                            for q = e + 1, p do if Needs(q, i, e) then ok = false break end end
                        end
                        if ok then
                            local g1, g2, g3 = G(p, i), G(e, p + 1), G(p, p + 1)
                            local guess
                            if gOut1 and gOut2 and gIn and g1 and g2 and g3 then
                                guess = gIn - gOut1 - gOut2 + g1 + g2 - g3
                            end
                            local a, b, order = math.min(i, p + 1), math.max(e, p), {}
                            if p < i then
                                for k = i, e do order[#order + 1] = k end
                                for k = p + 1, i - 1 do order[#order + 1] = k end
                            else
                                for k = e + 1, p do order[#order + 1] = k end
                                for k = i, e do order[#order + 1] = k end
                            end
                            if Try(a, b, order, guess) then return true end
                        end
                    end
                end
            end
        end
        return false
    end
    while checks < ns.IMPROVE_CHECKS and Pass() do end

    local out = {}
    for _, s in ipairs(stops) do
        for _, t in ipairs(s.tasks) do out[#out + 1] = t end
    end
    return out
end

-- first: the key of the step to put first, when it's ready (the step the
-- guide is on: it stays the step to do).
local function Order(tasks, first)
    local placed, out = {}, {}
    local pos, posKey, posWorld, lastKey
    local keys = {}
    for _, t in ipairs(tasks) do
        if t.spot then keys[t] = t.spot.mapID .. ":" .. t.spot.x .. ":" .. t.spot.y end
    end
    -- from where the character stands (kept while they stay there)
    local fromHere, hereWorld, hearth = ns.FromHere()
    -- From one task's place to another's (a = nil: from where the character
    -- stands). Known: kept from before (place to place, between plans).
    local function EdgeKnown(a, b)
        if a and keys[a] == keys[b] then return 0 end
        if not a then return fromHere[keys[b]] end
        return ns.costCache[keys[a] .. ">" .. keys[b]]
    end
    -- Asked of the journal's way finder: dear, so the frame is given back after it.
    local function EdgeAsk(a, b)
        local cost = EdgeKnown(a, b)
        if cost ~= nil then return cost end
        cost = ns.Cost(a and a.spot, b.spot) or ns.FAR
        if not a then
            fromHere[keys[b]] = cost
        else
            if ns.costCount >= ns.COST_KEEP then ns.costCache, ns.costCount = {}, 0 end
            ns.costCache[keys[a] .. ">" .. keys[b]], ns.costCount = cost, ns.costCount + 1
        end
        ns.Breathe()
        return cost
    end
    -- A guess from the straight line, asking nothing (nil: can't tell).
    local function EdgeGuess(a, b)
        if a and keys[a] == keys[b] then return 0 end
        return ns.CostGuess(a and ns.WorldOf(a.spot) or hereWorld, b.spot)
    end
    local posTask
    local function Known(t) return EdgeKnown(posTask, t) end
    local function Cost(t) return EdgeAsk(posTask, t) end
    -- What the cost is at least, without asking (0: can't tell). From where
    -- the character stands with the hearthstone ready, nothing is known.
    local function Floor(t)
        if not pos then return hearth and 0 or ns.CostFloor(hereWorld, t.spot) end
        return ns.CostFloor(posWorld, t.spot)
    end
    local function Ready(t)
        for _, k in ipairs(t.after) do
            if not placed[k] then return false end
        end
        return true
    end
    -- Straight-line yards from a world position to a task's place (nil: can't tell).
    local function Straight(w, t)
        local b = w and ns.WorldOf(t.spot)
        if not b or b[1] ~= w[1] then return nil end
        local dx, dy = w[2] - b[2], w[3] - b[3]
        return math.sqrt(dx * dx + dy * dy)
    end
    local me = ns.PlayerSpot()
    local lead, leadCount = hereWorld ~= nil and me ~= nil, 0
    local last
    for _ = 1, #tasks do
        local best, bestCost
        -- Whatever else is to do at the person just talked to, now, before
        -- any tier: hand in one chain step, take the next (or the dungeon's
        -- own quest) there and then, never on a second trip. Then anyone a
        -- few steps away (the same town), nearest first.
        local here = last and last.spot
        -- Someone to talk to where the character stands: first of all, the
        -- nearest of them next, before the arrow's step and before any trip.
        if lead then
            local bestYards
            for _, t in ipairs(tasks) do
                if not placed[t.key] and Ready(t) and TALK[t.kind] and t.spot and t.spot.mapID == me.mapID
                    and (t.tier or ns.TIER_OUTSIDE) == ns.TIER_OUTSIDE then
                    local fromMe = Straight(hereWorld, t)
                    if fromMe and fromMe <= ns.HERE_NEAR then
                        local d = Straight(posWorld or hereWorld, t) or fromMe
                        if not bestYards or d < bestYards then best, bestYards = t, d end
                    end
                end
            end
            if best then leadCount = leadCount + 1 else lead = false end
        end
        if not best and first and #out == leadCount then
            for _, t in ipairs(tasks) do
                if t.key == first and Ready(t) then best = t break end
            end
        end
        for _, t in ipairs(best and {} or tasks) do
            if not placed[t.key] and Ready(t) and TALK[t.kind] then
                local near
                if SameNpc(t, last) then
                    near = -1
                elseif here and t.spot and t.spot.mapID == here.mapID then
                    local dx, dy = t.spot.x - here.x, t.spot.y - here.y
                    local d = math.sqrt(dx * dx + dy * dy)
                    if d <= ns.NEARBY then near = d end
                end
                if near and (not best or near < bestCost) then best, bestCost = t, near end
            end
        end
        if not best then
            -- The tier that comes next, and every step ready in it. Only
            -- those are weighed: a later tier never goes first.
            local tier, ready = nil, {}
            for _, t in ipairs(tasks) do
                if not placed[t.key] and Ready(t) then
                    local mine = t.tier or ns.TIER_OUTSIDE
                    if not tier or mine < tier then tier, ready = mine, {} end
                    if mine == tier then ready[#ready + 1] = t end
                end
            end
            if #ready == 1 then
                best = ready[1] -- nothing to weigh it against
            elseif #ready > 1 then
                -- The nearest; at the same cost, the first. Those whose cost
                -- is known, or can't be under some figure, in that order: once
                -- one is found that the rest can't beat, the rest aren't asked.
                local list = {}
                for i, t in ipairs(ready) do
                    local e = { task = t, i = i }
                    if not t.spot then
                        e.cost = (lastKey and t.after[#t.after] == lastKey) and -1 or ns.FAR * 5
                    else
                        e.cost = Known(t)
                    end
                    e.low = e.cost or Floor(t)
                    list[i] = e
                end
                table.sort(list, function(a, b)
                    if a.low ~= b.low then return a.low < b.low end
                    return a.i < b.i
                end)
                local pick
                for _, e in ipairs(list) do
                    if pick and e.low > pick.cost then break end
                    if not e.cost then e.cost = Cost(e.task) end
                    if not pick or e.cost < pick.cost or (e.cost == pick.cost and e.i < pick.i) then pick = e end
                end
                best = pick.task
            end
        end
        if not best then break end
        placed[best.key] = true
        out[#out + 1] = best
        lastKey, last = best.key, best
        if best.spot then pos, posKey, posWorld, posTask = best.spot, keys[best], ns.WorldOf(best.spot), best end
    end
    local fixed = leadCount
    if first ~= nil and out[fixed + 1] ~= nil and out[fixed + 1].key == first then fixed = fixed + 1 end
    out = ns.ImproveOrder(out, fixed, keys,
        { known = EdgeKnown, ask = EdgeAsk, guess = EdgeGuess })
    for _, t in ipairs(tasks) do -- a loop in the data: never lose a task
        if not placed[t.key] then out[#out + 1] = t end
    end
    return out
end
ns.OrderTasks = Order

-- "A", "A and B", "A, B and C"
local function List(names)
    if #names <= 1 then return names[1] or "" end
    return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- Steps one after another at the same person are one step: "Hand in
-- Tramping Paws, pick up Fire Taboo". The first step stands for them all
-- (its spot, key and quest); t.group lists them.
local function Group(tasks)
    local out = {}
    local i = 1
    while i <= #tasks do
        local t = tasks[i]
        local j = i
        -- never "pick up X, hand in X" in one row: something comes between
        local took = {}
        if t.kind == "pickup" then took[t.questID] = true end
        while tasks[j + 1] and SameNpc(t, tasks[j + 1])
            and not (tasks[j + 1].kind == "turnin" and took[tasks[j + 1].questID]) do
            j = j + 1
            if tasks[j].kind == "pickup" then took[tasks[j].questID] = true end
        end
        if j > i then
            local group, parts, has, handed = {}, {}, {}, {}
            for _, q in ipairs(t.forQuests) do has[q] = true end
            for k = i, j do
                local s = tasks[k]
                group[#group + 1] = s
                local v = s.kind == "turnin" and "hand in" or "pick up"
                if not parts[#parts] or parts[#parts].verb ~= v then parts[#parts + 1] = { verb = v, names = {} } end
                -- a chain whose parts share one name: "Hand in X, pick up the next part"
                table.insert(parts[#parts].names, (v == "pick up" and handed[s.questName]) and "the next part" or s.questName)
                if v == "hand in" then handed[s.questName] = true end
                if k > i then
                    for _, q in ipairs(s.forQuests) do
                        if not has[q] then has[q] = true t.forQuests[#t.forQuests + 1] = q end
                    end
                    if s.note then t.note = (t.note and (t.note .. "\n") or "") .. s.note end
                end
            end
            local words = {}
            for _, p in ipairs(parts) do words[#words + 1] = p.verb .. " " .. List(p.names) end
            local title = table.concat(words, ", ")
            t.title = title:sub(1, 1):upper() .. title:sub(2)
            t.group = group
        end
        out[#out + 1] = t
        i = j + 1
    end
    return out
end
ns.GroupTasks = Group

------------------------------------------------------------------ the plan

-- Everything a plan depends on, as a string: the guide only plans again
-- when it changes (the quest log updates on every kill).
function ns.PlanSignature(dungeon, skip)
    local parts = { dungeon or "", ns.PlayerLevel(), ns.PlayerFaction() or "", ns.InInstance() and "in" or "out" }
    local function Quest(id)
        if not id then return end
        parts[#parts + 1] = id .. (ns.TurnedIn(id) and "d" or (ns.InLog(id) and (ns.Complete(id) and "c" or "l") or "-"))
    end
    local function Item(item)
        if type(item) == "table" and item[1] then parts[#parts + 1] = "i" .. item[1] .. "=" .. (ns.ItemCount(item[1]) > 0 and 1 or 0) end
    end
    for _, q in ipairs(ns.DungeonQuests(dungeon)) do
        Quest(q.id)
        Item(q.startItem)
        local chain = ChainOf(q)
        for _, step in ipairs(type(chain) == "table" and chain or {}) do
            if type(step) == "table" and step.id then
                Quest(step.id)
                Item(Details(step.id).startItem)
            end
        end
    end
    for id in pairs(skip or {}) do parts[#parts + 1] = "s" .. id end
    return table.concat(parts, ",")
end

-- skip: { [questID] = true } quests the user left out. first: the key of the
-- step to start with, if it's still there to do (else the nearest).
function ns.BuildPlan(dungeon, skip, first)
    local FDJ = ns.FDJ() or {}
    local data = FDJ.DB and FDJ.DB[dungeon]
    local plan = { dungeon = dungeon, tasks = {}, inside = {}, after = {}, later = {}, have = {}, ready = {}, skipped = {},
        doneCount = 0, total = 0 }
    if type(data) ~= "table" then return plan end
    plan.icon = data.icon
    skip = skip or {}
    local level = ns.PlayerLevel()
    local all, byKey, insideKeys = {}, {}, {}

    for _, q in ipairs(ns.DungeonQuests(dungeon)) do
        local name = q.name or ("Quest " .. q.id)
        plan.total = plan.total + 1
        local prev
        -- each task waits for the one before it in the same quest's chain; a
        -- step two quests share is planned once
        local function add(t)
            local have = byKey[t.key]
            if have then
                have.forQuests[#have.forQuests + 1] = name
                -- one of the dungeon's quests that is also a step in another's chain: a prerequisite
                have.tier = math.min(have.tier or ns.TIER_OUTSIDE, t.tier or ns.TIER_OUTSIDE)
                have.chain = have.chain or t.chain
                prev = have.key
                return
            end
            if prev then t.after[#t.after + 1] = prev end
            t.forQuests[1] = name
            t.mainQuestID = q.id
            all[#all + 1] = t
            byKey[t.key] = t
            prev = t.key
        end

        if ns.TurnedIn(q.id) then
            plan.doneCount = plan.doneCount + 1
        elseif skip[q.id] then
            plan.skipped[#plan.skipped + 1] = { quest = q, name = name }
        elseif ns.InLog(q.id) then
            plan.doneCount = plan.doneCount + 1 -- picked up
            if ns.Complete(q.id) then
                if SaysInside(q.turnin) then
                    plan.inside[#plan.inside + 1] = { quest = q, name = name, title = "Hand in: " .. name, detail = q.turnin, icon = ns.ICONS.turnin }
                else
                    add(NewTask("turnin", q.id, name, { spot = TurnInSpot(q), title = "Hand in: " .. name,
                        detail = q.turnin, handIn = true }))
                    plan.ready[#plan.ready + 1] = { quest = q, name = name }
                end
            else
                plan.have[#plan.have + 1] = { quest = q, name = name, detail = q.objective }
            end
        elseif tonumber(q.requires) and level < tonumber(q.requires) then
            plan.later[#plan.later + 1] = { quest = q, name = name, why = "needs level " .. tonumber(q.requires) }
        else
            local ok, why, afterRun, insideStep = ChainTasks(q, add, level, dungeon)
            local startItem = type(q.startItem) == "table" and q.startItem[1] or nil
            local dropsElsewhere = startItem and ns.ItemCount(startItem) == 0 and not DropsInside(q, data)
                and ItemDropDungeon(q.startItem, dungeon)
            if dropsElsewhere == dungeon then dropsElsewhere = nil end
            if not ok and afterRun then
                -- carries on once the dungeon is done: last, after the run
                plan.after[#plan.after + 1] = { quest = q, name = name, why = why, title = "After the run: " .. name,
                    icon = ns.ICONS.pickup }
                if insideStep then
                    local key = insideStep.itemID or insideStep.title
                    if not insideKeys[key] then
                        insideKeys[key] = true
                        local detail = insideStep.detail and insideStep.detail ~= "" and (insideStep.detail .. " · ") or ""
                        plan.inside[#plan.inside + 1] = { quest = q, name = name, title = insideStep.title,
                            detail = insideStep.title:find(name, 1, true) and (insideStep.detail or "")
                                or (detail .. "leads to " .. name), itemID = insideStep.itemID,
                            icon = insideStep.itemID and ns.ICONS.item or ns.ICONS.objective }
                    end
                end
            elseif not ok then
                plan.later[#plan.later + 1] = { quest = q, name = name, why = why }
            elseif dropsElsewhere then
                plan.later[#plan.later + 1] = { quest = q, name = name,
                    why = ("first %s, from %s"):format(tostring(q.startItem[2] or "its item"), dropsElsewhere) }
            elseif startItem and ns.ItemCount(startItem) > 0 then
                -- the item that starts it is already in the bags (wherever it drops)
                add(NewTask("useitem", q.id, name, { itemID = startItem, main = true,
                    title = "Use " .. tostring(q.startItem[2] or "the item") .. " in your bags", detail = "Starts " .. name }))
            elseif q.startsInDungeon or SaysInside(q.pickup) or (startItem and (DropsInside(q, data)
                or ItemDropDungeon(q.startItem, dungeon) == dungeon)) then
                plan.inside[#plan.inside + 1] = { quest = q, name = name, title = "Pick up inside: " .. name,
                    detail = q.pickup, icon = ns.ICONS.pickup, itemID = type(q.startItem) == "table" and q.startItem[1] or nil }
            elseif startItem then
                local item = q.startItem
                add(NewTask("item", q.id, name, { itemID = startItem, main = true,
                    spot = ns.ValidSpot(q.startMap) and q.startMap or nil,
                    title = "Get: " .. tostring(item[2] or name), detail = (item[4] or q.pickup or "") .. " (starts " .. name .. ")" }))
            else
                add(NewTask("pickup", q.id, name, { spot = StartSpot(q), main = true,
                    title = "Pick up: " .. name, detail = q.pickup }))
            end
        end
        ns.Breathe() -- (a long dungeon's quests, looked up in QuestieDB the first time: not all in one frame)
    end

    -- The entrance, after every pick-up, when there is anything to do inside.
    local needRun = #plan.have > 0 or #plan.inside > 0
    for _, t in ipairs(all) do
        if not t.handIn then needRun = true break end
    end
    if needRun and ns.ValidSpot(data.entrance) then
        local entrance = NewTask("entrance", dungeon, dungeon, { spot = data.entrance, tier = ns.TIER_DUNGEON, icon = data.icon or ns.ICONS.entrance,
            title = "Go to " .. dungeon, detail = data.entrance.detail or data.location })
        for _, t in ipairs(all) do
            if not t.handIn then entrance.after[#entrance.after + 1] = t.key end
        end
        all[#all + 1] = entrance
    end

    plan.tasks = Group(Order(all, first))
    return plan
end
