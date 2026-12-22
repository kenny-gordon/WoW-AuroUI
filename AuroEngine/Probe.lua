-- /auro probe (ENG-102): what this client build supports, so modules are built
-- on facts. Shown in a copy window to paste elsewhere; nothing is saved. Run
-- it once out of combat, and once in combat with an enemy targeted to sample
-- restricted values. HoT and DoT probes are in ProbeHots.lua.
local _, engine = ...
local Probe = {}
engine.Probe = Probe

-- Globals and APIs AuroUI uses or plans to use, by area.
Probe.apis = {
    { "Client", { "C_AddOns.GetAddOnMetadata", "C_AddOns.IsAddOnLoaded", "C_Timer.After", "C_Timer.NewTicker",
        "issecretvalue", "canaccesstable", "C_UIFileAsset.IsKnownFile", "GetPhysicalScreenSize",
        "hooksecurefunc", "EventRegistry.RegisterCallback", "AddonCompartmentFrame", "Settings.RegisterCanvasLayoutCategory" } },
    { "Talents", { "C_SpecializationInfo.GetActiveSpecGroup", "C_SpecializationInfo.GetSpecialization",
        "C_SpecializationInfo.GetSpecializationInfo", "GetNumSpecGroups", "C_ClassTalents.GetActiveConfigID",
        "C_Traits" } },
    { "Edit Mode", { "EditModeManagerFrame", "EditModeManagerFrame.IsEditModeActive", "C_EditMode.GetLayouts" } },
    { "Units", { "UnitHealth", "UnitHealthMax", "UnitHealthPercent", "UnitHealthMissing", "UnitPower",
        "UnitPowerMax", "UnitPowerPercent", "UnitGetTotalAbsorbs", "UnitGetIncomingHeals",
        "UnitGetTotalHealAbsorbs", "CreateUnitHealPredictionCalculator", "UnitCastingInfo", "UnitChannelInfo",
        "UnitCastingDuration", "UnitChannelDuration", "UnitPhaseReason", "UnitDetailedThreatSituation",
        "RegisterUnitWatch", "C_IncomingSummon.IncomingSummonStatus", "GetReadyCheckStatus",
        "AbbreviateNumbers", "AbbreviateLargeNumbers", "CurveConstants.ScaleTo100", "C_CurveUtil" } },
    { "Class resources", { "Enum.PowerType.ComboPoints", "Enum.PowerType.HolyPower", "GetTotemInfo",
        "DestroyTotem", "UnitHasVehicleUI", "SHAMAN_TOTEM_PRIORITIES", "PowerBarColor.COMBO_POINTS",
        "PowerBarColor.HOLY_POWER" } },
    { "Auras", { "C_UnitAuras.GetAuraDataByIndex", "C_UnitAuras.GetAuraDataByAuraInstanceID",
        "C_UnitAuras.GetUnitAuraInstanceIDs", "C_UnitAuras.GetAuraDuration", "C_UnitAuras.AddPrivateAuraAnchor",
        "AuraUtil.ForEachAura", "C_Secrets.ShouldUnitAuraIndexBeSecret", "C_Secrets.ShouldAurasBeSecret",
        "C_AuraContainerUtil", "AuraContainerSortMethod", "AuraContainerSortDirection",
        "AuraContainerItemEnchantmentSlot", "Enum.CustomAuraButtonDispelTypeTextureStyle" } },
    { "Raid tools", { "C_PartyInfo.DoCountdown", "DoReadyCheck", "InitiateRolePoll", "PlaceRaidMarker",
        "ClearRaidMarker", "SetRaidTarget", "C_PartyInfo.LeaveParty", "C_PartyInfo.ConvertToRaid",
        "C_PartyInfo.ConvertToParty", "SetEveryoneIsAssistant",
        "IsEveryoneAssistant", "UnitIsGroupLeader", "UnitIsGroupAssistant" } },
    { "Tooltips", { "TooltipDataProcessor.AddTooltipPostCall", "Enum.TooltipDataType", "SharedTooltip_SetBackdropStyle",
        "GameTooltip_SetDefaultAnchor", "GameTooltip_ShowStatusBar", "GameTooltip_ShowProgressBar", "GameTooltipStatusBar",
        "GameTooltipText", "GameTooltipHeaderText", "GameTooltipTextSmall", "NotifyInspect", "CanInspect",
        "ClearInspectPlayer", "GetInventoryItemLink", "C_Item.GetDetailedItemLevelInfo", "GetGuildInfo",
        "GetAverageItemLevel", "C_Item.GetItemQualityByID", "C_Item.GetItemInfoInstant", "UnitIsTapDenied" } },
    { "Action bars", { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight",
        "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7", "StanceBar", "PetActionBar", "PossessActionBar",
        "OverrideActionBar", "MainMenuBarVehicleLeaveButton", "ExtraActionButton1", "ZoneAbilityFrame",
        "MultiCastActionBarFrame", "GetActionBarToggles", "GetActionBarPage", "GetBonusBarOffset",
        "C_ActionBar.GetActionBarPage", "C_ActionBar.IsUsableAction", "GetVehicleBarIndex", "GetOverrideBarIndex",
        "GetTempShapeshiftBarIndex", "GetBonusBarIndex", "HasBonusActionBar", "GetNumShapeshiftForms",
        "ActionButtonDown", "GetActionButtonForID", "QuickKeybindFrame", "MicroMenu", "MicroMenuContainer",
        "BagsBar", "MainStatusTrackingBarContainer", "StatusTrackingBarManager", "C_Reputation.GetWatchedFactionData",
        "UnitXP", "GetXPExhaustion", "UnitHonor", "IsXPUserDisabled" } },
    { "Click casting", { "C_ClickBindings.GetProfileInfo", "C_ClickBindings.ResetCurrentProfile",
        "C_ClickBindings.GetStringFromModifiers", "C_ClickBindings.GetBindingType",
        "C_ClickBindings.GetEffectiveInteractionButton", "Enum.ClickBindingType", "Enum.ClickBindingInteraction",
        "SecureHandlerWrapScript", "SecureHandlerExecute", "SecureHandlerSetFrameRef", "SetOverrideBindingClick",
        "ClearOverrideBindings", "SecureButton_GetModifiedAttribute", "GetMouseFoci",
        "UnitFrame_Initialize", "CompactUnitFrame_SetUnit", "CompactUnitFrame_SetUpFrame",
        "C_SpellBook.GetNumSpellBookSkillLines", "GetCursorInfo" } },
    -- Forever 1.60 names (Blizzard_Minimap); M9 AuroMaps.
    { "Minimap", { "Minimap", "MinimapCluster", "MinimapCluster.ZoneTextButton", "MinimapCluster.Tracking",
        "MinimapCluster.Tracking.Button", "MinimapCluster.IndicatorFrame.MailFrame", "MinimapCluster.DielFrame",
        "MinimapCluster.MinimapContainer", "MinimapCluster.MinimapContainer.PlayerCoords", "MinimapCluster.UpdateMinimapConfig",
        "Minimap.ZoomIn", "Minimap.ZoomOut", "Minimap.ZoomHitArea", "MinimapBackdrop", "MinimapCompassTexture",
        "MinimapCompassTextureUnderlay", "GameTimeFrame", "TimeManagerClockButton", "AddonCompartmentFrame",
        "ExpansionLandingPageMinimapButton", "HybridMinimap", "GetMinimapShape", "GetMinimapZoneText", "C_PvP.GetZonePVPInfo",
        "GetInstanceInfo", "GetDifficultyInfo", "C_Map.GetBestMapForUnit", "C_Map.GetPlayerMapPosition",
        "MenuUtil.CreateContextMenu", "ToggleCalendar", "ToggleWorldMap", "Minimap_ZoomIn" } },
    { "Quests", { "C_SuperTrack.GetSuperTrackedQuestID", "C_QuestLog.GetNumQuestWatches",
        "C_QuestLog.GetQuestIDForQuestWatchIndex", "C_QuestLog.GetQuestsOnMap", "C_QuestLog.GetNextWaypointForMap",
        "C_QuestLog.GetNextWaypoint", "C_QuestLog.GetNextWaypointText", "C_QuestLog.GetTitleForQuestID",
        "GetQuestUiMapID" } },
    { "Bags and items", { "C_Container.GetContainerNumSlots", "C_Container.GetContainerItemInfo",
        "C_Container.SortBags", "C_Item", "C_Bank", "ToggleAllBags" } },
    { "Other", { "C_Spell.GetSpellInfo", "C_NamePlate", "C_DamageMeter", "C_ClassColor",
        "C_TooltipInfo" } },
}

Probe.templates = {
    { "Button", "SecureActionButtonTemplate" },
    { "Button", "SecureUnitButtonTemplate" },
    { "Frame", "SecureHandlerStateTemplate" },
    { "Frame", "SecureHandlerBaseTemplate" },
    { "Button", "SecureHandlerClickTemplate" },
    { "Frame", "SecureGroupHeaderTemplate" },
    { "Frame", "SecureGroupPetHeaderTemplate" },
    { "AuraContainer", "CustomAuraContainerTemplate" },
}

local UNIT_VALUES = { "UnitHealth", "UnitHealthMax", "UnitPower", "UnitPowerMax", "UnitPowerType",
    "UnitGetTotalAbsorbs", "UnitGetIncomingHeals", "UnitLevel", "UnitName", "UnitGUID", "UnitCastingInfo",
    "UnitChannelInfo", "UnitThreatSituation", "UnitIsDeadOrGhost", "UnitIsConnected" }

local function lookup(path)
    local value = _G
    for part in path:gmatch("[^%.]+") do
        if type(value) ~= "table" then return nil end
        value = value[part]
    end
    return value
end

local templateResults = {}
local function templateWorks(kind, template)
    if templateResults[template] == nil then
        local ok, frame = pcall(CreateFrame, kind, nil, UIParent, template)
        if ok and frame then frame:Hide() end
        templateResults[template] = ok and true or false
    end
    return templateResults[template]
end

-- Whether a secure snippet runs: Forever's beta could not compile them
-- (no loadstring_untainted), which would stop group headers' setup code,
-- state handlers and click-casting. Out of combat only.
local snippetResult
local function snippetsRun()
    if snippetResult ~= nil then return snippetResult end
    snippetResult = false
    if type(SecureHandlerExecute) ~= "function" then return false end
    local ok, frame = pcall(CreateFrame, "Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    if not ok or not frame then return false end
    frame:Hide()
    if pcall(SecureHandlerExecute, frame, [[ self:SetAttribute("auro-probe", 1) ]]) then
        snippetResult = frame:GetAttribute("auro-probe") == 1
    end
    return snippetResult
end

-- For modules choosing a secure snippet path (AuroFrames' boss alignment).
function engine:SecureSnippetsRun()
    if InCombatLockdown() then return snippetResult == true end
    return snippetsRun()
end

-- "restricted", "missing", "nil" or the plain value, without inspecting a
-- restricted value.
local function sample(fn, unit)
    if type(fn) ~= "function" then return "missing" end
    local ok, value = pcall(fn, unit)
    if not ok then return "error" end
    if engine.IsSecret(value) then return "restricted" end
    if value == nil then return "nil" end
    return tostring(value)
end

-- Which widget calls take a restricted value: unit frames depend on these.
-- Tried with the first restricted value found; nil when there is none.
local function widgetTests(value)
    local bar, text = CreateFrame("StatusBar", nil, UIParent), UIParent:CreateFontString(nil, "OVERLAY")
    bar:Hide()
    text:SetFont(engine.Media:GetFont(), 12, "")
    local results = {
        { "StatusBar:SetMinMaxValues", pcall(bar.SetMinMaxValues, bar, 0, value) },
        { "StatusBar:SetValue", pcall(bar.SetValue, bar, value) },
        { "FontString:SetText", pcall(text.SetText, text, value) },
        { "FontString:SetFormattedText %d", pcall(text.SetFormattedText, text, "%d", value) },
        { "tostring", pcall(tostring, value) },
        { "compare with 0", pcall(function() return value > 0 end) },
    }
    text:Hide()
    return results
end

local function firstSecret()
    for _, unit in ipairs({ "target", "player" }) do
        for _, name in ipairs({ "UnitHealth", "UnitPower", "UnitHealthMax" }) do
            local fn = _G[name]
            if type(fn) == "function" then
                local ok, value = pcall(fn, unit)
                if ok and engine.IsSecret(value) then return value, unit .. " " .. name end
            end
        end
    end
end

function Probe:Build()
    local lines = {}
    local function add(text) lines[#lines + 1] = text end
    local version, build, _, interface = GetBuildInfo()
    add("AuroUI probe, AuroEngine " .. engine.version .. " (API " .. engine.apiVersion .. ")")
    add("Client " .. tostring(version) .. " build " .. tostring(build) .. ", interface " .. tostring(interface))
    local combat = InCombatLockdown() and true or false
    add("In combat: " .. tostring(combat))
    add("")

    add("== Scale and fonts ==")
    if type(GetPhysicalScreenSize) == "function" then
        local width, height = GetPhysicalScreenSize()
        add("Physical screen: " .. tostring(width) .. " x " .. tostring(height))
    end
    add("UIParent scale: " .. tostring(UIParent:GetScale()) .. ", one pixel: " .. tostring(engine.Pixel:Scale()))
    add("Font: " .. tostring(engine.Media:GetFontName()) .. ", objects on the fallback font: "
        .. engine.Media:CountFallbacks())
    add("")

    for _, area in ipairs(self.apis) do
        add("== " .. area[1] .. " ==")
        for _, path in ipairs(area[2]) do add((lookup(path) ~= nil and "[yes] " or "[ no] ") .. path) end
        add("")
    end

    add("== Secure and client templates ==")
    if combat then
        add("Skipped in combat; run /auro probe again out of combat.")
    else
        for _, entry in ipairs(self.templates) do
            add((templateWorks(entry[1], entry[2]) and "[yes] " or "[ no] ") .. entry[2])
        end
        add((snippetsRun() and "[yes] " or "[ no] ") .. "Secure snippets run (SecureHandlerExecute)")
    end
    add("")

    add("== Restricted unit values ==")
    for _, unit in ipairs({ "player", "target" }) do
        local ok, exists = pcall(UnitExists, unit)
        if ok and exists == true then
            local parts = {}
            for _, name in ipairs(UNIT_VALUES) do parts[#parts + 1] = name .. " " .. sample(_G[name], unit) end
            add(unit .. ": " .. table.concat(parts, ", "))
        else
            add(unit .. ": none")
        end
    end
    local ok, same = pcall(UnitIsUnit, "target", "player")
    add("UnitIsUnit(target, player): " .. (not ok and "error" or engine.IsSecret(same) and "restricted"
        or tostring(same)))
    local secrets = C_Secrets and C_Secrets.ShouldAurasBeSecret
    add("Auras restricted now (C_Secrets.ShouldAurasBeSecret): " .. sample(secrets))
    local getAura = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    add("First player aura (C_UnitAuras.GetAuraDataByIndex): " .. sample(type(getAura) == "function"
        and function() local aura = getAura("player", 1, "HELPFUL"); return aura and aura.name end))
    local secret, source = firstSecret()
    if secret == nil then
        add("Widgets and restricted values: no restricted value to test now.")
    elseif combat then
        add("Widgets and restricted values: skipped in combat.")
    else
        local parts = {}
        for _, row in ipairs(widgetTests(secret)) do parts[#parts + 1] = row[1] .. " " .. (row[2] and "yes" or "no") end
        add("Widgets take a restricted value (" .. source .. "): " .. table.concat(parts, ", "))
    end
    add(combat and "Sampled in combat." or "Sampled out of combat; repeat in combat with an enemy target.")
    add("")

    if self.HotLines then
        for _, line in ipairs(self:HotLines()) do add(line) end
    end

    add("== Dual spec ==")
    local api = engine.Spec.API
    add("Talent groups: " .. sample(api.numGroups()) .. ", active: " .. sample(api.activeGroup())
        .. ", specialization: " .. sample(api.specialization()))
    local key, label = engine.Spec:Active()
    add("AuroUI uses: " .. tostring(key) .. (label and (" (" .. label .. ")") or ""))
    add("")

    add("== Edit Mode ==")
    add("Open now: " .. tostring(engine.EditMode:IsActive()))
    add("")

    -- How Blizzard's buttons get their page (M7: AuroBars adopts them).
    add("== Action buttons ==")
    local function attribute(frame, name)
        if type(frame) ~= "table" or type(frame.GetAttribute) ~= "function" then return "-" end
        local ok, value = pcall(frame.GetAttribute, frame, name)
        if not ok then return "error" end
        if engine.IsSecret(value) then return "restricted" end
        return tostring(value)
    end
    local function nameOf(frame)
        if type(frame) ~= "table" then return "none" end
        return (frame.GetName and frame:GetName()) or "unnamed"
    end
    for _, prefix in ipairs({ "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
        "MultiBarRightButton", "MultiBarLeftButton", "MultiBar5Button", "PetActionButton", "StanceButton" }) do
        local button = _G[prefix .. "1"]
        if type(button) == "table" and button.GetParent then
            local parent = button:GetParent()
            local grand = parent and parent.GetParent and parent:GetParent()
            add(prefix .. "1: parent " .. nameOf(parent) .. ", then " .. nameOf(grand)
                .. ", size " .. sample(function() return math.floor((button:GetWidth() or 0) + 0.5) end)
                .. ", useparent-actionpage " .. attribute(button, "useparent-actionpage")
                .. ", actionpage " .. attribute(button, "actionpage") .. " / " .. attribute(parent, "actionpage")
                .. " / " .. attribute(grand, "actionpage")
                .. ", action " .. tostring(rawget(button, "action")) .. ", bar " .. nameOf(rawget(button, "bar")))
        else
            add(prefix .. "1: missing")
        end
    end
    -- What a button skin can reach on ActionButton1, and how cooldowns read.
    local first = _G.ActionButton1
    if type(first) == "table" then
        local parts = {}
        for _, key in ipairs({ "icon", "IconMask", "SlotArt", "SlotBackground", "Border", "Flash", "NewActionTexture",
            "SpellHighlightTexture", "HotKey", "Count", "Name", "cooldown", "chargeCooldown", "bar" }) do
            parts[#parts + 1] = key .. (type(rawget(first, key)) == "table" and "" or " missing")
        end
        add("ActionButton1 regions: " .. table.concat(parts, ", "))
        local methods = {}
        for _, key in ipairs({ "Update", "UpdateUsable", "UpdateHotkeys", "HasAction", "GetShowGrid" }) do
            methods[#methods + 1] = key .. (type(first[key]) == "function" and "" or " missing")
        end
        add("ActionButton1 methods: " .. table.concat(methods, ", ") .. ", showgrid " .. attribute(first, "showgrid"))
        local action = rawget(first, "action")
        local getCooldown = C_ActionBar and C_ActionBar.GetActionCooldown
        if type(action) == "number" and type(getCooldown) == "function" then
            add("C_ActionBar.GetActionCooldown(" .. action .. "): " .. sample(function()
                local info = getCooldown(action)
                if type(info) ~= "table" then return info end
                return "table startTime " .. tostring(engine.IsSecret(info.startTime) and "restricted" or info.startTime)
                    .. ", duration " .. tostring(engine.IsSecret(info.duration) and "restricted" or info.duration)
                    .. ", isOnGCD " .. tostring(info.isOnGCD)
            end))
        end
        local cooldown = rawget(first, "cooldown")
        add("Countdown font string: " .. tostring(type(cooldown) == "table"
            and type(cooldown.GetCountdownFontString) == "function"))
    end
    for _, name in ipairs({ "ActionButton_UpdateRangeIndicator", "ActionButton_UpdateCooldown",
        "ActionButton_UpdateCooldownNumberHidden" }) do
        add(name .. ": " .. type(_G[name]))
    end
    local getPage = C_ActionBar and C_ActionBar.GetActionBarPage or GetActionBarPage
    add("Page: " .. sample(getPage) .. ", bonus offset: " .. sample(GetBonusBarOffset)
        .. ", forms: " .. sample(GetNumShapeshiftForms))
    if type(GetActionBarToggles) == "function" then
        local toggles = { pcall(GetActionBarToggles) }
        local parts = {}
        for i = 2, #toggles do parts[#parts + 1] = tostring(toggles[i]) end
        add("Blizzard's bar toggles: " .. table.concat(parts, ", "))
    end
    local getCVar = C_CVar and C_CVar.GetCVar or GetCVar
    if type(getCVar) == "function" then
        add("Press and hold casting (ActionButtonUseKeyHeldSpell): " .. sample(function()
            return getCVar("ActionButtonUseKeyHeldSpell") end))
    end
    add("")

    -- M8: who owns the shared click casting interfaces, and what Blizzard's holds.
    add("== Click casting ==")
    local bindings = _G.C_ClickBindings
    if type(bindings) == "table" and type(bindings.GetProfileInfo) == "function" then
        add("Blizzard Click Casting bindings: " .. sample(function()
            local info = bindings.GetProfileInfo()
            return type(info) == "table" and #info or info
        end))
    else
        add("Blizzard Click Casting: not on this client")
    end
    local click = _G.AuroClick
    local registry = _G.ClickCastFrames
    if type(registry) == "table" then
        local count = 0
        for _, enabled in pairs(registry) do if enabled then count = count + 1 end end
        local owner = getmetatable(registry) == nil and "nobody (no metatable)"
            or ((type(click) == "table" and click.ownsClickCastFrames) and "AuroClick" or "another addon")
        add("ClickCastFrames: " .. count .. " frame(s), watched by " .. owner)
    else
        add("ClickCastFrames: " .. type(registry))
    end
    local header = _G.ClickCastHeader
    add("ClickCastHeader: " .. (header == nil and "none" or ((type(click) == "table" and click.Header
        and click.Header:Owned()) and "AuroClick's" or "another addon's")))
    if type(click) == "table" and type(click.CountBySource) == "function" then
        local parts = {}
        for source, count in pairs(click:CountBySource()) do parts[#parts + 1] = source .. " " .. count end
        table.sort(parts)
        add("AuroClick frames: " .. (#parts > 0 and table.concat(parts, ", ") or "none")
            .. "; paused for Blizzard: " .. tostring(click.nativeConflict == true))
    end
    add("")

    add("== Blizzard frames AuroUI can hide ==")
    for _, row in ipairs(engine.Cleaner:Describe()) do
        local frames = {}
        for _, frame in ipairs(row.frames) do
            frames[#frames + 1] = (frame.exists and "" or "no ") .. frame.name
                .. (frame.where and frame.where ~= "native" and (" (" .. frame.where .. ")") or "")
        end
        add(row.group .. " [" .. row.strategy .. "]: " .. table.concat(frames, ", "))
    end
    add("")

    add("== Modules ==")
    for _, module in ipairs(engine:GetModules()) do
        add(module.name .. ": " .. module.status .. (module.active and ", on" or ""))
    end
    for _, capability in ipairs(engine:GetCapabilities()) do
        local owner = engine:GetProvider(capability)
        add("capability " .. capability .. ": " .. (owner and owner.name or "nobody"))
    end
    add("Click frames registered: " .. engine.ClickFrames:Count())
    add("")

    local Diagnostics = engine.Diagnostics
    add("== Module checks ==")
    for _, line in ipairs((Diagnostics:CheckModules())) do add(line) end
    add("")

    add("== Client APIs AuroUI uses that are missing ==")
    local missing = Diagnostics:MissingAPIs()
    if #missing == 0 then add("None.") end
    for _, item in ipairs(missing) do add(item.addon .. ": " .. item.api) end
    add("")

    add("== Events not on this client ==")
    local events = Diagnostics:MissingEvents()
    if #events == 0 then add("None.") end
    for _, line in ipairs(events) do add(line) end
    return lines
end

function Probe:Run()
    local lines = self:Build()
    local text = table.concat(lines, "\n")
    -- The last probe is kept with the diagnostics log (not the settings), so
    -- it can be read from the saved variables after /reload too.
    if engine.Log.persistent and type(AuroEngineLog) == "table" then
        AuroEngineLog.probe = { at = time(), text = text:sub(1, 65536) }
    end
    engine.UI.ShowShare("export", { title = "AuroUI probe", note = "Ctrl+C copies it.", text = text })
    return lines
end
