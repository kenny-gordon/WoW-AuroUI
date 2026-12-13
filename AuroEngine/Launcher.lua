-- Ways into AuroUI besides /auro: one LibDataBroker launcher for the whole
-- suite (shown by broker displays, and as a LibDBIcon minimap button), an
-- entry in the client's addon compartment, and a page in Blizzard's
-- Options > AddOns that opens the AuroUI window. Ported from EverSuit's
-- EverCore. Left-click opens the settings; right-click unlocks frames.
local addonName, engine = ...
local UI, Skin = engine.UI, engine.Skin

local NAME = "AuroUI"
local ICON = "Interface\\Icons\\INV_Misc_Gear_01"
local Launcher = { name = NAME, icon = ICON }
engine.Launcher = Launcher

local function libs()
    if not LibStub then return end
    return LibStub("LibDataBroker-1.1", true), LibStub("LibDBIcon-1.0", true)
end

-- Account-wide { hide, minimapPos }, as LibDBIcon expects.
local function saved()
    return engine.ace and engine.ace.global.launcher
end

local function toggleLayout()
    engine.Layout:SetUnlocked(not engine.Layout:IsUnlocked())
end

local function onClick(_, button)
    if button == "RightButton" then toggleLayout() else engine:ToggleOptions() end
end

local function describe(tooltip)
    if not (tooltip and tooltip.AddLine) then return end
    local accent, muted = Skin.colors.accent, Skin.colors.muted
    tooltip:AddLine(NAME, accent[1], accent[2], accent[3])
    tooltip:AddLine("Left-click: open AuroUI settings", muted[1], muted[2], muted[3])
    tooltip:AddLine("Right-click: " .. (engine.Layout:IsUnlocked() and "lock frames" or "unlock frames to move them"),
        muted[1], muted[2], muted[3])
end

-- The round tracking-ring button EverSuit drew: the icon cropped to its
-- artwork inside the ring.
local CROP = 0.08
local function style(button)
    if type(button) ~= "table" then return end
    button.keepShape = true
    button:SetSize(31, 31)
    if button.border then
        button.border:Show()
        button.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        button.border:SetSize(53, 53)
        button.border:ClearAllPoints()
        button.border:SetPoint("TOPLEFT")
    end
    if button.background then
        button.background:Show()
        button.background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
        button.background:SetSize(20, 20)
        button.background:ClearAllPoints()
        button.background:SetPoint("TOPLEFT", 7, -5)
    end
    if button.icon then
        button.icon:SetSize(18, 18)
        button.icon:ClearAllPoints()
        button.icon:SetPoint("TOPLEFT", 7, -6)
    end
end

-- A module's own launcher (AuroAlts): a LibDataBroker object named name and,
-- where there is a minimap, a LibDBIcon button styled like AuroUI's. db is the
-- module's account-wide { hide, minimapPos }. spec: icon, label, OnClick,
-- OnTooltipShow. Returns the object, or nil where the libraries are missing.
function Launcher:RegisterModuleButton(owner, name, spec, db)
    local ldb, icon = libs()
    if not ldb then return nil end
    local object = ldb:GetDataObjectByName(name) or ldb:NewDataObject(name, {
        type = "launcher", label = spec.label or name, text = spec.label or name, icon = spec.icon,
        iconCoords = { CROP - 0.05, 1 - CROP + 0.05, CROP - 0.05, 1 - CROP + 0.05 },
        OnClick = spec.OnClick, OnTooltipShow = spec.OnTooltipShow,
    })
    if icon and Minimap and object and not icon:IsRegistered(name) then
        local ok, failure = pcall(icon.Register, icon, name, object, db)
        if ok then
            style(icon:GetMinimapButton(name))
        else
            engine:ReportError(owner, "launcher.minimap", owner .. ": the minimap button failed: " .. tostring(failure))
        end
    end
    return object
end

-- Shows or hides a module's minimap button without touching its saved state.
function Launcher:ShowModuleButton(name, show)
    local _, icon = libs()
    if not (icon and icon:IsRegistered(name)) then return false end
    return pcall(show and icon.Show or icon.Hide, icon, name) == true
end

function Launcher:RegisterBroker()
    if self.object then return end
    local ldb, icon = libs()
    local db = saved()
    if not (ldb and db) then return end
    self.object = ldb:GetDataObjectByName(NAME) or ldb:NewDataObject(NAME, {
        type = "launcher", label = NAME, text = NAME, icon = ICON,
        -- LibDBIcon trims another 5% per side, which lands on the 0.08 crop.
        iconCoords = { CROP - 0.05, 1 - CROP + 0.05, CROP - 0.05, 1 - CROP + 0.05 },
        OnClick = onClick, OnTooltipShow = describe,
    })
    -- LibDBIcon parents its button to the minimap; without one only the broker entry exists.
    if icon and Minimap and self.object and not icon:IsRegistered(NAME) then
        local ok, failure = pcall(icon.Register, icon, NAME, self.object, db)
        if ok then
            style(icon:GetMinimapButton(NAME))
        else
            engine:ReportError(addonName, "launcher.minimap", "AuroEngine: the minimap button failed: " .. tostring(failure))
        end
    end
end

function Launcher:IsShown()
    local db = saved()
    return db ~= nil and not db.hide
end

function Launcher:SetShown(show)
    local db = saved()
    if not db then return nil, "AuroUI settings are not available." end
    db.hide = not show
    local _, icon = libs()
    if icon and icon:IsRegistered(NAME) then
        if show then icon:Show(NAME) else icon:Hide(NAME) end
    end
    return true
end

-- The client's addon compartment (the minimap AddOns menu), registered at
-- runtime so it reads "AuroUI" and needs no global function.
function Launcher:RegisterCompartment()
    local frame = AddonCompartmentFrame
    if self.compartment or type(frame) ~= "table" or type(frame.RegisterAddon) ~= "function" then return end
    self.compartment = {
        text = NAME, icon = ICON, notCheckable = true, registerForAnyClick = true,
        func = function(_, _, _, _, button) onClick(nil, button) end,
        funcOnEnter = function(button)
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            describe(GameTooltip)
            GameTooltip:Show()
        end,
        funcOnLeave = function(button)
            if GameTooltip:GetOwner() == button then GameTooltip:Hide() end
        end,
    }
    local ok, failure = pcall(frame.RegisterAddon, frame, self.compartment)
    if not ok then
        engine:ReportError(addonName, "launcher.compartment", "AuroEngine: the addon compartment entry failed: "
            .. tostring(failure))
    end
end

-- A page in Blizzard's Options > AddOns with a button that opens AuroUI.
function Launcher:RegisterBlizzardPanel()
    if self.panel then return end
    local modern = Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory
    if not (modern or InterfaceOptions_AddCategory) then return end
    local panel = CreateFrame("Frame")
    panel.name = NAME
    panel.OnCommit, panel.OnDefault, panel.OnRefresh = function() end, function() end, function() end
    local title = UI.Text(panel, NAME, "title", "accent")
    title:SetPoint("TOPLEFT", 16, -16)
    local description = UI.Text(panel, "Profiles, layout, appearance and every module's settings are in the AuroUI "
        .. "window.", "label", "muted")
    description:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    panel.open = UI.Button(panel, "Open AuroUI settings", 200, 26, function()
        if SettingsPanel and SettingsPanel:IsShown() then pcall(HideUIPanel, SettingsPanel) end
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then pcall(HideUIPanel, InterfaceOptionsFrame) end
        engine:ToggleOptions(true)
    end)
    panel.open:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -16)
    local hint = UI.Text(panel, "You can also type /auro, or click the AuroUI minimap button.", "label", "muted")
    hint:SetPoint("TOPLEFT", panel.open, "BOTTOMLEFT", 0, -10)
    if modern then
        local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, NAME)
        if ok and category then pcall(Settings.RegisterAddOnCategory, category) end
        panel.category = ok and category or nil
    elseif InterfaceOptions_AddCategory then
        pcall(InterfaceOptions_AddCategory, panel)
    end
    self.panel = panel
end

function Launcher:Register()
    self:RegisterBroker()
    self:RegisterCompartment()
    self:RegisterBlizzardPanel()
end

function engine:BuildLauncherSettings()
    return {
        { type = "header", label = "Minimap" },
        { type = "toggle", label = "Show AuroUI minimap button",
          description = "A gear button on the minimap: left-click opens these settings, right-click unlocks frames "
              .. "for moving. Broker displays and the addon compartment list AuroUI either way.",
          get = function() return Launcher:IsShown() end,
          set = function(value) Launcher:SetShown(value) end },
    }
end
