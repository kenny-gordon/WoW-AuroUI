-- Pixel-exact geometry. One rule: controls take sizes in their parent's UI
-- units; borders and hairlines use Pixel:Px, which converts physical screen
-- pixels into a region's own coordinates (its effective scale included).
-- When the UI scale or the display changes, the engine fires ScaleChanged once;
-- the skin re-snaps borders and engine windows refit the screen.
local _, engine = ...

local Pixel = {}
engine.Pixel = Pixel

local function number(value, fallback)
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then return fallback end
    return value
end

-- One physical pixel, in UIParent coordinates.
function Pixel:Scale()
    local height
    if type(GetPhysicalScreenSize) == "function" then
        local _, physical = GetPhysicalScreenSize()
        height = number(physical)
    end
    local scale = UIParent and UIParent.GetEffectiveScale and number(UIParent:GetEffectiveScale()) or 1
    if not height or height <= 0 or scale <= 0 then return 1 end
    return 768 / height / scale
end

-- n physical pixels (default 1) in region's coordinates (UIParent's when nil).
-- Whole numbers stay whole pixels, never less than one.
function Pixel:Px(n, region)
    n = n or 1
    local size = n * self:Scale()
    if region and region.GetEffectiveScale and UIParent and UIParent.GetEffectiveScale then
        local own, root = number(region:GetEffectiveScale()), number(UIParent:GetEffectiveScale())
        if own and root and own > 0 then size = size * root / own end
    end
    return size
end

-- Puts a value (an offset or measured size) on the physical pixel grid.
function Pixel:Snap(value, region)
    local step = self:Px(1, region)
    return math.floor(value / step + 0.5) * step
end

-- Engine windows (settings, diagnostics) shrink to fit a small screen and grow
-- back when there is room, keeping their anchor. Never larger than 1.
local windows = setmetatable({}, { __mode = "k" })

function Pixel:FitWindow(frame)
    if not (UIParent and UIParent.GetWidth) then return end
    local width, height = number(frame:GetWidth(), 0), number(frame:GetHeight(), 0)
    if width <= 0 or height <= 0 then return end
    local room = math.min(1, (number(UIParent:GetWidth(), width) - 32) / width,
        (number(UIParent:GetHeight(), height) - 32) / height)
    local scale = math.max(0.5, room)
    if math.abs((number(frame:GetScale(), 1)) - scale) > 0.0001 then frame:SetScale(scale) end
end

function Pixel:RegisterWindow(frame)
    if windows[frame] then return end
    windows[frame] = true
    frame:HookScript("OnShow", function(self) Pixel:FitWindow(self) end)
    self:FitWindow(frame)
end

local pending
local function changed()
    pending = nil
    for frame in pairs(windows) do Pixel:FitWindow(frame) end
    engine:Fire("ScaleChanged", Pixel:Scale())
end

local frame = CreateFrame("Frame")
for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do pcall(frame.RegisterEvent, frame, event) end
frame:SetScript("OnEvent", function()
    -- Both events can arrive together; repaint once, on the next frame.
    if pending then return end
    pending = true
    if C_Timer and C_Timer.After then C_Timer.After(0, changed) else changed() end
end)
