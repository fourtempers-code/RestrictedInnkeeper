local _, RC = ...
local Eligibility = RC.Eligibility
local Guild = RC.InnkeeperGuild
RC.UIBuilders = RC.UIBuilders or {}

local function plain(text)
    return (text:gsub("|", "||"))
end

local function label(ui, parent, text, font, x, y, width, lines)
    local region = ui.Label(parent, text, font)
    region:SetPoint("TOPLEFT", x, y)
    region:SetWidth(width)
    if lines then region:SetMaxLines(lines) end
    return region
end

local function card(ui, parent, y, height)
    local panel = ui.Panel(parent)
    panel:SetPoint("TOPLEFT", 4, y)
    panel:SetSize(612, height)
    return panel
end

local function setClassColor(ui, region, classFile)
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if color then region:SetTextColor(color.r, color.g, color.b) else ui.SetColor(region, ui.Colors.text) end
end

local function shortcut(ui, parent, caption, page, x, width)
    local button = ui.Button(parent, caption, width, 28, function() ui.Open(page) end)
    button:SetPoint("TOPLEFT", x, -431)
end

RC.UIBuilders.overview = function(parent, ui)
    if not Eligibility.Allows() then return end
    ui.Heading(parent, "Overview", "Your character and guild in World of Warcraft.")
    local character = card(ui, parent, -54, 101)
    local characterName = label(ui, character, "", "GameFontNormalLarge", 14, -12, 421, 1)
    local characterStatus = label(ui, character, "", "GameFontHighlightSmall", 444, -16, 153, 1)
    characterStatus:SetJustifyH("RIGHT")
    local characterClass = label(ui, character, "", "GameFontHighlight", 14, -40, 585, 1)
    local characterGuild = label(ui, character, "", "GameFontHighlight", 14, -65, 585, 2)

    local message = card(ui, parent, -165, 181)
    label(ui, message, "Guild Message of the Day", "GameFontNormalLarge", 14, -13, 415, 1)
    local motdStatus = label(ui, message, "", "GameFontHighlightSmall", 444, -17, 153, 1)
    motdStatus:SetJustifyH("RIGHT")
    local scroll, child = ui.Scroll(message, 558, 123)
    scroll:SetPoint("TOPLEFT", 14, -43)
    local motdText = label(ui, child, "", "GameFontHighlight", 1, -2, 548)
    motdText:SetWordWrap(true)
    motdText:SetNonSpaceWrap(true)

    local verification = card(ui, parent, -356, 60)
    label(ui, verification, "Character Verification", "GameFontNormal", 14, -11, 580, 1)
    local verificationText = label(ui, verification, "Check your status in Restricted Discord with /verify or in the Member Portal.",
        "GameFontHighlight", 14, -31, 580, 2)
    ui.SetColor(verificationText, ui.Colors.muted)

    shortcut(ui, parent, "Guild Roster", "roster", 4, 109)
    shortcut(ui, parent, "Professions & Crafting", "crafting", 122, 179)
    shortcut(ui, parent, "Verification Information", "verification", 310, 190)

    local displayedMOTD
    return function()
        if not Eligibility.Allows() then return end
        local player = Guild.Character()
        local motdState, text = Guild.MOTD()
        characterName:SetText(plain(player.name or "Character unavailable"))
        setClassColor(ui, characterName, player.classFile)
        characterStatus:SetText(player.status == "live" and "Live / In game" or "Unavailable")
        ui.SetColor(characterStatus, player.status == "live" and ui.Colors.gold or ui.Colors.muted)
        local summary = player.class and plain(player.class) or "Class unavailable"
        if player.level then summary = summary .. "  /  Level " .. player.level end
        characterClass:SetText(summary)
        local guild = player.guild and "Guild: " .. plain(player.guild) or "Guild unavailable"
        if player.rank then guild = guild .. "  /  Rank: " .. plain(player.rank) end
        characterGuild:SetText(guild)

        local live = motdState == "live" and type(text) == "string"
        motdStatus:SetText(live and "Live" or "Unavailable")
        ui.SetColor(motdStatus, live and ui.Colors.gold or ui.Colors.muted)
        if live then
            text = text == "" and "No guild message of the day is set." or text
        else
            text = "Waiting for the current guild message."
        end
        if displayedMOTD ~= text then
            displayedMOTD = text
            motdText:SetText(plain(text))
            child:SetHeight(math.max(123, motdText:GetStringHeight() + 4))
            scroll:SetVerticalScroll(0)
        end
    end, function()
        displayedMOTD = nil
        for _, region in ipairs({ characterName, characterStatus, characterClass, characterGuild, motdStatus, motdText }) do
            region:SetText("")
        end
        child:SetHeight(123)
        scroll:SetVerticalScroll(0)
    end
end

RC.UIBuilders.verification = function(parent, ui)
    if not Eligibility.Allows() then return end
    ui.Heading(parent, "Verification", "Character ownership for Restricted guild services.")
    local panel = card(ui, parent, -58, 125)
    label(ui, panel, "In-game Verification Coming Soon", "GameFontNormalLarge", 16, -14, 574, 1)
    label(ui, panel, "Use /verify in Restricted Discord to request character ownership review or check an existing request.",
        "GameFontHighlight", 16, -49, 574, 2)
    local portal = label(ui, panel, "You can also review your verification status in the Restricted Member Portal.",
        "GameFontHighlight", 16, -85, 574, 2)
    ui.SetColor(portal, ui.Colors.muted)
end

local columns = {
    { key = "name", label = "Character", x = 0, width = 179 },
    { key = "class", label = "Class", x = 179, width = 122 },
    { key = "level", label = "Level", x = 301, width = 63 },
    { key = "rank", label = "Guild Rank", x = 364, width = 150 },
    { key = "online", label = "Status", x = 514, width = 79 },
}
local visibleRows, rowHeight = 10, 23

local function presence(row)
    if row.online == true then return "Online" end
    if row.online == false then return "Offline" end
    return "Unknown"
end

local rosterStates = {
    live = "Live roster",
    partial = "Partial roster / waiting for guild data",
    cached = "Cached roster",
    unavailable = "Guild roster unavailable",
}
local unavailableRoster = { status = "unavailable", rows = {}, classes = {}, ranks = {} }

local function sourceText(snapshot)
    local state = rosterStates[snapshot.status] or rosterStates.unavailable
    if snapshot.status == "cached" and snapshot.updatedAt then
        state = state .. " / " .. date("%b %d, %H:%M", snapshot.updatedAt)
    end
    return state
end

local function filterMenu(ui, parent, x, width, title, getValues, getValue, selectValue, caption)
    local contextMenu
    local button = ui.Button(parent, title, width, 26, function(owner)
        local generation = Eligibility.Generation()
        local function choice(text, value, menu)
            menu:CreateRadio(plain(text), function()
                return Eligibility.Allows(generation) and owner:IsVisible() and getValue() == value
            end, function()
                if owner:IsVisible() and RC.CheckEligibility(generation) then selectValue(value) end
            end)
        end
        contextMenu = MenuUtil.CreateContextMenu(owner, function(_, menu)
            choice(title, nil, menu)
            for _, value in ipairs(getValues()) do
                choice(caption and caption[value] or value, value, menu)
            end
        end)
    end)
    local function closeMenu(owner)
        if contextMenu and contextMenu:GetOwnerRegion() == owner then contextMenu:Close() end
        contextMenu = nil
    end
    button:HookScript("OnHide", closeMenu)
    button.innkeeperCloseContextMenu = closeMenu
    button:SetPoint("TOPLEFT", x, -55)
    button.innkeeperLabel:SetMaxLines(1)
    button:SetEnabled(type(MenuUtil) == "table" and type(MenuUtil.CreateContextMenu) == "function")
    return button
end

local function makeRow(ui, parent, index, onSelect, onWheel)
    local row = CreateFrame("Button", nil, parent)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight)
    row:SetSize(593, rowHeight)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", onWheel)
    row:SetScript("OnClick", function(self)
        if self:IsVisible() and RC.CheckEligibility(Eligibility.Generation()) and self.entry then onSelect(self.entry) end
    end)
    row:SetScript("OnEnter", function(self)
        if not self:IsVisible() or not GameTooltip or not RC.CheckEligibility(Eligibility.Generation()) or not self.entry then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(plain(self.entry.name))
        GameTooltip:AddLine("Click for character details.")
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", ui.ClearTooltip)
    row:SetScript("OnHide", ui.ClearTooltip)
    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetAllPoints()
    ui.SetColor(row.background, index % 2 == 0 and ui.Colors.panelRaised or ui.Colors.panel)
    row.fields = {}
    for columnIndex, column in ipairs(columns) do
        row.fields[columnIndex] = label(ui, row, "", "GameFontHighlight", column.x + 6, -5, column.width - 11, 1)
    end
    row:Hide()
    return row
end

RC.UIBuilders.roster = function(parent, ui)
    if not Eligibility.Allows() then return end
    ui.Heading(parent, "Guild Roster", "Find characters in your current guild.")
    local snapshot = unavailableRoster
    local matches, selected, options = {}, nil, { sort = "name" }
    local status = label(ui, parent, "", "GameFontHighlightSmall", 5, -90, 428, 1)
    local count = label(ui, parent, "", "GameFontHighlightSmall", 433, -90, 180, 1)
    count:SetJustifyH("RIGHT")
    local refreshButton = ui.Button(parent, "Refresh Roster", 108, 25, function()
        local requested = Guild.RequestRoster()
        local feedback = requested and "Refresh requested" or "Refresh unavailable or pending"
        status:SetText(sourceText(snapshot) .. " / " .. feedback)
    end)
    refreshButton:SetPoint("TOPRIGHT", -4, -3)
    ui.Tooltip(refreshButton, "Refresh Roster", "Ask WoW for a current roster. Recent requests are throttled.")

    local empty = label(ui, parent, "", "GameFontHighlight", 10, -155, 596, 2)
    ui.SetColor(empty, ui.Colors.muted)
    local detail = card(ui, parent, -376, 88)
    local detailName = label(ui, detail, "Character Details", "GameFontNormal", 12, -10, 585, 1)
    local detailInfo = label(ui, detail, "Select a character to view details.", "GameFontHighlight", 12, -32, 585, 2)
    local detailActivity = label(ui, detail, "", "GameFontHighlightSmall", 12, -63, 585, 2)
    ui.SetColor(detailActivity, ui.Colors.muted)

    local function showDetail()
        if not selected then
            detailName:SetText("Character Details")
            ui.SetColor(detailName, ui.Colors.gold)
            detailInfo:SetText("Select a character to view details.")
            detailActivity:SetText("")
            return
        end
        local person = Guild.Detail(selected) or selected
        detailName:SetText(plain(person.name))
        setClassColor(ui, detailName, person.classFile)
        local class = person.class and plain(person.class) or "Class unavailable"
        if person.level then class = "Level " .. person.level .. " " .. class end
        detailInfo:SetText(class .. "  /  Rank: " .. plain(person.rank or "Unavailable") .. "  /  " .. presence(person))
        local extra = {}
        if person.zone and person.zone ~= "" then extra[#extra + 1] = "Zone: " .. plain(person.zone) end
        if person.lastOnline then extra[#extra + 1] = "Last online: " .. plain(person.lastOnline) end
        detailActivity:SetText(table.concat(extra, "  /  "))
    end

    local list = CreateFrame("Frame", nil, parent)
    list:SetPoint("TOPLEFT", 4, -138)
    list:SetSize(612, visibleRows * rowHeight)
    list:EnableMouseWheel(true)
    local bar = CreateFrame("Slider", nil, list)
    bar:SetPoint("TOPRIGHT", -1, 0)
    bar:SetSize(16, visibleRows * rowHeight)
    bar:SetOrientation("VERTICAL")
    bar:SetMinMaxValues(0, 1)
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    bar:SetThumbTexture([[Interface\Buttons\UI-ScrollBar-Knob]])
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("TOP", 0, -4)
    track:SetPoint("BOTTOM", 0, 4)
    track:SetWidth(3)
    ui.SetColor(track, ui.Colors.border)

    local pool, headers = {}, {}
    local function renderRows()
        if not Eligibility.Allows() then return end
        local offset = math.floor(bar:GetValue() + 0.5)
        for index, row in ipairs(pool) do
            local entry = matches[offset + index]
            if row.entry ~= entry then ui.ClearTooltip(row) end
            row.entry = entry
            if entry then
                local cells = row.fields
                cells[1]:SetText(plain(entry.name))
                cells[2]:SetText(plain(entry.class or "Unavailable"))
                cells[3]:SetText(entry.level and tostring(entry.level) or "-")
                cells[4]:SetText(plain(entry.rank or "Unavailable"))
                cells[5]:SetText(presence(entry))
                setClassColor(ui, cells[1], entry.classFile)
                ui.SetColor(cells[5], entry.online == true and ui.Colors.gold or ui.Colors.muted)
                ui.SetColor(row.background, selected == entry and ui.Colors.blue
                    or (index % 2 == 0 and ui.Colors.panelRaised or ui.Colors.panel))
                row:Show()
            else
                row:Hide()
            end
        end
    end

    local function onWheel(self, delta)
        if not Eligibility.Allows() or not self:IsVisible() or #matches <= visibleRows then return end
        bar:SetValue(math.max(0, math.min(#matches - visibleRows, bar:GetValue() - delta * 3)))
    end
    list:SetScript("OnMouseWheel", onWheel)
    bar:SetScript("OnValueChanged", renderRows)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", onWheel)
    for index = 1, visibleRows do
        pool[index] = makeRow(ui, list, index, function(entry)
            selected = entry
            showDetail()
            renderRows()
        end, onWheel)
    end

    local function apply(resetScroll)
        matches = Guild.Filter(snapshot.rows, options)
        if selected then
            local stillVisible = false
            for _, row in ipairs(matches) do
                if row == selected then stillVisible = true break end
            end
            if not stillVisible then selected = nil end
        end
        local maxScroll = math.max(0, #matches - visibleRows)
        bar:SetMinMaxValues(0, math.max(1, maxScroll))
        bar:SetValue(resetScroll and 0 or math.min(bar:GetValue(), maxScroll))
        bar:SetShown(maxScroll > 0)
        count:SetText(("%d of %d characters"):format(#matches, #snapshot.rows))
        local message = ""
        if #matches == 0 then
            if #snapshot.rows > 0 then
                message = "No characters match these filters."
            elseif snapshot.status == "live" then
                message = "WoW returned an empty roster."
            else
                message = rosterStates[snapshot.status] or rosterStates.unavailable
            end
        end
        empty:SetText(message)
        renderRows()
        showDetail()
    end

    for index, column in ipairs(columns) do
        local header = ui.Button(parent, column.label, column.width - 3, 23, function()
            options.descending = options.sort == column.key and not options.descending
            options.sort = column.key
            for headerIndex, heading in ipairs(headers) do
                local definition = columns[headerIndex]
                local suffix = definition.key == options.sort and (options.descending and " (-)" or " (+)") or ""
                heading:SetText(definition.label .. suffix)
            end
            apply(true)
        end)
        header:SetPoint("TOPLEFT", 4 + column.x, -112)
        header.innkeeperLabel:ClearAllPoints()
        header.innkeeperLabel:SetPoint("LEFT", header, "LEFT", 4, 0)
        header.innkeeperLabel:SetPoint("RIGHT", header, "RIGHT", -4, 0)
        header.innkeeperLabel:SetMaxLines(1)
        ui.Tooltip(header, "Sort by " .. column.label, "Click again to reverse the order. (+) ascending / (-) descending.")
        headers[index] = header
    end
    headers[1]:SetText("Character (+)")

    local search = ui.Search(parent, 172, function(text)
        options.search = text
        apply(true)
    end)
    search:SetPoint("TOPLEFT", 4, -55)
    local placeholder = label(ui, search, "Search characters", "GameFontHighlight", 8, -7, 154, 1)
    ui.SetColor(placeholder, ui.Colors.muted)
    local function updatePlaceholder()
        placeholder:SetShown(search:GetText() == "" and not search:HasFocus())
    end
    search:HookScript("OnTextChanged", updatePlaceholder)
    search:HookScript("OnEditFocusGained", updatePlaceholder)
    search:HookScript("OnEditFocusLost", updatePlaceholder)
    ui.Tooltip(search, "Search the roster", "Find a character by name, class, or guild rank.")

    local filterButtons = {}
    local function addFilter(key, x, width, title, getValues, labels)
        filterButtons[key] = filterMenu(ui, parent, x, width, title, getValues, function() return options[key] end, function(value)
            options[key] = value
            filterButtons[key]:SetText(value and (labels and labels[value] or plain(value)) or title)
            apply(true)
        end, labels)
    end

    addFilter("class", 185, 119, "All Classes", function() return snapshot.classes end)
    addFilter("rank", 313, 121, "All Ranks", function() return snapshot.ranks end)
    addFilter("online", 443, 96, "Any Status", function() return { "online", "offline" } end,
        { online = "Online", offline = "Offline" })

    local clear = ui.Button(parent, "Clear", 68, 26, function()
        options.class, options.rank, options.online, options.search = nil, nil, nil, nil
        filterButtons.class:SetText("All Classes")
        filterButtons.rank:SetText("All Ranks")
        filterButtons.online:SetText("Any Status")
        if search:GetText() == "" then apply(true) else search:SetText("") end
    end)
    clear:SetPoint("TOPLEFT", 548, -55)

    return function(reason)
        if not Eligibility.Allows() then return end
        if reason == "open" or reason == "navigate" then Guild.RequestRoster() end
        local fresh = Guild.Roster()
        if fresh ~= snapshot then
            if selected then selected = fresh.byKey[selected.key] end
            snapshot = fresh
            apply(false)
        end
        status:SetText(sourceText(snapshot))
        ui.SetColor(status, snapshot.status == "live" and ui.Colors.gold or ui.Colors.muted)
        refreshButton:SetEnabled(true)
    end, function()
        snapshot, matches, selected, options = unavailableRoster, {}, nil, { sort = "name" }
        for index, heading in ipairs(headers) do heading:SetText(columns[index].label) end
        headers[1]:SetText("Character (+)")
        for _, button in pairs(filterButtons) do button:innkeeperCloseContextMenu() end
        filterButtons.class:SetText("All Classes")
        filterButtons.rank:SetText("All Ranks")
        filterButtons.online:SetText("Any Status")
        search:ClearFocus()
        search:SetText("")
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
        bar:Hide()
        status:SetText("")
        count:SetText("")
        empty:SetText("")
        refreshButton:SetEnabled(false)
        for _, row in ipairs(pool) do
            row.entry = nil
            ui.ClearTooltip(row)
            row:Hide()
            for _, field in ipairs(row.fields) do field:SetText("") end
        end
        showDetail()
    end
end
