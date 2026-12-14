-- AuroMaps addon compartment: Blizzard's AddOns menu button is faded and a
-- flat button in the map's top-right corner opens the same menu; or it is
-- hidden; or it makes way for AuroPanel's addon menu. Blizzard keeps the
-- button, its entries and its menu.
local _, maps = ...
local engine = AuroEngine
local Layout = engine.Layout
local Media = engine.Media

local function compartment()
    local frame = rawget(_G, "AddonCompartmentFrame")
    if type(frame) == "table" and type(frame.GetParent) == "function" then return frame end
end

function maps.CompartmentCount()
    local frame = compartment()
    local list = frame and rawget(frame, "registeredAddons")
    return type(list) == "table" and #list or 0
end

-- Opens Blizzard's addon menu at owner, rebuilt from its own generator; else
-- Blizzard's own button is clicked (its menu opens where the button sits).
function maps.CompartmentOpener()
    local frame = compartment()
    if not frame then return end
    local generator = frame.menuGenerator
    if type(generator) == "function" and type(MenuUtil) == "table"
        and type(MenuUtil.CreateContextMenu) == "function" then
        return function(owner)
            MenuUtil.CreateContextMenu(owner or maps.Map(), function(_, root) generator(frame, root) end)
        end
    end
    local button = maps.Clickable(frame)
    if button then return function() button:Click("LeftButton") end end
end

-- native (AuroMaps off), show, hide or panel. Panel counts only while
-- AuroPanel shows its addon menu; until then the button stays on the map.
function maps:CompartmentPlacement(db)
    if not self.active or not compartment() then return "native" end
    local mode = db.addonButton
    if mode == "hide" then return "hide" end
    if mode == "panel" and Layout:GetShared("panelAddons") == true then return "panel" end
    if not maps.CompartmentOpener() then return "native" end
    return "show"
end

-- The drawer toggle sits beside the compartment button.
function maps:PlaceToggle()
    local toggle = self.toggle
    if not toggle then return end
    local beside = self.compartmentButton and self.compartmentButton:IsShown()
    toggle:ClearAllPoints()
    toggle:SetPoint("TOPRIGHT", maps.Map(), "TOPRIGHT",
        -(maps.ICON_INSET + (beside and (maps.ICON_SIZE + maps.ICON_GAP) or 0)), -maps.ICON_INSET)
end

function maps:UpdateCompartmentCount()
    local button = self.compartmentButton
    if not button then return end
    local count = maps.CompartmentCount()
    button.count:SetText(count > 0 and tostring(count) or "")
end

local function setup()
    local button = maps.IconButton(nil, nil, "Addons", function()
        local count = maps.CompartmentCount()
        return (count == 1 and "1 addon has a menu entry." or (count .. " addons have a menu entry."))
            .. "\nClick: open the addon menu"
    end)
    button.count = button:CreateFontString(nil, "OVERLAY")
    Media:SetNumberFont(button.count, Media.type.small, "OUTLINE")
    engine.Skin:Text(button.count, "text")
    button.count:SetPoint("CENTER")
    button:SetPoint("TOPRIGHT", maps.Map(), "TOPRIGHT", -maps.ICON_INSET, -maps.ICON_INSET)
    button:SetScript("OnClick", function(self)
        local open = maps.CompartmentOpener()
        if not open then
            maps.handle:Log("warn", "compartment", "Nothing to open: the client has no addon menu.")
            return
        end
        local ok, failure = pcall(open, self)
        if not ok then maps.handle:Log("warn", "compartment", engine.SafeString(failure, "restricted error")) end
    end)
    maps.compartmentButton = button
    -- Entries can arrive late.
    maps.Hook(compartment(), "UpdateDisplay", "compartmentCount", function() maps:UpdateCompartmentCount() end)
end

function maps:ApplyCompartment(db)
    -- Tells AuroPanel the menu is wanted there.
    self.handle:Publish("minimapAddons", (self.active and db.addonButton == "panel") and "panel" or nil)
    local placement = self:CompartmentPlacement(db)
    self.compartmentPlacement = placement
    if placement == "native" then
        self.handle:RestoreBlizzard("compartment")
    else
        self.handle:HideBlizzard("compartment")
    end
    if placement == "show" and not self.compartmentButton and maps.Map() then setup() end
    if self.compartmentButton then
        self.compartmentButton:SetShown(placement == "show")
        self:UpdateCompartmentCount()
    end
    self:PlaceToggle()
end
