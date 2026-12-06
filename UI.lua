-- Dungeon Quest Guide: the window (the dungeon list, and the guide's steps),
-- the minimap button, /dqg, and a Guide button on the Dungeon Journal's quest
-- list for when the journal is open anyway.
--
-- The window is drawn in Forever's own art, like Bag Ledger and Skin to Win
-- (ns.ART in Core.lua): the bank's stone, the list in a bronze-framed sheet,
-- headings on bands, one card a row. The list is a table of dungeons (levels,
-- bosses, quests); the guide is numbered step cards, the step you're on lit,
-- with a bar for how many quests are picked up or done. Drag the corner to
-- make it taller.
local ADDON, ns = ...

local UI = {}
ns.UI = UI

local ART, Art = ns.ART, ns.Art
local ROW_WIDTH = 362
local WIDTH = ROW_WIDTH + 52
local DEFAULT_H, MIN_H, MAX_H = 520, 340, 1100
local HEADER_LEFT, HEADER_RIGHT = 62, 14
local TOP = 80                    -- where the sheet starts
local FOOT = 36                   -- the arrow switches and Turn off, under the sheet
local STEP_H, LINE_H, BAND_H = 38, 26, 22
local BAR_W = 150
-- the dungeon list's columns: x and width inside a row
local COL = { icon = 8, name = 36, nameW = 152, levels = 194, levelsW = 50, bosses = 250, bossesW = 50, quests = 306, questsW = 46 }

local GOLD, WHITE, GREY, GREEN, RED = "|cffffd100", "|cffffffff", "|cff9d9d9d", "|cff40ff40", "|cffff6060"

local window

------------------------------------------------------------------ the dungeon list

-- Dungeons with quests for this character, by the level they start at.
local function DungeonNames()
    local FDJ = ns.FDJ() or {}
    local list = {}
    for name, data in pairs(FDJ.DB or {}) do
        if type(data) == "table" and not data.questChainPage and #ns.DungeonQuests(name) > 0 then
            list[#list + 1] = { name = name, low = tonumber(tostring(data.level or ""):match("^(%d+)")) or 99 }
        end
    end
    table.sort(list, function(a, b)
        if a.low ~= b.low then return a.low < b.low end
        return a.name < b.name
    end)
    return list
end
UI.DungeonNames = DungeonNames

-- How a dungeon's levels sit with the character's: above (orange), right
-- now (green), behind (grey).
local function LevelColor(low, high)
    local level = ns.PlayerLevel()
    if low and level < low then return "|cffff8040" end
    if high and level > high + 3 then return GREY end
    return GREEN
end

local function Range(a, b)
    if not a then return "?" end
    if not b or a == b then return tostring(a) end
    return a .. "-" .. b
end
UI.Range = Range

local function DungeonTooltip(row, info)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(info.name, 1, 0.82, 0)
    if info.location then GameTooltip:AddLine(info.location, 0.8, 0.8, 0.8, true) end
    GameTooltip:AddLine("Levels " .. (info.level or "?"), 1, 1, 1)
    if #info.bosses > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Bosses", 1, 0.82, 0)
        for _, boss in ipairs(info.bosses) do
            GameTooltip:AddDoubleLine(boss.name, boss.level and ("level " .. boss.level) or "level unknown",
                1, 1, 1, 0.8, 0.8, 0.8)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(info.quests .. (info.quests == 1 and " quest" or " quests") .. " you can take there", 0.6, 0.8, 1)
    if ns.Guide.Active() == info.name then
        GameTooltip:AddLine("Click: back to its guide", 0.5, 1, 0.5)
    else
        GameTooltip:AddLine("Click: guide me to its quests", 0.5, 1, 0.5)
    end
    GameTooltip:Show()
end

------------------------------------------------------------------ rows

local function RowTooltip(row)
    local item = row.item
    if not item then return end
    if item.dungeonInfo then return DungeonTooltip(row, item.dungeonInfo) end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if item.itemID and GameTooltip.SetItemByID then
        pcall(GameTooltip.SetItemByID, GameTooltip, item.itemID)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(item.title or item.name or "", 1, 0.82, 0, true)
    else
        GameTooltip:AddLine(item.title or item.name or "", 1, 0.82, 0, true)
    end
    if item.detail then GameTooltip:AddLine(item.detail, 1, 1, 1, true) end
    if item.why then GameTooltip:AddLine(item.why, 1, 0.4, 0.4, true) end
    if item.note then GameTooltip:AddLine(item.note, 0.8, 0.8, 0.8, true) end
    if item.forQuests and item.questName and (item.forQuests[1] ~= item.questName or #item.forQuests > 1) then
        GameTooltip:AddLine("For: " .. table.concat(item.forQuests, ", "), 0.6, 0.8, 1, true)
    end
    local spot = item.spot
    if spot then
        local where = spot.label or ""
        GameTooltip:AddLine(("%s (%.1f, %.1f)%s"):format(where, spot.x * 100, spot.y * 100,
            spot.fromQuestie and " - from Questie's data" or ""), 0.7, 0.7, 0.7, true)
        if spot.guess then
            GameTooltip:AddLine("The journal doesn't say where this is handed in; this is where the next step starts.", 1, 0.6, 0.2, true)
        end
    elseif item.key then
        GameTooltip:AddLine("No map spot known for this step.", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:AddLine(" ")
    if item.key then GameTooltip:AddLine("Click: point the arrows here", 0.5, 1, 0.5) end
    GameTooltip:Show()
end

local function Text(parent, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- One card: a dungeon (one line, with its columns) or a step (number, icon,
-- what to do, and where under it). The step you're on is lit.
local function NewRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(ROW_WIDTH, STEP_H)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.card = row:CreateTexture(nil, "BACKGROUND")
    row.card:SetAllPoints()
    Art(row.card, ART.row, 8, 1, 1, 1, 0.03)
    row.lit = row:CreateTexture(nil, "BORDER")
    row.lit:SetAllPoints()
    Art(row.lit, ART.rowOn, 8, 1, 0.82, 0, 0.12)
    row.lit:SetAlpha(0.8)
    row.hl = row:CreateTexture(nil, "HIGHLIGHT")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 0.9, 0.6, 0.08)
    row.num = Text(row, "GameFontNormal")
    row.num:SetWidth(24)
    row.num:SetJustifyH("CENTER")
    row.icon = ns.SlotIcon(row, 20)
    row.title = Text(row, "GameFontNormal")
    row.detail = Text(row)
    row.levels = Text(row)
    row.levels:SetJustifyH("RIGHT")
    row.bosses = Text(row)
    row.bosses:SetJustifyH("RIGHT")
    row.quests = Text(row)
    row.quests:SetJustifyH("RIGHT")
    row:SetScript("OnEnter", RowTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self, button)
        local item = self.item
        if not item then return end
        if item.dungeonInfo then
            if button == "LeftButton" then
                if ns.Guide.Active() == item.dungeonInfo.name then UI.ShowWindow("guide")
                else ns.Guide.Start(item.dungeonInfo.name) end
            end
        elseif button == "LeftButton" and item.key then
            ns.Guide.Focus(item)
        end
    end)
    return row
end

-- A heading on the band art, with words on the left and, for the dungeon
-- list, the column names; or (wrap) a note in plain words.
local function NewHeading(parent)
    local h = CreateFrame("Frame", nil, parent)
    h:SetSize(ROW_WIDTH, BAND_H)
    h.band = h:CreateTexture(nil, "BACKGROUND")
    h.band:SetAllPoints()
    Art(h.band, ART.head, nil, 0.16, 0.12, 0.08, 0.9)
    h.label = Text(h, "GameFontNormalSmall")
    h.label:SetPoint("LEFT", 8, 0)
    h.label:SetWidth(ROW_WIDTH - 16)
    h.cols = {}
    for i, c in ipairs({ { COL.levels, COL.levelsW, "Levels" }, { COL.bosses, COL.bossesW, "Bosses" }, { COL.quests, COL.questsW, "Quests" } }) do
        local fs = Text(h, "GameFontNormalSmall")
        fs:SetPoint("LEFT", c[1], 0)
        fs:SetWidth(c[2])
        fs:SetJustifyH("RIGHT")
        fs:SetText(c[3])
        h.cols[i] = fs
    end
    return h
end

-- A stat bar in Forever's art: Set(share) sizes the fill.
local function Bar(parent)
    local back = parent:CreateTexture(nil, "ARTWORK") -- draws nothing itself: where the bar's back goes
    back:SetSize(BAR_W, 16)
    back.capped = ns.Capped(parent, "ARTWORK", back, ART.barBack, 12, 16, 0, 0, 0, 0.6)
    local fill = parent:CreateTexture(nil, "OVERLAY")
    fill:SetHeight(8)
    fill:SetPoint("LEFT", back, "LEFT", 5, 0)
    back.Set = function(self, share)
        share = math.max(0, math.min(1, share or 0))
        fill:SetWidth(math.max(1, math.floor((BAR_W - 10) * share + 0.5)))
        fill:SetShown(share > 0)
        Art(fill, share >= 1 and ART.barWhite or ART.barGreen, nil, 0.3, 0.8, 0.2, 1)
        if share >= 1 then fill:SetVertexColor(1, 0.82, 0.2) else fill:SetVertexColor(1, 1, 1) end
    end
    back.fill = fill
    return back
end

------------------------------------------------------------------ the journal's arrow, on top of the window

-- While the window is up and the journal's arrow is on the guide's step, the
-- arrow sits on top of the window and moves with it (the user: "anchor arrow
-- to top of DQG ui"). The journal places its arrow only when it makes it and
-- when it's dragged, so an anchor set here stays. Its words hang under its
-- frame (FDJ.ArrowStackBottom): it's lifted by as much as they've ever hung
-- since it was docked, so it moves up for a longer text and never bobs back
-- down. Undocked (window closed, guide off, unticked, another arrow in the
-- journal) it goes back where the journal keeps it.
local DOCK_GAP = 4
local docked, dockDrop = false, 0

local function Undock()
    if not docked then return end
    docked, dockDrop = false, 0
    local arrow = _G.ForeverDungeonJournalArrow
    if not (arrow and arrow.ClearAllPoints) then return end
    local db = _G.ForeverDungeonJournalDB
    local point = type(db) == "table" and type(db.arrow) == "table" and db.arrow.point
    arrow:ClearAllPoints()
    if type(point) == "table" and type(point[1]) == "string" and tonumber(point[3]) and tonumber(point[4]) then
        arrow:SetPoint(point[1], UIParent, point[2] or point[1], tonumber(point[3]), tonumber(point[4]))
    else
        arrow:SetPoint("TOP", UIParent, "TOP", 0, -150) -- (the journal's own first place)
    end
end

function UI.DockArrow()
    local arrow = _G.ForeverDungeonJournalArrow
    local FDJ = ns.FDJ()
    local db = ns.DB()
    local want = arrow and arrow.SetPoint and window and window:IsShown() and db.dockArrow and db.journalArrow
        and ns.Guide.Active() and FDJ and FDJ.WaypointArrowTarget
    if want then
        local _, source = ns.Try(FDJ.WaypointArrowTarget)
        want = source == ns.SOURCE
    end
    if not want then return Undock() end
    if arrow.fdjDragging then return end -- (being dragged: back on top once let go)
    local drop = 0
    local low = ns.Try(FDJ.ArrowStackBottom)
    local bottom = tonumber(ns.Try(arrow.GetBottom, arrow))
    if tonumber(low) and bottom then drop = math.max(0, math.ceil(bottom - low)) end
    local _, anchoredTo = ns.Try(arrow.GetPoint, arrow, 1)
    if docked and anchoredTo == window and drop <= dockDrop then return end -- as it should be
    docked, dockDrop = true, math.max(dockDrop, drop)
    arrow:ClearAllPoints()
    arrow:SetPoint("BOTTOM", window, "TOP", 0, dockDrop + DOCK_GAP)
end
UI.ArrowDocked = function() return docked, dockDrop end

-- The window closed (its X, the minimap button, /dqg, the guide turned off):
-- the guide's arrow stays, back in the journal's own place.
local function Closed()
    UI.DockArrow()
end

------------------------------------------------------------------ the window

local function SavePlace(frame)
    local point, _, relPoint, x, y = frame:GetPoint(1)
    if point then ns.DB().window = { point, relPoint, x, y } end
    local h = tonumber(frame:GetHeight())
    if h then ns.DB().height = math.floor(h + 0.5) end
end

local function Build()
    if window then return window end
    local name = "DungeonQuestGuideFrame"
    local ok, frame = pcall(CreateFrame, "Frame", name, UIParent, "PortraitFrameTemplate")
    if not ok or not frame then frame = CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset") end
    if UISpecialFrames then table.insert(UISpecialFrames, name) end
    local height = tonumber(ns.DB().height)
    height = height and math.max(MIN_H, math.min(MAX_H, height)) or DEFAULT_H
    frame:SetSize(WIDTH, height)
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePlace(self)
    end)
    -- Closing the window keeps the guide (and its arrows) going.
    frame:SetScript("OnHide", function()
        if not frame.byCode then ns.CharDB().windowShown = nil end
        Closed()
    end)
    -- The journal's arrow can go (right-clicked, arrived) without the guide
    -- hearing of it: look once a second whether the note about it changed.
    -- Four times a second: the journal's arrow kept on top of the window.
    frame:SetScript("OnUpdate", function(self, elapsed)
        self.dockWait = (self.dockWait or 0) - (elapsed or 0)
        if self.dockWait <= 0 then
            self.dockWait = 0.25
            UI.DockArrow()
        end
        self.noteWait = (self.noteWait or 1) - (elapsed or 0)
        if self.noteWait > 0 then return end
        self.noteWait = 1
        if UI.view == "guide" and ns.Guide.ArrowStatus() ~= self.arrowNote then UI.Update() end
    end)
    frame:Hide()
    ns.Stone(frame)

    -- The dungeon (or "Dungeons"), and a button to the other view.
    frame.switch = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.switch:SetSize(100, 22)
    frame.switch:SetPoint("TOPRIGHT", -HEADER_RIGHT, -30)
    frame.switch:SetScript("OnClick", function()
        UI.ShowWindow(UI.view == "list" and "guide" or "list")
    end)
    frame.heading = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    frame.heading:SetPoint("TOPLEFT", HEADER_LEFT + 6, -34)
    frame.heading:SetPoint("RIGHT", frame.switch, "LEFT", -6, 0)
    frame.heading:SetJustifyH("LEFT")
    frame.heading:SetWordWrap(false)

    -- Under it: in the guide, a bar for the quests picked up or done; in the
    -- list, a line of words.
    frame.bar = Bar(frame)
    frame.bar:SetPoint("TOPLEFT", HEADER_LEFT + 6, -56)
    frame.summary = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.summary:SetPoint("RIGHT", frame, "RIGHT", -HEADER_RIGHT, 0)
    frame.summary:SetJustifyH("LEFT")
    frame.summary:SetWordWrap(false)

    local inset = ns.Sheet(frame)
    inset:SetPoint("TOPLEFT", 8, -TOP)
    inset:SetPoint("BOTTOMRIGHT", -8, FOOT)
    local scroll = CreateFrame("ScrollFrame", nil, inset, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(ROW_WIDTH, 10)
    scroll:SetScrollChild(content)
    frame.content, frame.rows, frame.headings = content, {}, {}
    frame.note = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.note:SetWidth(ROW_WIDTH - 16)
    frame.note:SetJustifyH("LEFT")
    frame.note:SetWordWrap(true)

    -- Bottom: the two arrows on or off, and Stop.
    local function Check(label, x, key, tip, available)
        local c = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        c:SetSize(22, 22)
        c:SetPoint("BOTTOMLEFT", x, 8)
        c.label = c:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        c.label:SetPoint("LEFT", c, "RIGHT", 1, 0)
        c.label:SetText(label)
        c:SetScript("OnClick", function(self)
            ns.DB()[key] = self:GetChecked() and true or false
            ns.Guide.Repoint()
            UI.DockArrow()
        end)
        c:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(label)
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            if available and not available() then GameTooltip:AddLine("Not installed or not loaded.", 1, 0.4, 0.4, true) end
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        c.key, c.available = key, available
        return c
    end
    frame.journalCheck = Check("Journal arrow", 12, "journalArrow",
        "The Dungeon Journal's arrow leads to the step you're on, with its flight, boat and hearthstone advice.")
    frame.tomtomCheck = Check("TomTom", 122, "tomtom",
        "A TomTom waypoint on the map and minimap for the step you're on. It moves on with you. TomTom's own arrow is used only when the journal arrow is off.", ns.HasTomTom)
    frame.dockCheck = Check("Arrow on top", 192, "dockArrow",
        "The Journal's arrow sits on top of this window and moves with it while the window is open. Unticked (or with the window closed), it stays where you dragged it.")

    local stop = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    stop:SetSize(90, 22)
    stop:SetPoint("BOTTOMRIGHT", -24, 8)
    stop:SetText("Turn off")
    stop:SetScript("OnClick", function() ns.Guide.Stop() end)
    frame.stop = stop

    -- Taller or shorter: drag the corner.
    if frame.SetResizable then
        frame:SetResizable(true)
        if frame.SetResizeBounds then frame:SetResizeBounds(WIDTH, MIN_H, WIDTH, MAX_H) end
        local grip = CreateFrame("Button", nil, frame)
        grip:SetSize(16, 16)
        grip:SetPoint("BOTTOMRIGHT", -2, 2)
        if grip.SetFrameLevel and frame.GetFrameLevel then grip:SetFrameLevel((tonumber(frame:GetFrameLevel()) or 1) + 60) end
        grip:SetNormalTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Up]])
        grip:SetHighlightTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Highlight]])
        grip:SetPushedTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Down]])
        grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOM") end)
        grip:SetScript("OnMouseUp", function()
            frame:StopMovingOrSizing()
            SavePlace(frame)
        end)
    end

    window = frame
    return frame
end

local function Place(frame)
    frame:ClearAllPoints()
    local journal = _G.ForeverDungeonJournalFrame
    if journal and journal:IsShown() and journal:GetRight() then
        -- Beside the journal when it is open.
        local room = (UIParent:GetRight() or 0) - journal:GetRight()
        if room >= WIDTH + 4 then
            frame:SetPoint("TOPLEFT", journal, "TOPRIGHT", 4, 0)
        else
            frame:SetPoint("TOPRIGHT", journal, "TOPLEFT", -4, 0)
        end
        return
    end
    local pos = ns.DB().window
    if type(pos) == "table" and pos[1] then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 260, 40)
    end
end

-- view: "list" (the dungeons) or "guide" (the steps); by default the guide
-- when one is running, else the list.
UI.view = "list"
function UI.ShowWindow(view)
    UI.view = view or (ns.Guide.Active() and "guide" or "list")
    if UI.view == "guide" and not ns.Guide.Active() then UI.view = "list" end
    local frame = Build()
    if not frame:IsShown() then Place(frame) end
    frame.byCode = true
    frame:Show()
    frame.byCode = nil
    ns.CharDB().windowShown = true
    UI.Update()
end

function UI.HideWindow()
    if not window then return end
    window.byCode = true
    window:Hide()
    window.byCode = nil
    Closed()
end

function UI.GetWindow() return window end
function UI.IsOpen() return (window and window:IsShown()) and true or false end

function UI.ToggleWindow()
    if window and window:IsShown() then
        window:Hide()
        ns.CharDB().windowShown = nil
        Closed()
    else
        UI.ShowWindow()
    end
end

------------------------------------------------------------------ filling it

function UI.Update()
    UI.UpdateJournalButton()
    UI.UpdateMinimapIcon()
    UI.DockArrow()
    if not (window and window:IsShown()) then return end
    local guide = ns.Guide
    local plan = guide.plan
    local dungeon = guide.Active()
    local FDJ = ns.FDJ() or {}
    local data = dungeon and FDJ.DB and FDJ.DB[dungeon]

    -- a first plan still being worked out: the guide, with a word about it
    local working = dungeon and not plan and guide.Planning and guide.Planning()
    if UI.view == "guide" and not (dungeon and (plan or working)) then UI.view = "list" end
    local listing = UI.view == "list"

    if window.SetTitle then window:SetTitle("Dungeon Quest Guide") end
    local icon = (not listing and data and data.icon) or "Interface\\Icons\\INV_Misc_Map_01"
    if window.SetPortraitToAsset then
        pcall(window.SetPortraitToAsset, window, icon)
    elseif window.GetPortrait then
        local portrait = window:GetPortrait()
        if portrait then portrait:SetTexture(icon) end
    end
    window.heading:SetText(listing and "Dungeons" or dungeon)
    window.switch:SetText(listing and "Back to guide" or "All dungeons")
    window.switch:SetShown((not listing or dungeon) and true or false)
    window.stop:SetShown(dungeon and true or false)
    window.journalCheck:SetChecked(ns.DB().journalArrow and true or false)
    window.tomtomCheck:SetChecked(ns.DB().tomtom and true or false)
    window.tomtomCheck:SetEnabled(ns.HasTomTom())
    window.dockCheck:SetChecked(ns.DB().dockArrow and true or false)

    for _, row in ipairs(window.rows) do row:Hide() row.item = nil end
    for _, h in ipairs(window.headings) do h:Hide() end
    window.note:Hide()

    local y, nRow, nHead = 0, 0, 0
    -- A section heading on a band; columns: with the dungeon list's column names.
    local function Heading(text, columns)
        nHead = nHead + 1
        local h = window.headings[nHead] or NewHeading(window.content)
        window.headings[nHead] = h
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", window.content, "TOPLEFT", 0, -y)
        h.label:SetText(text)
        for _, fs in ipairs(h.cols) do fs:SetShown(columns and true or false) end
        h:Show()
        y = y + BAND_H + 3
    end
    -- A note in plain words, over as many lines as it takes (one a window).
    local function Note(text)
        local fs = window.note
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", window.content, "TOPLEFT", 8, -y - 4)
        fs:SetText(text)
        fs:Show()
        y = y + (tonumber(fs:GetStringHeight()) or 12) + 12
    end
    local function NextRow()
        nRow = nRow + 1
        local row = window.rows[nRow] or NewRow(window.content)
        window.rows[nRow] = row
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", window.content, "TOPLEFT", 0, -y)
        return row
    end
    local function SetIcon(row, tex, x, middle)
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", x, 0)
        row.icon:SetTexture(tex)
        -- the quest marks are glyphs, not pictures: no slot frame round them
        local glyph = type(tex) == "string" and tex:find("GossipFrame", 1, true) ~= nil
        row.icon:SetTexCoord(glyph and 0 or 0.08, glyph and 1 or 0.92, glyph and 0 or 0.08, glyph and 1 or 0.92)
        row.icon.slot:SetShown(not glyph)
    end
    -- A step: its number, icon, what to do, and where or why under it.
    local function Step(item, num, title, detail, iconPath, current)
        local row = NextRow()
        row:SetHeight(STEP_H)
        row.item = item
        local tex = iconPath
        if item.itemID and C_Item and C_Item.GetItemIconByID then tex = ns.Try(C_Item.GetItemIconByID, item.itemID) or tex end
        row.num:ClearAllPoints()
        row.num:SetPoint("LEFT", 4, 0)
        row.num:SetText(num or "")
        if current then row.num:SetTextColor(1, 0.82, 0) else row.num:SetTextColor(0.6, 0.6, 0.6) end
        SetIcon(row, tex or ns.ICONS.pickup, 32)
        row.icon:SetSize(22, 22)
        row.title:ClearAllPoints()
        row.title:SetPoint("TOPLEFT", 62, -5)
        row.title:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.title:SetText(title)
        row.detail:ClearAllPoints()
        row.detail:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
        row.detail:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.detail:SetText(detail or "")
        row.detail:Show()
        row.levels:Hide() row.bosses:Hide() row.quests:Hide()
        row.lit:SetShown(current and true or false)
        row:Show()
        y = y + STEP_H + 2
    end

    if listing then
        local list = DungeonNames()
        window.bar:Hide()
        window.summary:ClearAllPoints()
        window.summary:SetPoint("TOPLEFT", HEADER_LEFT + 6, -58)
        window.summary:SetPoint("RIGHT", window, "RIGHT", -HEADER_RIGHT, 0)
        window.summary:SetText(GREY .. "Every dungeon with quests for you, by level. Click one.|r")
        if #list > 0 then Heading("Dungeon", true) end
        for _, entry in ipairs(list) do
            local info = ns.DungeonInfo(entry.name)
            if info then
                local guiding = dungeon == info.name
                local row = NextRow()
                row:SetHeight(LINE_H)
                row.item = { dungeonInfo = info }
                row.num:SetText("")
                SetIcon(row, info.icon or "Interface\\Icons\\INV_Misc_Map_01", COL.icon)
                row.icon:SetSize(18, 18)
                row.title:ClearAllPoints()
                row.title:SetPoint("LEFT", COL.name, 0)
                row.title:SetWidth(COL.nameW)
                row.title:SetText((guiding and WHITE or GOLD) .. info.name .. "|r")
                row.detail:Hide()
                local function Cell(fs, x, w, text)
                    fs:ClearAllPoints()
                    fs:SetPoint("LEFT", x, 0)
                    fs:SetWidth(w)
                    fs:SetText(text)
                    fs:Show()
                end
                Cell(row.levels, COL.levels, COL.levelsW, LevelColor(info.low, info.high) .. Range(info.low, info.high) .. "|r")
                Cell(row.bosses, COL.bosses, COL.bossesW, GREY .. (info.bossLow and Range(info.bossLow, info.bossHigh) or "?") .. "|r")
                Cell(row.quests, COL.quests, COL.questsW, WHITE .. info.quests .. "|r")
                row.lit:SetShown(guiding)
                row:Show()
                y = y + LINE_H + 2
            end
        end
        if #list == 0 then Note(GREY .. "No dungeon has quests for you.|r") end
        window.content:SetHeight(math.max(10, y + 4))
        return
    end

    if not plan then
        window.bar:Hide()
        window.summary:ClearAllPoints()
        window.summary:SetPoint("TOPLEFT", HEADER_LEFT + 6, -58)
        window.summary:SetPoint("RIGHT", window, "RIGHT", -HEADER_RIGHT, 0)
        window.summary:SetText(GREY .. "Working out the quickest order...|r")
        window.arrowNote = ns.Guide.ArrowStatus()
        window.content:SetHeight(10)
        return
    end

    -- How far along: a bar and the count beside it.
    local togo = plan.total - plan.doneCount - #plan.skipped
    local counted = plan.total - #plan.skipped
    window.bar:Show()
    window.bar:Set(counted > 0 and plan.doneCount / counted or 1)
    window.summary:ClearAllPoints()
    window.summary:SetPoint("LEFT", window.bar, "RIGHT", 8, 0)
    window.summary:SetPoint("RIGHT", window, "RIGHT", -HEADER_RIGHT, 0)
    window.summary:SetText(("%s%d|r of %d quests%s"):format(togo == 0 and GREEN or GOLD,
        plan.doneCount, plan.total, (#plan.after > 0 and (GREY .. " · " .. #plan.after .. " after the run|r") or "")
        .. ((#plan.later > 0) and (GREY .. " · " .. #plan.later .. " later|r") or "")))

    -- No arrow on the step: say why, at the top.
    local note = ns.Guide.ArrowStatus()
    window.arrowNote = note
    if note then Note("|cffff9933" .. note .. "|r") end

    -- Every step is numbered, in the order it's done: out in the world, then
    -- inside the dungeon, then what carries on after the run. Inside the
    -- dungeon its own steps come first.
    local inside = ns.InInstance()
    local n = 0
    local function Num() n = n + 1 return tostring(n) end
    local function Tasks()
        if #plan.tasks == 0 then return end
        local TIER_HEADINGS = { "Before the dungeon, nearest first", "Then the dungeon" }
        local lastTier
        if inside then Heading("When you're out again") end
        for _, task in ipairs(plan.tasks) do
            -- a quest taken early, at someone on the way, stays under the heading it's done in
            if not inside and (not lastTier or task.tier > lastTier) then
                lastTier = task.tier
                Heading(TIER_HEADINGS[task.tier] or "Steps")
            end
            local current = task == guide.current and not inside
            local title = (current and WHITE or GOLD) .. task.title .. "|r"
            local detail = task.detail or ""
            if task.forQuests[1] and task.forQuests[1] ~= task.questName then
                detail = "for " .. task.forQuests[1] .. (detail ~= "" and (" · " .. detail) or "")
            end
            if not task.spot and task.kind ~= "objective" and task.kind ~= "useitem" then
                detail = RED .. "(no map spot)|r " .. detail
            end
            Step(task, Num(), title, GREY .. detail .. "|r", task.icon, current)
        end
    end
    local function Inside()
        if #plan.inside > 0 then
            Heading("Inside the dungeon")
            for _, entry in ipairs(plan.inside) do
                Step(entry, Num(), GOLD .. entry.title .. "|r", GREY .. (entry.detail or "") .. "|r", entry.icon)
            end
        end
        if #plan.have > 0 then
            Heading("In your quest log")
            for _, entry in ipairs(plan.have) do
                Step(entry, Num(), WHITE .. entry.name .. "|r", GREY .. (entry.detail or "") .. "|r", ns.ICONS.objective)
            end
        end
    end
    if inside then Inside() Tasks() else Tasks() Inside() end
    if #plan.after > 0 then
        Heading("After the dungeon")
        for _, entry in ipairs(plan.after) do
            Step(entry, Num(), GOLD .. entry.title .. "|r", GREY .. (entry.why or "") .. "|r", entry.icon)
        end
    end
    if #plan.later > 0 then
        Heading("Not yet")
        for _, entry in ipairs(plan.later) do
            Step(entry, nil, GREY .. entry.name .. "|r", RED .. entry.why .. "|r", ns.ICONS.pickup)
        end
    end
    if y == 0 then
        Note(GREEN .. "Nothing left to do for this dungeon.|r")
    end
    window.content:SetHeight(math.max(10, y + 4))
end

------------------------------------------------------------------ the journal's button

-- The journal's quest list has a Track button under its "Quests" title, with
-- room left of it for a button the journal calls questRouteButton (its own
-- Route is not in the release). Guide sits there; Track moves right of it.
local journalButton

local function MakeJournalButton(journal)
    local parent = journal.questLeftPanel
    if not parent then return nil end
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    local FDJ = ns.FDJ()
    if FDJ and FDJ.OwnFonts then ns.Try(FDJ.OwnFonts, b) end
    b:SetSize(80, 22)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, -30)
    b:SetText("Guide")
    b:SetScript("OnClick", function(self)
        if not self.dungeon then return end
        if ns.Guide.Active() == self.dungeon then
            if window and window:IsShown() then ns.Guide.Stop() else UI.ShowWindow() end
        else
            ns.Guide.Start(self.dungeon)
        end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if ns.Guide.Active() == self.dungeon then
            GameTooltip:AddLine("Dungeon Quest Guide: on")
            GameTooltip:AddLine("Click to stop guiding (or to show the guide if you closed it).", 1, 1, 1, true)
        else
            GameTooltip:AddLine("Dungeon Quest Guide")
            GameTooltip:AddLine("Step by step to every quest for this dungeon you can take: each quest chain first, "
                .. "in the quickest order from where you stand, then the entrance. The journal's arrow and TomTom lead the way.", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    journal.questRouteButton = b
    return b
end

function UI.PlaceJournalButton(dungeon)
    local journal = _G.ForeverDungeonJournalFrame
    if not journal then return end
    journalButton = journalButton or MakeJournalButton(journal)
    if not journalButton then return end
    local show = dungeon and #ns.DungeonQuests(dungeon) > 0
    journalButton.dungeon = show and dungeon or nil
    journalButton:SetShown(show and true or false)
    UI.UpdateJournalButton()
end

function UI.UpdateJournalButton()
    local b = journalButton
    if not (b and b.dungeon) then return end
    local on = ns.Guide.Active() == b.dungeon
    b:SetText(on and "Guiding" or "Guide")
    if on then b:LockHighlight() else b:UnlockHighlight() end
end

local hooked
local function HookJournal()
    local FDJ = ns.FDJ()
    if hooked or not (FDJ and type(FDJ.UpdateQuestTrackButton) == "function") then return end
    hooked = true
    local original = FDJ.UpdateQuestTrackButton
    -- Ours first, so the journal lines Track up right of it.
    FDJ.UpdateQuestTrackButton = function(name, ...)
        pcall(UI.PlaceJournalButton, name)
        return original(name, ...)
    end
end

------------------------------------------------------------------ /dqg

local function FindDungeon(text)
    text = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    local FDJ = ns.FDJ() or {}
    local hit
    for name in pairs(FDJ.DB or {}) do
        local lower = name:lower()
        if lower == text then return name end
        if lower:find(text, 1, true) then hit = hit or name end
    end
    -- the journal's own short names: "dm", "sfk", "rfc"...
    for name, aliases in pairs(FDJ.DUNGEON_SEARCH_ALIASES or {}) do
        for _, alias in ipairs(type(aliases) == "table" and aliases or {}) do
            if type(alias) == "string" and alias:lower() == text and FDJ.DB and FDJ.DB[name] then return name end
        end
    end
    return hit
end

local function Slash(msg)
    msg = msg or ""
    local cmd = msg:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if cmd == "stop" then
        ns.Guide.Stop()
        ns.Print("stopped.")
    elseif cmd == "tomtom" or cmd == "arrow" then
        local key = cmd == "tomtom" and "tomtom" or "journalArrow"
        ns.DB()[key] = not ns.DB()[key]
        ns.Guide.Repoint()
        ns.Print((key == "tomtom" and "TomTom waypoints " or "Journal arrow ") .. (ns.DB()[key] and "on." or "off."))
        UI.Update()
    elseif cmd == "list" then
        UI.ShowWindow("list")
    elseif cmd == "" then
        UI.ToggleWindow()
    else
        local name = FindDungeon(msg)
        if name then
            ns.Guide.Start(name)
        else
            ns.Print("no dungeon called \"" .. msg .. "\". /dqg shows the list.")
        end
    end
end

------------------------------------------------------------------ the minimap button

local MINIMAP_ICON = "Interface\\Icons\\INV_Misc_Map_01"

local function MinimapTooltip(tip)
    tip:AddLine("Dungeon Quest Guide")
    local dungeon = ns.Guide.Active()
    local last = ns.CharDB().lastActive
    if dungeon then
        tip:AddLine("Guiding: " .. dungeon, 1, 1, 1)
        local current = ns.Guide.current
        if current and current.title then tip:AddLine("Next: " .. current.title, 1, 1, 1, true) end
    else
        tip:AddLine("Off", 0.6, 0.6, 0.6)
    end
    tip:AddLine("Click: show or hide the window (the arrow stays).", 0.8, 0.8, 0.8, true)
    if dungeon then
        tip:AddLine("Right-click: turn it off (the arrow and the window go away).", 0.8, 0.8, 0.8, true)
    elseif last then
        tip:AddLine("Right-click: turn it back on (" .. last .. ").", 0.8, 0.8, 0.8, true)
    end
end

-- Left: the window. Right: the guide off (arrows, pin and window away), or
-- back on with the dungeon it was on.
function UI.MinimapClick(button)
    if button == "RightButton" then
        local dungeon = ns.Guide.Active()
        if dungeon then
            ns.Guide.Stop()
            ns.Print("off.")
        else
            local last = ns.CharDB().lastActive
            if last then ns.Guide.Start(last) else UI.ShowWindow("list") end
        end
    else
        UI.ToggleWindow()
    end
    if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
end

-- The icon goes grey while the guide is off.
local minimapIcon
function UI.UpdateMinimapIcon()
    local tex = minimapIcon
    if not tex then
        local dbIcon = LibStub and LibStub("LibDBIcon-1.0", true)
        local button = dbIcon and dbIcon.GetMinimapButton and ns.Try(dbIcon.GetMinimapButton, dbIcon, "DungeonQuestGuide")
        tex = button and button.icon
    end
    if tex and tex.SetDesaturated then tex:SetDesaturated(not ns.Guide.Active()) end
end

local minimapButton
function UI.MakeMinimapButton()
    if minimapButton then return minimapButton end
    local db = ns.DB()
    db.minimap = type(db.minimap) == "table" and db.minimap or {}
    db.minimap.hide = false
    local broker = LibStub and LibStub("LibDataBroker-1.1", true)
    local dbIcon = LibStub and LibStub("LibDBIcon-1.0", true)
    if broker and dbIcon then
        local ok = pcall(function()
            local object = broker:NewDataObject("DungeonQuestGuide", {
                type = "launcher", text = "Dungeon Quest Guide", icon = MINIMAP_ICON,
                OnClick = function(_, button) UI.MinimapClick(button) end,
                OnTooltipShow = MinimapTooltip,
            })
            dbIcon:Register("DungeonQuestGuide", object, db.minimap)
        end)
        if ok then
            minimapButton = "LibDBIcon"
            UI.UpdateMinimapIcon()
            return minimapButton
        end
    end
    if not Minimap then return nil end
    -- A plain round button on the minimap's edge.
    local b = CreateFrame("Button", "DungeonQuestGuideMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexture(MINIMAP_ICON)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture([[Interface\Minimap\MiniMap-TrackingBorder]])
    b:SetHighlightTexture([[Interface\Minimap\UI-Minimap-ZoomButton-Highlight]])
    local radius = ((Minimap.GetWidth and Minimap:GetWidth()) or 140) / 2 + 5
    local a = math.rad(200)
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * radius, math.sin(a) * radius)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(_, button) UI.MinimapClick(button) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        MinimapTooltip(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    minimapButton, minimapIcon = b, icon
    UI.UpdateMinimapIcon()
    return b
end

function UI.Init()
    UI.MakeMinimapButton()
    HookJournal()
    if ns.Guide.Active() and ns.CharDB().windowShown then
        if C_Timer and C_Timer.After then C_Timer.After(3.5, UI.ShowWindow) else UI.ShowWindow() end
    end
end

SLASH_DUNGEONQUESTGUIDE1 = "/dqg"
SLASH_DUNGEONQUESTGUIDE2 = "/questguide"
SlashCmdList.DUNGEONQUESTGUIDE = Slash

HookJournal() -- the journal is loaded before us
