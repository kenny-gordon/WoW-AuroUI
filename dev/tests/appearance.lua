-- M3b: the appearance model and per-module custom appearance, custom accent
-- and border colors, media options (LibSharedMedia, bar textures and
-- backgrounds, number font, outline, shadow, contrast, icon zoom, cooldown
-- sweep), color and text settings, the color picker, profile strings, and the
-- launcher, addon compartment and Blizzard Options entry.
local client = dofile("dev/tests/support/client.lua")
local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.GetUnitName = function() return "Test Character" end
env.IsLoggedIn = function() return false end
env.UnitClass = function() return "Mage", "MAGE" end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
local state = { output = {}, errors = {}, timers = {} }
local inCombat = false
env.InCombatLockdown = function() return inCombat end
-- Blizzard's UI scale CVars (ENG-91).
local cvars = { useUiScale = "1", uiScale = "0.65" }
env.GetCVar = function(name) return cvars[name] end
env.SetCVar = function(name, value) cvars[name] = tostring(value) end
env.C_Timer = { After = function(_, fn) state.timers[#state.timers + 1] = fn end }
env.print = function(message) state.output[#state.output + 1] = message end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.hooksecurefunc = function(object, method, hook)
    local original = object[method]
    object[method] = function(...)
        original(...)
        hook(...)
    end
end
-- Blizzard's Options > AddOns and the addon compartment.
local category
env.Settings = {
    RegisterCanvasLayoutCategory = function(panel, name) return { panel = panel, name = name } end,
    RegisterAddOnCategory = function(registered) category = registered end,
}
env.AddonCompartmentFrame = { RegisterAddon = function(self, entry) self.entry = entry end }
local created = client.install(env)
env.LibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.UIParent.width, env.UIParent.height = 1920, 1080
client.extend(env.GameTooltip)

local function runTimers()
    local due = state.timers
    state.timers = {}
    for _, fn in ipairs(due) do fn() end
end
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function last() return state.output[#state.output] or "" end

local engine = {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    local path = "AuroEngine/" .. file .. ".lua"
    local chunk
    if setfenv then
        chunk = assert(loadfile(path))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile(path, "t", env))
    end
    chunk("AuroEngine", engine)
end
local Appearance, Skin, Media, UI = engine.Appearance, engine.Skin, engine.Media, engine.UI

-- A module with its own appearance section, a color and a text setting.
local handle
local module = engine:RegisterModule("Example", {
    appearance = true,
    defaults = { tint = { 1, 0, 0 }, title = "Hello" },
    settings = {
        { type = "header", label = "General" },
        { type = "color", key = "tint", label = "Tint" },
        { type = "text", key = "title", label = "Title", maxLetters = 8,
          validate = function(text) return text ~= "bad", "That title is not allowed." end },
    },
    setup = function() end,
})
handle = module
assert(not pcall(engine.RegisterModule, engine, "Broken", { setup = function() end, appearance = "yes" }))
assert(not pcall(engine.RegisterModule, engine, "Broken", { setup = function() end,
    settings = { { type = "text", label = "Long", maxLetters = 0, get = function() end, set = function() end } } }))
local events = engine.events
events.scripts.OnEvent(events, "ADDON_LOADED", "AuroEngine")
events.scripts.OnEvent(events, "PLAYER_LOGIN")
assert(module.status == "ready" and #state.errors == 0, state.errors[1])
local saved = engine.settings

-- AuroUI's look out of the box, as Docs/Brand.md says: change both together.
local brand = { theme = "aurochs", palette = "aurochs", accent = "gold", texture = "Auro Bevel",
    font = "Friz Quadrata", numberFont = "Arial Narrow", hornPlayer = false }
for key, value in pairs(brand) do assert(Appearance.defaults[key] == value, "brand default " .. key) end
assert(engine.Skin.accents.gold[2] == 0.82 and engine.Skin.accents.gold[3] == 0, "Blizzard's gold")
assert(saved.layout.preset == "aurochs", "the Aurochs layout")
-- The model: defaults, validation, invalid saved values shown as defaults.
assert(Appearance:Get(nil, "texture") == "Auro Bevel" and Appearance:Get(nil, "iconZoom") == 8)
assert(not Appearance:Set(nil, "iconZoom", 21) and not Appearance:Set(nil, "iconZoom", 2.5))
assert(not Appearance:Set(nil, "outline", "sparkly") and not Appearance:Set(nil, "nope", 1))
assert(not Appearance:Set(nil, "accentColor", { 1, 2, 0 }))
assert(not Appearance:Set(nil, "font", "Not A Font"))
saved.appearance.shadow = "sometimes"
assert(Appearance:Get(nil, "shadow") == "auto" and saved.appearance.shadow == "sometimes")
saved.appearance.shadow = nil

-- Custom accent and border colors repaint every surface.
local panel = env.CreateFrame("Frame", nil, env.UIParent)
Skin:Flat(panel, "surface", "border")
assert(Appearance:Set(nil, "accent", "custom") and Appearance:Set(nil, "accentColor", { 0.1, 0.2, 0.3 }))
assert(near(Skin.colors.accent[1], 0.1) and near(Skin.colors.accent[3], 0.3))
assert(Appearance:Set(nil, "borderColor", { 0.5, 0.5, 0.5 }) and Skin.colors.border[1] == 0.5)
assert(Appearance:Set(nil, "accent", "gold") and Skin.colors.accent[1] == 1)
-- Unbind: a texture its owner colors itself stops following the palette.
local tinted = panel:CreateTexture()
Skin:Vertex(tinted, "accent")
Skin:Unbind(tinted)
tinted:SetVertexColor(1, 0, 0, 1)
assert(Appearance:Set(nil, "accent", "blue") and tinted.vertexColor[1] == 1 and tinted.vertexColor[2] == 0)
assert(Appearance:Set(nil, "accent", "gold"))

-- Per-module appearance: only regions the module owns follow its custom look.
local owned = handle:SetAppearanceOwner(env.CreateFrame("Frame", nil, env.UIParent))
local inner = env.CreateFrame("Frame", nil, owned)
local ownedFill = inner:CreateTexture()
Skin:Texture(ownedFill, "surface")
local suiteFill = panel:CreateTexture()
Skin:Texture(suiteFill, "surface")
assert(Appearance:GetOwner(ownedFill) == "Example" and Appearance:GetOwner(suiteFill) == nil)
assert(not Appearance:IsCustom("Example") and ownedFill.colorTexture[1] == suiteFill.colorTexture[1])
assert(Appearance:Set(nil, "palette", "forest"))
assert(Appearance:SetCustom("Example", true))
-- Custom starts from the suite values in effect.
assert(Appearance:Get("Example", "palette") == "forest" and saved.moduleAppearance.Example.initialized)
assert(Appearance:Set("Example", "palette", "crimson"))
assert(ownedFill.colorTexture[1] == 0.085 and suiteFill.colorTexture[1] == 0.045)
assert(Skin:GetColors("Example").surface[1] == 0.085 and Skin:GetColors(nil) == Skin.colors)
-- Switching back keeps the custom values for later; reset erases them.
assert(Appearance:SetCustom("Example", false) and ownedFill.colorTexture[1] == 0.045)
assert(saved.moduleAppearance.Example.palette == "crimson")
assert(Appearance:SetCustom("Example", true) and ownedFill.colorTexture[1] == 0.085)
assert(Appearance:ResetCustom("Example") and not Appearance:HasCustom("Example") and ownedFill.colorTexture[1] == 0.045)

-- The module page ends with its Appearance section. While it follows the
-- suite the section is the choice and a way to the Appearance page; its own
-- rows show for a custom look.
engine:ToggleOptions(true)
local options = env.AuroEngineOptions
engine:SelectOptionsPage("Example")
local page = options.page
client.openSection(engine, page, "Appearance")
local function rowNamed(label)
    return assert(client.find(page.rows, function(row) return row.setting and row.setting.label == label end), label)
end
local function shown(label)
    return client.find(page.rows, function(row) return row:IsShown() and row.setting and row.setting.label == label end)
end
local source = rowNamed("Appearance source")
assert(source.control.label.text == "Use suite appearance (default)")
assert(not shown("Palette") and not shown("Reset custom appearance") and shown("Open the Appearance page"))
source.control:Choose("custom")
local modulePalette = rowNamed("Palette")
assert(Appearance:IsCustom("Example") and modulePalette:IsShown() and modulePalette.control:IsEnabled())
assert(not shown("Open the Appearance page"))
modulePalette.control:Choose("plum")
assert(Appearance:Get("Example", "palette") == "plum" and Appearance:Get(nil, "palette") == "forest")
rowNamed("Reset custom appearance").control:Click()
rowNamed("Reset custom appearance").control:Click()
assert(not Appearance:IsCustom("Example") and source.control.label.text == "Use suite appearance (default)")
assert(not shown("Palette"))
shown("Open the Appearance page").control:Click()
assert(options.crumb.text:find("^Appearance"), options.crumb.text)
engine:SelectOptionsPage("Example")

-- Color and text settings: validated, saved, and drawn as a swatch and box.
assert(engine:SetOption("Example", "tint", { 0, 1, 0 }) and engine:GetOption("Example", "tint")[2] == 1)
assert(not engine:SetOption("Example", "tint", { 0, 2, 0 }) and not engine:SetOption("Example", "tint", "red"))
assert(engine:SetOption("Example", "title", "  A|bc  ") and engine:GetOption("Example", "title") == "Abc")
assert(not engine:SetOption("Example", "title", "Far too long"))
assert(not engine:SetOption("Example", "title", "bad"))
client.openSection(engine, page, "General")
local tintRow, titleRow = rowNamed("Tint"), rowNamed("Title")
assert(tintRow.kind == "color" and tintRow.control.color.colorTexture[2] == 1)
assert(titleRow.kind == "text" and titleRow.control:GetText() == "Abc")
titleRow.control:SetFocus()
titleRow.control:SetText("Bye")
titleRow.control:ClearFocus()
assert(engine:GetOption("Example", "title") == "Bye")
titleRow.control:SetFocus()
titleRow.control:SetText("bad")
titleRow.control:ClearFocus()
assert(engine:GetOption("Example", "title") == "Bye" and titleRow.control:GetText() == "Bye"
    and last():find("not allowed", 1, true))

-- The color picker: hex, presets and sliders preview live; Cancel restores,
-- OK saves.
tintRow.control:Click()
local picker = env.AuroEngineColorPicker
assert(picker:IsShown() and picker.hex:GetText() == "#00FF00" and picker.title:GetText() == "Tint")
picker.hex:SetText("#3366CC")
picker.ReadHex()
assert(near(picker.state.r, 0x33 / 255) and tintRow.control.color.colorTexture[3] == picker.state.b)
picker.cancel:Click()
assert(not picker:IsShown() and engine:GetOption("Example", "tint")[2] == 1)
assert(tintRow.control.color.colorTexture[1] == 0)
tintRow.control:Click()
picker.presets[11]:Click() -- white
picker.sliders[3].slider:SetValue(50)
assert(picker.hex:GetText() == "#808080")
picker.ok:Click()
assert(near(engine:GetOption("Example", "tint")[1], 0.5) and not picker:IsShown())
-- Escape (hiding) is a cancel.
local cancelled
UI.OpenColorPicker(1, 0, 0, nil, function() error("not accepted") end, function(r) cancelled = r end)
picker:Hide()
assert(cancelled == 1)
assert(UI.ColorToHex(UI.HSVToRGB(UI.RGBToHSV(0.2, 0.4, 0.6))) == "#336699" and not UI.HexToColor("#12345"))

-- Fonts and text style: outline, shadow and the number font.
local text = UI.Text(env.UIParent, "Label", "label")
local number = Media:SetNumberFont(env.UIParent:CreateFontString(), "label")
assert(text.font[3] == "" and text.shadowOffset[1] > 0)
assert(number.font[3] == "OUTLINE" and number.shadowOffset[1] == 0)
assert(Appearance:Set(nil, "outline", "thick") and text.font[3] == "THICKOUTLINE")
assert(Appearance:Set(nil, "shadow", "off") and text.shadowOffset[1] == 0)
assert(Appearance:Set(nil, "outline", "auto") and Appearance:Set(nil, "shadow", "auto") and text.font[3] == "")
assert(number.font[1]:find("ARIALN", 1, true) and text.font[1]:find("FRIZQT", 1, true)) -- Blizzard's by default
assert(Appearance:Set(nil, "numberFont", "Barlow Condensed"))
assert(number.font[1]:find("BarlowCondensed", 1, true) and text.font[1]:find("FRIZQT", 1, true))
assert(Appearance:Set(nil, "numberFont", "same") and number.font[1]:find("FRIZQT", 1, true))

-- Bar text contrast picks black or white for the fill; warnings keep color.
local barLabel = UI.Text(env.UIParent, "100", "label")
Media:SetBarTextColor(barLabel, 0.9, 0.9, 0.2, 1, 1, 1)
assert(barLabel.textColor[1] == 1)
assert(Appearance:Set(nil, "contrast", "adaptive") and barLabel.textColor[1] == 0)
Media:SetBarTextColor(barLabel, 0.9, 0.9, 0.2, 1, 0, 0, true)
assert(barLabel.textColor[1] == 1 and barLabel.textColor[2] == 0)
assert(Appearance:Set(nil, "contrast", "off"))

-- Bars, backgrounds, icons and cooldowns follow live, per module too.
local bar = Media:CreateStatusBar(env.UIParent)
bar:SetStatusBarColor(0.2, 0.8, 0.2, 1)
local background = Media:SetBarBackground(bar:CreateTexture(), 0.1, 0.1, 0.1, 0.8)
assert(bar.barTexture:find("Bevel.tga", 1, true) and background.colorTexture[4] == 0.8)
assert(Appearance:Set(nil, "texture", "Auro Gloss") and bar.barTexture:find("Gloss.tga", 1, true))
assert(bar.barColor[2] == 0.8)
assert(Appearance:Set(nil, "barBackground", "texture") and background.texture:find("Gloss.tga", 1, true)
    and background.vertexColor[4] == 0.8)
local ownedBar = Media:CreateStatusBar(owned)
assert(Appearance:SetCustom("Example", true) and Appearance:Set("Example", "texture", "Solid"))
assert(ownedBar.barTexture == "Interface\\Buttons\\WHITE8X8" and bar.barTexture:find("Gloss.tga", 1, true))
assert(Appearance:ResetCustom("Example"))
local icon = Media:CropIcon(env.UIParent:CreateTexture())
assert(near(icon.texCoord[1], 0.08) and Appearance:Set(nil, "iconZoom", 0) and icon.texCoord[1] == 0)
local cooldown = Media:StyleCooldown(env.CreateFrame("Cooldown", nil, env.UIParent))
assert(near(cooldown.swipeColor[4], 0.8))
cooldown:SetSwipeColor(1, 0, 0, 1) -- Blizzard's loss-of-control red keeps its hue.
assert(cooldown.swipeColor[1] == 1 and near(cooldown.swipeColor[4], 0.8))
assert(Appearance:Set(nil, "cooldownSwipe", 40) and near(cooldown.swipeColor[4], 0.4))

-- LibSharedMedia: bundled media is shared; other addons' media can be chosen,
-- and a missing choice falls back once, keeps the saved name and repaints
-- when its addon registers it.
local lsm = env.LibStub("LibSharedMedia-3.0")
assert(lsm:Fetch("font", "Inter", true) and lsm:Fetch("statusbar", "Auro Gloss", true))
local fontNames = {}
for _, choice in ipairs(Media:GetFontChoices()) do fontNames[choice.value] = true end
assert(fontNames.Inter and fontNames["Friz Quadrata"] and not fontNames["Friz Quadrata TT"]) -- same file once
saved.appearance.texture = "Late Texture"
local warnings = #engine.Log.entries
Skin:Apply()
assert(bar.barTexture:find("Bevel.tga", 1, true) and saved.appearance.texture == "Late Texture")
assert(#engine.Log.entries == warnings + 1)
Skin:Apply()
assert(#engine.Log.entries == warnings + 1)
lsm:Register("statusbar", "Late Texture", "Interface\\AddOns\\Other\\Late.tga")
runTimers()
assert(bar.barTexture == "Interface\\AddOns\\Other\\Late.tga")
assert(Appearance:IsChoice("texture", "Late Texture"))
assert(Appearance:ResetSuite() and Appearance:Get(nil, "texture") == "Auro Bevel" and saved.appearance.palette == "aurochs")

-- Profile strings: export, then import as a new profile; existing profiles
-- are never overwritten, and damaged or foreign strings are refused.
assert(engine:SetOption("Example", "title", "Shared"))
assert(Appearance:Set(nil, "palette", "slate"))
local exported = assert(engine:ExportProfile())
assert(exported:sub(1, 7) == "!AURO1!" and not exported:find("[%s|]"))
assert(engine:ExportProfile() == exported) -- the same profile exports the same text
local imported = assert(engine:ImportProfile(exported))
assert(imported == "Default (2)" and engine:ProfileExists(imported))
assert(engine.db.profiles[imported].appearance.palette == "slate")
assert(engine.db.namespaces.Example.profiles[imported].title == "Shared")
assert(engine.profileName == "Default")
assert(engine:ImportProfile(exported, "Raid") == "Raid")
assert(not engine:ImportProfile(exported, "Raid") and not engine:ImportProfile(exported, "Bad|Name"))
-- AceDB fills defaults into the profile in use; they are not exported.
assert(engine:SetOption("Example", "title", "Hello"))
local _, plain = engine:ReadProfileString(engine:ExportProfile())
assert((plain.modules.Example or {}).title == nil, "no defaults in the string")
assert(engine:SetOption("Example", "title", "Shared"))
-- Damage the middle of the payload: the last characters can be padding bits.
local middle = math.floor(#exported * 3 / 4)
local damaged = exported:sub(1, middle - 1) .. (exported:sub(middle, middle) == "A" and "B" or "A")
    .. exported:sub(middle + 1)
local ok, problem = engine:ImportProfile(damaged)
assert(not ok and (problem:find("damaged", 1, true) or problem:find("changed", 1, true)))
assert(not engine:ImportProfile(exported:sub(1, 40)))
-- A string whose checksum does not match its contents is refused.
local forged = "!AURO1!00000000" .. exported:sub(16)
ok, problem = engine:ImportProfile(forged)
assert(not ok and problem:find("changed after export", 1, true))
ok, problem = engine:ImportProfile("!OTHER1!abcdef12!AAAA")
assert(not ok and problem:find("not an AuroUI profile string", 1, true))
assert(not engine:ImportProfile("hello") and not engine:ImportProfile(""))
assert(not engine:ImportProfile("!AURO1!" .. string.rep("A", 300 * 1024)))
local Share = engine.ProfileShare
ok, problem = engine:ImportProfile(Share.Encode(Share.Serialize({ kind = "profile", format = 2, data = {} })))
assert(not ok and problem:find("newer", 1, true))
assert(not engine:ImportProfile(Share.Encode(Share.Serialize({ kind = "profile", format = 1,
    data = { modules = { ["../x"] = {} } } }))))
-- The serializer is data only, bounded, and refuses what it cannot write.
assert(not pcall(Share.Serialize, { value = 0 / 0 }))
assert(select(2, Share.Deserialize("T" .. string.rep("T", 40) .. string.rep("E", 41))) == "nested too deeply")
assert(not Share.Deserialize("S99:abc") and not Share.Deserialize("X"))
local round = Share.Deserialize(Share.Serialize({ a = { 1, "two", true }, b = false, [3] = 1.5 }))
assert(round.a[2] == "two" and round.a[3] == true and round.b == false and round[3] == 1.5)

-- The share window: export shows the string; import adds a profile.
client.methods.HighlightText = function(self) self.highlighted = true end
client.methods.SetMaxLetters = function(self, value) self.maxLetters = value end
engine:ShowProfileExport()
local share = env.AuroEngineShare
local shown = share.text:GetText()
assert(share:IsShown() and shown:gsub("%s", "") == exported and not share.name:IsShown())
-- In a one-line box, whole: the client doesn't draw a long text in a
-- multi-line one.
assert(shown == exported and share.text == share.line and share.line.maxLetters == 0 and not share.box:IsShown())
assert(share.line.highlighted and share:GetHeight() < 200, "a small window, the code selected")
assert(share.status:GetText() == #exported .. " characters, all selected.")
share.line.text = "typed over"
share.line:GetScript("OnTextChanged")(share.line, true)
assert(share.line:GetText() == exported, "typing puts the code back")
-- A moment later the window checks itself: the text is there and has room.
-- Passes under the check's old name, which claimed the text was seen, go.
engine.Checks:Store()["AuroEngine:share.shown"] = { p = 3, f = 0 }
local function runShareCheck()
    local due = state.timers
    state.timers = {}
    for _, fn in ipairs(due) do fn() end
    return engine.Checks:Store()["AuroEngine:share.filled"]
end
assert(runShareCheck().p == 1 and runShareCheck().f == 0)
assert(engine.Checks:Store()["AuroEngine:share.shown"] == nil)
local textWidth = share.text.width
share.text.width = 0
engine:ShowProfileExport()
local unseen = runShareCheck()
assert(unseen.f == 1 and unseen.l == "f" and unseen.d:find("in a box 0 by", 1, true), unseen.d)
share.text.width = textWidth
-- A multi-line box holding more than the client draws is a failure, though
-- the text is there.
local part = engine.UI.COPY_PART
engine.UI.COPY_PART = 1e6
engine.UI.ShowShare("export", { text = ("a line\n"):rep(2000) })
engine.UI.COPY_PART = part
unseen = runShareCheck()
assert(unseen.f == 2 and unseen.d:find("more than the client draws", 1, true), unseen.d)
engine:ShowProfileExport()
assert(engine:ReadProfileString(shown), "the shown lines import as they are")
share.action:Click()
assert(not share:IsShown())
env.SlashCmdList.AUROENGINE("import")
assert(share:IsShown() and share.name:IsShown() and not share.action:IsEnabled())
share.text:SetText(exported)
share.name:SetText("Pasted")
share.action:Click()
assert(engine:ProfileExists("Pasted") and share.status:GetText() == "Imported as Pasted.")
share.text:SetText("garbage")
share.action:Click()
assert(share.status:GetText():find("not an AuroUI profile", 1, true))

-- The launcher: broker object, minimap setting, compartment and Options page.
local launcher = engine.Launcher
local broker = env.LibStub("LibDataBroker-1.1"):GetDataObjectByName("AuroUI")
assert(broker and broker == launcher.object and broker.type == "launcher")
broker.OnClick(nil, "RightButton")
assert(engine.Layout:IsUnlocked())
broker.OnClick(nil, "RightButton")
assert(not engine.Layout:IsUnlocked())
local tooltip = { lines = {} }
function tooltip:AddLine(line) self.lines[#self.lines + 1] = line end
broker.OnTooltipShow(tooltip)
assert(tooltip.lines[1] == "AuroUI" and tooltip.lines[3]:find("unlock", 1, true))
assert(launcher:IsShown())
env.SlashCmdList.AUROENGINE("minimap")
assert(not launcher:IsShown() and engine.ace.global.launcher.hide == true and last():find("hidden", 1, true))
env.SlashCmdList.AUROENGINE("minimap")
assert(launcher:IsShown())
local entry = env.AddonCompartmentFrame.entry
assert(entry and entry.text == "AuroUI" and entry.icon == launcher.icon)
options:Hide()
entry.func(nil, nil, nil, nil, "LeftButton")
assert(options:IsShown())
assert(category and category.name == "AuroUI")
options:Hide()
category.panel.open:Click()
assert(options:IsShown())
category.panel.open:Click()
assert(options:IsShown()) -- opening from Blizzard's page never closes it

-- The Appearance page holds every section and the minimap toggle, one
-- section at a time.
engine:SelectOptionsPage("Appearance")
local function rowInPage(label)
    for index = 1, math.max(1, #page.sections) do
        if #page.sections > 0 then engine:ShowOptionsSection(index) end
        local row = client.find(page.rows, function(row) return row.setting and row.setting.label == label end)
        if row then return row end
    end
    error("no row " .. label)
end
assert(#page.sections > 1 and page.sections[1].label == "Theme" and page.sections[2].label == "Colors")
for _, label in ipairs({ "Theme", "Horn frames", "Palette", "Custom accent color", "Border color", "Number font", "Text outline",
    "Text shadow", "Bar text contrast", "Bar texture", "Bar background", "Icon zoom", "Cooldown sweep darkness",
    "Surface opacity", "Show AuroUI minimap button", "Reset appearance" }) do
    rowInPage(label)
end
assert(not rowInPage("Custom accent color").control:IsEnabled())

-- ENG-91: Blizzard's UI scale, one percent at a time, 64% to 100%, never in combat.
local smaller, larger = rowInPage("Smaller (-1%)"), rowInPage("Larger (+1%)")
local function usable(row) return not row.setting.disabled() end
assert(usable(smaller) and usable(larger))
larger.setting.action()
assert(cvars.uiScale == "0.66", cvars.uiScale)
smaller.setting.action(); smaller.setting.action()
assert(cvars.uiScale == "0.64" and not usable(smaller), "64% is Blizzard's smallest")
smaller.setting.action()
assert(cvars.uiScale == "0.64")
cvars.uiScale = "1.00"
assert(not usable(larger) and usable(smaller), "100% is Blizzard's largest")
assert(rowInPage("Smaller (-1%)").control:IsEnabled() and options:IsShown())
inCombat = true
local function shownRow(label)
    return client.find(page.rows, function(row) return row:IsShown() and row.setting and row.setting.label == label end)
end
assert(shownRow("Smaller (-1%)").control:IsEnabled(), "unchanged until combat starts")
for _, object in ipairs(created) do
    if object.events and object.events.PLAYER_REGEN_DISABLED and object.scripts.OnEvent then
        object.scripts.OnEvent(object, "PLAYER_REGEN_DISABLED")
    end
end
assert(not shownRow("Smaller (-1%)").control:IsEnabled(), "an open window greys the steps when combat starts")
assert(not usable(smaller) and not usable(rowInPage("Use Blizzard UI scale")), "not in combat")
smaller.setting.action()
assert(cvars.uiScale == "1.00", "a step in combat does nothing")
inCombat = false
rowInPage("Use Blizzard UI scale").setting.set(false)
assert(cvars.useUiScale == "0" and not usable(larger), "the steps need Blizzard's scale on")
assert(rowInPage("Scale note").setting.text():find("is off", 1, true))
rowInPage("Use Blizzard UI scale").setting.set(true)
assert(rowInPage("Scale note").setting.text():find("100%", 1, true))

-- The Aurochs theme (the default; Flat is plain): horn frames round the
-- frames given them and the settings' faint bull, both following the theme.
local Theme = engine.Theme
assert(Appearance:Get(nil, "theme") == "aurochs" and Appearance:Get(nil, "hornFrames") == "auto")
-- Each theme brings its palette, unless the player picked another.
local palette = Appearance:Get(nil, "palette")
assert(Appearance:Set(nil, "palette", "aurochs"))
assert(Appearance:Set(nil, "theme", "flat") and Appearance:Get(nil, "palette") == "charcoal", "Flat: charcoal")
assert(Appearance:Get(nil, "texture") == "Auro Smooth", "and the smooth bar")
assert(Appearance:Set(nil, "theme", "aurochs") and Appearance:Get(nil, "palette") == "aurochs", "Aurochs: its own")
assert(Appearance:Get(nil, "texture") == "Auro Bevel", "and the shaded bar")
assert(Appearance:Set(nil, "palette", "plum") and Appearance:Set(nil, "theme", "flat"))
assert(Appearance:Get(nil, "palette") == "plum", "a palette the player picked stays")
assert(Appearance:Set(nil, "palette", palette))
assert(Appearance:Set(nil, "theme", "flat"))
assert(not Appearance:Get(nil, "hornPlayer") and Appearance:Get(nil, "hornTarget") and not Appearance:Get(nil, "hornNormal"))
assert(not Theme:IsAurochs() and Theme:HornColor("target", "target") == nil)
assert(not rowInPage("Horn frames").control:IsEnabled(), "horn frames wait for the Aurochs theme")
assert(not rowInPage("Horns for bosses").control:IsEnabled())
assert(not Appearance:Set(nil, "theme", "plaid") and not Appearance:Set(nil, "hornFrames", "bronze"))
assert(not Appearance:Set(nil, "hornBoss", "yes"))
local unitState = { classification = "elite", level = 60 }
env.UnitClassification = function() return unitState.classification end
env.UnitLevel = function() return unitState.level end
local unitFrame = env.CreateFrame("Button", nil, env.UIParent)
unitFrame:SetSize(260, 60)
unitFrame.unit = "target"
assert(Theme:SetHorns(unitFrame, "RIGHT", "target") == false and Theme:GetHorns(unitFrame) == nil, "nothing in Flat")
local backdrop = Theme:AddBackdrop(env.CreateFrame("Frame", nil, env.UIParent))
assert(backdrop:IsShown() and backdrop.texture == Theme.BACKDROP, "the settings bull is brand: Flat too")
assert(Appearance:Set(nil, "theme", "aurochs") and Theme:IsAurochs())
assert(rowInPage("Horn frames").control:IsEnabled() and rowInPage("Horns for bosses").control:IsEnabled())
local horns = Theme:GetHorns(unitFrame)
assert(horns and horns:IsShown() and backdrop:IsShown(), "the theme change draws them")
assert(horns.pieces[1].texture:find("HornsGold$"), "an elite target: gold")
-- By default only special targets get horns, in their badge's metal; the
-- player frame and ordinary units stay plain.
for classification, file in pairs({ rare = "HornsSilver$", rareelite = "HornsMixed$", worldboss = "HornsEmber$" }) do
    unitState.classification = classification
    Theme:UpdateHorns(unitFrame)
    assert(horns:IsShown() and horns.pieces[1].texture:find(file), classification)
end
unitState.classification, unitState.level = "elite", -1
Theme:UpdateHorns(unitFrame)
assert(horns.pieces[1].texture:find("HornsEmber$"), "a ?? level is a boss")
unitState.classification, unitState.level = "elite", 55
env.UnitCanAttack = function() return false end
Theme:UpdateHorns(unitFrame)
assert(horns:IsShown(), "a friendly elite (a flight master) too, as Blizzard's dragon")
env.UnitCanAttack = nil
unitState.classification, unitState.level = "normal", 60
Theme:UpdateHorns(unitFrame)
assert(not horns:IsShown(), "an ordinary target: no horns")
assert(Theme:HornColor("player", "player") == nil, "the player frame: off by default")
-- Each frame and each kind can be switched.
assert(Appearance:Set(nil, "hornNormal", true) and horns:IsShown() and horns.pieces[1].texture:find("HornsIron$"))
assert(Appearance:Set(nil, "hornPlayer", true) and Theme:HornColor("player", "player") == "iron")
assert(Appearance:Set(nil, "hornTarget", false) and not horns:IsShown())
assert(Appearance:Set(nil, "hornTarget", true) and horns:IsShown())
unitState.classification = "rare"
assert(Appearance:Set(nil, "hornRare", false) and not horns:IsShown(), "rares turned off")
assert(Appearance:Set(nil, "hornRare", true) and horns:IsShown())
assert(Theme:HornColor("focus", "focus") == "silver" and Theme:HornColor("pet", "pet") == nil)
-- The art keeps its shape: it scales with the frame up to its cap, then is
-- centred; it ends at the frame's bottom edge. The head's side mirrors it.
for _, color in ipairs({ "iron", "gold", "silver", "mixed", "ember" }) do
    local art = Theme.HORNS[color]
    for _, height in ipairs({ 37, 60, 200 }) do
        local pieces, scale, width, offset = Theme:HornPieces(color, height)
        assert(near(pieces[1][3], art.bottom * scale) and near(width, art.width * scale), "never stretched")
        assert(near((art.bottom - art.top) * scale + 2 * offset, height), color .. " opening fits " .. height)
        assert(#pieces == 1, "the art ends at the frame's bottom edge: no bottom horn")
        assert(scale <= 0.9 and (height > 100 or offset == 0))
    end
end
local coords = horns.pieces[1].texCoord
assert(coords[1] == 0 and coords[2] > 0.9, "the head on the right: the art as drawn")
Theme:SetHorns(unitFrame, "LEFT")
coords = horns.pieces[1].texCoord
assert(coords[1] > 0.9 and coords[2] == 0, "the head on the left: mirrored")
assert(Appearance:Set(nil, "hornFrames", "ember") and horns.pieces[1].texture:find("HornsEmber$"), "one metal")
assert(Appearance:Set(nil, "hornFrames", "off") and not horns:IsShown() and backdrop:IsShown())
assert(Appearance:Set(nil, "settingsBull", false) and not backdrop:IsShown(), "the settings bull's switch")
assert(Appearance:Set(nil, "settingsBull", true) and backdrop:IsShown())
assert(Appearance:Set(nil, "hornFrames", "auto") and horns:IsShown())
Theme:SetHorns(unitFrame, nil)
assert(not horns:IsShown(), "a frame can give its horns back")
Theme:SetHorns(unitFrame, "RIGHT")
-- Badges and nameplate heads have their own switches.
assert(Theme:Badge("elite") and Theme:PlateHead("elite"):find("PlateGold$"))
assert(Appearance:Set(nil, "badgeUnitFrames", false) and Theme:Badge("elite") == nil and Theme:PlateHead("elite"))
assert(Appearance:Set(nil, "badgeNameplates", false) and Theme:PlateHead("elite") == nil)
assert(Appearance:Set(nil, "theme", "flat") and not horns:IsShown() and backdrop:IsShown(), "brand: the bull stays")
assert(rowInPage("Bull behind the settings").control:IsEnabled(), "its switch works in Flat")
-- Reset theme to defaults: Aurochs, every switch, the brand's palette,
-- accent and bar; other choices stay.
assert(Appearance:Set(nil, "hornPlayer", true) and Appearance:Set(nil, "palette", "plum"))
assert(Appearance:Set(nil, "slotArt", false) and Appearance:Set(nil, "iconZoom", 12))
local themeReset = rowInPage("Reset theme to defaults")
assert(themeReset and themeReset.control:IsEnabled(), "offered in Flat too")
assert(Appearance:ResetTheme())
assert(Appearance:Get(nil, "theme") == "aurochs" and not Appearance:Get(nil, "hornPlayer"))
assert(Appearance:Get(nil, "slotArt") and Appearance:Get(nil, "palette") == "aurochs")
assert(Appearance:Get(nil, "texture") == "Auro Bevel" and Appearance:Get(nil, "iconZoom") == 12, "the rest stays")
assert(engine.Skin.colors.button[2] == 0.82 and engine.Skin.colors.button[3] == 0, "Aurochs: gold button labels")
assert(Appearance:Set(nil, "iconZoom", 8) and Appearance:Set(nil, "theme", "flat"))
-- Flat is AuroUI's look before the art (main at 0.2.0-dev): charcoal, the
-- warmer gold, the smooth bar, no rims, badges, plate heads or slot bulls.
assert(Appearance:Get(nil, "palette") == "charcoal" and Appearance:Get(nil, "texture") == "Auro Smooth")
assert(Appearance:Get(nil, "accent") == "amber")
assert(engine.Skin.colors.button[2] == 1, "Flat: white button labels")
do
    local accent = engine.Skin.colors.accent
    assert(accent[1] == 1 and accent[2] == 0.75 and accent[3] == 0.25, "main's gold")
end
assert(not Theme:EdgesOn() and Theme:SlotArt() == nil and Theme:PlateHead("elite") == nil and Theme:Badge("elite") == nil)
assert(launcher.icon == Theme.ICON, "the bull's head is AuroUI's icon in every theme")

-- Nothing the engine made uses a Blizzard template, and nothing errored.
for _, object in ipairs(created) do assert(object.template == nil, "template " .. tostring(object.template)) end
assert(#state.errors == 0, state.errors[1])
print("AuroEngine: appearance model, module appearance, colors, media options, profile strings and launcher passed")
