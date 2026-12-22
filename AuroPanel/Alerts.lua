-- AuroPanel's menu alerts (PNL-03): Blizzard's popups that point at a micro
-- button ("You have unspent Talent points."). They belong to UIParent, not to
-- the button, so with the micro menu in the panel they would float over
-- nothing. While their button is out of sight the popup is made invisible and
-- the Menu readout and its row carry the reminder instead.
--
-- Nothing here writes to Blizzard's tables or calls its alert functions: the
-- micro buttons read those before opening their windows, and an addon's mark
-- on them would break the action bars in combat. The popup stays open as far
-- as Blizzard knows, and ends when Blizzard closes it.
local _, panel = ...
local engine = AuroEngine
local SafeString = engine.SafeString

local alerts = {}                                    -- { button, text }, as Blizzard shows them
local muted = setmetatable({}, { __mode = "k" })     -- popup -> true while made invisible
local watched = setmetatable({}, { __mode = "k" })   -- popups and buttons hooked

local function setMuted(tip, on)
    if (muted[tip] or false) == on then return end
    muted[tip] = on or nil
    tip:SetAlpha(on and 0 or 1)
    tip:EnableMouse(not on)
    if tip.CloseButton then tip.CloseButton:EnableMouse(not on) end
    if tip.OkayButton then tip.OkayButton:EnableMouse(not on) end
end

-- Popups are reused for other things: a closed one gets its looks back.
local function watchTip(tip)
    if watched[tip] then return end
    watched[tip] = true
    tip:HookScript("OnHide", function(self)
        setMuted(self, false)
        panel:ScanAlerts()
    end)
end

local function watchButton(button)
    if watched[button] then return end
    watched[button] = true
    local function scan() panel:ScanAlerts() end
    button:HookScript("OnShow", scan)
    button:HookScript("OnHide", scan)
end

-- The panel's Menu stands in for the micro menu.
local function hosting()
    local menu = panel.ReadoutById("menu")
    return panel:MenusInPanel() and menu ~= nil and panel:Shown(menu)
end

function panel:ScanAlerts()
    local found = {}
    local pool = type(HelpTip) == "table" and HelpTip.framePool
    if pool then
        local hosts = hosting()
        for tip in pool:EnumerateActive() do
            local button = tip.relativeRegion
            if tip.info and self.IsMicroButton(button) then
                watchTip(tip)
                watchButton(button)
                local mute = hosts and not button:IsVisible()
                setMuted(tip, mute)
                local text = SafeString(tip.info.text)
                if mute and text then found[#found + 1] = { button = button, text = text } end
            end
        end
    end
    local changed = #found ~= #alerts
    for i, alert in ipairs(found) do
        changed = changed or alert.button ~= alerts[i].button or alert.text ~= alerts[i].text
    end
    if not changed then return end
    alerts = found
    self:RefreshMicroMenu()
end

-- The hidden popups' texts, and the text for one button.
function panel.Alerts() return alerts end
function panel.AlertFor(button)
    for _, alert in ipairs(alerts) do
        if alert.button == button then return alert.text end
    end
end

local hooked
function panel:HookAlerts()
    if hooked or type(HelpTip) ~= "table" or type(HelpTip.Show) ~= "function" then return end
    hooked = true
    hooksecurefunc(HelpTip, "Show", function() panel:ScanAlerts() end)
end
