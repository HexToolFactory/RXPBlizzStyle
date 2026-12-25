local addonName, ns = ...

-- The same switches in two places: as a "Blizzard Style" tab inside RestedXP's own settings, and
-- as a category of the game's Options > AddOns list (/rxpstyle opens that one).
local TITLE = "RestedXP Blizzard Style"

local OPTIONS = {
    {
        key = "tracker",
        name = "Quest tracker style",
        tooltip = "Shows the guide like a section of the quest tracker (current step and upcoming steps) instead of the RestedXP guide window.",
    }, {
        key = "attach",
        name = "Attach to the quest tracker",
        tooltip = "Keeps the guide directly below the quest tracker. Turn this off to drag the guide anywhere by its header bar.",
    }, {
        key = "limit",
        name = "Limit the guide's height",
        tooltip = "The guide gets no taller than its height (Display > Height), so it does not cover what sits underneath. Move the mouse over the guide and drag the yellow line at its free end.",
    }, {
        key = "hideQuests",
        name = "Guide in place of the quest tracker",
        tooltip = "While a guide is shown, Blizzard's quest tracker is hidden and the guide takes its place under a copy of its header bar. The + button on that bar brings your quests back until the guide is hidden or the interface reloads. During a fight they come back when it is over.",
    }, {
        key = "questie",
        name = "Questie tooltips on quest lines",
        tooltip = "With Questie: hovering a line that picks up, works on or hands in a quest shows the tooltip of that quest's pin on the map. Hold Shift for experience, money and the rest of the quest chain. Questie has it only for quests it marks on the map.",
    }, {
        key = "prereqPrompt",
        name = "Ask about missing prerequisites",
        tooltip = "When you pick a guide that has quests you cannot pick up yet (Missing Prerequisites), asks whether you want to review them. Not when the game loads or reloads the guide you already had. Needs Questie.",
    }, {
        key = "holdMissing",
        name = "Keep steps with missing prerequisites",
        tooltip = "RestedXP skips a step on its own when its quest is not in your quest log or a quest before it is not done (\"Step skipped: Missing pre-requisites\"). With this on, the step stays, with a red line saying what is missing: click the line to see the quest in Missing Prerequisites, tick it off to skip the step. Only when no later step has that quest: otherwise RestedXP skips as usual.",
    }, {
        key = "reroute",
        name = "Reroute the route guide",
        tooltip = "A route guide made with Generate route is planned again from where you are when you leave the way, change zone, land, use your hearthstone or take a quest. It is only loaded anew when the steps ahead change.",
    }, {
        key = "dungeonRoute",
        name = "Generate route in DungeonJournal",
        tooltip = "With the DungeonJournal addon: a Generate route button on its quest list. One trip that picks up the dungeon's quests, with the quests to do first, and ends at the entrance, as a RestedXP guide of its own.",
    }, {
        key = "groupQuests",
        name = "Group in DungeonJournal's tracker",
        tooltip = "Hovering a quest in DungeonJournal's track window shows each group member: completed, has it, can take it or not eligible. Members with RXPBlizzStyle answer in full; for others Questie, their level and the game's replies when you share a quest are used.",
    }, {
        key = "tagSpell",
        name = "Tag spell in the target macro",
        tooltip = "Adds a line that casts this spell to RestedXP's target macro (RXPTargeting), so one key press targets the mob of the current step and tags it. Pick an instant spell. The macro cannot be changed during a fight: the line is added after it.",
        values = function() return ns.TagSpellChoices and ns.TagSpellChoices() or {{"", "None"}} end,
    }, {
        key = "upcoming",
        name = "Upcoming steps",
        tooltip = "How many of the next steps are listed below the current step. Scroll over the list to look further ahead.",
        min = 0,
        max = 10,
    }, {
        key = "arrowText",
        name = "Current step on the arrow",
        tooltip = "Writes what is left to do in the current step below the waypoint arrow.",
    }, {
        key = "tomtom",
        name = "Use TomTom's arrow",
        tooltip = "Lets TomTom's arrow point to the current step and hides the RestedXP arrow. Only has an effect while TomTom is installed.",
    },
}

-- Options > AddOns > RestedXP Blizzard Style > Display
local DISPLAY = {
    {
        key = "scale",
        name = "Scale",
        tooltip = "Size of the guide, on top of the quest tracker's own scale.",
        percent = true,
    }, {
        key = "width",
        name = "Width",
        tooltip = "Width of the guide.",
    }, {
        key = "height",
        name = "Height",
        tooltip = "How tall the guide may get. You can also drag the yellow line that shows while the mouse is on the guide. Turns on \"Limit the guide's height\".",
    }, {
        key = "anchor",
        name = "Anchor",
        tooltip = "Top: the current step at the top, the next steps below it (as the quest tracker does). Bottom: the current step at the bottom, the next steps above it, and the guide grows upwards from its lower end (like RestedXP's \"Current step frame anchor\"). With Bottom, turn on the height limit to keep the current step in one place below the quest tracker.",
        values = {{"TOP", "Top"}, {"BOTTOM", "Bottom"}},
    }, {
        key = "sideFrames",
        name = "Active Items and Targets in tracker style",
        tooltip = "RestedXP's Active Items and Active Targets windows get the quest tracker's header bar and button borders, without their background box. Drag them by the header bar. Off: RestedXP's own look.",
    }, {
        key = "hideItemWindow",
        name = "Hide Active Items",
        tooltip = "Hides RestedXP's Active Items window. Its key bindings still use the items.",
    }, {
        key = "hideTargetWindow",
        name = "Hide Active Targets",
        tooltip = "Hides RestedXP's Active Targets window. Its key bindings and the target macro still work.",
    }, {
        key = "lineButtons",
        name = "Target and item buttons on lines",
        tooltip = "Small buttons at the end of a line of the current step: target its NPC or mob, or use its item. RestedXP's own target macro and key bindings stay as they are. Placed after a fight when the lines change during one.",
    }, {
        key = "lineButtonSide",
        name = "Line buttons side",
        tooltip = "Target and item buttons at the right or left end of the lines.",
        values = {{"RIGHT", "Right"}, {"LEFT", "Left"}},
    }, {
        key = "textAlign",
        name = "Text alignment",
        tooltip = "The guide's text at the left or right side of its frame.",
        values = {{"LEFT", "Left"}, {"RIGHT", "Right"}},
    }, {
        key = "darkMode",
        name = "Dark mode",
        tooltip = "Grey header bars, header buttons and borders, and a dark page with light text in Missing Prerequisites. Fits the DarkMode addon.",
    }, {
        key = "textDesaturate",
        name = "Text desaturation",
        tooltip = "Moves the guide's text colours toward grey. 0%: RestedXP's colours. 100%: grey.",
        percent = true,
    }, {
        key = "fontSize",
        name = "Font size",
        tooltip = "Size of the guide's text, header bars 2 larger. Scale still applies on top. Off: the quest tracker's own fonts.",
        zeroLabel = "Off",
    },
}

for _, option in ipairs(DISPLAY) do
    local range = ns.RANGES[option.key]
    if range then option.min, option.max, option.step = range[1], range[2], range[3] end
end

ns.settings = {}

local function AddControl(category, option)
    local default = ns.defaults[option.key]
    local setting = Settings.RegisterAddOnSetting(category, "RXPBlizzStyle_" .. option.key, option.key,
                                                  ns.db, type(default), option.name, default)
    ns.settings[option.key] = setting
    setting:SetValueChangedCallback(function()
        if option.key == "height" and not ns.db.limit then ns.SetOption("limit", true) end
        ns.Refresh()
    end)
    if type(default) == "boolean" then
        Settings.CreateCheckbox(category, setting, option.tooltip)
    elseif option.values then
        local function Values()
            local container = Settings.CreateControlTextContainer()
            -- A list, or a function for one that is only known in the game (the player's spells).
            local values = type(option.values) == "function" and option.values() or option.values
            for _, value in ipairs(values) do container:Add(value[1], value[2]) end
            return container:GetData()
        end
        local create = Settings.CreateDropdown or Settings.CreateDropDown
        create(category, setting, Values, option.tooltip)
    else
        local slider = Settings.CreateSliderOptions(option.min, option.max, option.step or 1)
        if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
            if option.percent then
                slider:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,
                    function(value) return ("%d%%"):format(value * 100 + 0.5) end)
            elseif option.zeroLabel then
                slider:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,
                    function(value) return value < 0.5 and option.zeroLabel or ("%d"):format(value + 0.5) end)
            else
                slider:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
            end
        end
        Settings.CreateSlider(category, setting, slider, option.tooltip)
    end
end

function ns.InitOptions()
    local category = Settings.RegisterVerticalLayoutCategory(TITLE)
    for _, option in ipairs(OPTIONS) do AddControl(category, option) end
    local display = Settings.RegisterVerticalLayoutSubcategory(category, "Display")
    for _, option in ipairs(DISPLAY) do AddControl(display, option) end
    Settings.RegisterAddOnCategory(category)
    ns.category = category
end

-- Changes a setting from the guide itself (dragging it, the yellow line) so that an open settings panel shows it.
function ns.SetOption(key, value)
    local setting = ns.settings[key]
    if setting then
        -- The setting reads the saved variable itself: a value that is already there would not count as a change.
        ns.db[key] = nil
        if not pcall(setting.SetValue, setting, value) then
            ns.db[key] = value
            ns.Refresh()
        end
    else
        ns.db[key] = value
        ns.Refresh()
    end
end

function ns.OpenOptions()
    if ns.category then Settings.OpenToCategory(ns.category:GetID()) end
end

-- RestedXP builds its settings with AceConfig; its options table can be fetched from the registry
-- by the name it was registered under (the addon's title) and extended with one more tab.
local function AddRestedXPTab(rxp)
    local registry = LibStub and LibStub("AceConfigRegistry-3.0", true)
    local getOptions = registry and rxp.title and registry:GetOptionsTable(rxp.title)
    local options = getOptions and getOptions("dialog", "AceConfigDialog-3.0")
    if not (options and options.args) then return end

    local tab = {
        type = "group",
        name = "Blizzard Style",
        order = 19,
        get = function(info) return ns.db[info[#info]] end,
        set = function(info, value)
            ns.db[info[#info]] = value
            ns.Refresh()
        end,
        args = {},
    }
    local function Add(option, order)
        tab.args[option.key] = {
            type = option.values and "select" or option.max and "range" or "toggle",
            name = option.name,
            desc = option.tooltip,
            order = order,
            width = "full",
            min = option.min,
            max = option.max,
            step = option.max and (option.step or 1) or nil,
            isPercent = option.percent,
        }
        if type(option.values) == "function" then
            tab.args[option.key].values = function()
                local values = {}
                for _, value in ipairs(option.values()) do values[value[1]] = value[2] end
                return values
            end
        elseif option.values then
            local values = {}
            for _, value in ipairs(option.values) do values[value[1]] = value[2] end
            tab.args[option.key].values = values
        end
    end
    for order, option in ipairs(OPTIONS) do Add(option, order) end
    tab.args.displayHeader = {type = "header", name = "Display", order = 100}
    for order, option in ipairs(DISPLAY) do Add(option, 100 + order) end
    tab.set = function(info, value)
        local key = info[#info]
        if key == "height" and not ns.db.limit then ns.db.limit = true end
        ns.db[key] = value
        ns.Refresh()
    end
    options.args.blizzardStyle = tab
    registry:NotifyChange(rxp.title)
    return true
end

local tabAdded
ns.RegisterPart("settings tab", function(rxp)
    -- RestedXP registers its options a moment after login; keep trying until they are there.
    if not tabAdded then tabAdded = AddRestedXPTab(rxp) end
end, function() end)
