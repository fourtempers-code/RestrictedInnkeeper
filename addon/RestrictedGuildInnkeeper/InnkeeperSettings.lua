local addonName, RC = ...
local Eligibility = RC.Eligibility

RC.EmblemTexture = "Interface\\AddOns\\" .. addonName .. "\\Media\\GuildEmblem"
RC.UIBuilders = RC.UIBuilders or {}

local minimapTexture = "Interface\\AddOns\\" .. addonName .. "\\Media\\MinimapEmblem"
local defaultAngle = 210
local preferences
local launcher
local originalAngle, dragMoved

local function inRange(value, low, high)
    return type(value) == "number" and value >= low and value <= high
end

function RC.UISettings()
    if not Eligibility.Allows() then return nil end
    if preferences then return preferences end
    local root = RestrictedCraftingDB
    local data = type(root) == "table" and root.innkeeperUI
    preferences = type(data) == "table" and data or {}
    if type(root) == "table" then root.innkeeperUI = preferences end
    if type(preferences.showMinimap) ~= "boolean" then preferences.showMinimap = true end
    if not inRange(preferences.minimapAngle, 0, 360) or preferences.minimapAngle == 360 then
        preferences.minimapAngle = defaultAngle
    end
    if not inRange(preferences.windowX, 0, 1) or not inRange(preferences.windowY, 0, 1) then
        preferences.windowX, preferences.windowY = nil, nil
    end
    return preferences
end

local function positionLauncher()
    if not launcher then return end
    local angle = math.rad(RC.UISettings().minimapAngle)
    local minimap = launcher:GetParent()
    launcher:ClearAllPoints()
    launcher:SetPoint("CENTER", minimap, "CENTER",
        (minimap:GetWidth() / 2 + 3) * math.cos(angle), (minimap:GetHeight() / 2 + 3) * math.sin(angle))
end

local function trackDrag(button)
    if not originalAngle or not Eligibility.Allows() then return end
    local minimap = button:GetParent()
    local centerX, centerY = minimap:GetCenter()
    if not centerX or not centerY then return end
    local x, y = GetCursorPosition()
    local scale = minimap:GetEffectiveScale()
    if not scale or scale <= 0 then return end
    local dx, dy = x / scale - centerX, y / scale - centerY
    if dx * dx + dy * dy < 16 then return end
    local angle = math.deg(math.atan2(dy, dx)) % 360
    local movement = math.abs((angle - originalAngle + 180) % 360 - 180)
    if dragMoved or movement > 2 then
        dragMoved = true
        RC.UISettings().minimapAngle = angle
        positionLauncher()
    end
end

local function stopDrag(button)
    button:SetScript("OnUpdate", nil)
    originalAngle = nil
end

function RC.HideLauncher()
    if not launcher then return end
    stopDrag(launcher)
    dragMoved = nil
    RC.UI.ClearTooltip(launcher)
    launcher:Hide()
end

function RC.RefreshLauncher()
    if not Eligibility.Allows() then
        RC.HideLauncher()
        return
    end
    if not launcher and Minimap then
        launcher = CreateFrame("Button", "RestrictedInnkeeperMinimapButton", Minimap)
        launcher:SetSize(34, 34)
        launcher:SetFrameLevel(Minimap:GetFrameLevel() + 8)
        launcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        launcher:RegisterForDrag("LeftButton")
        -- The circular rim, fill and optically centered crest share one transparent texture.
        local face = launcher:CreateTexture(nil, "ARTWORK")
        face:SetAllPoints(launcher)
        face:SetTexture(minimapTexture)
        face:SetTexCoord(0, 1, 0, 1)
        launcher:SetHighlightTexture(minimapTexture)
        local highlight = launcher:GetHighlightTexture()
        if highlight then
            highlight:SetAllPoints(launcher)
            highlight:SetTexCoord(0, 1, 0, 1)
            highlight:SetBlendMode("ADD")
            highlight:SetAlpha(0.2)
        end
        launcher:SetScript("OnMouseDown", function() dragMoved = false end)
        launcher:SetScript("OnClick", function(button, mouse)
            if not button:IsVisible() or not RC.CheckEligibility(Eligibility.Generation()) then return end
            if mouse == "RightButton" then
                RC.UI.Open("settings")
            elseif not dragMoved then
                RC.UI.Toggle()
            end
        end)
        launcher:SetScript("OnDragStart", function(button)
            if not button:IsVisible() or not RC.CheckEligibility(Eligibility.Generation()) then return end
            originalAngle = RC.UISettings().minimapAngle
            button:SetScript("OnUpdate", trackDrag)
        end)
        launcher:SetScript("OnDragStop", function(button)
            if originalAngle then trackDrag(button) end
            stopDrag(button)
            if RC.UI.IsPage("settings") then RC.UI.Refresh("minimap") end
        end)
        launcher:SetScript("OnHide", stopDrag)
        launcher:SetScript("OnShow", function(button)
            if not Eligibility.Allows() then button:Hide() end
        end)
        RC.UI.Tooltip(launcher, "RestrictedInnkeeper",
            "Left-click to open or close. Right-click for Settings. Drag to move around the minimap.")
    end
    if launcher then
        positionLauncher()
        launcher:SetShown(RC.UISettings().showMinimap)
    end
end

function RC.UIBuilders.settings(parent, UI)
    if not Eligibility.Allows() then return end
    UI.Heading(parent, "Settings", "Manage the addon window, minimap launcher, and crafting preferences.")

    local box = UI.Panel(parent)
    box:SetPoint("TOPLEFT", 0, -60)
    box:SetWidth(620)
    box:SetHeight(162)

    local title = UI.Label(box, "Minimap & Window", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    local description = UI.Label(box, "", "GameFontHighlightSmall")
    description:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -9)
    description:SetWidth(588)

    local toggle
    local function update()
        local data = RC.UISettings()
        if not data then return end
        toggle:SetText(data.showMinimap and "Hide Minimap Button" or "Show Minimap Button")
        description:SetText(string.format("Minimap button %s • Position %d°\nDrag the emblem around the minimap to move it.",
            data.showMinimap and "shown" or "hidden", math.floor(data.minimapAngle + 0.5) % 360))
    end
    toggle = UI.Button(box, "", 185, 26, function()
        local data = RC.UISettings()
        data.showMinimap = not data.showMinimap
        RC.RefreshLauncher()
        update()
    end)
    toggle:SetPoint("TOPLEFT", 16, -91)
    local resetMinimap = UI.Button(box, "Reset Minimap Position", 185, 26, function()
        RC.UISettings().minimapAngle = defaultAngle
        RC.RefreshLauncher()
        update()
    end)
    resetMinimap:SetPoint("LEFT", toggle, "RIGHT", 8, 0)
    local resetWindow = UI.Button(box, "Center Main Window", 185, 26, UI.ResetPosition)
    resetWindow:SetPoint("LEFT", resetMinimap, "RIGHT", 8, 0)

    local crafting = UI.Panel(parent)
    crafting:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -12)
    crafting:SetWidth(620)
    crafting:SetHeight(107)
    local craftingTitle = UI.Label(crafting, "Crafting Preferences", "GameFontNormalLarge")
    craftingTitle:SetPoint("TOPLEFT", 16, -13)
    local note = UI.Label(crafting, "Recipe sharing is optional and applies to each character.", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", craftingTitle, "BOTTOMLEFT", 0, -6)
    local action = UI.Button(crafting, "Open Sharing Preferences", 200, 26, function() UI.Open("crafting") end)
    action:SetPoint("TOPLEFT", 16, -65)

    local version = UI.Label(parent, "RestrictedInnkeeper " .. RC.AddonVersion(), "GameFontNormal")
    version:SetPoint("TOPLEFT", crafting, "BOTTOMLEFT", 0, -18)
    local help = UI.Label(parent,
        "/restrictedinnkeeper opens this addon. /rcraft and /restrictedcraft open Crafting.\nWoW stores your layout on logout, exit, or a normal UI reload.", "GameFontHighlightSmall")
    help:SetPoint("TOPLEFT", version, "BOTTOMLEFT", 0, -6)
    help:SetWidth(610)
    return update, function()
        toggle:SetText("")
        description:SetText("")
    end
end
