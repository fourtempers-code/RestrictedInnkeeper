local addonName, RC = ...
local Access = RC.Eligibility
local frame, details, toggle, exportButton, editBox, pageButton, instruction
local exportGuids, exportStart, exportNext
local refreshStatus
local craftingData
local loaded, ending

local function guildData()
    if Access.Allows() then return craftingData end
end

function RC.CheckEligibility(generation, event, value)
    if not loaded or ending or (generation ~= nil and not Access.Allows(generation)) then return false end
    Access.Refresh(event, value)
    return Access.Allows(generation)
end

function RC.Records()
    local data = guildData()
    return data and data.records or {}
end

function RC.Own()
    local data = guildData()
    local guid = RC.player and RC.player.guid
    if data and guid and type(data.saved.consent[guid]) == "boolean" then return data.records[guid] end
end

function RC.SetOwn(sharing, professions)
    local data = guildData()
    local player = RC.player
    if not data or not player or not RC.members or not RC.members[player.guid] then return nil end
    local previous, now = data.records[player.guid], RC.Now()
    local candidate = RC.CleanRecord({ guid = player.guid, name = player.name, realm = player.realm,
        updatedAt = previous and math.max(now, previous.updatedAt + 1) or now,
        sharing = sharing, professions = professions }, now)
    if not candidate then return nil end
    data.records[player.guid] = candidate
    data.saved.records[player.guid], data.saved.consent[player.guid] = candidate, sharing
    RC.sync.outbound = nil
    RC.Announce()
    if refreshStatus then refreshStatus() end
    return candidate
end

function RC.Accept(record)
    local data = guildData()
    if not data then return end
    local previous = data.records[record.guid]
    if previous and previous.updatedAt >= record.updatedAt then return end
    if previous and previous.sharing and record.sharing then
        local merged = {}
        for _, value in ipairs(previous.professions) do merged[value.id] = value end
        for _, value in ipairs(record.professions) do
            local older = merged[value.id]
            if older and not value.complete then value.recipes = RC.CombineRecipes(older.recipes, value.recipes) end
            merged[value.id] = value
        end
        record.professions = {}
        for _, value in pairs(merged) do record.professions[#record.professions + 1] = value end
        record = RC.CleanRecord(record, RC.Now())
        if not record then return end
    end
    data.records[record.guid], data.saved.records[record.guid] = record, record
    if refreshStatus then refreshStatus() end
end

local function loadCraftingData(guild)
    if RestrictedCraftingDB == nil then RestrictedCraftingDB = { schema = 1, guilds = {} } end
    local db = RestrictedCraftingDB
    if type(db) ~= "table" or db.schema ~= 1 or type(db.guilds) ~= "table" then return nil end
    local saved = db.guilds[guild.id]
    if saved == nil then
        saved = { records = {}, consent = {} }
        db.guilds[guild.id] = saved
    end
    if type(saved) ~= "table" or type(saved.records) ~= "table" or type(saved.consent) ~= "table" then return nil end
    -- Validate an in-memory view of the approved guild only. Saved records stay untouched.
    local records, now = {}, RC.Now()
    for guid, record in pairs(saved.records) do
        local valid = RC.CleanRecord(record, now)
        if valid and valid.guid == guid then records[guid] = valid end
    end
    return { saved = saved, records = records }
end

local function refreshMembership()
    local guild = Access.Context()
    if not guild or RC.incompatible then return end
    local members, complete = RC.Roster()
    RC.members, RC.rosterReady, RC.names = members, complete == true, {}
    if members then
        for guid, name in pairs(members) do
            local key = name:lower()
            if RC.names[key] == nil then RC.names[key] = guid else RC.names[key] = false end
        end
    end
    local player = RC.Player()
    RC.player = player and player.guid == guild.guid and player or nil
    local current = RC.Own()
    if current and current.name ~= RC.player.name then RC.SetOwn(current.sharing, current.professions) end
    if refreshStatus then refreshStatus() end
end

local function canExport()
    return Access.Allows() and RC.guild and RC.player and RC.rosterReady and RC.members[RC.player.guid]
end

local function saveUploadScope()
    if not canExport() then return end
    local eligibleGuids = {}
    for guid in pairs(RC.Records()) do
        if RC.members[guid] then eligibleGuids[guid] = true end
    end
    if next(eligibleGuids) then
        RestrictedCraftingDB.upload = { guildId = RC.guild.id, guildName = RC.guild.name,
            characterGuid = RC.player.guid, eligibleGuids = eligibleGuids }
    end
end

function RC.ExportPage(guids, start)
    if not canExport() then return nil end
    local now, records, nextIndex, bytes = RC.Now(), {}, nil, 0
    for index = start, #guids do
        local guid = guids[index]
        local record = RC.members[guid] and RC.Records()[guid]
        if record then
            local length = #RC.Export(RC.guild, RC.player.guid, { record }, now)
            if #records > 0 and bytes + length > 100000 then
                nextIndex = index
                break
            end
            records[#records + 1], bytes = record, bytes + length
        end
    end
    return RC.Export(RC.guild, RC.player.guid, records, now), nextIndex, #records
end

local exportPrompt = "Prepare an export to copy shared recipes to the Restricted website."

local function clearCraftingPage()
    exportGuids, exportStart, exportNext = nil, nil, nil
    editBox:ClearFocus()
    editBox:SetText("")
    details:SetText("")
    instruction:SetText(exportPrompt)
    toggle:SetText("")
    toggle:Disable()
    pageButton:Disable()
    exportButton:Disable()
end

local function showPage()
    if not Access.Allows() or not exportGuids then return end
    local text, nextIndex, total = RC.ExportPage(exportGuids, exportStart)
    if not text then
        instruction:SetText("Wait for the current Restricted guild roster to load.")
        return
    end
    if total == 0 then
        editBox:SetText("")
        pageButton:Disable()
        instruction:SetText("No shared recipes or withdrawals have been collected for this export.")
        return
    end
    exportNext = nextIndex
    editBox:SetText(text)
    editBox:SetFocus()
    editBox:HighlightText()
    pageButton:SetEnabled(nextIndex ~= nil)
    instruction:SetText(total .. " character records on this page. Ctrl+C to copy, then paste into the owner import.")
end

function RC.AddonVersion()
    local metadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    return RC.Text(RC.Call(metadata, addonName, "Version"), 40) or "version unavailable"
end

local function makeCraftingPage(parent, UI)
    if not Access.Allows() then return end
    frame = parent
    UI.Heading(frame, "Professions & Crafting", "Manage recipe sharing and prepare a guild export.")
    local statusPanel = UI.Panel(frame)
    statusPanel:SetPoint("TOPLEFT", 0, -58)
    statusPanel:SetWidth(620)
    statusPanel:SetHeight(180)
    local detailScroll, detailContent = UI.Scroll(statusPanel, 572, 157)
    detailScroll:SetPoint("TOPLEFT", 12, -12)
    details = UI.Label(detailContent, "", "GameFontHighlight")
    details:SetPoint("TOPLEFT", 0, 0)
    details:SetWidth(565)
    frame.innkeeperCraftingDetailContent = detailContent

    toggle = UI.Button(frame, "", 155, 26, function()
        local current = RC.Own()
        if current and current.sharing then
            RC.SetOwn(false, {})
            exportGuids, exportStart, exportNext = nil, nil, nil
            editBox:SetText("")
            pageButton:Disable()
            instruction:SetText("Sharing is disabled. Leave the addon running to let guild collectors receive the withdrawal.")
        else
            if RC.SetOwn(true, {}) then RC.Scan(true) end
        end
    end)
    toggle:SetPoint("TOPLEFT", 0, -251)
    exportButton = UI.Button(frame, "Prepare guild export", 161, 26, function()
        refreshMembership()
        exportGuids, exportStart = {}, 1
        for guid in pairs(RC.Records()) do
            if RC.members and RC.members[guid] then exportGuids[#exportGuids + 1] = guid end
        end
        table.sort(exportGuids)
        showPage()
    end)
    exportButton:SetPoint("LEFT", toggle, "RIGHT", 10, 0)
    pageButton = UI.Button(frame, "Next page", 92, 26, function()
        if exportNext then
            exportStart = exportNext
            showPage()
        end
    end)
    pageButton:SetPoint("LEFT", exportButton, "RIGHT", 10, 0)
    pageButton:Disable()
    instruction = UI.Label(frame, exportPrompt, "GameFontHighlightSmall")
    instruction:SetPoint("TOPLEFT", toggle, "BOTTOMLEFT", 1, -10)
    instruction:SetWidth(606)

    local exportPanel = UI.Panel(frame)
    exportPanel:SetPoint("TOPLEFT", 0, -314)
    exportPanel:SetPoint("BOTTOMRIGHT", -1, 2)
    local scroll = CreateFrame("ScrollFrame", nil, exportPanel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -10)
    scroll:SetPoint("BOTTOMRIGHT", -32, 9)
    editBox = CreateFrame("EditBox", nil, scroll)
    editBox:SetMultiLine(true)
    editBox:SetMaxLetters(0)
    editBox:SetFontObject("ChatFontNormal")
    editBox:SetWidth(575)
    editBox:SetHeight(150)
    editBox:SetAutoFocus(false)
    editBox:SetScript("OnEscapePressed", editBox.ClearFocus)
    editBox:HookScript("OnHide", editBox.ClearFocus)
    scroll:SetScrollChild(editBox)
    return function(reason)
        if reason == "open" or reason == "navigate" then
            refreshMembership()
            if RC.incompatible then refreshStatus() end
        elseif reason ~= "GUILD_ROSTER_UPDATE" and reason ~= "PLAYER_GUILD_UPDATE" and reason ~= "PLAYER_ENTERING_WORLD" then
            refreshStatus()
        end
    end, clearCraftingPage
end
RC.UIBuilders.crafting = makeCraftingPage

refreshStatus = function()
    if not Access.Allows() or not frame or not RC.UI.IsPage("crafting") then return end
    local current = RC.Own()
    local sharing = current ~= nil and current.sharing
    local ready = RC.guild ~= nil and RC.player ~= nil and RC.members ~= nil and RC.members[RC.player.guid] ~= nil
    local status = { "This character's sharing is " .. (sharing and "enabled." or "disabled."),
        "Open each of your own profession windows to collect its learned recipes.",
        "Opting in shares your character name, profession skill and known recipes with participating Restricted guildmates." }
    if RC.incompatible then
        status[#status + 1] = "Saved data requires another addon version."
    elseif not ready then
        status[#status + 1] = "Waiting for the Restricted guild, its community ID and your roster entry."
    elseif current then
        status[#status + 1] = "Last local update " .. date("%Y-%m-%d %H:%M", current.updatedAt)
        for _, list in ipairs(current.professions) do
            status[#status + 1] = string.format("%s (%d) • %d recipes%s", list.name, list.skill,
                #list.recipes, list.complete and "" or " • partial")
        end
    end
    details:SetText(table.concat(status, "\n"))
    frame.innkeeperCraftingDetailContent:SetHeight(math.max(157, details:GetStringHeight() + 8))
    toggle:SetText(sharing and "Disable sharing" or "Enable sharing")
    toggle:SetEnabled(ready and not RC.incompatible)
    exportButton:SetEnabled(ready and RC.rosterReady)
end

SLASH_RESTRICTEDCRAFTING1 = "/restrictedcraft"
SLASH_RESTRICTEDCRAFTING2 = "/rcraft"
SlashCmdList.RESTRICTEDCRAFTING = function()
    if RC.CheckEligibility() then RC.UI.Toggle("crafting") end
end

SLASH_RESTRICTEDINNKEEPER1 = "/restrictedinnkeeper"
SlashCmdList.RESTRICTEDINNKEEPER = function(message)
    if not RC.CheckEligibility() then return end
    local page = (message or ""):match("^%s*(.-)%s*$"):lower()
    local presenceAction = page:match("^presence%s+(.*)$")
    if page == "" then
        RC.UI.Toggle()
    elseif page == "version" then
        print("RestrictedInnkeeper " .. RC.AddonVersion())
    elseif page == "presence" or presenceAction then
        RC.Presence.Command(presenceAction or "")
    elseif page == "overview" or page == "roster" or page == "verification" or page == "crafting" or page == "settings" then
        RC.UI.Open(page)
    else
        print("RestrictedInnkeeper: /restrictedinnkeeper [overview | roster | verification | crafting | settings | version]")
    end
end

local events = CreateFrame("Frame")
local registered = {}
local identityEvents = { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE",
    "INITIAL_CLUBS_LOADED", "CLUB_ADDED", "CLUB_UPDATED", "CLUB_REMOVED", "PLAYER_LOGOUT" }
local displayEvents = { "GUILD_MOTD", "CLUB_MEMBER_PRESENCE_UPDATED", "PLAYER_LEVEL_UP", "UNIT_LEVEL", "UNIT_NAME_UPDATE", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED" }
local craftingEvents = { "CHAT_MSG_ADDON", "SKILL_LINES_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "NEW_RECIPE_LEARNED",
    "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED" }
local identityWake, craftWake = {}, {}
for _, event in ipairs(identityEvents) do identityWake[event] = true end
for _, event in ipairs(craftingEvents) do craftWake[event] = true end

local function subscribe(event)
    if registered[event] then return end
    local ok, result = pcall(events.RegisterEvent, events, event)
    if ok and result ~= false then registered[event] = true end
end

local function unsubscribe(event)
    if not registered[event] then return end
    events:UnregisterEvent(event)
    registered[event] = nil
end

local scanJob, commTicker, readinessJob
local readinessLimit, readinessDelay = 4, 2
local readinessRemaining = readinessLimit

local function cancel(timer)
    if timer and timer.Cancel then timer:Cancel() end
end

local function scheduleScan(includeWindow, recipe)
    if not Access.Allows() or RC.incompatible then return end
    local job = scanJob or { learned = {} }
    job.includeWindow = job.includeWindow or includeWindow
    recipe = RC.Plain(recipe)
    if RC.Integer(recipe, 1, 2147483647) then job.learned[recipe] = true end
    if scanJob then return end
    scanJob = job
    local generation = Access.Generation()
    job.timer = C_Timer.NewTimer(0.8, function()
        if scanJob ~= job then return end
        scanJob = nil
        if RC.CheckEligibility(generation) then RC.Scan(job.includeWindow, job.learned) end
    end)
end

local function cancelReadiness()
    if readinessJob then cancel(readinessJob.timer) end
    readinessJob = nil
end

local function scheduleReadiness()
    local state = Access.State()
    if ending or readinessJob or readinessRemaining == 0 or (state ~= "unknown" and state ~= "revoked") then return end
    readinessRemaining = readinessRemaining - 1
    local job = {}
    readinessJob = job
    job.timer = C_Timer.NewTimer(readinessDelay, function()
        if readinessJob ~= job then return end
        readinessJob = nil
        RC.CheckEligibility()
        scheduleReadiness()
    end)
end

local function deactivate()
    RC.Presence.Stop("eligibility-lost")
    RC.RosterCapture.Stop()
    if scanJob then cancel(scanJob.timer) end
    cancel(commTicker)
    scanJob, commTicker = nil, nil
    for _, event in ipairs(craftingEvents) do unsubscribe(event) end
    for _, event in ipairs(displayEvents) do unsubscribe(event) end
    RC.ResetSync()
    craftingData, RC.guild, RC.player, RC.members, RC.names, RC.rosterReady = nil, nil, nil, nil, nil, false
    RC.UI.Deactivate()
    RC.HideLauncher()
    RC.InnkeeperGuild.Reset()
end

Access.Changed = function(state, previous, guild)
    if previous == "authorized" then
        deactivate()
        readinessRemaining = readinessLimit
    end
    if state ~= "authorized" then
        if state == "unauthorized" then cancelReadiness() else scheduleReadiness() end
        return
    end
    cancelReadiness()
    RC.guild, craftingData = guild, loadCraftingData(guild)
    RC.incompatible = craftingData == nil
    RC.RefreshLauncher()
    for _, event in ipairs(displayEvents) do subscribe(event) end
    if RC.incompatible then return end
    refreshMembership()
    RC.Announce()
    for _, event in ipairs(craftingEvents) do subscribe(event) end
    local generation = Access.Generation()
    commTicker = C_Timer.NewTicker(1.25, function()
        if Access.Allows(generation) then RC.Tick() end
    end)
    RC.Presence.Start()
    RC.RosterCapture.Start()
end

subscribe("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event, ...)
    local value = RC.Plain((...))
    if event == "ADDON_LOADED" then
        if value ~= addonName then return end
        unsubscribe(event)
        loaded = true
        for _, name in ipairs(identityEvents) do subscribe(name) end
        RC.CheckEligibility()
        scheduleReadiness()
        return
    end
    if event == "PLAYER_LOGOUT" then
        if Access.Allows() and RC.CheckEligibility(Access.Generation()) then
            saveUploadScope()
            RC.RosterCapture.PresenceReadNow()
            RC.Presence.Stop("logout")
        end
        ending = true
        cancelReadiness()
        Access.EndSession()
        return
    end
    if identityWake[event] then
        if event == "PLAYER_GUILD_UPDATE" and value ~= nil and value ~= "player" then return end
        if (event == "CLUB_ADDED" or event == "CLUB_REMOVED" or event == "CLUB_UPDATED")
            and not Access.IsRestrictedClub(value) then return end
        if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" or event == "CLUB_ADDED" then
            readinessRemaining = readinessLimit
        end
        local generation = Access.Generation()
        if not RC.CheckEligibility(nil, event, value) then scheduleReadiness() return end
        if generation == Access.Generation() and event ~= "CLUB_UPDATED" then refreshMembership() end
        if event == "PLAYER_ENTERING_WORLD" then
            RC.RefreshLauncher()
            RC.Presence.RosterUpdated()
        end
        if event == "GUILD_ROSTER_UPDATE" then RC.RosterCapture.RosterUpdated() end
        if not RC.incompatible and (event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_GUILD_UPDATE"
            or event == "GUILD_ROSTER_UPDATE") then scheduleScan(false) end
        if RC.InnkeeperGuild.Invalidate(event, ...) then RC.UI.Refresh(event) end
        return
    end
    if not Access.Allows() then return end
    if event == "CLUB_MEMBER_PRESENCE_UPDATED" then
        if Access.IsRestrictedClub(value) then RC.Presence.RosterUpdated() end
    elseif event == "CHAT_MSG_ADDON" then
        RC.Receive(...)
    elseif craftWake[event] then
        if event == "NEW_RECIPE_LEARNED" then
            scheduleScan(true, value)
        else
            scheduleScan(event ~= "SKILL_LINES_CHANGED" and event ~= "LEARNED_SPELL_IN_SKILL_LINE")
        end
    else
        if (event == "UNIT_LEVEL" or event == "UNIT_NAME_UPDATE") and value ~= "player" then return end
        if not RC.CheckEligibility(Access.Generation()) then return end
        if RC.InnkeeperGuild.Invalidate(event, ...) then RC.UI.Refresh(event) end
        if event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then RC.RefreshLauncher() end
    end
end)
