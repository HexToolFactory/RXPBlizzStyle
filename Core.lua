local addonName, ns = ...

-- RestedXP is restyled from the outside: RXPGuides is replaced as a whole on every update, so
-- nothing in its folder is touched. Its addon table is private, but RXPGuides.lua publishes it as
-- the global "RXP" (for debugging), and its windows are the global frames RXPFrame / RXPG_ARROW.
--
-- RestedXP's own windows cannot simply be hidden or switched off: every line of a step is bound
-- to a frame in those windows, and those frames' events and OnUpdate scripts are what detect that
-- a line is done. So the windows stay alive and shown, parked in an invisible holder (see Stow),
-- while this addon draws the same data in its own frames.

ns.defaults = {
    tracker = true,       -- quest tracker style display instead of the RestedXP guide window
    attach = true,        -- keep that display where the quest tracker's next section would be
    limit = true,         -- cut that display off at a line on the screen (RXPBlizzStyleDB.bottom)
    hideQuests = true,    -- hide Blizzard's quest tracker while a guide is shown
    questie = true,       -- Questie's map pin tooltip when hovering a quest line
    upcoming = 3,         -- how many upcoming steps to list
    arrowText = true,     -- write the current step under the waypoint arrow
    tomtom = true,        -- hand the waypoint to TomTom's arrow when TomTom is loaded
    prereqPrompt = true,  -- ask about missing prerequisites when a guide is picked
    holdMissing = true,   -- keep steps RestedXP would skip for a missing prerequisite, until ticked off
    reroute = true,       -- plan the route guide again as the player travels (Route.lua)
    tagSpell = "",        -- a spell cast by RestedXP's target macro, to tag the step's mob ("": none)
    dungeonRoute = true,  -- a Generate route button on the DungeonJournal addon's quest list (DungeonJournal.lua)
    groupQuests = true,   -- group members' quest states in DungeonJournal's track window tooltips (GroupQuests.lua)
    sideFrames = true,    -- RestedXP's Active Items and Active Targets windows in the quest tracker's look (SideFrames.lua)
    hideItemWindow = false,   -- hide RestedXP's Active Items window (its key bindings still work)
    hideTargetWindow = false, -- hide RestedXP's Active Targets window (its key bindings and target macro still work)
    lineButtons = true,   -- target and item buttons on the guide's lines (LineButtons.lua)
    lineButtonSide = "RIGHT",   -- those buttons after the lines' text or before it
    textAlign = "LEFT",   -- the guide's text at the frame's left or right side
    darkMode = false,     -- grey frame art and a dark page in Missing Prerequisites, like the DarkMode addon
    textDesaturate = 0,   -- 0-1: the guide's text colours moved toward grey
    fontSize = 0,         -- size of the guide's lines (header bars 2 larger); 0: the quest tracker's own fonts
    upcomingHidden = false,   -- the upcoming steps hidden as a whole (arrow button on the header bar)
    -- Display
    scale = 1,            -- on top of the quest tracker's own scale
    width = 260,
    height = 350,         -- how tall the guide may get while "limit" is on (the yellow line)
    anchor = "TOP",       -- the edge that stays put: the guide grows down from its top, or up from its bottom
}

-- The ranges of the display settings, for the settings panel and for dragging the yellow line.
ns.RANGES = {
    scale = {0.5, 2, 0.05},
    width = {200, 600, 5},
    height = {100, 1200, 10},
    textDesaturate = {0, 1, 0.05},
    fontSize = {0, 30, 1},
}

function ns.Clamp(key, value)
    local range = ns.RANGES[key]
    value = tonumber(value) or ns.defaults[key]
    value = math.min(math.max(value, range[1]), range[2])
    return math.floor(value / range[3] + 0.5) * range[3]
end

local UPDATE_INTERVAL = 0.2

-- Shown but invisible and too small to hover or click: frames parked here keep running.
local holder = CreateFrame("Frame", nil, UIParent)
holder:SetPoint("CENTER")
holder:SetSize(1, 1)
holder:SetScale(0.001)
holder:SetAlpha(0)

local stowed = {}

function ns.Stow(frame)
    if not frame or frame:GetParent() == holder then return end
    if InCombatLockdown() and frame:IsProtected() then return end
    stowed[frame] = stowed[frame] or
        {parent = frame:GetParent(), strata = frame:GetFrameStrata(), level = frame:GetFrameLevel()}
    frame:SetParent(holder)
end

function ns.Unstow(frame)
    local was = frame and stowed[frame]
    if not was then return end
    if InCombatLockdown() and frame:IsProtected() then return end
    stowed[frame] = nil
    if frame:GetParent() ~= holder then return end
    frame:SetParent(was.parent)
    frame:SetFrameStrata(was.strata)
    frame:SetFrameLevel(was.level)
end

local function Print(message)
    print("|cffffd100RestedXP Blizzard Style:|r " .. message)
end
ns.Print = Print

-- The RestedXP addon table once it is far enough along to be read.
function ns.GetRXP()
    local rxp = _G.RXP
    if type(rxp) == "table" and rxp.settings and rxp.settings.profile and rxp.arrowFrame and
        _G.RXPFrame and _G.RXPFrame.activeSteps then
        return rxp
    end
end

-- A line of a step as RestedXP would print it, or nil if the element has no text (yet).
function ns.ElementText(rxp, element)
    local text = element.text
    if type(text) ~= "string" or text == "" or text == " " then return end
    text = rxp.locale.Get(text) or text
    return rxp.ReplaceNpcIds(text, element) or text
end

function ns.StepTitle(rxp, step)
    if step.title and step.title ~= "" then return step.title end
    if step.index then return rxp.locale.Get("Step %d"):format(step.index) end
end

-- Parts that read RestedXP internals run through here: a RestedXP update that changes those
-- internals then switches the part off with one chat line instead of an error on every tick.
local parts = {}

function ns.RegisterPart(name, update, disable)
    parts[#parts + 1] = {name = name, update = update, disable = disable}
end

local function RunParts(rxp)
    for _, part in ipairs(parts) do
        if not part.failed then
            local ok, err = pcall(part.update, rxp)
            if not ok then
                part.failed = true
                pcall(part.disable)
                Print(("the %s was switched off after an error: %s"):format(part.name, tostring(err)))
            end
        end
    end
end

--------------------------------------------------------------------------------------------------
-- Dark mode: the addon's frame art in grey instead of the game's brown and gold, the way the DarkMode addon tints the
-- default interface. Textures register once (ns.Tint) and keep their light colour; a change of the option colours
-- them again, and parts with a look of their own (Missing Prerequisites) are called through ns.OnTheme.

local DARK_ART = 0.35
local tinted = setmetatable({}, {__mode = "k"})
local themeCallbacks = {}
local themeShown

function ns.IsDark()
    return ns.db and ns.db.darkMode and true or false
end

local function TintOne(texture, light)
    if ns.IsDark() then
        local grey = light.dark or DARK_ART
        if texture.SetDesaturated then texture:SetDesaturated(true) end
        texture:SetVertexColor(grey, grey, grey, light[4])
    else
        if texture.SetDesaturated then texture:SetDesaturated(false) end
        texture:SetVertexColor(light[1], light[2], light[3], light[4])
    end
end

-- dark: how light the texture's grey is in dark mode (0-1). Again for a registered texture: its colour once more
-- (after a button got a new texture or atlas).
function ns.Tint(texture, dark)
    if not texture then return end
    if tinted[texture] then
        TintOne(texture, tinted[texture])
        return texture
    end
    local r, g, b, a = texture:GetVertexColor()
    tinted[texture] = {r or 1, g or 1, b or 1, a or 1, dark = dark}
    TintOne(texture, tinted[texture])
    return texture
end

function ns.OnTheme(callback)
    themeCallbacks[#themeCallbacks + 1] = callback
end

local function ApplyTheme()
    local dark = ns.IsDark()
    if dark == themeShown then return end
    themeShown = dark
    for texture, light in pairs(tinted) do TintOne(texture, light) end
    for _, callback in ipairs(themeCallbacks) do callback(dark) end
end

ns.RegisterPart("dark mode", ApplyTheme, function() end)

-- Settings changed: redraw now instead of on the next tick.
function ns.Refresh()
    ns.forceRedraw = true
    local rxp = ns.GetRXP()
    if rxp then RunParts(rxp) end
end

local driver = CreateFrame("Frame")
local sinceUpdate = 0

driver:RegisterEvent("ADDON_LOADED")
driver:SetScript("OnEvent", function(self, event, name)
    if name ~= addonName then return end
    self:UnregisterEvent(event)

    RXPBlizzStyleDB = RXPBlizzStyleDB or {}
    RXPBlizzStyleDB.collapseTainted = nil   -- left by a version that was never released
    -- Up to 1.1 the yellow line was a fixed height on the screen (bottom); since 1.2 it is the guide's height.
    local old = RXPBlizzStyleDB
    if old.height == nil and type(old.bottom) == "number" then
        local spot = old.attach ~= false and old.attachedAt or old.position
        local top = type(spot) == "table" and tonumber(spot.top)
        if top and top - old.bottom >= 100 then old.height = math.floor(math.min(top - old.bottom, 1200) / 10 + 0.5) * 10 end
    end
    -- A 1.2 test build had an Unlock option whose dragging detached the guide from the quest tracker. It is gone:
    -- whoever had it gets the guide back under the tracker, once.
    if old.unlock ~= nil then
        old.unlock = nil
        old.attach = true
    end
    for key, value in pairs(ns.defaults) do
        if RXPBlizzStyleDB[key] == nil then RXPBlizzStyleDB[key] = value end
    end
    ns.db = RXPBlizzStyleDB
    ns.InitOptions()

    self:SetScript("OnUpdate", function(_, elapsed)
        sinceUpdate = sinceUpdate + elapsed
        if sinceUpdate < UPDATE_INTERVAL then return end
        sinceUpdate = 0
        local rxp = ns.GetRXP()
        if rxp then RunParts(rxp) end
    end)
end)

--------------------------------------------------------------------------------------------------
-- Debug report: what this addon is working from right now, as text to copy into a bug report.

local function Plain(value)
    if issecretvalue and issecretvalue(value) then return "<secret>" end
    local text = tostring(value)
    -- The edit box would interpret these codes instead of showing them.
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
    text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|n", " "):gsub("\r?\n", " ")
    return text
end

local function AddOnVersion(name)
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(name, "Version")
    return version and Plain(version) or "?"
end

local function ReportHeader(add, rxp)
    local build, buildNumber, _, interface = GetBuildInfo()
    add(("%s %s, RXPGuides %s, client %s.%s (%s)"):format(addonName, AddOnVersion(addonName), AddOnVersion("RXPGuides"),
                                                         Plain(build), Plain(buildNumber), Plain(interface)))
    add(date("%Y-%m-%d %H:%M:%S"))

    local first, last = UnitName("player")
    local _, class = UnitClass("player")
    local race = UnitRace("player")
    add(("%s%s, %s %s, level %s, %s"):format(Plain(first), last and (" " .. Plain(last)) or "", Plain(race), Plain(class),
                                             Plain(UnitLevel("player")), Plain(UnitFactionGroup("player"))))

    local map = C_Map.GetBestMapForUnit("player")
    local position = map and C_Map.GetPlayerMapPosition(map, "player")
    add(("%s / %s, map %s at %s"):format(Plain(GetRealZoneText()), Plain(GetSubZoneText()), Plain(map),
        position and ("%.1f, %.1f"):format(position.x * 100, position.y * 100) or "?"))

    local keys = {}
    for key in pairs(ns.defaults) do keys[#keys + 1] = key end
    table.sort(keys)
    for i, key in ipairs(keys) do keys[i] = key .. "=" .. Plain(ns.db[key]) end
    add("Settings: " .. table.concat(keys, ", "))

    local status = {}
    for _, part in ipairs(parts) do status[#status + 1] = part.name .. "=" .. (part.failed and "FAILED" or "ok") end
    add("Parts: " .. table.concat(status, ", "))
end

local function ReportElement(add, rxp, element)
    local flags = {}
    if element.completed then flags[#flags + 1] = "completed" end
    if element.skip then flags[#flags + 1] = "skipped" end
    if element.optional then flags[#flags + 1] = "optional" end
    if element.textOnly then flags[#flags + 1] = "note" end
    if element.questId then flags[#flags + 1] = "quest " .. Plain(element.questId) end
    if element.x and element.y then
        flags[#flags + 1] = ("goto %s %.1f, %.1f"):format(Plain(element.zone), element.x, element.y)
    end
    local tag = element.tag and Plain(element.tag) or "?"
    local text = ns.ElementText(rxp, element)
    add(("    %s: %s%s"):format(tag, text and Plain(text) or "(no text)",
                                #flags > 0 and " [" .. table.concat(flags, ", ") .. "]" or ""))
end

local function ReportStep(add, rxp)
    local guide = rxp.currentGuide
    if not guide then return add("No guide loaded.") end
    add(("Guide: %s / %s, version %s"):format(Plain(guide.group), Plain(guide.name), Plain(guide.version)))
    add("Guide progress: step " .. Plain(rxp.GetGuideProgress and rxp.GetGuideProgress()))
    -- What the groups of Missing Prerequisites name towns by (ns.LandmarkReport in Prereqs.lua).
    if ns.LandmarkReport then
        local ok, text = pcall(ns.LandmarkReport)
        add("Landmarks of this zone's map: " .. Plain(ok and text or "error: " .. tostring(text)))
    end
    local steps = _G.RXPFrame and _G.RXPFrame.activeSteps or {}
    if #steps == 0 then add("No active step.") end
    for _, step in ipairs(steps) do
        add(("  Step %s, id %s: %s"):format(Plain(step.index), Plain(step.stepId), Plain(ns.StepTitle(rxp, step))))
        for _, element in ipairs(step.elements or {}) do ReportElement(add, rxp, element) end
    end
end

-- A number for the report: rounded, or what it is instead.
local function Number(value, places)
    if issecretvalue and issecretvalue(value) then return "<secret>" end
    if type(value) ~= "number" then return tostring(value) end
    return ("%." .. (places or 0) .. "f"):format(value)
end

local function YesNo(value)
    if issecretvalue and issecretvalue(value) then return "<secret>" end
    return value and "yes" or "no"
end

-- Why a step has no pin on the map: RestedXP's pin settings, the waypoints of the current and the next steps as its
-- pin code sees them, and the pins it handed to the map library (HereBeDragons-Pins) with what became of them.
local PIN_STEPS, PIN_LINES = 4, 4
local function ReportPins(add, rxp)
    local profile = type(rxp.settings) == "table" and type(rxp.settings.profile) == "table" and rxp.settings.profile or {}
    add(("  RestedXP: %s pins, minimap pins hidden %s, pins disabled %s, gamepad %s, in an instance %s"):format(
        Plain(profile.numMapPins), YesNo(profile.hideMiniMapPins), YesNo(profile.disableMapPins),
        YesNo(rxp.IsGamePadEnabled and rxp.IsGamePadEnabled()), YesNo(IsInInstance and IsInInstance())))
    local map = _G.WorldMapFrame
    add(("  World map: open %s, showing map %s"):format(YesNo(map and map:IsShown()), Plain(map and map.GetMapID and map:GetMapID())))

    local guide = rxp.currentGuide
    if type(guide) ~= "table" or type(guide.steps) ~= "table" then return add("  No guide loaded.") end
    local progress = tonumber(rxp.GetGuideProgress and rxp.GetGuideProgress()) or 1
    local reached = type(_G.RXPCData) == "table" and type(_G.RXPCData.completedWaypoints) == "table" and _G.RXPCData.completedWaypoints or {}
    for index = progress, math.min(progress + PIN_STEPS - 1, #guide.steps) do
        local step = guide.steps[index]
        local name = ("Step %d%s"):format(index, step.active and " (active)" or "")
        local found = 0
        for _, element in ipairs(step.elements or {}) do
            if element.zone or element.x or element.wx then
                found = found + 1
                local flags = {}
                if element.hidePin then flags[#flags + 1] = "pin hidden" end
                if element.skip then flags[#flags + 1] = "skipped" end
                if element.hidden then flags[#flags + 1] = "not active yet" end
                if type(element.parent) == "table" and (element.parent.completed or element.parent.skip) then
                    flags[#flags + 1] = "its objective is done"
                end
                local list = reached[step.index or "tip"]
                if type(list) == "table" and element.wpHash and list[element.wpHash] then flags[#flags + 1] = "reached" end
                add(("  %s, %s: map %s at %s, %s; world %s, %s in %s; id %s%s"):format(name, Plain(element.tag),
                    Plain(element.zone), Number(element.x, 2), Number(element.y, 2), Number(element.wx), Number(element.wy),
                    Plain(element.instance), Plain(element.wpHash), #flags > 0 and " [" .. table.concat(flags, ", ") .. "]" or ""))
            end
        end
        if found == 0 then add("  " .. name .. ": no waypoint") end
    end

    local lib, version
    if LibStub then lib, version = LibStub("HereBeDragons-Pins-2.0", true) end
    if type(lib) ~= "table" then return add("  Map library (HereBeDragons-Pins): not loaded") end
    add("  Map library (HereBeDragons-Pins): version " .. Plain(version))
    local function pins(title, registry, store, drawn)
        local icons = type(registry) == "table" and type(registry[rxp]) == "table" and registry[rxp] or {}
        local count, lines = 0, {}
        for icon in pairs(icons) do
            count = count + 1
            if count <= PIN_LINES then
                local data = type(store) == "table" and type(store[icon]) == "table" and store[icon] or {}
                local label = type(icon.text) == "table" and icon.text.GetText and icon.text:GetText()
                local parent = icon.GetParent and icon:GetParent()
                lines[#lines + 1] = ("    \"%s\": map %s, world %s, %s in %s; %s, shown %s, visible %s, alpha %s, %s x %s, scale %s"):format(
                    Plain(label), Plain(data.uiMapID), Number(data.x), Number(data.y), Plain(data.instanceID),
                    drawn and (drawn[icon] and "on the minimap" or "not on the minimap")
                        or (parent and parent ~= UIParent and "on the map" or "not on the map"),
                    YesNo(icon:IsShown()), YesNo(icon:IsVisible()), Number(icon:GetAlpha(), 2), Number(icon:GetWidth()),
                    Number(icon:GetHeight()), Number(icon:GetScale(), 2))
            end
        end
        add(("  %s from RestedXP: %d"):format(title, count))
        for _, line in ipairs(lines) do add(line) end
    end
    pins("World map pins", lib.worldmapPinRegistry, lib.worldmapPins)
    pins("Minimap pins", lib.minimapPinRegistry, lib.minimapPins, type(lib.activeMinimapPins) == "table" and lib.activeMinimapPins or {})
end

local function ReportQuests(add)
    local count = 0
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and not info.isHidden then
            count = count + 1
            local done = C_QuestLog.IsComplete(info.questID)
            add(("  %s: %s, level %s%s"):format(Plain(info.questID), Plain(info.title), Plain(info.level),
                                                done and " [complete]" or ""))
            for _, objective in ipairs(C_QuestLog.GetQuestObjectives(info.questID) or {}) do
                add(("    %s %s"):format(objective.finished and "done:" or "open:", Plain(objective.text)))
            end
        end
    end
    if count == 0 then add("  none") end
end

-- A section that fails shows its error in the report instead of taking the whole report with it.
function ns.BuildReport()
    local lines = {}
    local function add(line) lines[#lines + 1] = line end
    local function section(title, build, ...)
        if title then
            add("")
            add(title)
        end
        local ok, err = pcall(build, add, ...)
        if not ok then add("  <error: " .. Plain(err) .. ">") end
    end
    local rxp = ns.GetRXP()
    section(nil, ReportHeader, rxp)
    if rxp then
        section("Current step", ReportStep, rxp)
        section("Map pins", ReportPins, rxp)
        if ns.ReportArrow then section("Waypoint arrow", ns.ReportArrow, rxp) end
    else
        add("")
        add("RestedXP is not ready yet.")
    end
    section("Active quests", ReportQuests)
    return table.concat(lines, "\n")
end

local reportFrame

local function ShowText(text)
    reportFrame.text = text
    reportFrame.Edit:SetText(text)
    reportFrame.Edit:SetFocus()
    reportFrame.Edit:HighlightText()
end

local function CreateReportFrame()
    local frame = CreateFrame("Frame", "RXPBlizzStyleReport", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(620, 460)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if frame.TitleText then frame.TitleText:SetText("RestedXP Blizzard Style: debug report") end
    tinsert(UISpecialFrames, "RXPBlizzStyleReport")   -- Escape closes it

    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOMLEFT", 14, 12)
    hint:SetText("Everything is selected: press Ctrl+C to copy.")

    local refresh = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    refresh:SetSize(90, 22)
    refresh:SetPoint("BOTTOMRIGHT", -10, 7)
    refresh:SetText("Refresh")
    refresh:SetScript("OnClick", function() ShowText(ns.BuildReport()) end)

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -32)
    scroll:SetPoint("BOTTOMRIGHT", -32, 34)

    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject("ChatFontNormal")
    edit:SetSize(570, 400)
    edit:SetScript("OnEscapePressed", function() frame:Hide() end)
    frame:SetScript("OnHide", function() edit:ClearFocus() end)
    -- Read only: anything typed into it is put back, so the report cannot be changed by accident.
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput then ShowText(frame.text or "") end
    end)
    scroll:SetScrollChild(edit)
    frame.Edit = edit
    frame:Hide()
    return frame
end

function ns.ShowReport()
    reportFrame = reportFrame or CreateReportFrame()
    reportFrame:Show()
    ShowText(ns.BuildReport())
end

SLASH_RXPBLIZZSTYLE1 = "/rxpstyle"
SlashCmdList.RXPBLIZZSTYLE = function(message)
    local command = strtrim(message or ""):lower()
    if command == "report" then
        ns.ShowReport()
    elseif command == "prereqs" or command == "prerequisites" then
        ns.TogglePrereqs()
    else
        ns.OpenOptions()
    end
end
