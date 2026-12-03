local addonName, ns = ...

-- The waypoint arrow. RestedXP has no TomTom support, but it keeps the waypoint it is pointing at
-- in arrowFrame.element, so that waypoint can be handed to TomTom's arrow instead. Without TomTom,
-- RestedXP's own arrow stays and only the text below it is replaced by the current step.
local MAX_LINES = 3
local LABEL_WIDTH = 230

local label
local waypoint, waypointKey

-- What the arrow should say for the waypoint it points at.
local function Summary(rxp, element)
    -- Corpse, spirit healer and other waypoints with a name of their own.
    if element.title then return element.title end
    local step = element.step
    if not step then return end
    if step.arrowtext and step.arrowtext ~= "" then return step.arrowtext end
    if not ns.db.arrowText then return ns.StepTitle(rxp, step) end

    -- What is left to do in the step; a step that only has notes (e.g. "run to ...") shows those.
    local todo, notes = {}, {}
    for _, other in ipairs(step.elements or {}) do
        local text = not other.hideTooltip and ns.ElementText(rxp, other)
        if text then
            if other.textOnly then
                notes[#notes + 1] = text
            elseif not (other.completed or other.skip) then
                todo[#todo + 1] = text
            end
        end
    end
    local lines = #todo > 0 and todo or notes
    if #lines == 0 then return ns.StepTitle(rxp, step) end
    return table.concat(lines, "\n", 1, math.min(#lines, MAX_LINES))
end

--------------------------------------------------------------------------------------------------
-- TomTom

local function GetTomTom()
    local tomtom = _G.TomTom
    if ns.db.tomtom and type(tomtom) == "table" and tomtom.AddWaypoint and tomtom.RemoveWaypoint and
        tomtom.profile then
        return tomtom
    end
end

-- A waypoint this file gave TomTom: from this addon and silent (the route stops' waypoints are not silent).
local function IsGuideWaypoint(uid)
    return type(uid) == "table" and uid.from == addonName and uid.silent
end

local function ClearWaypoint()
    local tomtom = _G.TomTom
    if waypoint and tomtom then pcall(tomtom.RemoveWaypoint, tomtom, waypoint) end
    waypoint, waypointKey = nil, nil
    -- Any older one left behind: TomTom's arrow could pick it again as the closest waypoint.
    if type(tomtom) ~= "table" or type(tomtom.waypoints) ~= "table" then return end
    local stale = {}
    for _, list in pairs(tomtom.waypoints) do
        for _, uid in pairs(type(list) == "table" and list or {}) do
            if IsGuideWaypoint(uid) then stale[#stale + 1] = uid end
        end
    end
    for _, uid in ipairs(stale) do pcall(tomtom.RemoveWaypoint, tomtom, uid) end
end

-- Map id and 0-1 map position of a RestedXP waypoint.
local function MapPosition(element)
    if type(element.zone) == "number" and element.x and element.y then
        return element.zone, element.x / 100, element.y / 100
    end
    -- Corpse and spirit healer only come with world coordinates.
    local hbd = LibStub and LibStub("HereBeDragons-2.0", true)
    local zone = hbd and hbd:GetPlayerZone()
    if type(zone) == "number" and element.wx and element.wy then
        local x, y = hbd:GetZoneCoordinatesFromWorld(element.wx, element.wy, zone, true)
        if x and y then return zone, x, y end
    end
end

-- The waypoint TomTom's arrow points at, when TomTom tells (its arrow feed reads it the same way).
local function ArrowTarget(tomtom)
    local private = type(tomtom.private) == "table" and tomtom.private
    if private and type(private.GetCrazyArrowTarget) == "function" then
        local ok, uid, title = pcall(private.GetCrazyArrowTarget)
        if ok then return uid, title, true end
    end
end

local function SetWaypoint(tomtom, zone, x, y, title)
    local key = strjoin(":", zone, x, y, title)
    if key == waypointKey then
        -- TomTom's arrow left the guide's waypoint for an older one of the guide's, or for none: back to the current
        -- one. A waypoint the player, a route stop or another addon set stays the arrow's.
        local target, _, known = ArrowTarget(tomtom)
        if waypoint and known and target ~= waypoint and tomtom.SetCrazyArrow and (target == nil or IsGuideWaypoint(target)) then
            if target then pcall(tomtom.RemoveWaypoint, tomtom, target) end
            tomtom:SetCrazyArrow(waypoint, tomtom.profile.arrow and tomtom.profile.arrow.arrival or 15, title)
        end
        return
    end
    ClearWaypoint()
    waypointKey = key
    -- RestedXP already draws its own map pins and decides when the step is done.
    waypoint = tomtom:AddWaypoint(zone, x, y, {
        title = title,
        from = addonName,
        persistent = false,
        minimap = false,
        world = false,
        crazy = true,
        cleardistance = 0,
        silent = true,
    })
    -- TomTom returns a waypoint it already has at that spot without pointing its arrow at it.
    local target, _, known = ArrowTarget(tomtom)
    if waypoint and known and target ~= waypoint and tomtom.SetCrazyArrow then
        tomtom:SetCrazyArrow(waypoint, tomtom.profile.arrow and tomtom.profile.arrow.arrival or 15, title)
    end
end

--------------------------------------------------------------------------------------------------
-- For the debug report: where RestedXP's arrow points, what TomTom was given and where TomTom's arrow points.

local function Spot(add, label, zone, x, y)
    local hbd = LibStub and LibStub("HereBeDragons-2.0", true)
    local px, py, pinstance = hbd and hbd:GetPlayerWorldPosition()
    local wx, wy, instance
    if hbd and zone and x and y then wx, wy, instance = hbd:GetWorldCoordinatesFromZone(x, y, zone) end
    local angle, distance
    if px and wx and instance == pinstance then angle, distance = hbd:GetWorldVector(instance, px, py, wx, wy) end
    add(("  %s: map %s at %.2f, %.2f; %s yd, direction %s"):format(label, tostring(zone), (x or 0) * 100, (y or 0) * 100,
        distance and ("%d"):format(distance) or "?", angle and ("%d deg"):format(math.deg(angle)) or "?"))
end

function ns.ReportArrow(add, rxp)
    local hbd = LibStub and LibStub("HereBeDragons-2.0", true)
    local px, py, zone = nil, nil, nil
    if hbd then px, py, zone = hbd:GetPlayerZonePosition() end
    local facing = GetPlayerFacing and GetPlayerFacing()
    add(("  Player: map %s at %.2f, %.2f, facing %s"):format(tostring(zone), (px or 0) * 100, (py or 0) * 100,
        type(facing) == "number" and ("%d deg"):format(math.deg(facing)) or tostring(facing)))
    local arrow = rxp.arrowFrame
    local element = arrow and arrow.element
    if element then
        local step = element.step
        add(("  RestedXP arrow: shown %s, step %s, %s%s"):format(tostring(arrow:IsShown()), tostring(step and step.index),
            tostring(element.tag), element.completed and ", completed" or ""))
        local z, x, y = MapPosition(element)
        if z then Spot(add, "RestedXP arrow points at", z, x, y) end
    else
        add("  RestedXP arrow: no waypoint")
    end
    local tomtom = _G.TomTom
    if type(tomtom) ~= "table" then return add("  TomTom: not loaded") end
    add(("  TomTom: option %s, waypoint given %s"):format(tostring(ns.db.tomtom), waypoint and "yes" or "no"))
    if type(waypoint) == "table" then Spot(add, "Given to TomTom (" .. tostring(waypoint.title) .. ")", waypoint[1], waypoint[2], waypoint[3]) end
    local target, title, known = ArrowTarget(tomtom)
    if not known then return add("  TomTom's arrow: cannot be read") end
    if type(target) ~= "table" then return add("  TomTom's arrow: no target") end
    Spot(add, ("TomTom's arrow points at (%s, from %s%s)"):format(tostring(title), tostring(target.from),
        target == waypoint and ", the one given" or ", another waypoint"), target[1], target[2], target[3])
    local ok, distance = pcall(tomtom.GetDistanceToWaypoint, tomtom, target)
    add(("  TomTom's own distance: %s"):format(ok and distance and ("%d yd"):format(distance) or "?"))
end

--------------------------------------------------------------------------------------------------
-- RestedXP's arrow

local function ShowLabel(arrow, text)
    if not label then
        label = CreateFrame("Frame", nil, arrow)
        label:SetSize(1, 1)
        label:SetPoint("TOP", arrow, "BOTTOM", 0, -4)
        label.Text = label:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label.Text:SetPoint("TOP")
        label.Text:SetWidth(LABEL_WIDTH)
        label.Text:SetJustifyH("CENTER")
        label.Distance = label:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label.Distance:SetPoint("TOP", label.Text, "BOTTOM", 0, -2)
    end
    arrow.text:SetAlpha(0)
    label.Text:SetText(text)
    label.Distance:SetFormattedText("%d yd", arrow.distance or 0)
    label:Show()
end

local function HideLabel(arrow)
    arrow.text:SetAlpha(1)
    if label then label:Hide() end
end

--------------------------------------------------------------------------------------------------

local function Disable()
    ClearWaypoint()
    local rxp = _G.RXP
    local arrow = type(rxp) == "table" and rxp.arrowFrame
    if arrow then
        ns.Unstow(arrow)
        HideLabel(arrow)
    end
end

local function Update(rxp)
    local arrow = rxp.arrowFrame
    -- RestedXP shows the arrow frame whenever it has a waypoint to point at.
    local element = arrow:IsShown() and not arrow.wrongContinent and arrow.element or nil
    local text = element and Summary(rxp, element)

    local tomtom = GetTomTom()
    if tomtom then
        ns.Stow(arrow)
        HideLabel(arrow)
        local zone, x, y
        if element then zone, x, y = MapPosition(element) end
        if zone then
            SetWaypoint(tomtom, zone, x, y, text or "")
        else
            ClearWaypoint()
        end
        return
    end

    ClearWaypoint()
    ns.Unstow(arrow)
    if ns.db.arrowText and text then
        ShowLabel(arrow, text)
    else
        HideLabel(arrow)
    end
end

ns.RegisterPart("waypoint arrow", Update, Disable)
