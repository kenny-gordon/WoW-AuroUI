local env = setmetatable({}, { __index = _G })
env._G = env
env.UIParent, env.UISpecialFrames, env.SlashCmdList = {}, {}, {}
env.InCombatLockdown = function() return false end
env.geterrorhandler = function() return function(err) error(err, 0) end end
env.LibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
local output, created = {}, {}
local popup
env.print = function(message) output[#output + 1] = message end
env.StaticPopupDialogs = {}
env.StaticPopup_Show = function(which, name, _, data)
    popup = { which = which, name = name, data = data }
    return popup
end

local function widget()
    local object = { scripts = {}, visible = true }
    function object:SetSize() end
    function object:RegisterEvent() end
    function object:UnregisterEvent() end
    function object:SetHeight(height) self.height = height end
    function object:SetScrollChild(child) self.scrollChild = child end
    function object:SetVerticalScroll(value) self.scroll = value end
    function object:SetPoint() end
    function object:ClearAllPoints() end
    function object:SetWidth() end
    function object:SetJustifyH() end
    function object:SetWordWrap() end
    function object:SetTextColor(...) self.textColor = { ... } end
    function object:SetFrameStrata() end
    function object:SetClampedToScreen() end
    function object:SetMovable() end
    function object:EnableMouse() end
    function object:RegisterForDrag() end
    function object:SetBackdrop() end
    function object:SetBackdropColor() end
    function object:SetBackdropBorderColor() end
    function object:SetAutoFocus() end
    function object:SetMaxLetters() end
    function object:SetChecked(value) self.checked = value end
    function object:GetChecked() return self.checked end
    function object:ClearFocus() end
    function object:StartMoving() end
    function object:StopMovingOrSizing() end
    function object:SetText(text)
        self.text = text
        if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
    end
    function object:GetText() return self.text or "" end
    function object:SetScript(name, fn) self.scripts[name] = fn end
    function object:Hide() self.visible = false end
    function object:Show()
        self.visible = true
        if self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function object:IsShown() return self.visible end
    function object:CreateFontString()
        local text = widget()
        return text
    end
    return object
end
env.CreateFrame = function(kind, name, parent, template)
    local frame = widget()
    frame.kind, frame.template = kind, template
    if name then env[name] = frame end
    created[#created + 1] = frame
    return frame
end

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
for _, file in ipairs({ "Core", "Restricted", "Log", "Database", "Events", "Settings", "Specialization", "Profiles",
    "Skin", "Version", "ModuleOptions", "Options", "Commands" }) do
    local chunk
    if setfenv then
        chunk = assert(loadfile("AuroEngine/" .. file .. ".lua"))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile("AuroEngine/" .. file .. ".lua", "t", env))
    end
    chunk("AuroEngine", engine)
end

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
assert(frame.profile.text == "Active profile: Default")
assert(frame.rows[1].label.text == "AuroExample - ready")
assert(frame.rows[1].buttons[1].text == "Enable")
assert(not frame.rows[1].buttons[2]:IsShown() and not frame.rows[2].buttons[1]:IsShown())
frame.rows[1].buttons[1].scripts.OnClick()
assert(enabled and frame.rows[1].buttons[1].text == "Disable")
example.status = "failed"
frame.rows[1].buttons[1].scripts.OnClick()
assert(enabled)
engine:RefreshOptions()
assert(frame.rows[1].label.text == "AuroExample - failed" and not frame.rows[1].buttons[1]:IsShown())
example.status = "ready"
engine:RefreshOptions()
frame.navigation[2].scripts.OnClick(frame.navigation[2])
assert(frame.page:IsShown() and not frame.overview:IsShown())
assert(frame.page.title.text == "AuroExample" and frame.page.rows[1].control.checked)
frame.navigation[3].scripts.OnClick(frame.navigation[3])
assert(frame.page.title.text == "AuroPending" and frame.page.info.text:find("pending", 1, true))
assert(not frame.page.rows[1]:IsShown())
frame.navigation[1].scripts.OnClick(frame.navigation[1])
assert(frame.overview:IsShown() and not frame.page:IsShown())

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
frame.navigation[2].scripts.OnClick(frame.navigation[2])
frame.navScroll:SetVerticalScroll(100)
frame.page.scroll:SetVerticalScroll(100)
frame.search:SetText("  APPEARANCE tint  ")
assert(frame.navScroll.scroll == 0 and frame.page.scroll.scroll == 0)
assert(not frame.navigation[1]:IsShown() and frame.navigation[2].pageName == "AuroExample")
assert(not frame.navigation[3]:IsShown() and frame.page:IsShown())
assert(frame.page.rows[1].label.text == "Appearance" and frame.page.rows[2].label.text == "Health colors")
assert(not frame.page.rows[3]:IsShown())
frame.page.rows[2].control:SetChecked(false)
frame.page.rows[2].control.scripts.OnClick(frame.page.rows[2].control)
assert(not enabled)
frame.search:SetText("appearance")
assert(frame.page.rows[1].label.text == "Appearance" and frame.page.rows[3].label.text == "Show border")
assert(frame.navigation[3].pageName == "AuroPending" and frame.navigation[3]:IsShown())
frame.navigation[3].scripts.OnClick(frame.navigation[3])
assert(frame.page.title.text == "AuroPending" and frame.page.info.text:find("pending", 1, true))
assert(not frame.page.rows[1]:IsShown())
frame.search:SetText("auroexample anchor")
assert(frame.page.title.text == "AuroExample" and frame.page.rows[1].label.text == "Position")
assert(frame.page.rows[2].label.text == "Anchor" and not frame.page.rows[3]:IsShown())
frame.search:SetText("preview")
assert(frame.page.title.text == "AuroExample" and frame.page.rows[1].label.text == "Example setting")
frame.search:SetText("no such setting")
assert(frame.noResults:IsShown() and not frame.page:IsShown() and not frame.overview:IsShown())
assert(not frame.navigation[2]:IsShown() and frame.noResults.text:find("no such setting", 1, true))
frame.search.scripts.OnEscapePressed(frame.search)
assert(frame.search:GetText() == "" and not frame.noResults:IsShown())
assert(frame.page.title.text == "AuroExample" and frame.navigation[1]:IsShown())
frame.navigation[1].scripts.OnClick(frame.navigation[1])
frame.search:SetText("AuroPending")
assert(frame.page.title.text == "AuroPending" and not frame.page.rows[1]:IsShown())
frame.search:SetText("   ")
assert(frame.overview:IsShown() and frame.navigation[1]:IsShown())
settings[2], settings[3], settings[4], settings[5], settings[6] = nil, nil, nil, nil, nil
pending.options.settings = nil
for i = 3, 13 do
    modules[i] = { name = "Module" .. i, status = "ready", options = {} }
end
engine:RefreshOptions()
assert(#frame.rows == 13 and frame.list.height == 13 * 28 and frame.rows[13]:IsShown())
for i = 3, 13 do modules[i] = nil end
engine:RefreshOptions()
assert(frame.list.height == 56 and not frame.rows[13]:IsShown())
local input, create, use, copy, delete
for _, object in ipairs(created) do
    if object.template == "InputBoxTemplate" then input = object end
    if object.text == "New" then create = object end
    if object.text == "Use" then use = object end
    if object.text == "Copy" then copy = object end
    if object.text == "Delete" then delete = object end
end
assert(input and create and use and copy and delete)
input:SetText("Raid")
create.scripts.OnClick()
assert(engine.profileName == "Raid" and frame.profile.text == "Active profile: Raid")
assert(frame.profiles.text:find("Raid", 1, true))
input:SetText("Default")
use.scripts.OnClick()
assert(engine.profileName == "Default" and frame.pending.text == "")
example.store.profile.value = 5
input:SetText("Copy of Default")
copy.scripts.OnClick()
assert(engine.profileName == "Copy of Default" and example.store.profile.value == 5)
example.store.profile.value = 10
delete.scripts.OnClick()
assert(engine:ProfileExists("Copy of Default"))
input:SetText("Default")
use.scripts.OnClick()
assert(example.store.profile.value == 5)
input:SetText("Copy of Default")
delete.scripts.OnClick()
assert(popup and popup.name == "Copy of Default")
env.StaticPopupDialogs.AUROUI_DELETE_PROFILE.OnCancel(nil, popup.data)
assert(engine:ProfileExists("Copy of Default"))
delete.scripts.OnClick()
env.StaticPopupDialogs.AUROUI_DELETE_PROFILE.OnAccept(nil, popup.data)
assert(not engine:ProfileExists("Copy of Default") and not frame.profiles.text:find("Copy of Default", 1, true))
env.SlashCmdList.AUROENGINE("")
assert(not frame:IsShown())
env.SlashCmdList.AUROENGINE("options")
assert(frame:IsShown() and #env.UISpecialFrames == 1)
print("AuroEngine: options window and profile controls passed")
