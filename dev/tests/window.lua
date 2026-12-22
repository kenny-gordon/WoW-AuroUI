-- The /auro settings window: overview, navigation and search, settings rows,
-- advanced and disabled settings, the footer, size and position memory,
-- minimising, and the profile controls. Uses the shared client mock.
local client = dofile("dev/tests/support/client.lua")
local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.InCombatLockdown = function() return false end
env.geterrorhandler = function() return function(err) error(err, 0) end end
local created = client.install(env)
env.LibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
local output = {}
env.print = function(message) output[#output + 1] = message end
env.C_AddOns = { GetAddOnMetadata = function(name, field)
    if name == "AuroExample" and field == "IconTexture" then return "Interface\\Icons\\Example" end
end }

local engine = {}
local enabled = false
local previews = 0
local example = { name = "AuroExample", status = "ready", options = {
    title = "Example",
    onProfile = function() end,
    description = "An example module.",
    controls = {
        { label = function() return "Preview" end, action = function() previews = previews + 1 end },
    },
    settings = {
        { type = "toggle", label = "Example setting",
          get = function() return enabled end, set = function(value) enabled = value end },
    },
} }
local pending = { name = "AuroPending", status = "pending", options = {
    title = "Pending",
    controls = {
        { label = function() error("pending module control must not be evaluated") end,
          action = function() error("pending module control must not be called") end },
    },
} }
local modules = { example, pending }
function engine:GetModules() return modules end
-- Modules.lua is not loaded: its on/off state, as the window sees it.
local moduleOn = { AuroExample = true }
local combatNext = false
function engine:IsModuleEnabled(name) return moduleOn[name] == true end
function engine:SetModuleEnabled(name, on)
    moduleOn[name] = on and true or false
    if combatNext then combatNext = false; return true, "combat" end
    return true
end
function engine:AllowModule(name)
    for _, module in ipairs(modules) do
        if module.name == name and module.status == "paused" then
            module.status, module.conflict = "ready", nil
            return true
        end
    end
    return nil, "Module is not paused by a conflict."
end
function engine:GetModuleByCommand() end
function engine:ModuleTitle(name)
    for _, module in ipairs(modules) do
        if module.name == name then return module.options.title or name end
    end
    return name
end
-- The real switch sentence, from Modules.lua loaded on a scratch table.
do
    local scratch = {}
    assert(loadfile("AuroEngine/Modules.lua"))("AuroEngine", scratch)
    engine.ModuleSwitchMessage = scratch.ModuleSwitchMessage
end
for _, file in ipairs({ "Core", "Restricted", "Log", "Database", "Events", "Settings", "Secure", "Specialization",
    "Profiles", "Appearance", "Pixel", "Media", "Skin", "Theme", "Widgets", "Dialogs", "Opener", "AppearanceOptions", "Version", "ModuleOptions", "Options",
    "ProfileShare", "Launcher", "Commands" }) do
    local chunk
    if setfenv then
        chunk = assert(loadfile("AuroEngine/" .. file .. ".lua"))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile("AuroEngine/" .. file .. ".lua", "t", env))
    end
    chunk("AuroEngine", engine)
end
engine.categories = { "Frames", "Combat", "Interface", "Tools" }

-- Engine services this test does not load; layout.lua and engine.lua cover them.
engine.Layout = { Refresh = function() engine:RefreshOptions() end }
function engine:BuildLayoutSettings() return {} end
function engine:ValidateSettings() end
function engine:RunPendingModules() end
function engine:ReconcileModule() end
local framesBefore = #created
env.SlashCmdList.AUROENGINE("")
assert(#created == framesBefore and output[#output]:find("not started", 1, true))
assert(engine:InitializeDatabase())
-- Keep the engine's own pages out of the module navigation checks below.
engine.settings = nil
env.SlashCmdList.AUROENGINE("")
local frame = assert(env.AuroEngineOptions)
assert(frame:IsShown() and env.UISpecialFrames[1] == "AuroEngineOptions")
assert(engine.Theme:GetEdge(frame) and engine.Theme:GetEdge(frame):IsShown(), "the window's iron rim (Aurochs)")

-- No Blizzard templates anywhere in the window.
for _, object in ipairs(created) do assert(object.template == nil, "template " .. tostring(object.template)) end

-- Overview: the profile and a way to the Profiles page, then the modules
-- grouped as in the sidebar. A row is a tick box (on or off) and the
-- module's name and what it does, which open its page. Plain on and off
-- need no words; quick actions live on the module's page.
assert(frame.profile.text == "Profile: Default" and frame.crumb.text == "Overview")
assert(frame.manageProfiles:IsShown() and frame.manageProfiles:GetText() == "Manage profiles")
assert(frame.overviewHeadings[1].text == "MODULES" and frame.overviewHeadings[1]:IsShown())
local row = frame.rows[1]
assert(row.name.text == "Example" and row.switch.mark:IsShown() and row.state.text == "")
assert(row.description.text == "An example module." and row.buttons == nil)
row.switch:Click()
assert(not moduleOn.AuroExample and row.state.text == "" and not row.switch.mark:IsShown())
assert(frame.status.text == "Example is off.")
combatNext = true
row.switch:Click()
assert(moduleOn.AuroExample and frame.status.text == "Example turns on after combat.")
-- A module that is not ready: no switch, no settings, its state in words.
assert(frame.rows[2].name.text == "Pending" and not frame.rows[2].switch:IsEnabled())
assert(frame.rows[2].state.text == "Starting" and not frame.rows[2].open:IsEnabled())
example.status = "failed"
engine:RefreshOptions()
assert(row.state.text == "Could not start" and not row.switch:IsEnabled() and not row.open:IsEnabled())
example.status = "ready"
engine:RefreshOptions()
-- Hovering a row lights it; a click opens the module's page.
row.open.scripts.OnEnter(row.open)
assert(row.open.hover:IsShown())
row.open.scripts.OnLeave(row.open)
assert(not row.open.hover:IsShown())
row.open:Click()
assert(frame.page:IsShown() and frame.crumb.text == "Example")
-- The page carries the module's quick actions while it is on.
local quick = frame.page.controls
assert(quick[1]:IsShown() and quick[1]:GetText() == "Preview" and not quick[2]:IsShown())
quick[1]:Click()
assert(previews == 1)
-- One that opens Blizzard's window gets the secure button laid over it.
local target = env.CreateFrame("Button", "TestTarget", env.UIParent)
local opened = 0
example.options.controls[1].opens = function() return target end
example.options.controls[1].opened = function() opened = opened + 1 end
rawset(quick[1], "GetRect", function() return 10, 10, 96, 22 end)
quick[1].scripts.OnEnter(quick[1])
local opener = env.AuroEngineOpener
assert(opener and opener:IsShown() and opener:GetAttribute("*clickbutton1") == target)
opener.scripts.PostClick(opener)
assert(opened == 1)
opener.scripts.OnLeave(opener)
assert(not opener:IsShown())
example.options.controls[1].opens = nil
frame.page.switch:Click()
assert(not moduleOn.AuroExample and not quick[1]:IsShown(), "quick actions wait until the module is on")
frame.page.switch:Click()
assert(moduleOn.AuroExample and quick[1]:IsShown())
engine:SelectOptionsPage(nil)
enabled = true

-- Navigation: Overview under Setup, modules without a category under Modules.
local headings = {}
for _, heading in ipairs(frame.navHeadings) do
    if heading:IsShown() then headings[#headings + 1] = heading.text end
end
assert(table.concat(headings, ",") == "SETUP,MODULES")
assert(frame.navigation[1].selected and frame.navigation[1].marker:IsShown())
-- Overview is the splash; Modules, under it, is the module list.
assert(frame.splash:IsShown() and not frame.moduleList:IsShown())
assert(frame.navigation[2]:GetText() == "Modules" and not frame.navigation[2].selected)
frame.navigation[2]:Click()
assert(frame.moduleList:IsShown() and not frame.splash:IsShown() and frame.crumb.text == "Modules")
assert(frame.navigation[2].selected and not frame.navigation[1].selected)
frame.navigation[1]:Click()
assert(frame.splash:IsShown() and frame.crumb.text == "Overview")
frame.chooseModules:Click()
assert(frame.moduleList:IsShown(), "the splash's Choose modules opens the list")
frame.navigation[1]:Click()
-- Text only: no icons in the sidebar.
assert(frame.navigation[3].icon == nil and frame.navigation[3].label.text == "Example")
assert(frame.navigation[4].unavailable and frame.navigation[4].state.text == "starting")
assert(frame.navigation[1].icon == nil and frame.navigation[1].state.text == "")
frame.navigation[3]:Click()
assert(frame.page:IsShown() and not frame.overview:IsShown() and frame.crumb.text == "Example")
assert(frame.navigation[3].selected and not frame.navigation[1].selected)
assert(frame.page.title.text == "Example" and frame.page.rows[1].control.mark:IsShown())
assert(frame.page.switch:IsShown() and frame.page.switch.mark:IsShown() and not frame.page.state:IsShown())
assert(frame.page.rows[1].control:IsEnabled())
frame.navigation[4]:Click()
assert(frame.page.title.text == "Pending" and frame.page.state.text:find("Starting", 1, true))
assert(#frame.page.rows == 0 and not frame.page.switch:IsShown() and not frame.page.action:IsShown())
frame.navigation[1]:Click()
assert(frame.overview:IsShown() and not frame.page:IsShown())

-- A module that is off: muted in the sidebar, its page locked with one line
-- saying why and a Turn on button. whenOff settings (Blizzard's own options)
-- stay usable; locked rows show no per-row reason.
example.options.about = "The longer story, under the title."
example.options.settings[2] = { type = "toggle", label = "Blizzard's option", whenOff = true,
    get = function() return false end, set = function() end }
example.options.settings[3] = { type = "toggle", label = "Guarded", disabled = function() return true end,
    disabledReason = "Turn on AuroExample first.", get = function() return false end, set = function() end }
moduleOn.AuroExample = false
frame.navigation[3]:Click()
assert(frame.navigation[3].unavailable and frame.navigation[3].state.text == "off",
    "an off module is muted in the sidebar and says why")
assert(frame.page.info.text == "The longer story, under the title.")
assert(frame.page.state:IsShown() and frame.page.state.text:find("Example is off", 1, true))
assert(frame.page.action:IsShown() and frame.page.action:GetText() == "Turn on")
assert(not frame.page.rows[1].control:IsEnabled() and frame.page.rows[2].control:IsEnabled())
assert(not frame.page.rows[3].control:IsEnabled() and frame.page.rows[3].description.text == "")
frame.page.action:Click()
assert(moduleOn.AuroExample and not frame.page.state:IsShown() and frame.page.rows[1].control:IsEnabled())
assert(not frame.navigation[3].unavailable and frame.status.text == "Example is on.")
assert(frame.navigation[3].state.text == "")
-- The page's own switch.
frame.page.switch:Click()
assert(not moduleOn.AuroExample and frame.page.action:IsShown())
frame.page.switch:Click()
assert(moduleOn.AuroExample)
example.options.settings[2], example.options.settings[3], example.options.about = nil, nil, nil
-- Paused by another addon: Use anyway.
pending.status, pending.conflict = "paused", "OtherFrames"
frame.navigation[4]:Click()
assert(frame.page.state.text:find("OtherFrames is loaded", 1, true) and frame.page.action:GetText() == "Use anyway")
assert(frame.rows[2].state.text == "Paused: OtherFrames is loaded")
frame.page.action:Click()
assert(pending.status == "ready" and frame.status.text == "Pending runs alongside OtherFrames.")
pending.status = "pending"
frame.navigation[1]:Click()

-- A category puts a module in its own group.
example.options.category = "Frames"
engine:RefreshOptions()
headings = {}
for _, heading in ipairs(frame.navHeadings) do
    if heading:IsShown() then headings[#headings + 1] = heading.text end
end
assert(table.concat(headings, ",") == "SETUP,FRAMES,MODULES")
-- The overview groups the same way, in the same order.
headings = {}
for _, heading in ipairs(frame.overviewHeadings) do
    if heading:IsShown() then headings[#headings + 1] = heading.text end
end
assert(table.concat(headings, ",") == "FRAMES,MODULES")
assert(frame.rows[1].name.text == "Example" and frame.rows[2].name.text == "Pending")
example.options.category = nil

-- Search.
example.options.description = "Configure preview"
local settings = example.options.settings
settings[2] = { type = "header", label = "Appearance" }
settings[3] = { type = "toggle", label = "Health colors", description = "Shared reaction tint",
    get = function() return enabled end, set = function(value) enabled = value end }
settings[4] = { type = "toggle", label = "Show border",
    get = function() return enabled end, set = function(value) enabled = value end }
settings[5] = { type = "header", label = "Position" }
settings[6] = { type = "toggle", label = "Anchor",
    get = function() return enabled end, set = function(value) enabled = value end }
pending.options.settings = {
    { type = "header", label = "Appearance" },
    { type = "toggle", label = "Shared color",
      get = function() error("pending module setting must not be evaluated") end,
      set = function() error("pending module setting must not be changed") end },
}
frame.navigation[3]:Click()
frame.navScroll:Scroll(100)
frame.page.scroll:Scroll(100)
frame.search:SetText("  APPEARANCE tint  ")
assert(frame.navScroll:GetVerticalScroll() == 0 and frame.page.scroll:GetVerticalScroll() == 0)
assert(frame.navigation[1].pageName == "AuroExample" and frame.crumb.text == "Example")
assert(frame.navigation[1]:GetText() == "Example", "the sidebar shows the module's title")
assert(not frame.navigation[2]:IsShown() and frame.page:IsShown())
assert(frame.page.rows[1].label.text == "Appearance" and frame.page.rows[2].label.text == "Health colors")
assert(frame.page.rows[2].description.text == "Shared reaction tint" and #frame.page.rows == 2)
frame.page.rows[2].control:Click()
assert(not enabled and not frame.page.rows[2].control.mark:IsShown())
frame.search:SetText("appearance")
assert(frame.page.rows[1].label.text == "Appearance" and frame.page.rows[3].label.text == "Show border")
assert(frame.navigation[2].pageName == "AuroPending" and frame.navigation[2]:IsShown())
frame.navigation[2]:Click()
assert(frame.page.title.text == "Pending" and frame.page.state.text:find("Starting", 1, true))
assert(#frame.page.rows == 0)
frame.search:SetText("auroexample anchor")
assert(frame.page.title.text == "Example" and frame.page.rows[1].label.text == "Position")
assert(frame.page.rows[2].label.text == "Anchor" and #frame.page.rows == 2)
frame.search:SetText("preview")
assert(frame.page.title.text == "Example" and frame.page.rows[1].label.text == "Example setting")
frame.search:SetText("no such setting")
assert(frame.noResults:IsShown() and not frame.page:IsShown() and not frame.overview:IsShown())
assert(not frame.navigation[1]:IsShown() and frame.noResults.text:find("no such setting", 1, true))
frame.search.scripts.OnEscapePressed(frame.search)
assert(frame.search:GetText() == "" and not frame.noResults:IsShown())
assert(frame.page.title.text == "Example" and frame.navigation[1]:IsShown())
frame.navigation[1]:Click()
frame.search:SetText("AuroPending")
assert(frame.page.title.text == "Pending" and #frame.page.rows == 0)
frame.search:SetText("   ")
assert(frame.overview:IsShown() and frame.navigation[1]:IsShown())

-- Rows are pooled by type: switching pages reuses them.
frame.navigation[3]:Click()
local toggleRow = frame.page.rows[1]
frame.navigation[1]:Click()
frame.navigation[3]:Click()
assert(frame.page.rows[1] == toggleRow)

-- Every control type, advanced settings and disabled settings.
local values = { width = 200, mode = "a" }
local locked, actions = true, 0
example.options.settings = {
    { type = "header", label = "General" },
    { type = "range", label = "Width", min = 150, max = 400, step = 10,
      get = function() return values.width end, set = function(value) values.width = value end },
    { type = "select", label = "Mode", choices = { { value = "a", label = "A" }, { value = "b", label = "B" } },
      get = function() return values.mode end, set = function(value) values.mode = value end },
    { type = "button", label = "Reset", confirm = true, action = function() actions = actions + 1 end },
    { type = "button", label = "Run", action = function() actions = actions + 10 end },
    { type = "toggle", label = "Locked", disabled = function() return locked end, disabledReason = "Needs a group.",
      description = "Only in groups.", get = function() return false end, set = function() error("disabled") end },
    { type = "header", label = "Expert" },
    { type = "toggle", label = "Debug", advanced = true, get = function() return false end, set = function() end },
}
engine:RefreshOptions()
local rows = frame.page.rows
assert(#rows == 6, "one section at a time: General")
assert(rows[2].kind == "range" and rows[2].value.text == "200")
rows[2].control:SetValue(253)
assert(values.width == 250 and rows[2].value.text == "250")
assert(rows[3].control.label.text == "A")
rows[3].control.next:Click()
assert(values.mode == "b" and rows[3].control.label.text == "B" and not rows[3].control.next:IsEnabled())
rows[4].control:Click()
assert(actions == 0 and rows[4].control.label.text == "Click again to confirm")
rows[4].control:Click()
assert(actions == 1 and rows[4].control.label.text == "Reset")
rows[5].control:Click()
assert(actions == 11 and rows[4].control:IsShown() and not rows[5].confirm:IsShown())
assert(not rows[6].control:IsEnabled() and rows[6].description.text:find("Unavailable: Needs a group.", 1, true))
assert(rows[6].description.text:find("Only in groups.", 1, true))
rows[6].control:Click()
locked = false
engine:RefreshOptions()
assert(rows[6].control:IsEnabled() and rows[6].description.text == "Only in groups.")
-- Sections: with two or more headers the sidebar lists them under the page
-- and the page shows one at a time, remembered per module. A section whose
-- settings are all advanced still shows, saying how many are hidden. A
-- search shows every match, advanced ones too, with no sections.
local function sectionsShown()
    local labels = {}
    for _, sub in ipairs(frame.navSections) do
        if sub:IsShown() then labels[#labels + 1] = sub:GetText() end
    end
    return table.concat(labels, ",")
end
assert(sectionsShown() == "General,Expert" and frame.page.section == 1)
assert(frame.crumb.text == "Example > General" and frame.navSections[1].selected)
frame.navSections[2]:Click()
rows = frame.page.rows
assert(frame.page.section == 2 and frame.crumb.text == "Example > Expert" and frame.navSections[2].selected)
assert(#rows == 2 and rows[1].label.text == "Expert" and rows[2].kind == "note")
assert(rows[2].label.text == "1 advanced setting is hidden here. Turn on Show advanced settings below, or "
    .. "search for it by name.")
frame.advanced:Click()
rows = frame.page.rows
assert(engine.ace.global.window.advanced == true and #rows == 2 and rows[2].label.text == "Debug")
frame.advanced:Click()
frame.navigation[1]:Click()
frame.navigation[3]:Click()
assert(frame.page.section == 2, "the open section is remembered")
frame.search:SetText("debug")
rows = frame.page.rows
assert(sectionsShown() == "" and frame.page.section == nil and frame.crumb.text == "Example")
assert(#rows == 2 and rows[1].label.text == "Expert" and rows[2].label.text == "Debug")
frame.search:SetText("")
frame.navSections[1]:Click()
assert(#frame.page.rows == 6)

-- Layout: two columns when wide enough; headers, subheaders and notes span both.
example.options.settings = {
    { type = "note", label = "Intro", text = function() return "About this page." end },
    { type = "subheader", label = "Pair" },
    { type = "toggle", label = "Left", get = function() return false end, set = function() end },
    { type = "toggle", label = "Right", get = function() return false end, set = function() end },
    { type = "subheader", label = "Empty" },
    { type = "toggle", label = "Hidden", hidden = true, get = function() return false end, set = function() end },
    { type = "subheader", label = "Last" },
    { type = "toggle", label = "Alone", get = function() return false end, set = function() end },
}
local scrollWidth = frame.page.scroll.Width
frame.page.scroll.Width = function() return 700 end
engine:RefreshOptions()
rows = frame.page.rows
assert(#rows == 6 and rows[1].label.text == "About this page." and rows[2].label.text == "Pair")
assert(rows[5].label.text == "Last", "a subheader with nothing shown under it is dropped")
assert(frame.page.columns and rows[3].column == 1 and rows[4].column == 2 and rows[6].column == 1)
assert(rows[3].width < rows[2].width and rows[1].width == rows[2].width, "notes and subheaders span the page")
assert(rows[4].points[1][2] > 0 and rows[4].points[1][3] == rows[3].points[1][3], "a pair shares one line")
frame.page.scroll.Width = function() return 400 end
engine:RefreshOptions()
assert(not frame.page.columns and frame.page.rows[4].column == 1)
frame.page.scroll.Width = scrollWidth
example.options.settings = settings
engine:RefreshOptions()

-- Custom rows: the module builds its control once; height and refresh follow the setting.
local built, refreshed = 0, nil
example.options.settings = {
    { type = "custom", label = "Picker", description = "Pick one.", height = function() return 50 end,
        build = function(row)
            built = built + 1
            return env.CreateFrame("Frame", nil, row)
        end,
        refresh = function(control, enabled) refreshed = { control, enabled } end },
}
engine:ValidateSettings(example.options.settings)
engine:RefreshOptions()
rows = frame.page.rows
assert(#rows == 1 and rows[1].kind == "custom" and rows[1].label.text == "Picker" and built == 1)
assert(refreshed[1] == rows[1].control and rows[1].controlHeight == 70)
engine:RefreshOptions()
assert(built == 1, "a custom control is built once per setting")
example.options.settings = settings
engine:RefreshOptions()

-- Footer: saved changes, reload needed, work waiting for combat.
engine:SetOptionsStatus(nil)
assert(frame.status.text == "Changes are saved as you make them." and not frame.reload:IsShown())
example.reloadNeeded = true
engine:RefreshOptions()
assert(frame.status.text == "Reload to finish: Example." and frame.reload:IsShown())
frame.reload:Click()
assert(env.reloaded)
example.reloadNeeded = nil
engine.CountPendingSafe = function() return 2 end
engine:RefreshOptions()
assert(frame.status.text == "2 changes wait for combat to end.")
engine.CountPendingSafe = function() return 0 end
example.options.settings = { { type = "toggle", key = "show", label = "Show" } }
engine.modules = { AuroExample = example }
engine:Fire("OptionChanged", "AuroExample", "show", true)
assert(frame.status.text == "Saved: Example - Show.")
example.options.settings = settings

-- Size and position are remembered; minimise and restore.
frame.left, frame.top, frame.width, frame.height = 300, 900, 900, 640
frame.grip.scripts.OnMouseDown(frame.grip)
frame.grip.scripts.OnMouseUp(frame.grip)
local saved = engine.ace.global.window
assert(saved.left == 300 and saved.top == 900 and saved.width == 900 and saved.height == 640)
frame.minimise:Click()
assert(not frame:IsShown() and engine.restoreBar:IsShown())
env.SlashCmdList.AUROENGINE("")
assert(frame:IsShown() and not engine.restoreBar:IsShown())

-- Many modules scroll in the overview (one heading, 26, above the rows).
settings[2], settings[3], settings[4], settings[5], settings[6] = nil, nil, nil, nil, nil
pending.options.settings = nil
for i = 3, 13 do
    modules[i] = { name = "Module" .. i, status = "ready", options = {} }
end
frame.navigation[1]:Click()
assert(#frame.rows == 13 and frame.list.height == 26 + 13 * 44 and frame.rows[13]:IsShown())
for i = 3, 13 do modules[i] = nil end
engine:RefreshOptions()
assert(frame.list.height == 26 + 2 * 44 and not frame.rows[13]:IsShown())

-- Profiles: new, copy and delete live on the Profiles page now; the
-- overview only shows the profile and links there.
local function profileSetting(label)
    for _, setting in ipairs(engine:BuildProfileSettings()) do
        if setting.label == label then return setting end
    end
end
assert(profileSetting("Profile to delete") == nil, "nothing to delete yet")
profileSetting("New profile").set("Raid")
engine:RefreshOptions()
assert(engine.profileName == "Raid" and frame.profile.text == "Profile: Raid")
profileSetting("Active profile").set("Default")
assert(engine.profileName == "Default" and frame.pending.text == "")
example.store.profile.value = 5
profileSetting("Copy this profile as").set("Copy of Default")
assert(engine.profileName == "Copy of Default" and example.store.profile.value == 5)
example.store.profile.value = 10
profileSetting("Active profile").set("Default")
assert(example.store.profile.value == 5)
local remove = profileSetting("Delete the chosen profile")
assert(remove.disabled(), "nothing chosen yet")
local choices = {}
for _, choice in ipairs(engine:GetSettingChoices(profileSetting("Profile to delete"))) do choices[#choices + 1] = choice.value end
assert(table.concat(choices, ",") == "Copy of Default,Raid", "never the active profile or Default")
profileSetting("Profile to delete").set("Copy of Default")
remove = profileSetting("Delete the chosen profile")
assert(not remove.disabled())
remove.action()
local dialog = env.AuroEngineDialog
assert(dialog:IsShown() and dialog.message.text:find("Copy of Default", 1, true))
dialog.cancel:Click()
assert(engine:ProfileExists("Copy of Default"))
profileSetting("Delete the chosen profile").action()
dialog.accept:Click()
assert(not engine:ProfileExists("Copy of Default"))
assert(profileSetting("Profile to delete").get() == nil, "a deleted profile is no longer chosen")
env.SlashCmdList.AUROENGINE("")
assert(not frame:IsShown())
env.SlashCmdList.AUROENGINE("options")
local listed = 0
for _, name in ipairs(env.UISpecialFrames) do
    if name == "AuroEngineOptions" then listed = listed + 1 end
end
assert(frame:IsShown() and listed == 1)

-- /auro and the minimap button open on the landing: the Overview, with the
-- bull and the line on AuroUI's name; a page link (a module's) opens its page.
engine:SelectOptionsPage("Example")
frame:Hide()
engine:ToggleOptionsHome()
assert(frame:IsShown() and frame.overview:IsShown() and not frame.page:IsShown() and frame.crumb.text == "Overview")
assert(frame.landingLogo.texture == engine.Theme.WORDMARK and frame.landingWhy.text:find("aurochs", 1, true))
assert(frame.landingWhyTitle.text == "Why Auro?" and frame.landingWhy.text:find("Tauren", 1, true))
do -- A short window shrinks the wordmark, never below its least; a tall one has it full size.
    local real = frame.splash.GetHeight
    local function logoAt(height)
        frame.splash.GetHeight = function() return height end
        frame.fitSplash()
        return frame.landingLogo.height
    end
    assert(logoAt(1000) == 128 and logoAt(1) == 64)
    frame.splash.GetHeight = real
    frame.fitSplash()
end
engine:ToggleOptionsHome()
assert(not frame:IsShown(), "it closes an open window")
print("AuroEngine: options window, navigation, settings rows, footer and profile controls passed")
