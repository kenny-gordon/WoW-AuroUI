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
local popup
env.print = function(message) output[#output + 1] = message end
env.StaticPopupDialogs = {}
env.StaticPopup_Show = function(which, name, _, data)
    popup = { which = which, name = name, data = data }
    return popup
end
env.C_AddOns = { GetAddOnMetadata = function(name, field)
    if name == "AuroExample" and field == "IconTexture" then return "Interface\\Icons\\Example" end
end }

local engine = {}
local enabled = false
local example = { name = "AuroExample", status = "ready", options = {
    onProfile = function() end,
    controls = {
        { label = function() return enabled and "Disable" or "Enable" end,
          action = function() enabled = not enabled end },
    },
    settings = {
        { type = "toggle", label = "Example setting",
          get = function() return enabled end, set = function(value) enabled = value end },
    },
} }
local pending = { name = "AuroPending", status = "pending", options = {
    controls = {
        { label = function() error("pending module control must not be evaluated") end,
          action = function() error("pending module control must not be called") end },
    },
} }
local modules = { example, pending }
function engine:GetModules() return modules end
function engine:GetModuleByCommand() end
for _, file in ipairs({ "Core", "Restricted", "Log", "Database", "Events", "Settings", "Secure", "Specialization",
    "Profiles", "Pixel", "Media", "Skin", "Widgets", "Version", "ModuleOptions", "Options", "Commands" }) do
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

-- No Blizzard templates anywhere in the window.
for _, object in ipairs(created) do assert(object.template == nil, "template " .. tostring(object.template)) end

-- Overview.
assert(frame.profile.text == "Active profile: Default" and frame.crumb.text == "Overview")
assert(frame.rows[1].label.text == "AuroExample - ready")
assert(frame.rows[1].buttons[1]:GetText() == "Enable")
assert(not frame.rows[1].buttons[2]:IsShown() and not frame.rows[2].buttons[1]:IsShown())
frame.rows[1].buttons[1]:Click()
assert(enabled and frame.rows[1].buttons[1]:GetText() == "Disable")
example.status = "failed"
frame.rows[1].buttons[1]:Click()
assert(enabled)
engine:RefreshOptions()
assert(frame.rows[1].label.text == "AuroExample - failed" and not frame.rows[1].buttons[1]:IsShown())
example.status = "ready"
engine:RefreshOptions()

-- Navigation: Overview under Setup, modules without a category under Modules.
local headings = {}
for _, heading in ipairs(frame.navHeadings) do
    if heading:IsShown() then headings[#headings + 1] = heading.text end
end
assert(table.concat(headings, ",") == "SETUP,MODULES")
assert(frame.navigation[1].selected and frame.navigation[1].marker:IsShown())
assert(frame.navigation[2].icon:IsShown() and frame.navigation[2].icon.texture == "Interface\\Icons\\Example")
assert(frame.navigation[3].unavailable)
frame.navigation[2]:Click()
assert(frame.page:IsShown() and not frame.overview:IsShown() and frame.crumb.text == "AuroExample")
assert(frame.navigation[2].selected and not frame.navigation[1].selected)
assert(frame.page.title.text == "AuroExample" and frame.page.rows[1].control.mark:IsShown())
frame.navigation[3]:Click()
assert(frame.page.title.text == "AuroPending" and frame.page.info.text:find("pending", 1, true))
assert(#frame.page.rows == 0)
frame.navigation[1]:Click()
assert(frame.overview:IsShown() and not frame.page:IsShown())

-- A category puts a module in its own group.
example.options.category = "Frames"
engine:RefreshOptions()
headings = {}
for _, heading in ipairs(frame.navHeadings) do
    if heading:IsShown() then headings[#headings + 1] = heading.text end
end
assert(table.concat(headings, ",") == "SETUP,FRAMES,MODULES")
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
frame.navigation[2]:Click()
frame.navScroll:Scroll(100)
frame.page.scroll:Scroll(100)
frame.search:SetText("  APPEARANCE tint  ")
assert(frame.navScroll:GetVerticalScroll() == 0 and frame.page.scroll:GetVerticalScroll() == 0)
assert(frame.navigation[1].pageName == "AuroExample" and frame.crumb.text == "AuroExample")
assert(not frame.navigation[2]:IsShown() and frame.page:IsShown())
assert(frame.page.rows[1].label.text == "Appearance" and frame.page.rows[2].label.text == "Health colors")
assert(frame.page.rows[2].description.text == "Shared reaction tint" and #frame.page.rows == 2)
frame.page.rows[2].control:Click()
assert(not enabled and not frame.page.rows[2].control.mark:IsShown())
frame.search:SetText("appearance")
assert(frame.page.rows[1].label.text == "Appearance" and frame.page.rows[3].label.text == "Show border")
assert(frame.navigation[2].pageName == "AuroPending" and frame.navigation[2]:IsShown())
frame.navigation[2]:Click()
assert(frame.page.title.text == "AuroPending" and frame.page.info.text:find("pending", 1, true))
assert(#frame.page.rows == 0)
frame.search:SetText("auroexample anchor")
assert(frame.page.title.text == "AuroExample" and frame.page.rows[1].label.text == "Position")
assert(frame.page.rows[2].label.text == "Anchor" and #frame.page.rows == 2)
frame.search:SetText("preview")
assert(frame.page.title.text == "AuroExample" and frame.page.rows[1].label.text == "Example setting")
frame.search:SetText("no such setting")
assert(frame.noResults:IsShown() and not frame.page:IsShown() and not frame.overview:IsShown())
assert(not frame.navigation[1]:IsShown() and frame.noResults.text:find("no such setting", 1, true))
frame.search.scripts.OnEscapePressed(frame.search)
assert(frame.search:GetText() == "" and not frame.noResults:IsShown())
assert(frame.page.title.text == "AuroExample" and frame.navigation[1]:IsShown())
frame.navigation[1]:Click()
frame.search:SetText("AuroPending")
assert(frame.page.title.text == "AuroPending" and #frame.page.rows == 0)
frame.search:SetText("   ")
assert(frame.overview:IsShown() and frame.navigation[1]:IsShown())

-- Rows are pooled by type: switching pages reuses them.
frame.navigation[2]:Click()
local toggleRow = frame.page.rows[1]
frame.navigation[1]:Click()
frame.navigation[2]:Click()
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
assert(#rows == 6, "advanced settings and their empty header are hidden")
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
frame.advanced:Click()
assert(engine.ace.global.window.advanced == true and #frame.page.rows == 8)
assert(frame.page.rows[8].label.text == "Debug")
frame.advanced:Click()
assert(#frame.page.rows == 6)

-- Footer: saved changes, reload needed, work waiting for combat.
assert(frame.status.text == "Changes are saved as you make them." and not frame.reload:IsShown())
example.reloadNeeded = true
engine:RefreshOptions()
assert(frame.status.text == "Reload to finish: AuroExample." and frame.reload:IsShown())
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
assert(frame.status.text == "Saved: AuroExample - Show.")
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

-- Many modules scroll in the overview.
settings[2], settings[3], settings[4], settings[5], settings[6] = nil, nil, nil, nil, nil
pending.options.settings = nil
for i = 3, 13 do
    modules[i] = { name = "Module" .. i, status = "ready", options = {} }
end
frame.navigation[1]:Click()
assert(#frame.rows == 13 and frame.list.height == 13 * 30 and frame.rows[13]:IsShown())
for i = 3, 13 do modules[i] = nil end
engine:RefreshOptions()
assert(frame.list.height == 60 and not frame.rows[13]:IsShown())

-- Profile controls on the overview.
local input, buttons = frame.profileInput, frame.profileButtons
input:SetText("Raid")
buttons.new:Click()
assert(engine.profileName == "Raid" and frame.profile.text == "Active profile: Raid")
assert(frame.profiles.text:find("Raid", 1, true) and frame.profileStatus.text == "Profile created and in use.")
input:SetText("Default")
buttons.use:Click()
assert(engine.profileName == "Default" and frame.pending.text == "")
example.store.profile.value = 5
input:SetText("Copy of Default")
buttons.copy:Click()
assert(engine.profileName == "Copy of Default" and example.store.profile.value == 5)
example.store.profile.value = 10
buttons.delete:Click()
assert(engine:ProfileExists("Copy of Default"))
input:SetText("Default")
buttons.use:Click()
assert(example.store.profile.value == 5)
input:SetText("Copy of Default")
buttons.delete:Click()
assert(popup and popup.name == "Copy of Default")
env.StaticPopupDialogs.AUROUI_DELETE_PROFILE.OnCancel(nil, popup.data)
assert(engine:ProfileExists("Copy of Default") and frame.profileStatus.text == "Cancelled.")
buttons.delete:Click()
env.StaticPopupDialogs.AUROUI_DELETE_PROFILE.OnAccept(nil, popup.data)
assert(not engine:ProfileExists("Copy of Default") and not frame.profiles.text:find("Copy of Default", 1, true))
env.SlashCmdList.AUROENGINE("")
assert(not frame:IsShown())
env.SlashCmdList.AUROENGINE("options")
assert(frame:IsShown() and #env.UISpecialFrames == 1)
print("AuroEngine: options window, navigation, settings rows, footer and profile controls passed")
