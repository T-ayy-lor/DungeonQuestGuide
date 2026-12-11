-- Dungeon Quest Guide: the running guide. Keeps the plan up to date as
-- quests are picked up and handed in, and points the way to the step the
-- character is on: the Dungeon Journal's own arrow and a TomTom waypoint
-- (with TomTom's arrow), each of which can be switched off.
local ADDON, ns = ...

local Guide = {}
ns.Guide = Guide

function ns.DB()
    DungeonQuestGuideDB = type(DungeonQuestGuideDB) == "table" and DungeonQuestGuideDB or {}
    local db = DungeonQuestGuideDB
    if db.journalArrow == nil then db.journalArrow = true end
    if db.tomtom == nil then db.tomtom = true end
    if db.autoAccept == nil then db.autoAccept = true end
    db.dockArrow = nil -- (the arrow on top of the window: gone 2026-12-07, the arrow stays where the journal keeps it)
    return db
end

function ns.CharDB()
    DungeonQuestGuideCharDB = type(DungeonQuestGuideCharDB) == "table" and DungeonQuestGuideCharDB or {}
    local db = DungeonQuestGuideCharDB
    -- Quests can no longer be left out (2026-12-06: a right-click took steps away by
    -- accident, with no clear way back): anything left out before comes back.
    db.skip = nil
    return db
end

function ns.HasTomTom()
    return type(_G.TomTom) == "table" and type(_G.TomTom.AddWaypoint) == "function"
end

Guide.plan, Guide.current, Guide.focusKey = nil, nil, nil

function Guide.Active()
    return ns.CharDB().active
end

------------------------------------------------------------------ the arrows

local tomtomUID, pointedKey

-- One arrow on screen: while the journal's arrow leads, the TomTom waypoint is
-- a map and minimap pin only, and TomTom's own arrow stays off it.
local function JournalLeads()
    local FDJ = ns.FDJ()
    return ns.DB().journalArrow and FDJ and FDJ.FollowWaypoint and true or false
end

-- The journal's own key for a followed spot (Systems/MapMarkers.lua), to tell
-- "hidden by a right-click or on arrival" from anything else.
local function JournalKey(spot, kind)
    return string.format("%s|%.4f|%.4f", tostring(spot.mapID), tonumber(spot.x) or 0, tonumber(spot.y) or 0)
        .. (kind == "turnin" and "|in" or "|up") .. (spot.useItem and "|use" or "")
end
local followed -- the journal's key for what it was last handed
local aimAt -- the point ahead on the way that was handed over instead of the step (nil: the step itself)
local function HiddenInJournal()
    local char = _G.ForeverDungeonJournalCharacterDB
    local done = type(char) == "table" and type(char.arrowDone) == "table" and char.arrowDone[ns.SOURCE]
    return done ~= nil and done == followed
end

-- TomTom can still move its arrow onto the pin by itself ("set to next
-- closest waypoint"): take it off again. The user's own waypoints are left
-- alone. Also noted: whether TomTom's arrow is on its corpse waypoint.
Guide.tomtomOnCorpse = false
local watchingTomTom
local function WatchTomTomArrow()
    if watchingTomTom or not ns.HasTomTom() then return end
    local TomTom = _G.TomTom
    if type(TomTom.RegisterCallback) ~= "function" then return end
    watchingTomTom = true
    local owner = {}
    ns.Try(TomTom.RegisterCallback, owner, "ArrowTargetChanged", function(_, uid)
        local onCorpse = type(uid) == "table" and uid.corpse == true
        if onCorpse ~= Guide.tomtomOnCorpse then
            Guide.tomtomOnCorpse = onCorpse
            -- not from inside TomTom's own arrow change
            if C_Timer and C_Timer.After then C_Timer.After(0, function() Guide.CheckArrow() end) end
        end
        if not (uid and uid == tomtomUID and JournalLeads()) then return end
        local function Off()
            -- still ours (a listener may have moved it on meanwhile)
            if uid == tomtomUID and TomTom.ClearCrazyArrowPoint then
                ns.Try(TomTom.ClearCrazyArrowPoint, TomTom, false)
            end
        end
        -- not from inside TomTom's own arrow change
        if C_Timer and C_Timer.After then C_Timer.After(0, Off) else Off() end
    end)
end

-- Dead, with TomTom's arrow on its corpse waypoint ("Automatically set a
-- waypoint when I die", on unless unticked): the guide's arrow and pin go
-- until alive again. Only once that arrow is really there: dead in a
-- dungeon, TomTom finds no corpse on the map outside and sets none, and
-- Feign Death sets none either; the guide's arrow then stays (the journal
-- turns it into "Your corpse").
-- Left up, the journal's arrow on the guide's step turned into its own
-- "Your corpse" arrow right under TomTom's (the user, 2026-11-23: "the tom
-- tom corpse waypoint should take prio ... just turn dungeon quest off while
-- dead and then back on on revive"). Without TomTom's corpse arrow the
-- guide's stays: the journal's "Your corpse" is then the only way back.
local function TomTomCorpseArrow()
    if not (ns.HasTomTom() and Guide.tomtomOnCorpse) then return false end
    local db = _G.TomTom.db
    local profile = type(db) == "table" and type(db.profile) == "table" and db.profile or {}
    local general, arrow = profile.general, profile.arrow
    if type(general) == "table" and general.corpse_arrow == false then return false end
    if type(arrow) == "table" and arrow.enable == false then return false end -- (no arrow drawn)
    return true -- (TomTom's defaults: both on)
end
local function Dead()
    if type(UnitIsDeadOrGhost) ~= "function" then return false end
    local ok, dead = pcall(UnitIsDeadOrGhost, "player")
    if not ok or (type(issecretvalue) == "function" and issecretvalue(dead)) then return false end
    return dead == true
end
Guide.deadOff = false
local function DeadOff() return Dead() and TomTomCorpseArrow() end

-- (The arrow and pin stay while the window is closed. A version that took
-- them away with the window lasted a day: the user, "actually i need the
-- arrow to be able to exist outside of ui". Only turning the guide off, the
-- minimap button's right-click, takes them away.)
Guide.WatchTomTomArrow = WatchTomTomArrow

local function ClearArrows()
    local FDJ = ns.FDJ()
    if FDJ and FDJ.FollowWaypoint then ns.Try(FDJ.FollowWaypoint, ns.SOURCE, nil) end
    if tomtomUID and ns.HasTomTom() then ns.Try(_G.TomTom.RemoveWaypoint, _G.TomTom, tomtomUID) end
    tomtomUID, pointedKey, followed, aimAt = nil, nil, nil, nil
end
Guide.ClearArrows = ClearArrows

-- The journal's arrow goes straight to the step, never along its roads (the
-- user, 480 yards from a hand-in with the arrow 751 yards round by the road:
-- "i dont want it to direct to road. direct to quest turn in"). A spot the
-- journal is told is swum to (its "swim" flag, Way.SwimStraight) is the one
-- way to have that: it then walks the straight line whenever the character
-- is in the spot's zone and within 1,000 yards. From farther off in the same
-- zone (up to STRAIGHT_FAR) the journal is handed a point on the straight
-- line STEP yards ahead instead: under 500 yards the journal weighs no flight
-- (the user, 1,170 yards from Menethil Harbor in the Wetlands, sent to fly
-- from Ironforge: "definitely faster to just walk"). Its arrow then says the
-- yards to that point. The point is handed over anew only once it is nearly
-- reached (AHEAD_NEAR yards) or left behind (AHEAD_FAR, still under the
-- journal's 500): every new target makes the journal start its arrow over
-- (the user: "the arrow trying to update itself too much"), so about every
-- 300 yards walked, not every 100. From another zone, or farther, the journal
-- still finds the way (roads, flights, boats).
-- Not in the three Stranglethorn ruins the journal knows wall by wall
-- (FDJ.WALKGRIDS, world yards on continent 0): a straight line there runs
-- into walls, and the journal's own way round them is only taken without the
-- swim flag.
Guide.SWIM_NEAR, Guide.STRAIGHT_FAR, Guide.STEP = 950, 2500, 450
Guide.AHEAD_NEAR, Guide.AHEAD_FAR = 150, 490
local WALLED = {
    { -11812.5, 500.0, 87, 96 },     -- Ruins of Zul'Kunda
    { -12141.6667, 187.5, 74, 75 },  -- Bal'lal Ruins
    { -12445.8333, 241.6667, 214, 168 }, -- Vile Reef coast
}
local CELL = 4.166667
local function Walled(spot)
    local c, x, y = ns.WorldPos(spot)
    if c ~= 0 or not (x and y) then return false end
    for _, g in ipairs(WALLED) do
        if x >= g[1] and x < g[1] + CELL * g[3] and y >= g[2] and y < g[2] + CELL * g[4] then return true end
    end
    return false
end
ns.Walled = Walled

-- Where to point the journal for this spot: the spot itself (swim: straight
-- there), or a point on the straight line ahead (and where the character
-- stood when it was worked out).
local function JournalAim(spot)
    if Walled(spot) then return spot, false end
    local me = ns.PlayerSpot()
    if not (me and me.mapID == spot.mapID) then return spot, true end
    local yards = ns.Yards(me, spot)
    if not yards or yards <= Guide.SWIM_NEAR or yards > Guide.STRAIGHT_FAR then return spot, true end
    local t = Guide.STEP / yards
    return { x = me.x + (spot.x - me.x) * t, y = me.y + (spot.y - me.y) * t }, true, me
end

-- In the quest area of a "Do:" step (within IN yards of any of its mobs,
-- objects or drop spots), no arrow: the area's spot is only the middle of
-- its thickest cluster, which pointed 600 yards off with the gnolls all
-- round. Out again past OUT yards from all of them, the arrow is back. A
-- click on the step brings it back there too (Guide.Focus). Not while on a
-- flight: flying over the area is no reason to lose the arrow.
Guide.AREA_IN, Guide.AREA_OUT = 200, 300
Guide.inArea = false
local arrowWanted -- the step a click asked an arrow for, quest area or not
local function OnTaxi()
    if type(UnitOnTaxi) ~= "function" then return false end
    local ok, on = pcall(UnitOnTaxi, "player")
    return ok and on == true
end
local function InArea(task)
    if not (task and task.kind == "objective" and task.spot) or ns.InInstance() then return false end
    if arrowWanted == task.key then return false end
    if OnTaxi() then return Guide.inArea end -- (as it was until landed)
    local points = task.spot.area and ns.QuestieAreaPoints(task.questID)
    local yards
    if points then yards = ns.NearestYards(points) else yards = ns.Yards(nil, task.spot) end
    if not yards then return false end
    return yards <= (Guide.inArea and Guide.AREA_OUT or Guide.AREA_IN)
end

-- A left-click on the journal's arrow, while it points for the guide, opens
-- the guide's window (the user: "i want clicking the arrow to open the dQG
-- ui"). The journal's own left-click shows the spot on the world map; a map
-- that click brought up is closed again, so the window is what's seen. The
-- journal's files are never touched: its button's click is hooked (after its
-- own handler: a secure button stays secure), once.
function Guide.OurArrow()
    local FDJ = ns.FDJ()
    if not (FDJ and type(FDJ.WaypointArrowTarget) == "function") then return false end
    local _, source = ns.Try(FDJ.WaypointArrowTarget)
    return source == ns.SOURCE
end

function Guide.ArrowClicked(arrow, button, mapWasShown)
    if button ~= "LeftButton" or not Guide.Active() or not Guide.OurArrow() then return false end
    if arrow.fdjDragging then return false end
    local now = GetTime and ns.Try(GetTime) or 0
    if now - (tonumber(arrow.fdjDragEnd) or -10) <= 0.3 then return false end -- (let go after a drag)
    if ns.UI then ns.UI.ShowWindow("guide") end
    local map = _G.WorldMapFrame
    if map and not mapWasShown then
        local function Shut()
            if map:IsShown() and not (InCombatLockdown and InCombatLockdown()) then
                if HideUIPanel then HideUIPanel(map) else map:Hide() end
            end
        end
        Shut()
        if C_Timer and C_Timer.After then C_Timer.After(0, Shut) end
    end
    return true
end

function Guide.HookArrow()
    local arrow = _G.ForeverDungeonJournalArrow
    if not arrow or arrow.dqgHooked or not arrow.HookScript then return end
    arrow.dqgHooked = true
    local mapWasShown
    local function Before() mapWasShown = _G.WorldMapFrame and _G.WorldMapFrame:IsShown() or false end
    local function After(self, button) ns.Try(Guide.ArrowClicked, self, button, mapWasShown) end
    -- the journal's handler is PostClick on its secure button, else OnClick
    if arrow:GetScript("PostClick") then
        arrow:HookScript("PreClick", Before)
        arrow:HookScript("PostClick", After)
    else
        arrow:HookScript("OnMouseDown", Before)
        arrow:HookScript("OnClick", After)
    end
    arrow:HookScript("OnEnter", function(self)
        if Guide.Active() and Guide.OurArrow() and GameTooltip and GameTooltip:GetOwner() == self then
            GameTooltip:AddLine("Click: open Dungeon Quest Guide", 0.5, 1, 0.5)
            GameTooltip:Show()
        end
    end)
end

-- Hand the journal the step (or the point ahead on the way to it).
local function Follow(task)
    local FDJ = ns.FDJ()
    if not (ns.DB().journalArrow and FDJ and FDJ.FollowWaypoint) then
        followed, aimAt = nil, nil
        return
    end
    local spot = task.spot
    local aim, swim, from = JournalAim(spot)
    local copy = {}
    for k, v in pairs(spot) do copy[k] = v end
    copy.label = spot.label or task.detail or task.title
    copy.x, copy.y = aim.x, aim.y
    copy.swim = swim or nil -- straight there (see above)
    followed = JournalKey(copy, task.kind)
    aimAt = from and { mapID = spot.mapID, x = aim.x, y = aim.y } or nil
    ns.Try(FDJ.FollowWaypoint, ns.SOURCE, copy, task.questName, task.kind == "turnin", nil,
        task.kind == "objective" or task.kind == "entrance" or task.kind == "item")    Guide.HookArrow() -- (the journal makes its arrow the first time it's needed)
end

-- Walked on: a point ahead is handed over anew once it's nearly reached or
-- left behind, and the spot itself once within reach (or a point ahead once
-- out of it). An arrow right-clicked away stays away.
local function FollowOn(task)
    if not followed or HiddenInJournal() then return end
    if OnTaxi() then return end -- (flying: the journal isn't given a new target every few seconds)
    local _, _, ahead = JournalAim(task.spot)
    if aimAt and ahead then
        local yards = ns.Yards(nil, aimAt)
        if yards and yards > Guide.AHEAD_NEAR and yards < Guide.AHEAD_FAR then return end
    elseif not aimAt and not ahead then
        return
    end
    Follow(task)
end

local function PointAt(task)
    local spot = task and task.spot
    local key
    Guide.inArea = InArea(task)
    Guide.deadOff = DeadOff()
    if spot and not ns.InInstance() and not Guide.inArea and not Guide.deadOff then
        key = task.key .. "@" .. spot.mapID .. ":" .. spot.x .. ":" .. spot.y
    end
    if key == pointedKey then
        if key then FollowOn(task) end
        return
    end
    ClearArrows()
    if not key then return end
    pointedKey = key
    local db = ns.DB()
    local label = spot.label or task.detail or task.title
    Follow(task)
    if db.tomtom and ns.HasTomTom() then
        WatchTomTomArrow()
        local TomTom = _G.TomTom
        local opts = {
            title = task.title .. (label and label ~= task.title and ("\n" .. label) or ""),
            persistent = false, minimap = true, world = true, crazy = not JournalLeads(), silent = true,
            from = ns.SOURCE,
        }
        -- TomTom's own callbacks, but no tooltip on the minimap pin: a far
        -- pin sits on the minimap's edge, and its tooltip popped up whenever
        -- the mouse crossed it. The world map pin keeps its tooltip.
        local callbacks = TomTom.DefaultCallbacks and ns.Try(TomTom.DefaultCallbacks, TomTom, opts)
        if type(callbacks) == "table" and type(callbacks.minimap) == "table" then
            callbacks.minimap.tooltip_show, callbacks.minimap.tooltip_update = nil, nil
            opts.callbacks = callbacks
        end
        tomtomUID = ns.Try(TomTom.AddWaypoint, TomTom, spot.mapID, spot.x, spot.y, opts)
    end
end

-- Once a second: coming into a quest area (or leaving it) takes the arrow
-- away (or brings it back), and a point ahead on the way moves on. The
-- journal remembers a hidden arrow by its spot, so this never brings one back.
function Guide.CheckArrow()
    local task = Guide.current
    if not (Guide.Active() and task and task.spot) or ns.InInstance() then return end
    if InArea(task) ~= Guide.inArea or DeadOff() ~= Guide.deadOff then
        PointAt(task)
        if ns.UI then ns.UI.Update() end
    elseif pointedKey then
        FollowOn(task)
    end
end

-- Settings changed: point again.
function Guide.Repoint()
    ClearArrows()
    if Guide.current then PointAt(Guide.current) end
end

------------------------------------------------------------------ refresh

local NO_SKIPS = {}
local function Skips()
    return NO_SKIPS
end

-- A plan is worked out a little a frame (BUDGET milliseconds of it), never
-- in one go: the journal's way finder, asked for the cost of every leg, can
-- take seconds over a long plan the first time (the user: "something in this
-- addon lags my game out to no end randomly"). The plan showing stays up
-- until the new one is ready.
-- With a plan already showing there's no hurry: after an answer that took
-- several frames' share by itself, as many frames are sat out (REST at most),
-- so it's a dropped frame now and then, not a run of them.
Guide.BUDGET, Guide.REST = 3, 8
local announced, lastSignature, flightsSeen
local job -- the plan being worked out: { co = its coroutine, dungeon = }

function Guide.Planning() return job ~= nil end

local function Apply(plan)
    local dungeon = plan.dungeon
    if Guide.Active() ~= dungeon then return end -- (turned off, or another dungeon, meanwhile)
    Guide.plan = plan
    local current = plan.tasks[1]
    if Guide.focusKey then
        local found
        for _, t in ipairs(plan.tasks) do
            -- a row of several steps at one person: any of them
            for _, s in ipairs(t.group or { t }) do
                if s.key == Guide.focusKey then found = t break end
            end
            if found then break end
        end
        if found then current = found else Guide.focusKey = nil end
    end
    Guide.current = current
    PointAt(current)
    if #plan.tasks == 0 and #plan.have == 0 and #plan.inside == 0 then
        if announced ~= dungeon then
            announced = dungeon
            local waiting = #plan.later + #(plan.after or {})
            ns.Print(("Nothing left to pick up for %s right now%s."):format(dungeon,
                waiting > 0 and (" (" .. waiting .. " for later)") or ""))
        end
    else
        announced = nil
    end
    if ns.UI then ns.UI.Update() end
end

-- One frame's share of the plan being worked out.
local function StepJob()
    local j = job
    if not j then return end
    if j.rest and j.rest > 0 then
        j.rest = j.rest - 1
        return
    end
    local clock = _G.debugprofilestop
    local began = type(clock) == "function" and clock() or nil
    ns.planDeadline = began and (began + Guide.BUDGET) or nil
    local ok, plan = coroutine.resume(j.co)
    ns.planDeadline = nil
    if job ~= j then return end
    if ok and coroutine.status(j.co) ~= "dead" then -- more next frame
        local took = began and (clock() - began) or 0
        if Guide.plan and took > Guide.BUDGET * 2 then
            j.rest = math.min(Guide.REST, math.floor(took / Guide.BUDGET))
        end
        return
    end
    job = nil
    if not ok then error(plan, 0) end
    if type(plan) == "table" then Apply(plan) end
end
Guide.StepJob = StepJob

local function RefreshNow(force)
    local dungeon = Guide.Active()
    local FDJ = ns.FDJ()
    if not dungeon or not (FDJ and FDJ.DB and FDJ.DB[dungeon]) then
        job = nil
        Guide.plan, Guide.current = nil, nil
        ClearArrows()
        if ns.UI then ns.UI.Update() end
        return
    end
    -- A flight point learned: the costs kept are out of date.
    local flights = ns.FlightsKnown()
    if flights ~= flightsSeen then
        if flightsSeen then
            ns.ClearCostCache()
            force = true
        end
        flightsSeen = flights
    end
    local signature = ns.PlanSignature(dungeon, Skips(dungeon))
    if not force and signature == lastSignature
        and ((job and job.dungeon == dungeon) or (Guide.plan and Guide.plan.dungeon == dungeon)) then
        return -- nothing that matters changed
    end
    lastSignature = signature
    local skips = Skips(dungeon)
    -- The step the arrow is on stays the step to do until it's done (or
    -- another is clicked): the plan carries on from it, never re-picked from
    -- where the character has wandered to.
    local stay = not Guide.focusKey and Guide.plan and Guide.plan.dungeon == dungeon and Guide.current
    local first = stay and stay.key or nil
    job = { dungeon = dungeon, co = coroutine.create(function() return ns.BuildPlan(dungeon, skips, first) end) }
    StepJob() -- the first share now: a plan with nothing new to ask about is ready at once
    if job and not Guide.plan and ns.UI then ns.UI.Update() end -- ("Working out the quickest order...")
end

local pending, pendingForce
-- now: at once. force: plan again even if no quest changed.
function Guide.Refresh(now, force)
    if now then
        pending, pendingForce = nil, nil
        RefreshNow(true)
        return
    end
    pendingForce = pendingForce or force
    if pending then return end
    pending = true
    local after = C_Timer and C_Timer.After
    if not after then pending = nil RefreshNow(pendingForce) pendingForce = nil return end
    after(0.4, function()
        local f = pendingForce
        pending, pendingForce = nil, nil
        RefreshNow(f)
    end)
end

------------------------------------------------------------------ start / stop

function Guide.Start(dungeon)
    local FDJ = ns.FDJ()
    if not (dungeon and FDJ and FDJ.DB and FDJ.DB[dungeon]) then return end
    arrowWanted = nil
    local char = ns.CharDB()
    char.active = dungeon
    char.lastActive = dungeon -- for the minimap button's right-click (back on)
    char.windowShown = true
    Guide.focusKey = nil
    announced = nil
    if FDJ.ResetWaypointDone then ns.Try(FDJ.ResetWaypointDone, ns.SOURCE) end -- the journal arrow right-clicked away before
    ClearArrows()
    Guide.plan, Guide.current = nil, nil -- afresh: the nearest step from here first
    Guide.Refresh(true)
    if ns.UI then ns.UI.ShowWindow() ns.UI.UpdateJournalButton() end
end

function Guide.Stop()
    local char = ns.CharDB()
    char.active = nil
    arrowWanted, Guide.inArea = nil, false
    char.windowShown = nil
    Guide.plan, Guide.current, Guide.focusKey = nil, nil, nil
    job = nil
    ClearArrows()
    if ns.UI then ns.UI.HideWindow() ns.UI.UpdateJournalButton() ns.UI.UpdateMinimapIcon() end
end

-- Point at another step until it is done (a click on its row). A click on the
-- step already pointed at brings back an arrow right-clicked away or reached.
function Guide.Focus(task)
    Guide.focusKey = task and task.key or nil
    arrowWanted = task and task.key or nil
    local FDJ = ns.FDJ()
    if FDJ and FDJ.ResetWaypointDone then ns.Try(FDJ.ResetWaypointDone, ns.SOURCE) end
    ClearArrows()
    Guide.Refresh(true)
end

------------------------------------------------------------------ is there an arrow?

-- Why no arrow points at the step the guide is on; nil when one does (or when
-- that's as it should be). For the window, so nobody is left wondering.
function Guide.ArrowStatus()
    local task = Guide.current
    if not (Guide.Active() and task) then return nil end
    if ns.InInstance() then return nil end -- the window says "When you're out again"
    if not task.spot then return "This step has no map spot, so no arrow: its description says where to go." end
    if Guide.deadOff then return "You're dead: TomTom's arrow leads to your corpse. The guide's arrow is back once you're alive." end
    if Guide.inArea then return "You're in the quest area, so no arrow. Click the step if you want one." end
    local db, FDJ = ns.DB(), ns.FDJ()
    local tomtomLeads = db.tomtom and ns.HasTomTom()
    local journalHas = FDJ and type(FDJ.FollowWaypoint) == "function"
    if not (db.journalArrow and journalHas) then
        if tomtomLeads then return nil end -- TomTom's arrow leads
        if not journalHas then
            return "No arrow: your Dungeon Journal has none (an old version?). Update it, or install TomTom."
        end
        return "No arrow: \"Journal arrow\" is unticked below."
    end
    if type(FDJ.WaypointArrowTarget) ~= "function" then return nil end -- can't tell
    local _, source = ns.Try(FDJ.WaypointArrowTarget)
    if source == ns.SOURCE and aimAt then
        return "The arrow leads straight there by a point a little ahead that moves on as you walk, so its yards count only to that point."
    end
    if source == ns.SOURCE or source == "corpse" then return nil end
    if source == "manual" then
        return "The journal's arrow is on a spot you showed on its map. Right-click that arrow to get the guide's back."
    end
    if source ~= nil then
        return "The journal's arrow is following a quest chain you track in the journal. Right-click that arrow, or untrack the chain, to get the guide's back."
    end
    if HiddenInJournal() then
        return "The arrow was hidden (right-clicked, or you got there). Click the step to bring it back."
    end
    return "The journal's arrow isn't showing. Click the step to try again."
end

------------------------------------------------------------------ taking the guide's quests

-- While a dungeon is guided, its own quests and every step of their chains are
-- accepted as soon as they're offered (a quest giver's list, the quest window,
-- an item that starts one). Nothing else a giver offers is touched, and a
-- quest is never handed in for you. Shift held: nothing is taken. The window's
-- "Auto accept" box turns it off (DungeonQuestGuideDB.autoAccept).

-- The quests that count: the dungeon's own and every quest in the plan's steps.
function Guide.Quests()
    local set = {}
    local dungeon = Guide.Active()
    if not dungeon then return set end
    for _, q in ipairs(ns.DungeonQuests(dungeon)) do
        if tonumber(q.id) then set[tonumber(q.id)] = true end
    end
    local function note(t)
        if t.kind ~= "entrance" and tonumber(t.questID) then set[tonumber(t.questID)] = true end
    end
    local plan = Guide.plan
    if plan and plan.dungeon == dungeon then
        for _, t in ipairs(plan.tasks or {}) do
            note(t)
            for _, s in ipairs(t.group or {}) do note(s) end
        end
    end
    return set
end

local function Taking()
    if not (ns.DB().autoAccept and Guide.Active()) then return false end
    if IsShiftKeyDown and ns.Try(IsShiftKeyDown) then return false end
    return true
end

function Guide.OnGossip()
    if not (Taking() and C_GossipInfo and C_GossipInfo.GetAvailableQuests) then return end
    local ours = Guide.Quests()
    for _, info in ipairs(ns.Try(C_GossipInfo.GetAvailableQuests) or {}) do
        if type(info) == "table" and ours[tonumber(info.questID) or 0] then
            ns.Try(C_GossipInfo.SelectAvailableQuest, info.questID)
            return
        end
    end
end

-- The old quest greeting (quests and no gossip): its list is by index.
function Guide.OnGreeting()
    if not Taking() then return end
    local ours = Guide.Quests()
    for i = 1, tonumber((ns.Try(GetNumAvailableQuests))) or 0 do
        local id -- (the 5th value: ns.Try hands back only four)
        if GetAvailableQuestInfo then
            local ok, _, _, _, _, questID = pcall(GetAvailableQuestInfo, i)
            if ok then id = questID end
        end
        if ours[tonumber(id) or 0] then
            ns.Try(SelectAvailableQuest, i)
            return
        end
    end
end

function Guide.OnDetail()
    if not Taking() then return end
    local id = tonumber((ns.Try(GetQuestID)))
    if id and Guide.Quests()[id] then
        ns.Try(AcceptQuest)
    end
end

------------------------------------------------------------------ events

-- Someone to talk to where the character stands (as Plan.lua's Order puts
-- first) who isn't first in the plan already.
function Guide.TalkNearHere()
    local plan = Guide.plan
    local me = ns.PlayerSpot()
    if not (plan and me) then return false end
    local inPlan = {}
    for _, t in ipairs(plan.tasks) do
        for _, s in ipairs(t.group or { t }) do inPlan[s.key] = true end
    end
    for i, t in ipairs(plan.tasks) do
        for _, s in ipairs(t.group or { t }) do
            if (s.kind == "pickup" or s.kind == "turnin") and s.spot and s.spot.mapID == me.mapID
                and (s.tier or ns.TIER_OUTSIDE) == ns.TIER_OUTSIDE then
                local ready = true
                for _, k in ipairs(s.after or {}) do
                    if inPlan[k] then ready = false break end
                end
                local yards = ready and ns.Yards(nil, s.spot)
                if yards and yards <= ns.HERE_NEAR then return i > 1 end
            end
        end
    end
    return false
end

local xpRedraw
local events = CreateFrame("Frame")
Guide.eventFrame = events
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED",
    "QUEST_LOG_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "TAXIMAP_CLOSED",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL",
    "QUEST_DATA_LOAD_RESULT", "ZONE_CHANGED_NEW_AREA" }) do
    pcall(events.RegisterEvent, events, event)
end
local wait = 1
events:SetScript("OnUpdate", function(_, elapsed)
    if job then StepJob() end -- a plan being worked out: this frame's share
    wait = wait - (elapsed or 0)
    if wait > 0 then return end
    wait = 1
    Guide.CheckArrow()
end)
-- The dungeon being guided, and the window open or closed, are kept through
-- a /reload and a login (2026-12-07, the user: "can it remember my selected
-- guide across reloads?", then "Logins too"; before, it was off at every login).
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        ns.DB()
        WatchTomTomArrow() -- (whether TomTom's arrow is on the corpse)
        if ns.UI then ns.UI.Init() end
    end
    if event == "QUEST_DATA_LOAD_RESULT" then
        -- a quest's XP from the game: the dungeon list shows it (once, a moment later)
        if ns.UI and ns.UI.IsOpen and ns.UI.IsOpen() and ns.UI.view == "list" and not xpRedraw then
            xpRedraw = true
            local after = C_Timer and C_Timer.After
            if after then after(0.5, function() xpRedraw = nil ns.UI.Update() end) else xpRedraw = nil ns.UI.Update() end
        end
        return
    end
    if not Guide.Active() then return end
    if event == "GOSSIP_SHOW" then return Guide.OnGossip() end
    if event == "ZONE_CHANGED_NEW_AREA" then
        -- Into a town with someone to talk to (a hearth to Stormwind): they
        -- come first now, so plan again; any other zone border plans nothing.
        local after = C_Timer and C_Timer.After
        local function Look() if Guide.TalkNearHere() then Guide.Refresh(false, true) end end
        if after then after(1, Look) else Look() end
        return
    end
    if event == "QUEST_GREETING" then return Guide.OnGreeting() end
    if event == "QUEST_DETAIL" then return Guide.OnDetail() end
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        -- the journal finishes its own data at login; the arrow after it
        if C_Timer and C_Timer.After then
            C_Timer.After(3, function() Guide.Refresh(true) end)
        end
        return
    end
    if event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        Guide.CheckArrow() -- dead: TomTom's corpse arrow leads; alive: the guide's is back
        return
    end
    -- (A new zone plans nothing, unless someone to talk to is there: see
    -- ZONE_CHANGED_NEW_AREA above.)
    if event == "TAXIMAP_CLOSED" then
        -- a flight master seen: a moment for the journal to note what's known now
        if C_Timer and C_Timer.After then C_Timer.After(1, function() Guide.Refresh() end) end
        return
    end
    Guide.Refresh(false)
    if event == "QUEST_TURNED_IN" and C_Timer and C_Timer.After then
        -- the game marks a quest done a moment after the hand-in
        C_Timer.After(1.5, function() Guide.Refresh() end)
    end
end)
