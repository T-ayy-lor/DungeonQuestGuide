-- Dungeon Quest Guide: shared helpers.
-- Everything about the dungeons (their quests, quest chains, where the quest
-- givers stand, the entrances) comes from ForeverDungeonJournal's data. This
-- addon only reads it. Where the journal has no map spot for a quest giver,
-- QuestieDB's NPC spawns fill in.
local ADDON, ns = ...

ns.SOURCE = "DungeonQuestGuide" -- the journal arrow's source key, and TomTom's "from"

function ns.FDJ()
    return _G.ForeverDungeonJournal_NS
end

-- A game or journal call that may be missing or may fail: nil instead.
function ns.Try(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(f, ...)
    if ok then return a, b, c, d end
    return nil
end

function ns.Print(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffDungeon Quest Guide:|r " .. tostring(msg))
    end
end

------------------------------------------------------------------ Forever's own art

-- Forever's new interface art, named here and drawn by the game (nothing
-- copied): atlas element names, the same pieces Bag Ledger and Skin to Win
-- use. Each falls back to a plain color when the client lacks it.
ns.ART = {
    stone = "bank-frame-background",         -- the bank's stone, tiled behind the window
    inset = "common-insideframe",            -- the bronze frame round the list
    head = "ui-stables-subheader-bg",        -- the band behind headings
    row = "common-button-list-small",
    rowOn = "common-button-list-small-selected",
    slot = "bank-frame-item-slotframe-c60",  -- round an icon
    divider = "bank-divider-c60",
    barBack = "common-stat-bar-heavy-BG",
    barGreen = "common-stat-bar-green",
    barWhite = "common-stat-bar-white",
}

function ns.AtlasInfo(atlas)
    if not (C_Texture and C_Texture.GetAtlasInfo) then return nil end
    local info = ns.Try(C_Texture.GetAtlasInfo, atlas)
    return type(info) == "table" and info or nil
end

-- The atlas on a texture; `slice` keeps that many pixels of its edges
-- unstretched (one number, or { left, top, right, bottom }). An atlas the
-- client doesn't have draws nothing, so it's checked first and the color goes
-- in its place.
function ns.Art(tex, atlas, slice, r, g, b, a)
    local known = ns.AtlasInfo(atlas) ~= nil or not (C_Texture and C_Texture.GetAtlasInfo)
    if known and pcall(tex.SetAtlas, tex, atlas) then
        if slice and tex.SetTextureSliceMargins then
            if type(slice) == "table" then
                pcall(tex.SetTextureSliceMargins, tex, slice[1], slice[2], slice[3], slice[4])
            else
                pcall(tex.SetTextureSliceMargins, tex, slice, slice, slice, slice)
            end
            -- some of the game's art is marked to repeat its middle instead of stretching it: always stretch
            if tex.SetTextureSliceMode then pcall(tex.SetTextureSliceMode, tex, 0) end
        end
        return true
    end
    if r then tex:SetColorTexture(r, g, b, a) end
    return false
end

-- An end-capped bar from an atlas, drawn over `region` as three pieces with the art's own coordinates:
-- left end, stretched middle, right end (`cap` = how many of the art's pixels an end takes; `height` =
-- how tall it's drawn, so the ends keep their shape). The game's own slicing isn't used for it: the bar
-- art (common-stat-bar-heavy-BG) is marked in the game's data to REPEAT its middle, and drew side by
-- side and cut off instead of stretched (seen in game in Bag Ledger, 2026-12-01).
function ns.Capped(owner, layer, region, atlas, cap, height, r, g, b, a)
    local info = ns.AtlasInfo(atlas)
    if not (info and info.file and (info.width or 0) > cap * 2 and (info.height or 0) > 0) then
        local flat = owner:CreateTexture(nil, layer)
        flat:SetAllPoints(region)
        flat:SetColorTexture(r, g, b, a)
        return false
    end
    local l, rt, t, bt = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    local u = (rt - l) * cap / info.width
    local w = cap * height / info.height
    local left, mid, right = owner:CreateTexture(nil, layer), owner:CreateTexture(nil, layer), owner:CreateTexture(nil, layer)
    left:SetTexture(info.file)
    left:SetTexCoord(l, l + u, t, bt)
    left:SetPoint("TOPLEFT", region, "TOPLEFT")
    left:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT")
    left:SetWidth(w)
    right:SetTexture(info.file)
    right:SetTexCoord(rt - u, rt, t, bt)
    right:SetPoint("TOPRIGHT", region, "TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT")
    right:SetWidth(w)
    mid:SetTexture(info.file)
    mid:SetTexCoord(l + u, rt - u, t, bt)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
    mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    return { left = left, mid = mid, right = right }
end

-- The atlas laid side by side over a w x h area whose top left is left, top
-- on the frame (stone looks wrong stretched); the last tiles are cut to fit.
function ns.Tile(frame, atlas, left, top, w, h)
    if type(rawget(frame, "tiles")) ~= "table" then frame.tiles = {} end
    local tiles, used = frame.tiles, 0
    local function Next()
        used = used + 1
        local t = tiles[used]
        if not t then
            t = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
            tiles[used] = t
        end
        t:ClearAllPoints()
        t:Show()
        return t
    end
    local info = ns.AtlasInfo(atlas)
    if not (info and info.file and (info.width or 0) > 0 and (info.height or 0) > 0) then
        local flat = Next()
        flat:SetPoint("TOPLEFT", left, -top)
        flat:SetSize(w, h)
        flat:SetColorTexture(0.07, 0.06, 0.05, 1)
    else
        local l, r, t0, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
        local y = 0
        while y < h - 0.5 do
            local th = math.min(info.height, h - y)
            local x = 0
            while x < w - 0.5 do
                local tw = math.min(info.width, w - x)
                local t = Next()
                t:SetPoint("TOPLEFT", left + x, -(top + y))
                t:SetSize(tw, th)
                t:SetTexture(info.file)
                t:SetTexCoord(l, l + (r - l) * tw / info.width, t0, t0 + (b - t0) * th / info.height)
                x = x + info.width
            end
            y = y + info.height
        end
    end
    for i = used + 1, #tiles do tiles[i]:Hide() end
end

-- A window's stone, kept filling it as it's resized.
function ns.Stone(frame)
    local function Lay()
        ns.Tile(frame, ns.ART.stone, 3, 22, (tonumber(frame:GetWidth()) or 300) - 6, (tonumber(frame:GetHeight()) or 300) - 25)
    end
    Lay()
    if frame.HookScript then frame:HookScript("OnSizeChanged", function() pcall(Lay) end) end
end

-- A sheet: a dark ground with Forever's bronze frame over its edge (drawn
-- above what's put in it). The caller places it.
function ns.Sheet(parent)
    local sheet = CreateFrame("Frame", nil, parent)
    local dark = sheet:CreateTexture(nil, "BACKGROUND", nil, -6)
    dark:SetPoint("TOPLEFT", 3, -3)
    dark:SetPoint("BOTTOMRIGHT", -3, 3)
    dark:SetColorTexture(0.03, 0.025, 0.02, 0.72)
    local edge = CreateFrame("Frame", nil, sheet)
    edge:SetAllPoints()
    if edge.SetFrameLevel and sheet.GetFrameLevel then edge:SetFrameLevel((tonumber(sheet:GetFrameLevel()) or 1) + 40) end
    local border = edge:CreateTexture(nil, "OVERLAY")
    border:SetAllPoints()
    ns.Art(border, ns.ART.inset, 26)
    return sheet
end

-- An icon in Forever's slot frame.
function ns.SlotIcon(parent, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    local slot = parent:CreateTexture(nil, "OVERLAY")
    slot:SetPoint("TOPLEFT", icon, "TOPLEFT", -2, 2)
    slot:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -2)
    ns.Art(slot, ns.ART.slot)
    icon.slot = slot
    return icon
end

------------------------------------------------------------------ the character

function ns.PlayerFaction()
    local f = ns.Try(UnitFactionGroup, "player")
    if f == "Alliance" or f == "Horde" then return f end
    return nil
end

function ns.PlayerLevel()
    return tonumber(ns.Try(UnitLevel, "player")) or 1
end

function ns.InInstance()
    local inside, kind = ns.Try(IsInInstance)
    return inside == true and (kind == "party" or kind == "raid")
end

function ns.ItemCount(itemID)
    if type(itemID) ~= "number" then return 0 end
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    return tonumber(ns.Try(count, itemID)) or 0
end

------------------------------------------------------------------ quest state

function ns.TurnedIn(id)
    if not id then return false end
    local FDJ = ns.FDJ()
    if FDJ and FDJ.QuestTurnedIn then return ns.Try(FDJ.QuestTurnedIn, id) == true end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        return ns.Try(C_QuestLog.IsQuestFlaggedCompleted, id) == true
    end
    return ns.Try(IsQuestFlaggedCompleted, id) == true
end

function ns.InLog(id)
    if not id then return false end
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local index = ns.Try(C_QuestLog.GetLogIndexForQuestID, id)
        if index and index > 0 then return true end
    end
    if GetQuestLogIndexByID then
        local index = ns.Try(GetQuestLogIndexByID, id)
        if index and index > 0 then return true end
    end
    return false
end

-- In the log with every objective done (ready to hand in).
function ns.Complete(id)
    if not ns.InLog(id) then return false end
    if C_QuestLog and C_QuestLog.IsComplete then
        return ns.Try(C_QuestLog.IsComplete, id) == true
    end
    return ns.Try(IsQuestComplete, id) == true
end

------------------------------------------------------------------ names and places

-- "Rahauro, Elder Rise, Thunder Bluff" -> "rahauro" (as the journal reads it)
function ns.NpcName(text)
    if type(text) ~= "string" then return nil end
    local name = text:match("^([^,(]+)")
    name = name and name:gsub("^%s+", ""):gsub("%s+$", ""):lower()
    if not name or name == "" then return nil end
    return name
end

local function NpcOf(loc)
    if type(loc) ~= "table" or not loc.mapID then return nil end
    local name = loc.targetName
    if type(name) ~= "string" or name == "" then
        local label = loc.label
        if type(label) ~= "string" then return nil end
        name = label:match("^(.-)%s+\226\128\148") or label:match("^([^,]+)") or label
    end
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    return name ~= "" and name:lower() or nil
end

-- Every NPC the journal has a map spot for, by name (built once).
local npcSpots
function ns.NpcSpot(name)
    if type(name) ~= "string" then return nil end
    if not npcSpots then
        npcSpots = {}
        local FDJ = ns.FDJ() or {}
        local function Add(loc)
            local npc = NpcOf(loc)
            if npc and not npcSpots[npc] then npcSpots[npc] = loc end
        end
        for _, loc in ipairs(FDJ.TURNIN_SPOTS or {}) do Add(loc) end
        for _, loc in pairs(FDJ.QUEST_START_MAPS or {}) do Add(loc) end
        for _, details in pairs(FDJ.QUEST_PREREQ_DETAILS or {}) do
            if type(details) == "table" then Add(details.map); Add(details.turninMap) end
        end
    end
    if npcSpots[name] then return npcSpots[name] end
    -- With or without a title in front ("Hamuul Runetotem" / "Arch Druid
    -- Hamuul Runetotem"), only when exactly one NPC fits.
    local hit, count = nil, 0
    for key, loc in pairs(npcSpots) do
        if (#key > #name and key:sub(-(#name + 1)) == " " .. name)
            or (#name > #key and name:sub(-(#key + 1)) == " " .. key) then
            hit, count = loc, count + 1
        end
    end
    return count == 1 and hit or nil
end

function ns.ValidSpot(spot)
    return type(spot) == "table" and tonumber(spot.mapID) ~= nil
        and tonumber(spot.x) ~= nil and tonumber(spot.y) ~= nil
        and spot.x > 0 and spot.y > 0 and spot.x < 1 and spot.y < 1
end

------------------------------------------------------------------ QuestieDB fallback

-- QuestieDB keeps its area -> map tables as Lua source ("return {...}") until
-- something compiles them; a table if Questie already has.
local zoneTables = {}
local function ZoneTable(private, field)
    local t = zoneTables[field]
    if t ~= nil then return t or nil end
    local value = private[field]
    if type(value) == "string" then
        local compile = _G.loadstring or load
        local chunk = compile and compile(value)
        local ok, result = false, nil
        if chunk then ok, result = pcall(chunk) end
        value = ok and result or nil
    end
    zoneTables[field] = type(value) == "table" and value or false
    return zoneTables[field] or nil
end

local function QuestieZoneMap(areaID)
    local lib = _G.LibQuestieDB
    local support = lib and lib.Support and ns.Try(lib.Support.Get, "ZoneDB")
    local private = type(support) == "table" and type(support.private) == "table" and support.private
    if not private then return nil end
    -- the overrides first: 0 there means "no map" (the Deeprun Tram)
    local override = ZoneTable(private, "areaIdToUiMapIdOverride")
    local map = override and override[areaID]
    if map == nil then
        local main = ZoneTable(private, "areaIdToUiMapId")
        map = main and main[areaID]
    end
    map = tonumber(map)
    return map and map > 0 and map or nil
end

-- The first spawn of an NPC or object in QuestieDB, as a journal-style spot.
local function QuestieSpawn(kind, id)
    local lib = _G.LibQuestieDB
    local entity = lib and lib[kind]
    if not (entity and entity.Get) then return nil end
    local spawns = ns.Try(entity.Get, id, "spawns")
    local name = ns.Try(entity.Get, id, "name")
    if type(spawns) ~= "table" then return nil end
    for areaID, list in pairs(spawns) do
        local first = type(list) == "table" and list[1]
        local mapID = QuestieZoneMap(areaID)
        if mapID and type(first) == "table" and tonumber(first[1]) and tonumber(first[2]) then
            local spot = { mapID = mapID, x = first[1] / 100, y = first[2] / 100,
                label = type(name) == "string" and name or nil, targetName = type(name) == "string" and name or nil,
                fromQuestie = true }
            if ns.ValidSpot(spot) then return spot end
        end
    end
    return nil
end

-- field: "startedBy" or "finishedBy" -> { {npcIDs}, {objectIDs}, {itemIDs} }
function ns.QuestieSpot(questID, field)
    local lib = _G.LibQuestieDB
    if not (lib and lib.Quest and lib.Quest.Get and questID) then return nil end
    local by = ns.Try(lib.Quest.Get, questID, field)
    if type(by) ~= "table" then return nil end
    for _, npcID in ipairs(type(by[1]) == "table" and by[1] or {}) do
        local spot = QuestieSpawn("Npc", npcID)
        if spot then return spot end
    end
    for _, objectID in ipairs(type(by[2]) == "table" and by[2] or {}) do
        local spot = QuestieSpawn("Object", objectID)
        if spot then return spot end
    end
    return nil
end

------------------------------------------------------------------ quest areas (QuestieDB)

-- Every spawn of an NPC or object, as {mapID, x, y, name} (0-1 map units).
local function AllSpawns(kind, id, out, cap)
    local lib = _G.LibQuestieDB
    local entity = lib and lib[kind]
    if not (entity and entity.Get) then return end
    local spawns = ns.Try(entity.Get, id, "spawns")
    if type(spawns) ~= "table" then return end
    local name = ns.Try(entity.Get, id, "name")
    for areaID, list in pairs(spawns) do
        local mapID = QuestieZoneMap(areaID)
        if mapID and type(list) == "table" then
            for _, p in ipairs(list) do
                if #out >= cap then return end
                local x, y = type(p) == "table" and tonumber(p[1]), type(p) == "table" and tonumber(p[2])
                if x and y and x > 0 and y > 0 and x < 100 and y < 100 then
                    out[#out + 1] = { mapID, x / 100, y / 100, type(name) == "string" and name or nil }
                end
            end
        end
    end
end

-- A spawn list straight from the quest ({[areaID] = {{x, y}, ...}}).
local function ListSpawns(spawns, name, out, cap)
    if type(spawns) ~= "table" then return end
    for areaID, list in pairs(spawns) do
        local mapID = QuestieZoneMap(areaID)
        if mapID and type(list) == "table" then
            for _, p in ipairs(list) do
                if #out >= cap then return end
                local x, y = type(p) == "table" and tonumber(p[1]), type(p) == "table" and tonumber(p[2])
                if x and y and x > 0 and y > 0 and x < 100 and y < 100 then
                    out[#out + 1] = { mapID, x / 100, y / 100, name }
                end
            end
        end
    end
end

-- Instance and micro maps (a cave's own map) don't take an arrow: the zone's do.
local function OutdoorMap(mapID)
    if not (C_Map and C_Map.GetMapInfo) then return true end
    local info = ns.Try(C_Map.GetMapInfo, mapID)
    if type(info) ~= "table" or not info.mapType then return true end
    return info.mapType ~= 4 -- Enum.UIMapType.Dungeon
end

-- Where a quest's objectives are done (the mobs to kill, the things to use,
-- where its items drop, the place to explore): the thickest cluster of their
-- spawns, as a journal-style spot. nil when QuestieDB has none.
local CAP, RADIUS = 600, 0.06
local areaCache, areaPoints = {}, {}
function ns.QuestieAreaSpot(questID)
    if not questID then return nil end
    if areaCache[questID] ~= nil then return areaCache[questID] or nil end
    local lib = _G.LibQuestieDB
    local Quest = lib and lib.Quest
    if not (Quest and Quest.Get) then return nil end -- not cached: QuestieDB may come later
    local points = {}
    local trigger = ns.Try(Quest.Get, questID, "triggerEnd")
    if type(trigger) == "table" then ListSpawns(trigger[2], type(trigger[1]) == "string" and trigger[1] or nil, points, CAP) end
    local objectives = ns.Try(Quest.Get, questID, "objectives")
    local source = ns.Try(Quest.Get, questID, "sourceItemId")
    if type(objectives) == "table" then
        for _, row in ipairs(type(objectives[1]) == "table" and objectives[1] or {}) do
            if type(row) == "table" and tonumber(row[1]) then AllSpawns("Npc", row[1], points, CAP) end
        end
        for _, row in ipairs(type(objectives[5]) == "table" and objectives[5] or {}) do
            if type(row) == "table" then
                if tonumber(row[2]) then AllSpawns("Npc", row[2], points, CAP) end
                for _, id in ipairs(type(row[1]) == "table" and row[1] or {}) do AllSpawns("Npc", id, points, CAP) end
            end
        end
        for _, row in ipairs(type(objectives[2]) == "table" and objectives[2] or {}) do
            if type(row) == "table" and tonumber(row[1]) then AllSpawns("Object", row[1], points, CAP) end
        end
        local Item = lib.Item
        for _, row in ipairs(type(objectives[3]) == "table" and objectives[3] or {}) do
            local itemID = type(row) == "table" and tonumber(row[1])
            -- the item the quest hands you (a letter to deliver) is no objective
            if itemID and itemID ~= source and Item and Item.Get then
                local npcs = ns.Try(Item.Get, itemID, "npcDrops")
                for i, id in ipairs(type(npcs) == "table" and npcs or {}) do
                    if i > 25 then break end
                    AllSpawns("Npc", id, points, CAP)
                end
                local objects = ns.Try(Item.Get, itemID, "objectDrops")
                for i, id in ipairs(type(objects) == "table" and objects or {}) do
                    if i > 25 then break end
                    AllSpawns("Object", id, points, CAP)
                end
            end
        end
    end
    local extra = ns.Try(Quest.Get, questID, "extraObjectives")
    for _, row in ipairs(type(extra) == "table" and extra or {}) do
        if type(row) == "table" then ListSpawns(row[1], type(row[3]) == "string" and row[3] or nil, points, CAP) end
    end

    -- The map with the most spawns (an outdoor one if there is any), then
    -- the spawn with the most others close by; the area is their middle.
    local byMap, outdoor = {}, {}
    for _, p in ipairs(points) do
        local list = byMap[p[1]]
        if not list then
            list = {}
            byMap[p[1]] = list
            outdoor[p[1]] = OutdoorMap(p[1])
        end
        list[#list + 1] = p
    end
    local best
    for mapID, list in pairs(byMap) do
        local b = best and byMap[best]
        if not best or (outdoor[mapID] and not outdoor[best])
            or (outdoor[mapID] == outdoor[best] and (#list > #b or (#list == #b and mapID < best))) then
            best = mapID
        end
    end
    local list = best and byMap[best]
    if not list then
        areaCache[questID] = false
        return nil
    end
    areaPoints[questID] = list
    local r2 = RADIUS * RADIUS
    local center, near
    for _, p in ipairs(list) do
        local count = 0
        for _, o in ipairs(list) do
            local dx, dy = p[2] - o[2], p[3] - o[3]
            if dx * dx + dy * dy <= r2 then count = count + 1 end
        end
        if not near or count > near then center, near = p, count end
    end
    local sx, sy, n, names, seen = 0, 0, 0, {}, {}
    for _, o in ipairs(list) do
        local dx, dy = center[2] - o[2], center[3] - o[3]
        if dx * dx + dy * dy <= r2 then
            sx, sy, n = sx + o[2], sy + o[3], n + 1
            if o[4] and not seen[o[4]] and #names < 3 then seen[o[4]] = true names[#names + 1] = o[4] end
        end
    end
    local spot = { mapID = best, x = sx / n, y = sy / n, fromQuestie = true, area = true, markerType = "location",
        label = "Quest area" .. (#names > 0 and (": " .. table.concat(names, ", ")) or "") }
    if not ns.ValidSpot(spot) then spot = nil end
    areaCache[questID] = spot or false
    return spot
end

-- Every spawn on the quest area's map ({ mapID, x, y, name }), nil when
-- QuestieDB has none.
function ns.QuestieAreaPoints(questID)
    if not ns.QuestieAreaSpot(questID) then return nil end
    return areaPoints[questID]
end

------------------------------------------------------------------ distance

local function WorldPos(spot)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local continent, pos = ns.Try(C_Map.GetWorldPosFromMapPos, spot.mapID, CreateVector2D(spot.x, spot.y))
    if not continent or type(pos) ~= "table" then return nil end
    local x, y = pos.x, pos.y
    if (x == nil or y == nil) and pos.GetXY then x, y = pos:GetXY() end
    return continent, x, y
end
ns.WorldPos = WorldPos

-- Where the character stands, as a spot (nil inside instances and the like).
function ns.PlayerSpot()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local map = ns.Try(C_Map.GetBestMapForUnit, "player")
    if not map then return nil end
    local pos = ns.Try(C_Map.GetPlayerMapPosition, map, "player")
    if type(pos) ~= "table" then return nil end
    local x, y = pos.x, pos.y
    if (x == nil or y == nil) and pos.GetXY then x, y = pos:GetXY() end
    local spot = { mapID = map, x = x, y = y }
    return ns.ValidSpot(spot) and spot or nil
end

-- Yards in a straight line between two spots on one continent (from = nil:
-- from the character); nil when it can't be told.
function ns.Yards(from, to)
    from = from or ns.PlayerSpot()
    if not (from and to) then return nil end
    local c1, x1, y1 = WorldPos(from)
    local c2, x2, y2 = WorldPos(to)
    if not (c1 and c2 and c1 == c2 and x1 and x2 and y1 and y2) then return nil end
    local dx, dy = x1 - x2, y1 - y2
    return math.sqrt(dx * dx + dy * dy)
end

-- Yards from the character to the nearest of these points ({ mapID, x, y }),
-- nil when it can't be told. Their world positions are kept on them.
function ns.NearestYards(points)
    local me = ns.PlayerSpot()
    local c, px, py
    if me then c, px, py = WorldPos(me) end
    if not (c and px and py) then return nil end
    local best
    for _, p in ipairs(points) do
        if p.wc == nil then
            local wc, wx, wy = WorldPos({ mapID = p[1], x = p[2], y = p[3] })
            p.wc, p.wx, p.wy = (wc and wx and wy) and wc or false, wx, wy
        end
        if p.wc == c then
            local dx, dy = p.wx - px, p.wy - py
            local d = math.sqrt(dx * dx + dy * dy)
            if not best or d < best then best = d end
        end
    end
    return best
end

local FAR = 1e7
ns.FAR = FAR
-- Yards from one spot to another (from = nil: from the character). The
-- journal's way finder first (flight paths, boats, the hearthstone), else
-- the straight line, else "far".
-- The journal's way finder is dear: a far place is a search over every boat
-- and zeppelin, each leg weighing flights and counting zone borders
-- (thousands of map lookups for one answer). A plan that asked it for every
-- pair of steps, again at every zone border, froze the game for seconds. So
-- it's asked as little as can be (ns.CostFloor), its answers are kept
-- (Plan.lua), and the asking is spread over frames (ns.Breathe).
function ns.Cost(from, to)
    local FDJ = ns.FDJ()
    if FDJ and FDJ.WayCost then
        local cost = ns.Try(FDJ.WayCost, from, to)
        if type(cost) == "number" then return cost end
    end
    from = from or ns.PlayerSpot()
    if not from then return FAR end
    if from.mapID == to.mapID then
        -- same map: map units are good enough to compare
        local dx, dy = from.x - to.x, from.y - to.y
        return math.sqrt(dx * dx + dy * dy) * 1000
    end
    local c1, x1, y1 = WorldPos(from)
    local c2, x2, y2 = WorldPos(to)
    if c1 and c2 and c1 == c2 and x1 and x2 then
        local dx, dy = x1 - x2, y1 - y2
        return math.sqrt(dx * dx + dy * dy)
    end
    return FAR
end

-- Where a spot is in the world, { continent, x, y } (spot = nil: where the
-- character stands, never kept); nil when it can't be told.
local worlds, worldCount = {}, 0
function ns.WorldOf(spot)
    if not spot then
        local me = ns.PlayerSpot()
        if not me then return nil end
        local c, x, y = WorldPos(me)
        return (c and x and y) and { c, x, y } or nil
    end
    local key = spot.mapID .. ":" .. spot.x .. ":" .. spot.y
    local w = worlds[key]
    if not w then
        local c, x, y = WorldPos(spot)
        if not (c and x and y) then return nil end
        w = { c, x, y }
        if worldCount >= 5000 then worlds, worldCount = {}, 0 end
        worlds[key], worldCount = w, worldCount + 1
    end
    return w
end

function ns.ForgetWorlds() worlds, worldCount = {}, 0 end -- (the tests' stand-in worlds change; the game's doesn't)

-- A figure ns.Cost is never under, from the straight line alone, so a place
-- whose floor is already over the best cost found needn't be asked about.
-- By the journal's own rules: under 500 yards the way is the walk; farther,
-- never quicker than flying the straight line (2.5 times walking pace);
-- another continent is a boat or zeppelin at least. A little under each, to
-- be safe. from: ns.WorldOf's answer. 0: nothing to go by, so ask.
ns.FLY_MIN, ns.FLY_SPEED, ns.RIDE_FLOOR = 500, 2.5, 1000
function ns.CostFloor(from, to)
    local FDJ = ns.FDJ()
    if not (FDJ and FDJ.WayCost) then return 0 end -- (ns.Cost is the straight line then: cheap)
    local b = from and ns.WorldOf(to)
    if not b then return 0 end
    if from[1] ~= b[1] then return ns.RIDE_FLOOR end
    local dx, dy = from[2] - b[2], from[3] - b[3]
    local yards = math.sqrt(dx * dx + dy * dy)
    if yards < ns.FLY_MIN then return yards * 0.8 end
    return yards / ns.FLY_SPEED * 0.9
end

-- A guess at ns.Cost from the straight line alone, asking nothing, to
-- propose a better order (Plan.lua checks it with the journal before using
-- it): under 500 yards the walk; farther, the walk or a flight, whichever is
-- less (a flight counted as 2.5 times walking pace plus 400 yards of getting
-- to and from flight masters); another continent 2,000. nil: can't tell.
ns.FLY_GUESS, ns.RIDE_GUESS = 400, 2000
function ns.CostGuess(from, to)
    local b = from and ns.WorldOf(to)
    if not b then return nil end
    if from[1] ~= b[1] then return ns.RIDE_GUESS end
    local dx, dy = from[2] - b[2], from[3] - b[3]
    local yards = math.sqrt(dx * dx + dy * dy)
    if yards < ns.FLY_MIN then return yards end
    return math.min(yards, yards / ns.FLY_SPEED + ns.FLY_GUESS)
end

-- The hearthstone in the bags and off cooldown: from where the character
-- stands the journal then weighs hearthing first, which no straight line
-- says anything about.
ns.HEARTHSTONE = 6948
function ns.HearthReady()
    if ns.ItemCount(ns.HEARTHSTONE) < 1 then return false end
    local cooldown = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if type(cooldown) ~= "function" then return true end
    local ok, start, duration, enable = pcall(cooldown, ns.HEARTHSTONE)
    if not ok then return true end
    if type(issecretvalue) == "function" and (issecretvalue(start) or issecretvalue(duration) or issecretvalue(enable)) then
        return true
    end
    start, duration = tonumber(start) or 0, tonumber(duration) or 0
    if enable == 0 or enable == false then return false end
    if start == 0 or duration <= 1.5 then return true end
    return start + duration - ((GetTime and GetTime()) or 0) <= 0
end

-- Costs from where the character stands, kept while they stay within HERE
-- yards (and for a minute at most): a quest picked up and another handed in
-- at the same spot plan twice, and ask once. Returns the costs kept (by the
-- spot's key), where the character is (ns.WorldOf) and whether the
-- hearthstone is ready.
ns.HERE, ns.HERE_FOR = 100, 60
local here = { costs = {} }
function ns.FromHere()
    local w = ns.WorldOf(nil)
    local hearth = ns.HearthReady()
    local now = GetTime and tonumber(ns.Try(GetTime))
    local key = w and now and (w[1] .. ":" .. math.floor(w[2] / ns.HERE) .. ":" .. math.floor(w[3] / ns.HERE)
        .. (hearth and ":h" or "")) or nil
    if not key or key ~= here.key or now - here.at > ns.HERE_FOR then
        here = { key = key, at = now, costs = {} }
    end
    return here.costs, w, hearth
end
function ns.ClearFromHere() here = { costs = {} } end

-- How many flight points the journal has seen this character know: more of
-- them, and the costs kept are out of date.
function ns.FlightsKnown()
    local FDJ = ns.FDJ()
    local found = FDJ and ns.Try(FDJ.FoundFlightNames)
    local n = 0
    if type(found) == "table" then
        for _ in pairs(found) do n = n + 1 end
    end
    return n
end

-- A plan is worked out a little a frame (Guide.lua): called after each dear
-- step, this gives the frame back once its share of time is used up. A plan
-- asked for directly (no share set) never stops here.
function ns.Breathe()
    local deadline = ns.planDeadline
    if deadline and type(debugprofilestop) == "function" and debugprofilestop() >= deadline then
        coroutine.yield()
    end
end
