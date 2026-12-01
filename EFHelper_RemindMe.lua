-- ----------------------------------------------------------------------------
-- EFHelper_RemindMe.lua
-- Minimalist Town & Capital City Arrival Reminders for WoW Forever
-- ----------------------------------------------------------------------------
local addonName, addonTable = ...
local EFHelper = _G.EFHelper or addonTable
local RemindMe = EFHelper:NewModule("RemindMe", "AceEvent-3.0", "AceTimer-3.0")
EFHelper.RemindMe = RemindMe
addonTable.RemindMe = RemindMe

local Utils = EFHelper.Utils
local UI = EFHelper.UI

local MAX_VISIBLE_ROWS = 8
local ROW_HEIGHT = 18
local BASE_FRAME_WIDTH = 260

-- Session runtime state (intentionally not persisted across /reload or logout)
RemindMe._wasInTown = false
RemindMe._wasInCapital = false
RemindMe._lastCapitalName = nil
RemindMe._hiddenForCurrentVisit = false
RemindMe._isTestPreview = false
RemindMe._configPanel = nil

-- ----------------------------------------------------------------------------
-- Database Accessors
-- ----------------------------------------------------------------------------
function RemindMe:GetProfileDB()
    if EFHelper.db and EFHelper.db.profile and EFHelper.db.profile.RemindMe then
        return EFHelper.db.profile.RemindMe
    end
    EFHelperDB = EFHelperDB or {}
    EFHelperDB.RemindMe = EFHelperDB.RemindMe or {}
    local db = EFHelperDB.RemindMe
    if db.enabled == nil then db.enabled = true end
    if db.includeSmallTowns == nil then db.includeSmallTowns = true end
    if db.snoozeDelayMinutes == nil then db.snoozeDelayMinutes = 10 end
    if db.exitDebounceSec == nil then db.exitDebounceSec = 60 end
    return db
end

function RemindMe:GetCharDB()
    if EFHelper.db and EFHelper.db.char and EFHelper.db.char.RemindMe then
        local db = EFHelper.db.char.RemindMe
        if not db.reminders then db.reminders = {} end
        if db.lastSnoozeTime == nil then db.lastSnoozeTime = 0 end
        if db.lastExitTime == nil then db.lastExitTime = 0 end
        return db
    end
    EFHelperCharDB = EFHelperCharDB or {}
    EFHelperCharDB.RemindMe = EFHelperCharDB.RemindMe or {}
    local db = EFHelperCharDB.RemindMe
    if not db.reminders then db.reminders = {} end
    if db.lastSnoozeTime == nil then db.lastSnoozeTime = 0 end
    if db.lastExitTime == nil then db.lastExitTime = 0 end
    return db
end

function RemindMe:NotifyConfigPanel()
    if self._configPanel and self._configPanel.OnRefresh and self._configPanel:IsVisible() then
        self._configPanel:OnRefresh()
    end
end

-- ----------------------------------------------------------------------------
-- Canonical Capital Cities & Vanilla Towns Database
-- ----------------------------------------------------------------------------
local CAPITAL_MAP_IDS = {
    [1453] = "Stormwind City",
    [1454] = "Orgrimmar",
    [1455] = "Ironforge",
    [1456] = "Thunder Bluff",
    [1457] = "Darnassus",
    [1458] = "Undercity",
    -- TBC / Expansion Compatibility
    [103]  = "The Exodar",
    [110]  = "Silvermoon City",
    [111]  = "Shattrath City",
    [125]  = "Dalaran",
}

local CAPITAL_NAMES = {
    ["stormwind city"] = "Stormwind City",
    ["stormwind"] = "Stormwind City",
    ["orgrimmar"] = "Orgrimmar",
    ["ironforge"] = "Ironforge",
    ["thunder bluff"] = "Thunder Bluff",
    ["darnassus"] = "Darnassus",
    ["undercity"] = "Undercity",
    ["the exodar"] = "The Exodar",
    ["exodar"] = "The Exodar",
    ["silvermoon city"] = "Silvermoon City",
    ["silvermoon"] = "Silvermoon City",
    ["shattrath city"] = "Shattrath City",
    ["shattrath"] = "Shattrath City",
    ["dalaran"] = "Dalaran",
}

local VANILLA_TOWNS = {
    -- Kalimdor Starter & Leveling Hubs
    ["valley of trials"] = "Valley of Trials",
    ["razor hill"] = "Razor Hill",
    ["sen'jin village"] = "Sen'jin Village",
    ["camp narache"] = "Camp Narache",
    ["bloodhoof village"] = "Bloodhoof Village",
    ["shadowglen"] = "Shadowglen",
    ["aldrassil"] = "Aldrassil",
    ["dolanaar"] = "Dolanaar",
    ["rut'theran village"] = "Rut'theran Village",
    ["auberdine"] = "Auberdine",
    ["grove of the ancients"] = "Grove of the Ancients",
    ["the crossroads"] = "The Crossroads",
    ["crossroads"] = "The Crossroads",
    ["camp taurajo"] = "Camp Taurajo",
    ["ratchet"] = "Ratchet",
    ["sun rock retreat"] = "Sun Rock Retreat",
    ["stonetalon peak"] = "Stonetalon Peak",
    ["malaka'jin"] = "Malaka'jin",
    ["astranaar"] = "Astranaar",
    ["splintertree post"] = "Splintertree Post",
    ["zoram'gar outpost"] = "Zoram'gar Outpost",
    ["silverwind refuge"] = "Silverwind Refuge",
    ["forest song"] = "Forest Song",
    ["freewind post"] = "Freewind Post",
    ["mirage raceway"] = "Mirage Raceway",
    ["nijel's point"] = "Nijel's Point",
    ["ghost walker post"] = "Ghost Walker Post",
    ["shadowprey village"] = "Shadowprey Village",
    ["feathermoon stronghold"] = "Feathermoon Stronghold",
    ["camp mojache"] = "Camp Mojache",
    ["thalanaar"] = "Thalanaar",
    ["gadgetzan"] = "Gadgetzan",
    ["steamwheedle port"] = "Steamwheedle Port",
    ["marshal's refuge"] = "Marshal's Refuge",
    ["cenarion hold"] = "Cenarion Hold",
    ["valor's rest"] = "Valor's Rest",
    ["bronzebeard encampment"] = "Bronzebeard Encampment",
    ["bloodvenom post"] = "Bloodvenom Post",
    ["emerald sanctuary"] = "Emerald Sanctuary",
    ["talonbranch glade"] = "Talonbranch Glade",
    ["timbermaw hold"] = "Timbermaw Hold",
    ["everlook"] = "Everlook",
    ["starfall village"] = "Starfall Village",
    ["theramore isle"] = "Theramore Isle",
    ["brackenwall village"] = "Brackenwall Village",
    ["mudsprocket"] = "Mudsprocket",
    ["nighthaven"] = "Nighthaven",
    ["shrine of remulos"] = "Shrine of Remulos",
    ["talrendis point"] = "Talrendis Point",
    ["valormok"] = "Valormok",

    -- Eastern Kingdoms Starter & Leveling Hubs
    ["deathknell"] = "Deathknell",
    ["brill"] = "Brill",
    ["the bulwark"] = "The Bulwark",
    ["bulwark"] = "The Bulwark",
    ["the sepulcher"] = "The Sepulcher",
    ["sepulcher"] = "The Sepulcher",
    ["southshore"] = "Southshore",
    ["tarren mill"] = "Tarren Mill",
    ["refuge pointe"] = "Refuge Pointe",
    ["hammerfall"] = "Hammerfall",
    ["aerie peak"] = "Aerie Peak",
    ["revantusk village"] = "Revantusk Village",
    ["chillwind camp"] = "Chillwind Camp",
    ["chillwind point"] = "Chillwind Camp",
    ["light's hope chapel"] = "Light's Hope Chapel",
    ["northshire abbey"] = "Northshire Abbey",
    ["northshire valley"] = "Northshire Valley",
    ["goldshire"] = "Goldshire",
    ["eastvale logging camp"] = "Eastvale Logging Camp",
    ["sentinel hill"] = "Sentinel Hill",
    ["lakeshire"] = "Lakeshire",
    ["darkshire"] = "Darkshire",
    ["booty bay"] = "Booty Bay",
    ["grom'gol base camp"] = "Grom'gol Base Camp",
    ["grom'gol"] = "Grom'gol Base Camp",
    ["rebel camp"] = "Rebel Camp",
    ["nesingwary's expedition"] = "Nesingwary's Expedition",
    ["coldridge valley"] = "Coldridge Valley",
    ["anvilmar"] = "Anvilmar",
    ["kharanos"] = "Kharanos",
    ["brewnall village"] = "Brewnall Village",
    ["steelgrill's depot"] = "Steelgrill's Depot",
    ["thelsamar"] = "Thelsamar",
    ["farstrider lodge"] = "Farstrider Lodge",
    ["ironband's compound"] = "Ironband's Compound",
    ["menethil harbor"] = "Menethil Harbor",
    ["greenwarden's grove"] = "Greenwarden's Grove",
    ["kargath"] = "Kargath",
    ["thorium point"] = "Thorium Point",
    ["morgan's vigil"] = "Morgan's Vigil",
    ["flame crest"] = "Flame Crest",
    ["stonard"] = "Stonard",
    ["nethergarde keep"] = "Nethergarde Keep",
}

-- Safe inn/tavern subzone suffixes (avoids false positives on hostile mob camps/keeps)
local SAFE_INN_PATTERNS = {
    "^inn$",
    "%s+inn$",
    "^tavern$",
    "%s+tavern$",
    "%s+hostel$",
    "wayfarer's rest$",
    "thunderbrew distillery$",
}

--- Evaluates the player's current location against capitals, small towns, and resting state.
-- @return inTown (boolean), isCapital (boolean), locationName (string)
function RemindMe:GetCurrentLocationInfo()
    -- 1. Check uiMapID for Capital Cities
    local mapID
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, id = pcall(C_Map.GetBestMapForUnit, "player")
        if ok and id then mapID = id end
    end

    if mapID and CAPITAL_MAP_IDS[mapID] then
        return true, true, CAPITAL_MAP_IDS[mapID]
    end

    -- 2. Check Primary Zone Text for Capital Cities
    local zoneText = GetRealZoneText and GetRealZoneText() or (GetZoneText and GetZoneText()) or ""
    if zoneText and not Utils.IsSecret(zoneText) and zoneText ~= "" then
        local lowerZone = zoneText:lower():match("^%s*(.-)%s*$")
        if CAPITAL_NAMES[lowerZone] then
            return true, true, CAPITAL_NAMES[lowerZone]
        end
    end

    -- If small towns are disabled in settings, stop here
    local profileDB = self:GetProfileDB()
    if profileDB.includeSmallTowns == false then
        return false, false, ""
    end

    -- 3. Check SubZone and Minimap Zone Text against explicit Vanilla Towns & safe Inn patterns
    local subZone = (GetSubZoneText and GetSubZoneText()) or ""
    local miniZone = (GetMinimapZoneText and GetMinimapZoneText()) or ""

    for _, rawName in ipairs({ subZone, miniZone }) do
        if rawName and not Utils.IsSecret(rawName) and rawName ~= "" then
            local clean = rawName:lower():match("^%s*(.-)%s*$")
            if clean and clean ~= "" then
                if VANILLA_TOWNS[clean] then
                    return true, false, VANILLA_TOWNS[clean]
                end

                for _, pat in ipairs(SAFE_INN_PATTERNS) do
                    if clean:find(pat) then
                        return true, false, rawName
                    end
                end
            end
        end
    end

    -- 4. Check Rested State (Catches inside of all minor settlement inns worldwide)
    if IsResting and IsResting() then
        local loc = (subZone ~= "" and not Utils.IsSecret(subZone) and subZone)
            or (miniZone ~= "" and not Utils.IsSecret(miniZone) and miniZone)
            or (zoneText ~= "" and not Utils.IsSecret(zoneText) and zoneText)
            or "Town Inn"
        return true, false, loc
    end

    return false, false, ""
end

-- ----------------------------------------------------------------------------
-- Reminder Management
-- ----------------------------------------------------------------------------
function RemindMe:AddReminder(text, capitalOnly)
    if not text or text == "" then return nil end
    local charDB = self:GetCharDB()
    local id = tostring(time()) .. "_" .. math.random(100, 999)

    local entry = {
        id = id,
        text = text,
        capitalOnly = (capitalOnly == true),
        created = time(),
    }

    table.insert(charDB.reminders, entry)
    self:NotifyConfigPanel()
    return entry
end

function RemindMe:DeleteReminder(id)
    if not id then return false end
    local charDB = self:GetCharDB()
    for i, r in ipairs(charDB.reminders) do
        if r.id == id then
            table.remove(charDB.reminders, i)
            self:RefreshHUD()
            self:NotifyConfigPanel()
            return true
        end
    end
    return false
end

function RemindMe:ClearAllReminders()
    local charDB = self:GetCharDB()
    charDB.reminders = {}
    self._isTestPreview = false
    self:HideHUD()
    self:NotifyConfigPanel()
end

function RemindMe:GetEligibleReminders(isCapital)
    local charDB = self:GetCharDB()
    local eligible = {}
    for _, r in ipairs(charDB.reminders or {}) do
        if isCapital or not r.capitalOnly then
            table.insert(eligible, r)
        end
    end
    return eligible
end

-- ----------------------------------------------------------------------------
-- Minimalist HUD Frame (Replicating PartyRXP HUD Architecture)
-- ----------------------------------------------------------------------------
function RemindMe:CreateHUD()
    if self.hud then return self.hud end

    local f = UI.CreateBackdropFrame("Frame", "EFHelperRemindMeFrame", UIParent, BASE_FRAME_WIDTH, 60)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)

    self:RestorePosition(f)

    -- Header Bar
    local headerText = f:CreateFontString(nil, "OVERLAY")
    UI.SetupFontString(headerText, 12, "OUTLINE")
    headerText:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -6)
    headerText:SetJustifyH("LEFT")
    headerText:SetWordWrap(false)
    headerText:SetText("|cff0cd29fRemindMe|r")
    f.headerText = headerText

    local divider = f:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -23)
    divider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -23)
    divider:SetColorTexture(0.20, 0.22, 0.26, 0.85)
    f.divider = divider

    -- Pool of interactive reminder rows
    f.rows = {}
    for i = 1, MAX_VISIBLE_ROWS do
        local row = CreateFrame("Button", nil, f)
        row:SetHeight(ROW_HEIGHT)
        row:SetPoint("LEFT", f, "LEFT", 6, 0)
        row:SetPoint("RIGHT", f, "RIGHT", -6, 0)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:RegisterForDrag("LeftButton")

        -- Subtle turquoise highlight matching PartyRXP
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(0.05, 0.82, 0.62, 0.16)
        row.hl = hl

        -- Close / Delete button [x] (single-point CENTER anchor prevents WoW FontString ellipsis truncation)
        local closeBtn = CreateFrame("Button", nil, row)
        closeBtn:SetSize(26, 16)
        closeBtn:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -1)
        local closeText = closeBtn:CreateFontString(nil, "OVERLAY")
        UI.SetupFontString(closeText, 11, "OUTLINE")
        closeText:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
        closeText:SetText("|cff8899aa[x]|r")
        closeBtn.text = closeText

        closeBtn:SetScript("OnEnter", function() closeText:SetText("|cffff5555[x]|r") end)
        closeBtn:SetScript("OnLeave", function() closeText:SetText("|cff8899aa[x]|r") end)
        closeBtn:SetScript("OnClick", function()
            if row._isTestSample then
                RemindMe:HideHUD()
            elseif row._reminderID then
                RemindMe:DeleteReminder(row._reminderID)
            end
        end)
        row.closeBtn = closeBtn

        -- Reminder text (multi-line word-wrapped; unconstrained vertically so it never truncates with "...")
        local text = row:CreateFontString(nil, "OVERLAY")
        UI.SetupFontString(text, 12, "OUTLINE")
        text:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -2)
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        text:SetWordWrap(true)
        if text.SetNonSpaceWrap then
            text:SetNonSpaceWrap(true)
        end
        row.text = text

        -- Drag forwarding to frame
        row:SetScript("OnDragStart", function()
            local s = f:GetScript("OnDragStart")
            if s then s(f) end
        end)
        row:SetScript("OnDragStop", function()
            local s = f:GetScript("OnDragStop")
            if s then s(f) end
        end)

        -- Forward Shift-RightClick for lock toggle
        row:SetScript("OnClick", function(_, mouseBtn)
            if mouseBtn == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() then
                local onRight = f:GetScript("OnMouseUp")
                if onRight then onRight(f, "RightButton") end
            end
        end)

        row:SetScript("OnEnter", function(selfRow)
            if selfRow._fullText then
                GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
                GameTooltip:ClearLines()
                if selfRow._isCapital then
                    GameTooltip:AddLine("Capital City Reminder", 1, 0.82, 0)
                else
                    GameTooltip:AddLine("Town Reminder", 0.05, 0.82, 0.62)
                end
                GameTooltip:AddLine(selfRow._fullText, 1, 1, 1, true)
                if selfRow._created then
                    local dt = date("%Y-%m-%d %H:%M", selfRow._created)
                    GameTooltip:AddLine("Set: " .. dt, 0.6, 0.6, 0.6)
                end
                GameTooltip:AddLine("|cff55ff55Click [x] to mark completed.|r", 0.7, 0.7, 0.7)
                GameTooltip:Show()
            end
        end)

        row:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        row:Hide()
        f.rows[i] = row
    end

    -- Bottom Snooze Button
    local snoozeBtn = CreateFrame("Button", nil, f)
    snoozeBtn:SetHeight(16)
    snoozeBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 4)
    snoozeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 4)
    local snoozeText = snoozeBtn:CreateFontString(nil, "OVERLAY")
    UI.SetupFontString(snoozeText, 11, "OUTLINE")
    snoozeText:SetPoint("CENTER", snoozeBtn, "CENTER", 0, 0)
    snoozeText:SetText("|cff8899aa[Hide / Snooze]|r")
    snoozeBtn.text = snoozeText

    snoozeBtn:SetScript("OnEnter", function() snoozeText:SetText("|cffffffff[Hide / Snooze]|r") end)
    snoozeBtn:SetScript("OnLeave", function() snoozeText:SetText("|cff8899aa[Hide / Snooze]|r") end)
    snoozeBtn:SetScript("OnClick", function() RemindMe:SnoozeAndHide() end)
    f.snoozeBtn = snoozeBtn

    -- Make frame movable by default and lockable via Shift-RightClick
    UI.MakeMovable(f, function() return self:GetProfileDB() end, {
        moduleTag = "[EFHelper RemindMe]",
        lockKey = "locked",
        propagateClicksWhenLocked = false,
        isTestModeFn = function() return self._isTestPreview end,
        onSavePos = function(frame)
            self:SavePosition(frame)
        end,
    })

    f:Hide()
    self.hud = f
    return f
end

function RemindMe:RestorePosition(f)
    local db = self:GetProfileDB()
    f:ClearAllPoints()
    if db.pos and db.pos.point then
        f:SetPoint(db.pos.point, UIParent, db.pos.relPoint or db.pos.point, db.pos.x or 0, db.pos.y or 0)
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -180)
    end
end

function RemindMe:SavePosition(f)
    local db = self:GetProfileDB()
    local point, _, relPoint, x, y = f:GetPoint()
    db.pos = {
        point = point,
        relPoint = relPoint,
        x = math.floor((x or 0) + 0.5),
        y = math.floor((y or 0) + 0.5),
    }
end

function RemindMe:ShowTestHUD()
    self._isTestPreview = true
    self:RefreshHUD("Test Orgrimmar", true)
end

function RemindMe:RefreshHUD(overrideLocation, overrideIsCapital)
    local f = self:CreateHUD()
    local inTown, isCapital, locName

    if overrideLocation then
        inTown = true
        isCapital = overrideIsCapital or false
        locName = overrideLocation
    elseif self._isTestPreview then
        inTown = true
        isCapital = true
        locName = "Test Orgrimmar"
    else
        inTown, isCapital, locName = self:GetCurrentLocationInfo()
    end

    local eligible = self:GetEligibleReminders(isCapital)

    -- If in test preview mode with no active reminders, provide sample entries for positioning
    if #eligible == 0 and self._isTestPreview then
        eligible = {
            { id = "_test_1", text = "Sample: Buy food & water (Town/City)", capitalOnly = false, isTestSample = true },
            { id = "_test_2", text = "Sample: Check Auction House (-c)", capitalOnly = true, isTestSample = true },
        }
    end

    if #eligible == 0 then
        self._isTestPreview = false
        f:Hide()
        return
    end

    -- Update header (include count badge if more than MAX_VISIBLE_ROWS)
    local displayLoc = locName ~= "" and locName or "Town"
    local overflowTag = (#eligible > MAX_VISIBLE_ROWS) and string.format(" |cff8899aa[%d/%d]|r", MAX_VISIBLE_ROWS, #eligible) or ""
    f.headerText:SetText(string.format("|cff0cd29fRemindMe|r |cff8899aa(|r|cffffd100%s|r|cff8899aa)|r%s", displayLoc, overflowTag))

    local headerW = (f.headerText.GetUnboundedStringWidth and f.headerText:GetUnboundedStringWidth()) or f.headerText:GetStringWidth() or 140
    local maxTextWidth = math.max(140, headerW)

    -- Pass 1: Set text unconstrained to measure natural single-line width
    for i = 1, MAX_VISIBLE_ROWS do
        local row = f.rows[i]
        local rem = eligible[i]
        if rem then
            local prefix = rem.capitalOnly and "|cffffd100[C]|r " or "|cff0cd29f•|r "
            row.text:SetWidth(0)
            row.text:SetText(prefix .. rem.text)
            row._reminderID = rem.id
            row._isTestSample = rem.isTestSample or false
            row._fullText = rem.text
            row._isCapital = rem.capitalOnly
            row._created = rem.created

            local w = (row.text.GetUnboundedStringWidth and row.text:GetUnboundedStringWidth()) or row.text:GetStringWidth() or 0
            if w > maxTextWidth then maxTextWidth = w end
        else
            row:Hide()
        end
    end

    local totalWidth = math.min(380, math.max(BASE_FRAME_WIDTH, maxTextWidth + 52))
    local textWrapWidth = totalWidth - 48
    local yOffset = -28

    -- Pass 2: Apply wrap width, measure multi-line height, and stack rows dynamically
    for i = 1, MAX_VISIBLE_ROWS do
        local row = f.rows[i]
        local rem = eligible[i]
        if rem then
            row.text:SetWidth(textWrapWidth)
            local textH = (row.text.GetStringHeight and row.text:GetStringHeight()) or 14
            local rowH = math.max(ROW_HEIGHT, math.ceil(textH) + 6)

            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", f, "TOPLEFT", 8, yOffset)
            row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, yOffset)
            row:SetHeight(rowH)
            row:Show()

            yOffset = yOffset - rowH - 2
        end
    end

    local totalHeight = math.abs(yOffset) + 24
    f:SetSize(totalWidth, totalHeight)
    f:Show()
end

function RemindMe:HideHUD()
    self._isTestPreview = false
    if self.hud then
        self.hud:Hide()
    end
end

function RemindMe:SnoozeAndHide()
    if self._isTestPreview then
        self:HideHUD()
        return
    end
    local charDB = self:GetCharDB()
    local _, isCapital, locName = self:GetCurrentLocationInfo()
    charDB.lastSnoozeTime = time()
    charDB.lastSnoozeTown = (locName ~= "" and locName) or charDB.lastSnoozeTown
    charDB.lastSnoozeCapital = isCapital or false
    self._hiddenForCurrentVisit = true
    self:HideHUD()
end

-- ----------------------------------------------------------------------------
-- Hysteresis & Location Tracking Ticker
-- ----------------------------------------------------------------------------
function RemindMe:CheckLocationState()
    local profileDB = self:GetProfileDB()
    if profileDB.enabled == false then
        self._wasInTown = false
        self._wasInCapital = false
        self:HideHUD()
        return
    end

    local charDB = self:GetCharDB()
    local inTown, isCapital, locName = self:GetCurrentLocationInfo()
    local now = time()

    -- Sanitize legacy GetTime() or future timestamps in SavedVariables
    if (charDB.lastSnoozeTime or 0) > now then charDB.lastSnoozeTime = 0 end
    if (charDB.lastExitTime or 0) > now then charDB.lastExitTime = 0 end

    if inTown then
        local enteredFromWilds = not self._wasInTown
        local upgradedToCapital = isCapital and not self._wasInCapital
        local changedCapital = isCapital and (self._lastCapitalName ~= nil and self._lastCapitalName ~= locName)

        self._wasInTown = true
        self._wasInCapital = isCapital
        if isCapital then
            self._lastCapitalName = locName
        end

        local snoozeSec = (profileDB.snoozeDelayMinutes or 10) * 60
        local exitSec = profileDB.exitDebounceSec or 60
        local hasActiveSnooze = (charDB.lastSnoozeTime or 0) > 0 and ((now - charDB.lastSnoozeTime) < snoozeSec)

        if upgradedToCapital or changedCapital then
            -- Arrived at a Capital City (e.g. Hearthstone/Portal from small town inn, or Zeppelin between capitals)
            local snoozedThisSameCapital = hasActiveSnooze and charDB.lastSnoozeCapital and (charDB.lastSnoozeTown == locName)
            self._hiddenForCurrentVisit = snoozedThisSameCapital
        elseif enteredFromWilds then
            -- Entered a town or capital from the outdoors
            local isSameSnoozedTown = (charDB.lastSnoozeTown == locName)
            local briefExitLockout = isSameSnoozedTown and (charDB.lastExitTime or 0) > 0 and ((now - charDB.lastExitTime) < exitSec)

            if hasActiveSnooze and (isSameSnoozedTown or not isCapital or charDB.lastSnoozeCapital) then
                self._hiddenForCurrentVisit = true
            elseif briefExitLockout and (charDB.lastSnoozeTime or 0) > 0 then
                self._hiddenForCurrentVisit = true
            else
                self._hiddenForCurrentVisit = false
            end
        end

        if not self._hiddenForCurrentVisit then
            local eligible = self:GetEligibleReminders(isCapital)
            if #eligible > 0 then
                if enteredFromWilds or upgradedToCapital or changedCapital or (self.hud and self.hud:IsShown() and not self._isTestPreview) then
                    self._isTestPreview = false
                    self:RefreshHUD(locName, isCapital)
                end
            elseif not self._isTestPreview then
                self:HideHUD()
            end
        end
    else
        if self._wasInTown then
            -- Exited town into the wilds
            self._wasInTown = false
            self._wasInCapital = false
            charDB.lastExitTime = now
        end
        if not self._isTestPreview then
            self:HideHUD()
        end
    end
end

-- ----------------------------------------------------------------------------
-- Slash Command (/remindme, /remind)
-- ----------------------------------------------------------------------------
SLASH_REMINDME1 = "/remindme"
SLASH_REMINDME2 = "/remind"

SlashCmdList["REMINDME"] = function(msg)
    local raw = msg and msg:match("^%s*(.-)%s*$") or ""

    if raw == "" or raw:lower() == "list" then
        local charDB = RemindMe:GetCharDB()
        local count = #(charDB.reminders or {})
        if count == 0 then
            print("|cff0cd29f[EFHelper RemindMe]|r No pending reminders. Use |cffffffff/remindme [-c] <text>|r to set one.")
        else
            print(string.format("|cff0cd29f[EFHelper RemindMe]|r Pending Reminders (%d):", count))
            for i, r in ipairs(charDB.reminders) do
                local tag = r.capitalOnly and " |cffffd100[Capital Only]|r" or ""
                print(string.format("  |cff8899aa[%d]|r %s%s", i, r.text, tag))
            end
            print("|cff8899aaType /remindme clear to remove all, or click [x] on the popup.|r")
        end
        return
    end

    if raw:lower() == "clear" then
        RemindMe:ClearAllReminders()
        print("|cff0cd29f[EFHelper RemindMe]|r Cleared all pending reminders.")
        return
    end

    if raw:lower() == "test" then
        RemindMe:ShowTestHUD()
        print("|cff0cd29f[EFHelper RemindMe]|r Displaying test popup (drag to move, Shift-RightClick to lock).")
        return
    end

    -- Parse standalone -c / -C flag (token-matched to avoid corrupting hyphenated words like "re-check")
    local capitalOnly = false
    local words = {}
    for token in raw:gmatch("%S+") do
        if token:lower() == "-c" then
            capitalOnly = true
        else
            table.insert(words, token)
        end
    end
    local clean = table.concat(words, " ")

    if clean == "" then
        print("|cff0cd29f[EFHelper RemindMe]|r Reminder text cannot be empty.")
        return
    end

    RemindMe:AddReminder(clean, capitalOnly)
    local cityBadge = capitalOnly and " |cffffd100[Capital City Only]|r" or " (Towns & Cities)"
    print(string.format("|cff0cd29f[EFHelper RemindMe]|r Reminder saved: \"|cffffffff%s|r\"%s.", clean, cityBadge))

    -- If player is currently already inside a matching town/city, immediately show/update HUD
    local inTown, isCapital, locName = RemindMe:GetCurrentLocationInfo()
    if inTown and (isCapital or not capitalOnly) then
        RemindMe._hiddenForCurrentVisit = false
        RemindMe._isTestPreview = false
        RemindMe:RefreshHUD(locName, isCapital)
    end
end

-- ----------------------------------------------------------------------------
-- Lifecycle & Event Handlers
-- ----------------------------------------------------------------------------
function RemindMe:OnInitialize()
    self:GetProfileDB()
    self:GetCharDB()
end

function RemindMe:OnEnable()
    self:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        RemindMe:CheckLocationState()
    end)
    self:RegisterEvent("ZONE_CHANGED", function()
        RemindMe:CheckLocationState()
    end)
    self:RegisterEvent("ZONE_CHANGED_NEW_AREA", function()
        RemindMe:CheckLocationState()
    end)
    self:RegisterEvent("ZONE_CHANGED_INDOORS", function()
        RemindMe:CheckLocationState()
    end)
    self:RegisterEvent("PLAYER_UPDATE_RESTING", function()
        RemindMe:CheckLocationState()
    end)

    -- 2.0s background location ticker to catch smooth border transitions
    self.locationTicker = self:ScheduleRepeatingTimer(function()
        RemindMe:CheckLocationState()
    end, 2.0)
end

function RemindMe:OnDisable()
    if self.locationTicker then
        self:CancelTimer(self.locationTicker)
        self.locationTicker = nil
    end
    self:HideHUD()
end
