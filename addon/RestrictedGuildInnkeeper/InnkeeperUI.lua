local _, RC = ...
local Eligibility = RC.Eligibility

local UI = {
    Colors = {
        dark = { 0.035, 0.050, 0.080, 0.98 },
        panel = { 0.055, 0.082, 0.132, 1 },
        panelRaised = { 0.080, 0.124, 0.192, 1 },
        border = { 0.240, 0.309, 0.401, 1 },
        gold = { 0.959, 0.806, 0.510, 1 },
        goldDim = { 0.503, 0.394, 0.230, 1 },
        text = { 0.940, 0.918, 0.852, 1 },
        muted = { 0.703, 0.767, 0.850, 1 },
        blue = { 0.102, 0.205, 0.341, 1 },
        blueLight = { 0.160, 0.291, 0.461, 1 },
    },
}
RC.UI = UI
RC.UIBuilders = RC.UIBuilders or {}

local colors = UI.Colors
local pages = {
    { id = "overview", label = "Overview" },
    { id = "roster", label = "Guild Roster" },
    { id = "verification", label = "Verification" },
    { id = "crafting", label = "Professions & Crafting" },
    { id = "settings", label = "Settings" },
}
local knownPages = {}
for _, page in ipairs(pages) do knownPages[page.id] = true end

local windowWidth, windowHeight = 832, 562
local pageWidth, pageHeight = 620, 468
local screenPadding = 12
local window, grip
local visiblePage = "overview"
local views, navigation = {}, {}
local screenWidth, screenHeight, windowScale
local positionX, positionY, drag

function UI.SetColor(region, color)
    if type(color) == "string" then color = colors[color] end
    local red, green, blue, alpha = color[1], color[2], color[3], color[4] or 1
    if region.SetColorTexture then
        region:SetColorTexture(red, green, blue, alpha)
    else
        region:SetTextColor(red, green, blue, alpha)
    end
end

local function fillFrame(frame, background, border)
    local outside = frame:CreateTexture(nil, "BACKGROUND")
    outside:SetAllPoints()
    UI.SetColor(outside, border)
    local inside = frame:CreateTexture(nil, "BORDER")
    inside:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    inside:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    UI.SetColor(inside, background)
    return inside, outside
end

function UI.Panel(parent, tone)
    local panel = CreateFrame("Frame", nil, parent)
    fillFrame(panel, tone or colors.panel, colors.border)
    return panel
end

function UI.Label(parent, text, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    UI.SetColor(label, colors.text)
    label:SetText(text or "")
    return label
end

function UI.Heading(parent, title, subtitle)
    local name = UI.Label(parent, title, "GameFontNormalLarge")
    name:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -3)
    UI.SetColor(name, colors.gold)
    if subtitle then
        local detail = UI.Label(parent, subtitle, "GameFontHighlightSmall")
        detail:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -29)
        detail:SetWidth(pageWidth - 8)
        UI.SetColor(detail, colors.muted)
    end
    return name
end

function UI.Button(parent, text, width, height, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    local background, border = fillFrame(button, colors.panelRaised, colors.border)
    local label = UI.Label(button, text, "GameFontHighlightSmall")
    label:SetPoint("LEFT", button, "LEFT", 10, 0)
    label:SetPoint("RIGHT", button, "RIGHT", -10, 0)
    label:SetJustifyH("CENTER")
    label:SetJustifyV("MIDDLE")
    button:SetFontString(label)
    button.innkeeperLabel = label

    local hovered = false
    local function repaint()
        local enabled, selected = button:IsEnabled(), button.innkeeperSelected
        local tone = selected and colors.blue or colors.panelRaised
        if hovered and enabled then tone = colors.blueLight end
        if not enabled then tone = colors.panel end
        UI.SetColor(background, tone)
        UI.SetColor(border, selected and colors.goldDim or colors.border)
        UI.SetColor(label, enabled and (selected and colors.gold or colors.text) or colors.muted)
    end
    button.innkeeperRepaint = repaint
    button:SetScript("OnEnter", function()
        hovered = true
        repaint()
    end)
    button:SetScript("OnLeave", function()
        hovered = false
        repaint()
    end)
    button:SetScript("OnEnable", repaint)
    button:SetScript("OnDisable", repaint)
    button:SetScript("OnClick", function(self, ...)
        if self:IsVisible() and RC.CheckEligibility(Eligibility.Generation()) then onClick(self, ...) end
    end)
    repaint()
    return button
end

function UI.ClearTooltip(owner)
    if GameTooltip and GameTooltip:IsOwned(owner) then
        GameTooltip:ClearLines()
        GameTooltip:Hide()
    end
end

function UI.Tooltip(widget, title, body)
    widget:HookScript("OnEnter", function(self)
        if not Eligibility.Allows() or not self:IsVisible() or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, colors.gold[1], colors.gold[2], colors.gold[3])
        if body then GameTooltip:AddLine(body, colors.text[1], colors.text[2], colors.text[3], true) end
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", UI.ClearTooltip)
    widget:HookScript("OnHide", UI.ClearTooltip)
end

function UI.Search(parent, width, onChange)
    local input = CreateFrame("EditBox", nil, parent)
    input:SetSize(width, 28)
    fillFrame(input, colors.panel, colors.border)
    input:SetFontObject("ChatFontNormal")
    input:SetTextInsets(8, 8, 0, 0)
    input:SetMaxLetters(80)
    input:SetAutoFocus(false)
    input:EnableMouse(true)
    input:SetScript("OnTextChanged", function(self)
        if Eligibility.Allows() and self:IsVisible() then onChange(self:GetText()) end
    end)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    input:SetScript("OnEnterPressed", input.ClearFocus)
    input:HookScript("OnHide", input.ClearFocus)
    return input
end

function UI.Scroll(parent, width, height)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetSize(width, height)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, height)
    scroll:SetScrollChild(content)
    return scroll, content
end

local function fraction(value)
    if type(value) == "number" and value >= 0 and value <= 1 then return value end
    return 0.5
end

local function clamp(value, inset)
    return math.min(math.max(value, inset), 1 - inset)
end

local function place(x, y)
    local xInset = (windowWidth * windowScale / 2 + screenPadding) / screenWidth
    local yInset = (windowHeight * windowScale / 2 + screenPadding) / screenHeight
    positionX, positionY = clamp(x, xInset), clamp(y, yInset)
    window:ClearAllPoints()
    -- SetPoint offsets use the scaled region's units. Stored centers use UIParent fractions.
    window:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
        positionX * screenWidth / windowScale, positionY * screenHeight / windowScale)
end

local function layout()
    local width, height = UIParent:GetSize()
    screenWidth = width > 2 * screenPadding and width or windowWidth + 2 * screenPadding
    screenHeight = height > 2 * screenPadding and height or windowHeight + 2 * screenPadding
    windowScale = math.min(1, (screenWidth - 2 * screenPadding) / windowWidth,
        (screenHeight - 2 * screenPadding) / windowHeight)
    window:SetScale(windowScale)
    local settings = RC.UISettings()
    place(fraction(settings.windowX), fraction(settings.windowY))
end

local function cursor()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    return x / scale, y / scale
end

local function moveWindow()
    if not Eligibility.Allows() then return end
    local x, y = cursor()
    place(drag.windowX + (x - drag.cursorX) / screenWidth, drag.windowY + (y - drag.cursorY) / screenHeight)
end

local function stopDragging(savePosition)
    if not drag then return end
    grip:SetScript("OnUpdate", nil)
    drag = nil
    if savePosition ~= false and Eligibility.Allows() then
        local settings = RC.UISettings()
        settings.windowX, settings.windowY = positionX, positionY
    end
end

function UI.Ensure()
    if not Eligibility.Allows() then return nil end
    if window then return window end
    window = CreateFrame("Frame", "RestrictedInnkeeperFrame", UIParent)
    window:Hide()
    window:SetSize(windowWidth, windowHeight)
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    fillFrame(window, colors.dark, colors.goldDim)
    if UISpecialFrames then table.insert(UISpecialFrames, window:GetName()) end

    grip = CreateFrame("Frame", nil, window)
    grip:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -1)
    grip:SetPoint("TOPRIGHT", window, "TOPRIGHT", -1, -1)
    grip:SetHeight(62)
    grip:EnableMouse(true)
    grip:RegisterForDrag("LeftButton")
    local header = grip:CreateTexture(nil, "BACKGROUND")
    header:SetAllPoints()
    UI.SetColor(header, colors.panelRaised)
    local rule = grip:CreateTexture(nil, "BORDER")
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    rule:SetHeight(1)
    UI.SetColor(rule, colors.goldDim)

    local titleLeft = 18
    if RC.EmblemTexture then
        local logo = grip:CreateTexture(nil, "ARTWORK")
        logo:SetSize(44, 44)
        logo:SetPoint("LEFT", grip, "LEFT", 15, 0)
        logo:SetTexture(RC.EmblemTexture)
        titleLeft = 70
    end
    local title = UI.Label(grip, "RestrictedInnkeeper", "GameFontNormalHuge")
    title:SetPoint("LEFT", grip, "LEFT", titleLeft, 0)
    UI.SetColor(title, colors.gold)
    local close = UI.Button(grip, "X", 34, 28, function() window:Hide() end)
    close:SetPoint("RIGHT", grip, "RIGHT", -15, 0)
    UI.Tooltip(close, "Close RestrictedInnkeeper")
    grip:SetScript("OnDragStart", function()
        if not grip:IsVisible() or not RC.CheckEligibility(Eligibility.Generation()) then return end
        local x, y = cursor()
        drag = { cursorX = x, cursorY = y, windowX = positionX, windowY = positionY }
        grip:SetScript("OnUpdate", moveWindow)
    end)
    grip:SetScript("OnDragStop", function()
        if drag then moveWindow() end
        stopDragging()
    end)
    window:SetScript("OnHide", stopDragging)
    window:SetScript("OnShow", function(self)
        if not Eligibility.Allows() then self:Hide() end
    end)

    local sidebar = UI.Panel(window)
    sidebar:SetPoint("TOPLEFT", window, "TOPLEFT", 12, -82)
    sidebar:SetSize(164, pageHeight + 1)
    for index, page in ipairs(pages) do
        local id = page.id
        local option = UI.Button(sidebar, page.label, 148, 37, function() UI.Open(id) end)
        option:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 8, -8 - (index - 1) * 44)
        option.innkeeperLabel:SetJustifyH("LEFT")
        local indicator = option:CreateTexture(nil, "ARTWORK")
        indicator:SetPoint("TOPLEFT", option, "TOPLEFT", 1, -2)
        indicator:SetPoint("BOTTOMLEFT", option, "BOTTOMLEFT", 1, 2)
        indicator:SetWidth(2)
        UI.SetColor(indicator, colors.gold)
        indicator:Hide()
        navigation[id] = { button = option, indicator = indicator }
    end
    layout()
    return window
end

local function viewFor(pageID)
    if not views[pageID] then
        local frame = CreateFrame("Frame", nil, window)
        frame:Hide()
        frame:SetSize(pageWidth, pageHeight)
        frame:SetPoint("TOPLEFT", window, "TOPLEFT", 190, -83)
        frame:SetScript("OnShow", function(self)
            if not Eligibility.Allows() or visiblePage ~= pageID then self:Hide() end
        end)
        local builder = RC.UIBuilders[pageID]
        local refresh, clear
        if builder then
            refresh, clear = builder(frame, UI)
        else
            UI.Heading(frame, "Page unavailable")
        end
        views[pageID] = { frame = frame, refresh = refresh, clear = clear }
    end
    return views[pageID]
end

function UI.IsVisible()
    return Eligibility.Allows() and window ~= nil and window:IsShown()
end

function UI.IsPage(pageID)
    return UI.IsVisible() and visiblePage == pageID
end

function UI.CurrentPage()
    return Eligibility.Allows() and visiblePage or nil
end

function UI.Open(pageID)
    if not Eligibility.Allows() then return nil end
    pageID = pageID or visiblePage
    if not knownPages[pageID] then return end
    UI.Ensure()
    local wasVisible = window:IsShown()
    if visiblePage ~= pageID and views[visiblePage] then views[visiblePage].frame:Hide() end
    visiblePage = pageID
    for id, option in pairs(navigation) do
        local selected = id == visiblePage
        option.button.innkeeperSelected = selected
        option.button.innkeeperRepaint()
        option.indicator:SetShown(selected)
    end
    local view = viewFor(visiblePage)
    if not wasVisible then
        layout()
        window:Show()
    end
    view.frame:Show()
    if view.refresh then view.refresh(wasVisible and "navigate" or "open") end
    return window
end

function UI.Toggle(pageID)
    if UI.IsVisible() and (not pageID or pageID == visiblePage) then
        window:Hide()
        return window
    end
    return UI.Open(pageID)
end

function UI.Refresh(reason)
    if not UI.IsVisible() then return end
    if reason == "DISPLAY_SIZE_CHANGED" or reason == "UI_SCALE_CHANGED" then
        stopDragging()
        layout()
    end
    local view = views[visiblePage]
    if view and view.refresh then view.refresh(reason) end
end

function UI.ResetPosition()
    if not Eligibility.Allows() then return end
    stopDragging()
    local settings = RC.UISettings()
    settings.windowX, settings.windowY = nil, nil
    if window then layout() end
end

function UI.Deactivate()
    if not window then return end
    stopDragging(false)
    window:Hide()
    for _, view in pairs(views) do
        view.frame:Hide()
        if view.clear then view.clear() end
    end
end
