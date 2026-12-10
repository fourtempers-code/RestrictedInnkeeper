-- Simulated WoW UI interactions against the files and load order in the addon TOC.
local addonName = "RestrictedGuildInnkeeper"
local source = arg[1] or ("addon/" .. addonName)
local guildId = "505583991"
local now = 1796659450
local playerId = "Player-3101-0abcef02"
local otherId = "Player-3101-0abcef01"

local function client(saved, configure, addonSource)
    local state = { frames = {}, named = {}, events = {}, cursorX = 100, cursorY = 100, guild = true,
        guildName = "Restricted", clubId = tonumber(guildId), playerId = playerId, selfReady = true,
        roster = {}, requests = 0, screenWidth = 1920, screenHeight = 1080, timers = {},
        sent = {}, rosterReads = 0, recipeReads = 0, prefixRegistrations = 0, duplicateEvents = 0,
        clock = now, printed = {} }
    local mock = { RestrictedCraftingDB = saved, SlashCmdList = {}, UISpecialFrames = {}, time = function() return now end,
        date = os.date, Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } },
        Enum = { ClubType = { Guild = 0 } },
        RAID_CLASS_COLORS = { DRUID = { r = 1, g = 0.49, b = 0.04 } },
    }
    local methods = {}
    local function frame(kind, name, parent)
        assert(not name or not state.named[name], "duplicate frame " .. tostring(name))
        local region = setmetatable({ kind = kind, name = name, parent = parent, children = {}, scripts = {},
            hooks = {}, shown = true, enabled = true, text = "", width = 0, height = 0, value = 0, scale = 1 },
            { __index = methods })
        state.frames[#state.frames + 1] = region
        if name then state.named[name] = region end
        if parent then parent.children[#parent.children + 1] = region end
        return region
    end
    function methods:Fire(event, ...)
        if self.scripts[event] then self.scripts[event](self, ...) end
        for _, hook in ipairs(self.hooks[event] or {}) do hook(self, ...) end
    end
    function methods:SetScript(id, script) self.scripts[id] = script end
    function methods:HookScript(id, script)
        self.hooks[id] = self.hooks[id] or {}
        table.insert(self.hooks[id], script)
    end
    function methods:RegisterEvent(event)
        if state.events[event] then state.duplicateEvents = state.duplicateEvents + 1 end
        assert(not state.events[event], "duplicate event " .. event)
        state.events[event] = self
    end
    function methods:UnregisterEvent(event) state.events[event] = nil end
    function methods:CreateTexture() return frame("Texture", nil, self) end
    function methods:CreateFontString() return frame("FontString", nil, self) end
    function methods:SetSize(w, h) self.width, self.height = w, h end
    function methods:GetSize() return self.width, self.height end
    function methods:GetWidth() return self.width end
    function methods:GetHeight() return self.height end
    function methods:SetWidth(w) self.width = w end
    function methods:SetHeight(h) self.height = h end
    function methods:GetCenter() return self.x, self.y end
    function methods:GetParent() return self.parent end
    function methods:GetName() return self.name end
    function methods:SetPoint(...) self.point = { ... } end
    function methods:ClearAllPoints() self.point = nil end
    function methods:SetScale(scale) self.scale = scale end
    function methods:GetEffectiveScale() return self.scale end
    function methods:GetFrameLevel() return 1 end
    function methods:Show() self:SetShown(true) end
    function methods:Hide() self:SetShown(false) end
    function methods:IsShown() return self.shown end
    function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function methods:SetShown(shown)
        local wasVisible = self:IsVisible()
        self.shown = not not shown
        local visible = self:IsVisible()
        if not not wasVisible ~= not not visible then
            local event = visible and "OnShow" or "OnHide"
            local function propagate(parent)
                parent:Fire(event)
                if visible and not parent:IsVisible() then return end
                for _, child in ipairs(parent.children) do
                    if child:IsShown() then propagate(child) end
                end
            end
            propagate(self)
        end
    end
    function methods:SetFontString(label) self.fontString, self.text = label, label:GetText() end
    function methods:SetText(value)
        self.text = value
        if self.fontString then self.fontString:SetText(value) end
        if self.kind == "EditBox" then self:Fire("OnTextChanged", false) end
    end
    function methods:GetText() return self.text end
    function methods:GetStringHeight() return 13 * (1 + select(2, self.text:gsub("\n", ""))) end
    function methods:SetFocus() self.focus = true; self:Fire("OnEditFocusGained") end
    function methods:ClearFocus()
        if self.focus then self.focus = false; self:Fire("OnEditFocusLost") end
    end
    function methods:HasFocus() return self.focus end
    function methods:IsEnabled() return self.enabled end
    function methods:SetEnabled(enabled)
        self.enabled = enabled
        self:Fire(enabled and "OnEnable" or "OnDisable")
    end
    function methods:Disable() self:SetEnabled(false) end
    function methods:SetTexture(path) self.texture = path end
    function methods:SetAllPoints(target) self.cover = target or self.parent end
    function methods:SetTexCoord(...) self.textureCoordinates = { ... } end
    function methods:SetHighlightTexture(path)
        self.highlight = self:CreateTexture()
        self.highlight:SetTexture(path)
    end
    function methods:GetHighlightTexture() return self.highlight end
    function methods:GetScript(event) return self.scripts[event] end
    function methods:SetMinMaxValues(min, max) self.min, self.max = min, max end
    function methods:SetValue(value) self.value = value; self:Fire("OnValueChanged", value) end
    function methods:GetValue() return self.value end
    function methods:Click(mouse)
        assert(self:IsVisible() and self:IsEnabled(), "hidden or disabled button " .. self.text)
        self:Fire("OnMouseDown", mouse or "LeftButton")
        self:Fire("OnClick", mouse or "LeftButton")
    end
    for _, method in ipairs({ "SetFrameLevel", "SetFrameStrata", "SetClampedToScreen", "EnableMouse", "EnableMouseWheel",
        "RegisterForDrag", "RegisterForClicks", "SetColorTexture", "SetTextColor", "SetJustifyH", "SetJustifyV",
        "SetFontObject", "SetTextInsets", "SetMaxLetters", "SetAutoFocus", "SetScrollChild", "SetWordWrap", "SetNonSpaceWrap",
        "SetMaxLines", "SetVerticalScroll", "SetOrientation", "SetValueStep", "SetObeyStepOnDrag", "SetThumbTexture",
        "SetMultiLine", "HighlightText", "SetBlendMode", "SetAlpha" }) do methods[method] = function() end end

    mock.UIParent = frame("Frame", "UIParent")
    mock.UIParent:SetSize(state.screenWidth, state.screenHeight)
    mock.Minimap = frame("Frame", "Minimap", mock.UIParent)
    mock.Minimap:SetSize(140, 140)
    mock.Minimap.x, mock.Minimap.y = 300, 300
    mock.CreateFrame = frame
    mock.GetCursorPosition = function() return state.cursorX, state.cursorY end
    mock.GetServerTime = function() return state.clock end
    mock.GetTime = function() return state.clock - now + 100 end
    mock.IsLoggedIn = function() return true end
    mock.UnitGUID = function() return state.playerId end
    mock.UnitName = function() return "Bob", "Oakroot" end
    mock.UnitClass = function() return "Druid", "DRUID" end
    mock.UnitLevel = function() return 54 end
    mock.IsInGuild = function() return state.guild end
    mock.GetGuildInfo = function() if state.guild then return state.guildName, "Guild Member" end end
    mock.C_Club = {
        GetGuildClubId = function() return state.clubId end,
        GetMemberInfoForSelf = function(club)
            assert(club == state.clubId)
            if state.selfReady then return { isSelf = true, guid = state.selfGuid or state.playerId } end
        end,
        GetClubInfo = function(club)
            assert(club == state.clubId)
            return { clubType = 0, clubId = club, name = state.guildName, broadcast = state.broadcast }
        end,
    }
    mock.C_ChatInfo = {
        InChatMessagingLockdown = function() return state.locked end,
        RegisterAddonMessagePrefix = function(prefix)
            assert(prefix == "RSTRCRAFT1")
            state.prefixRegistrations = state.prefixRegistrations + 1
            return 0
        end,
        SendAddonMessage = function(prefix, text, channel)
            assert(prefix == "RSTRCRAFT1" and channel == "GUILD")
            state.sent[#state.sent + 1] = text
            return 0
        end,
    }
    mock.C_GuildInfo = { GuildRoster = function() state.requests = state.requests + 1 end }
    local function timer(kind, delay, callback)
        local handle = { kind = kind, delay = delay, callback = callback, cancelled = false }
        function handle:Cancel() self.cancelled = true end
        function handle:IsCancelled() return self.cancelled end
        state.timers[#state.timers + 1] = handle
        return handle
    end
    mock.C_Timer = {
        NewTicker = function(delay, callback) return timer("ticker", delay, callback) end,
        NewTimer = function(delay, callback) return timer("timer", delay, callback) end,
    }
    mock.GetProfessions = function() state.recipeReads = state.recipeReads + 1 end
    mock.print = function(message) state.printed[#state.printed + 1] = message end
    mock.GetGuildRosterInfo = function(index)
        state.rosterReads = state.rosterReads + 1
        local row = state.roster[index]
        if row then
            return unpack({ [1] = row.name, [2] = row.rank, [3] = row.rankIndex, [4] = row.level, [5] = row.class,
                [6] = row.zone, [7] = "private public note", [8] = "private officer note", [9] = row.online,
                [11] = row.classFile, [17] = row.guid }, 1, 17)
        end
    end
    mock.GetNumGuildMembers = function() return #state.roster end
    mock.GetGuildRosterLastOnline = function() return 0, 0, 2, 1 end
    local function closeMenu() state.menu, state.menuOwner = nil, nil end
    mock.MenuUtil = { CreateContextMenu = function(owner, create)
        local menu = {}
        state.menu, state.menuOwner = menu, owner
        create(owner, { CreateRadio = function(_, name, _, select) menu[name] = select end })
        return {
            GetOwnerRegion = function() if state.menu == menu then return owner end end,
            Close = function() if state.menu == menu then closeMenu() end end,
        }
    end }
    mock.GameTooltip = {
        SetOwner = function(_, owner) state.tooltipOwner = owner end,
        IsOwned = function(_, owner) return state.tooltipOwner == owner end,
        SetText = function(_, value) state.tooltipText = value end,
        AddLine = function(_, value) state.tooltipText = (state.tooltipText or "") .. value end,
        ClearLines = function() state.tooltipText = nil end,
        Show = function() state.tooltipVisible = true end,
        Hide = function() state.tooltipOwner, state.tooltipText, state.tooltipVisible = nil, nil, nil end,
    }
    for index = 1, 550 do
        local isDruid = index % 2 == 1
        state.roster[index] = { name = string.format("Character %03d", index), rank = isDruid and "Guild Member" or "Officer",
            level = (index - 1) % 60 + 1, rankIndex = isDruid and 5 or 2,
            class = isDruid and "Druid" or "Mage", classFile = isDruid and "DRUID" or "MAGE", online = index % 3 == 0,
            zone = "Dun Morogh", guid = string.format("Player-3101-%08x", index) }
    end
    state.roster[1].guid, state.roster[1].name = playerId, "Bob Oakroot"
    state.roster[2].guid, state.roster[2].name = otherId, "Alice Moonstone"
    state.fire = function(event, ...)
        local registered = assert(state.events[event], "missing event " .. event)
        registered:Fire("OnEvent", event, ...)
    end
    state.emit = function(event, ...)
        if state.events[event] then state.fire(event, ...) end
    end
    if configure then configure(state) end
    setmetatable(mock, { __index = _G })
    local namespace = {}
    local folder = addonSource or source
    local version
    mock.C_AddOns = { GetAddOnMetadata = function(name, field)
        assert(name == addonName)
        if field == "Version" then return version end
    end }
    for line in io.lines(folder .. "/" .. addonName .. ".toc") do
        version = line:match("^## Version:%s*(.-)%s*$") or version
        local file = line:match("^([%w_]+%.lua)%s*$")
        if file then setfenv(assert(loadfile(folder .. "/" .. file)), mock)(addonName, namespace) end
    end
    state.fire("ADDON_LOADED", addonName)
    state.emit("PLAYER_ENTERING_WORLD", true, false)
    return namespace, state, mock
end

local function found(state, kind, text)
    for _, item in ipairs(state.frames) do
        if item:IsVisible() and item.kind == kind and (not text or item.text == text) then return item end
    end
end

local function expect(state, kind, text) return assert(found(state, kind, text), kind .. " missing: " .. tostring(text)) end

local function fixture()
    local legacy = {}
    setfenv(assert(loadfile(arg[2] or "addon/fixtures/RestrictedGuildInnkeeper-1.1.1.lua")), legacy)()
    local save = legacy.RestrictedCraftingDB
    local recordedGuild = save.upload.guildId
    if recordedGuild ~= guildId then
        -- Reuse the older synthetic fixture with the candidate's canonical guild identity.
        save.guilds[guildId], save.guilds[recordedGuild] = save.guilds[recordedGuild], nil
        save.upload.guildId = guildId
    end
    return save
end

local function writeFixture(path, save)
    if not path then return end
    local function literal(value)
        if type(value) == "string" then return string.format("%q", value) end
        if type(value) ~= "table" then return tostring(value) end
        local fields = {}
        for key, item in pairs(value) do fields[#fields + 1] = "[" .. literal(key) .. "]=" .. literal(item) end
        table.sort(fields)
        return "{" .. table.concat(fields, ",") .. "}"
    end
    local output = assert(io.open(path, "w"))
    output:write("RestrictedCraftingDB = ", literal(save), "\n")
    output:close()
end

local function activeTickerCount(state)
    local count = 0
    for _, timer in ipairs(state.timers) do
        if timer.kind == "ticker" and not timer.cancelled then count = count + 1 end
    end
    return count
end

local function assertInactive(addon, state, env)
    assert(not addon.Eligibility.Allows() and addon.Eligibility.Context() == nil)
    assert(not addon.UI.IsVisible() and not addon.UISettings())
    local launcher, window = state.named.RestrictedInnkeeperMinimapButton, state.named.RestrictedInnkeeperFrame
    assert(not launcher or not launcher:IsShown())
    assert(not window or not window:IsShown())
    local reads, recipes, messages, requested = state.rosterReads, state.recipeReads, #state.sent, state.requests
    env.SlashCmdList.RESTRICTEDCRAFTING()
    for _, page in ipairs({ "", "overview", "roster", "verification", "crafting", "settings", "version", "invalid" }) do
        env.SlashCmdList.RESTRICTEDINNKEEPER(page)
    end
    assert(#state.printed == 0 and not addon.UI.Open("overview") and not addon.UI.Toggle("crafting"))
    local records = addon.Records()
    assert((not records or next(records) == nil) and not addon.Own())
    assert(not addon.SetOwn(true, {}) and not addon.ExportPage({ playerId }, 1))
    local guild = addon.InnkeeperGuild
    assert(guild.Character().name == nil and #guild.Roster().rows == 0)
    assert(guild.MOTD() == "unavailable" and not guild.RequestRoster())
    addon.Scan(true, { [100] = true })
    addon.Announce()
    addon.Receive("RSTRCRAFT1", "1|" .. guildId .. "|A|" .. otherId .. "|" .. now, "GUILD", "Alice Moonstone")
    addon.Tick()
    assert(state.rosterReads == reads and state.recipeReads == recipes and #state.sent == messages and state.requests == requested)
    assert(activeTickerCount(state) == 0 and not state.events.CHAT_MSG_ADDON and not state.events.NEW_RECIPE_LEARNED)
end

if arg[5] then
    local file = fixture()
    file.innkeeperUI = { showMinimap = false, minimapAngle = 147 }
    local previous, previousState = client(file, nil, arg[5])
    assert(previous.AddonVersion() == "1.2.0-rc.5" and previous.prefix == "RSTRCRAFT1")
    previousState.fire("PLAYER_LOGOUT")
    local priorRecipes = file.guilds[guildId].records[playerId].professions
    assert(priorRecipes[1].recipes[1].id == 100 and file.upload.eligibleGuids[playerId])

    local upgraded, upgradedState, upgradedEnv = client(file)
    assert(upgraded.AddonVersion() == "1.2.1-beta.1" and upgraded.prefix == previous.prefix)
    assert(upgraded.Own().sharing and upgraded.Own().professions[1].recipes[1].id == 100)
    assert(not upgradedState.named.RestrictedInnkeeperMinimapButton:IsShown())
    assert(upgraded.UISettings().minimapAngle == 147)
    assert(not upgraded.Presence.Active() and file.presenceCollectorEnabled ~= true)
    upgradedEnv.SlashCmdList.RESTRICTEDINNKEEPER("version")
    assert(upgradedState.printed[#upgradedState.printed] == "RestrictedInnkeeper 1.2.1-beta.1")
    upgradedState.fire("PLAYER_LOGOUT")
    assert(file.upload.eligibleGuids[playerId])

    local reverted, revertedState = client(file, nil, arg[5])
    assert(reverted.AddonVersion() == "1.2.0-rc.5")
    assert(reverted.Own().sharing and reverted.Own().professions[1].recipes[1].id == 100)
    assert(reverted.UISettings().minimapAngle == 147)
    assert(not revertedState.named.RestrictedInnkeeperMinimapButton:IsShown())
    local nonmember, nonmemberState, nonmemberEnv = client(file, function(s) s.guild = false end)
    assertInactive(nonmember, nonmemberState, nonmemberEnv)
    print("PASS RC5 to Beta and rollback preserve recipe, upload metadata, preferences and member gating")
end

if arg[6] then
    local _, demo, env = client(fixture(), function(s)
        for index = #s.roster, 9, -1 do s.roster[index] = nil end
    end)
    env.SlashCmdList.RESTRICTEDINNKEEPER("overview")
    demo.fire("GUILD_MOTD", "Guild run tonight\nBring potions")
    local output = assert(io.open(arg[6], "w"))
    for _, page in ipairs({ "overview", "roster", "crafting" }) do
        env.SlashCmdList.RESTRICTEDINNKEEPER(page)
        output:write("[", page, "]\n")
        for _, region in ipairs(demo.frames) do
            if region:IsVisible() and region.text ~= "" then
                output:write(region.kind, "\t", region.text:gsub("\n", "\\n"), "\n")
            end
        end
    end
    output:close()
end

local addon, state, wow = client()
local launcher = assert(state.named.RestrictedInnkeeperMinimapButton)
assert(not state.named.RestrictedInnkeeperFrame and #wow.UISpecialFrames == 0)
local face, highlight = nil, launcher:GetHighlightTexture()
for _, region in ipairs(launcher.children) do
    if region ~= highlight and region.texture and region.texture:find("MinimapEmblem", 1, true) then face = region end
end
assert(face and highlight and face.texture == highlight.texture and addon.EmblemTexture:find("GuildEmblem", 1, true))
assert(launcher:GetWidth() == 34 and launcher:GetHeight() == 34)
for _, region in ipairs({ face, highlight }) do
    assert(region.cover == launcher and table.concat(region.textureCoordinates, ",") == "0,1,0,1")
end
local texture = assert(io.open(source .. "/Media/MinimapEmblem.tga", "rb"))
local asset = texture:read("*a")
texture:close()
assert(#asset == 18 + 128 * 128 * 4 and asset:byte(3) == 2)
assert(asset:byte(13) == 128 and asset:byte(15) == 128 and asset:byte(17) == 32 and asset:byte(18) == 8)
local function alpha(x, y) return asset:byte(22 + 4 * (y * 128 + x)) end
for y = 0, 127 do
    for x = 0, 127 do
        assert(alpha(x, y) == alpha(127 - x, y) and alpha(x, y) == alpha(x, 127 - y))
    end
end
assert(alpha(0, 0) == 0 and alpha(63, 63) == 255 and alpha(63, 4) > 0 and alpha(63, 3) == 0)
launcher:Click()
local window = assert(state.named.RestrictedInnkeeperFrame)
assert(addon.UI.IsPage("overview") and wow.UISpecialFrames[1] == window:GetName())
assert(expect(state, "Button", "Overview").innkeeperSelected)
launcher:Click()
assert(not addon.UI.IsVisible())
launcher:Click("RightButton")
assert(addon.UI.IsPage("settings") and not expect(state, "Button", "Overview").innkeeperSelected)
assert(expect(state, "Button", "Settings").innkeeperSelected)
for _ = 1, 4 do launcher:Click(); launcher:Click() end
assert(state.named.RestrictedInnkeeperFrame == window and #wow.UISpecialFrames == 1)
expect(state, "Button", "X"):Click()
assert(not addon.UI.IsVisible())
print("PASS singleton navigation, close and Escape registration, and centered launcher face and hover mask")

launcher:Click("RightButton")
state.cursorX, state.cursorY = 300, 380
launcher:Fire("OnDragStart")
launcher:Fire("OnUpdate")
launcher:Fire("OnDragStop")
assert(addon.UISettings().minimapAngle == 90 and launcher.scripts.OnUpdate == nil)
local grip
for _, child in ipairs(window.children) do if child.scripts.OnDragStart then grip = child end end
assert(grip)
grip:Fire("OnDragStart")
state.cursorX, state.cursorY = 5000, 5000
grip:Fire("OnDragStop")
assert(addon.UISettings().windowX < 1 and addon.UISettings().windowY < 1)
wow.UIParent:SetSize(650, 414)
state.fire("DISPLAY_SIZE_CHANGED")
assert(window:GetWidth() * window.scale <= 650 and window:GetHeight() * window.scale <= 414)
expect(state, "Button", "Hide Minimap Button"):Click()
assert(not launcher:IsShown())
local saved = wow.RestrictedCraftingDB
saved.extra = { keep = true }
local reopened, reload, newer = client(saved)
assert(not reload.named.RestrictedInnkeeperMinimapButton:IsShown() and reopened.UISettings().minimapAngle == 90)
assert(reopened.UISettings().windowX == addon.UISettings().windowX and newer.RestrictedCraftingDB.extra.keep)
assert(newer.SLASH_RESTRICTEDCRAFTING1 == "/restrictedcraft" and newer.SLASH_RESTRICTEDCRAFTING2 == "/rcraft")
newer.SlashCmdList.RESTRICTEDCRAFTING()
assert(reopened.UI.IsPage("crafting"))
newer.SlashCmdList.RESTRICTEDCRAFTING()
assert(not reopened.UI.IsVisible())
newer.SlashCmdList.RESTRICTEDINNKEEPER("settings")
expect(reload, "Button", "Center Main Window"):Click()
assert(reopened.UISettings().windowX == nil and reopened.UISettings().windowY == nil)
expect(reload, "Button", "Reset Minimap Position"):Click()
expect(reload, "Button", "Show Minimap Button"):Click()
assert(reload.named.RestrictedInnkeeperMinimapButton:IsShown() and reopened.UISettings().minimapAngle == 210)
local sanitized = client({ schema = 1, guilds = {}, innkeeperUI = { showMinimap = "yes", minimapAngle = 0/0, windowX = 4 } })
assert(sanitized.UISettings().showMinimap and sanitized.UISettings().minimapAngle == 210 and not sanitized.UISettings().windowX)
print("PASS minimap drag, hidden state and slash access, clamped window, scaled bounds, and layout persistence")

wow.SlashCmdList.RESTRICTEDINNKEEPER("overview")
expect(state, "FontString", "Bob Oakroot")
expect(state, "FontString", "Druid  /  Level 54")
expect(state, "FontString", "Guild: Restricted  /  Rank: Guild Member")
expect(state, "FontString", "Waiting for the current guild message.")
state.fire("GUILD_MOTD", "Guild run tonight\nBring potions")
expect(state, "FontString", "Guild run tonight\nBring potions")
assert(found(state, "FontString", "Live"))
state.fire("GUILD_MOTD", "")
expect(state, "FontString", "No guild message of the day is set.")
state.locked = true
state.fire("PLAYER_REGEN_DISABLED")
expect(state, "FontString", "Waiting for the current guild message.")
state.locked = false
state.fire("PLAYER_REGEN_ENABLED")
expect(state, "FontString", "No guild message of the day is set.")
expect(state, "Button", "Verification Information"):Click()
expect(state, "FontString", "In-game Verification Coming Soon")
assert(addon.UI.IsPage("verification") and state.requests == 1) -- authorized startup requests the roster once
print("PASS character summary, live and empty MOTD, unavailable and restricted states, and verification placeholder")

wow.SlashCmdList.RESTRICTEDINNKEEPER("roster")
expect(state, "FontString", "550 of 550 characters")
assert(state.requests == 1)
expect(state, "Button", "Refresh Roster"):Click()
assert(state.requests == 1)
local rowCount = #state.frames
local bar = expect(state, "Slider")
bar:SetValue(540)
assert(#state.frames == rowCount)
local search = expect(state, "EditBox")
search:SetText("ALICE")
expect(state, "FontString", "1 of 550 characters")
for _, row in ipairs(state.frames) do
    if row:IsVisible() and row.entry and row.entry.name == "Alice Moonstone" then row:Click() end
end
expect(state, "FontString", "Zone: Dun Morogh  /  Last online: 2 days, 1 hour ago")
for _, region in ipairs(state.frames) do assert(not region.text:find("private officer note", 1, true)) end
expect(state, "Button", "Clear"):Click()
expect(state, "Button", "All Classes"):Click()
state.menu.Mage()
expect(state, "FontString", "275 of 550 characters")
expect(state, "Button", "All Ranks"):Click()
state.menu.Officer()
expect(state, "Button", "Any Status"):Click()
state.menu.Online()
expect(state, "FontString", "91 of 550 characters")
expect(state, "Button", "Clear"):Click()
expect(state, "Button", "Level"):Click()
expect(state, "Button", "Level (+)"):Click()
expect(state, "Button", "Level (-)")
table.remove(state.roster, 550)
state.fire("GUILD_ROSTER_UPDATE")
expect(state, "FontString", "549 of 549 characters")
state.guild = false
state.fire("PLAYER_GUILD_UPDATE", "player")
assert(not addon.UI.IsVisible() and not launcher:IsShown())
print("PASS roster row reuse, search, three filters, sorting, details privacy, refresh throttle and guild departure")

do
    local file = fixture()
    writeFixture(arg[4], file)
    assert(file.schema == 1 and file.innkeeperUI == nil)
    local previous = file.guilds[guildId].records[playerId]
    local oldRecipeTime = previous.updatedAt
    assert(previous.sharing and #previous.professions[1].recipes > 0)
    local upgraded, migration, upgradedEnv = client(file)
    assert(upgraded.Own().sharing and upgraded.Own().updatedAt == oldRecipeTime)
    upgradedEnv.SlashCmdList.RESTRICTEDCRAFTING()
    expect(migration, "Button", "Disable sharing")
    expect(migration, "Button", "Prepare guild export"):Click()
    local exported = expect(migration, "EditBox")
    assert(exported.text:find("restricted-crafting-v1", 1, true) and exported:HasFocus())
    upgraded.UI.Open("overview")
    assert(not exported:HasFocus())
    expect(migration, "Button", "Professions & Crafting"):Click()
    assert(exported:IsVisible() and exported.text:find("restricted-crafting-v1", 1, true))
    migration.fire("PLAYER_LOGOUT")
    assert(file.upload and file.upload.eligibleGuids[playerId] and file.schema == 1)
    writeFixture(arg[3], file)
    print("PASS legacy save migration, recipe export, focus and page retention, and SavedVariables upload scope")
end

do
    local cases = {
        { status = "unauthorized", configure = function(s) s.guild = false end },
        { status = "unauthorized", configure = function(s) s.guildName = "Restricted Allies" end },
        { status = "unauthorized", configure = function(s) s.clubId = 502222222 end },
        { status = "unknown", configure = function(s) s.guild = nil end },
        { status = "unknown", configure = function(s) s.guildName = nil end },
        { status = "unknown", configure = function(s) s.clubId = nil end },
        { status = "unknown", configure = function(s) s.selfReady = false end },
        { status = "unknown", configure = function(s) s.selfGuid = otherId end },
        { status = "unknown", configure = function(s) s.playerId = nil end },
    }
    for _, case in ipairs(cases) do
        local file = fixture()
        file.innkeeperUI = { showMinimap = true, minimapAngle = 147 }
        local upload, prefs, record = file.upload, file.innkeeperUI, file.guilds[guildId].records[playerId]
        local blocked, blockedState, blockedEnv = client(file, case.configure)
        assert(blocked.Eligibility.State() == case.status)
        assertInactive(blocked, blockedState, blockedEnv)
        blockedState.emit("GUILD_MOTD", "stale message from a previous character")
        blockedState.emit("NEW_RECIPE_LEARNED", 100)
        blockedState.emit("PLAYER_LOGOUT")
        assert(not blockedState.named.RestrictedInnkeeperMinimapButton and not blockedState.named.RestrictedInnkeeperFrame)
        assert(blockedState.prefixRegistrations == 0 and blockedState.rosterReads == 0)
        assert(file.upload == upload and file.innkeeperUI == prefs and file.guilds[guildId].records[playerId] == record)
    end
    print("PASS fail-closed startup for unguilded, lookalike, same-name different club, missing and wrong self data")
end

do
    local delayed, delayedState, delayedEnv = client(fixture(), function(s)
        s.guildName, s.clubId, s.selfReady = nil, nil, false
    end)
    delayedState.emit("GUILD_MOTD", "arrived during unconfirmed login")
    delayedState.fire("GUILD_ROSTER_UPDATE")
    delayedState.guildName, delayedState.clubId = "Restricted", tonumber(guildId)
    delayedState.emit("INITIAL_CLUBS_LOADED")
    assertInactive(delayed, delayedState, delayedEnv)
    delayedState.selfReady = true
    delayedState.fire("GUILD_ROSTER_UPDATE")
    assert(delayed.Eligibility.State() == "authorized" and delayed.Eligibility.Context().guid == playerId)
    assert(delayedState.named.RestrictedInnkeeperMinimapButton:IsShown() and activeTickerCount(delayedState) > 0)
    assert(delayed.InnkeeperGuild.MOTD() == "unavailable")
    local launcher = delayedState.named.RestrictedInnkeeperMinimapButton
    local timerCount = activeTickerCount(delayedState)
    local generation = delayed.Eligibility.Generation()
    for _ = 1, 3 do
        delayedState.fire("PLAYER_GUILD_UPDATE", "player")
        delayedState.fire("GUILD_ROSTER_UPDATE")
    end
    assert(delayed.Eligibility.Allows(generation) and activeTickerCount(delayedState) == timerCount)
    assert(delayedState.named.RestrictedInnkeeperMinimapButton == launcher and delayedState.events.CHAT_MSG_ADDON)
    assert(delayedState.duplicateEvents == 0)
    delayedState.fire("GUILD_MOTD", "Currently confirmed MOTD")
    delayedEnv.SlashCmdList.RESTRICTEDINNKEEPER("overview")
    expect(delayedState, "FontString", "Currently confirmed MOTD")
    print("PASS out-of-order guild events, late native self confirmation, and single activation")
end

do
    local file = fixture()
    local accepted, acceptedState = client(file)
    local original = file.guilds[guildId].records[playerId]
    assert(accepted.Own().updatedAt == original.updatedAt and original.sharing and #original.professions[1].recipes > 0)
    acceptedState.fire("PLAYER_LOGOUT")
    local upload, prefs = file.upload, file.innkeeperUI
    for _, inGuild in ipairs({ false, true }) do
        local alt, altState, altEnv = client(file, function(s)
            s.playerId, s.guild, s.guildName, s.clubId = "Player-3101-00100000", inGuild, "Neighbor", 7000
        end)
        assertInactive(alt, altState, altEnv)
        altState.emit("PLAYER_LOGOUT")
        assert(file.upload == upload and file.innkeeperUI == prefs and file.guilds[guildId].records[playerId] == original)
    end
    local returned, returnedState, returnedEnv = client(file)
    assert(returned.Eligibility.State() == "authorized" and returned.Own().updatedAt == original.updatedAt)
    returnedEnv.SlashCmdList.RESTRICTEDCRAFTING()
    expect(returnedState, "Button", "Disable sharing")
    assert(returned.ExportPage({ playerId }, 1):find("Elixir of Steel", 1, true))
    print("PASS same-account character switching, delayed upload metadata, and intact crafting after returning")
end

do
    local file = fixture()
    local active, activeState, activeEnv = client(file)
    local generation = active.Eligibility.Generation()
    local activeTicks = activeTickerCount(activeState)
    local launcher = activeState.named.RestrictedInnkeeperMinimapButton
    activeState.fire("GUILD_MOTD", "Private MOTD now visible")
    activeEnv.SlashCmdList.RESTRICTEDINNKEEPER("overview")
    local motd = expect(activeState, "FontString", "Private MOTD now visible")
    activeEnv.SlashCmdList.RESTRICTEDINNKEEPER("roster")
    expect(activeState, "Button", "All Ranks"):Click()
    local retainedMenuAction = assert(activeState.menu.Officer)
    local retainedRow
    for _, item in ipairs(activeState.frames) do
        if item.entry and item.entry.name == "Alice Moonstone" then retainedRow = item break end
    end
    assert(retainedRow)
    retainedRow:Click()
    retainedRow:Fire("OnEnter")
    assert(activeState.tooltipVisible)
    activeEnv.SlashCmdList.RESTRICTEDCRAFTING()
    local prepare = expect(activeState, "Button", "Prepare guild export")
    prepare:Click()
    local export = expect(activeState, "EditBox")
    local window = activeState.named.RestrictedInnkeeperFrame
    assert(export.text:find("Elixir of Steel", 1, true) and export:HasFocus())
    launcher:Fire("OnEnter")
    assert(activeState.tooltipVisible and activeState.tooltipOwner == launcher)
    activeState.fire("NEW_RECIPE_LEARNED", 123)
    active.Receive("RSTRCRAFT1", "1|" .. guildId .. "|A|" .. otherId .. "|" .. now, "GUILD", "Alice Moonstone")
    local pending, oldTicker, oldRosterTicker, oldRosterJob
    for _, handle in ipairs(activeState.timers) do
        if handle.kind == "timer" and handle.delay == 0.8 and not handle.cancelled then pending = handle end
        if handle.kind == "ticker" and handle.delay == 1.25 and not handle.cancelled then oldTicker = handle end
        if handle.kind == "ticker" and handle.delay == 900 and not handle.cancelled then oldRosterTicker = handle end
        if handle.kind == "timer" and handle.delay == 2 and not handle.cancelled then oldRosterJob = handle end
    end
    assert(pending and oldTicker and oldRosterTicker and oldRosterJob and #active.sync.controls > 0)

    activeState.fire("CLUB_REMOVED", tonumber(guildId))
    -- The native getters can still report old membership when the removal event arrives.
    activeState.fire("PLAYER_GUILD_UPDATE", "player")
    assert(active.Eligibility.State() == "revoked" and not active.Eligibility.Allows(generation))
    assertInactive(active, activeState, activeEnv)
    assert(pending.cancelled and oldTicker.cancelled and oldRosterTicker.cancelled and oldRosterJob.cancelled
        and #active.sync.controls == 0)
    assert(export.text == "" and not export:HasFocus() and not motd.text:find("Private MOTD", 1, true))
    assert(retainedRow.entry == nil and not activeState.tooltipVisible and activeState.menu == nil)
    window:Show()
    launcher:Show()
    launcher:Fire("OnEnter")
    launcher:Fire("OnClick", "RightButton")
    prepare:Fire("OnClick", "LeftButton")
    retainedRow:Fire("OnClick", "LeftButton")
    retainedMenuAction()
    assert(not window:IsShown() and not launcher:IsShown() and not activeState.tooltipVisible and export.text == "")
    activeState.emit("GUILD_MOTD", "Revoked session event")
    activeState.fire("CLUB_ADDED", tonumber(guildId))
    assert(active.Eligibility.State() == "authorized" and active.Eligibility.Generation() ~= generation)
    assert(launcher:IsShown() and activeTickerCount(activeState) == activeTicks and not window:IsShown())
    assert(active.InnkeeperGuild.MOTD() == "unavailable")
    local beforeReads, beforeSends, beforeRosterReads = activeState.recipeReads, #activeState.sent, activeState.rosterReads
    activeState.clock = activeState.clock + 20
    -- A mocked event already queued by the client can still try to call a cancelled handle.
    pending.callback(pending)
    oldTicker.callback(oldTicker)
    oldRosterTicker.callback(oldRosterTicker)
    oldRosterJob.callback(oldRosterJob)
    assert(activeState.recipeReads == beforeReads and #activeState.sent == beforeSends
        and activeState.rosterReads == beforeRosterReads and file.rosterSnapshot == nil)
    assert(active.Own().sharing and file.guilds[guildId].records[playerId].professions[1].recipes[1].id == 100)
    activeEnv.SlashCmdList.RESTRICTEDINNKEEPER("roster")
    assert(active.UI.IsPage("roster") and activeState.named.RestrictedInnkeeperFrame == window)
    print("PASS removal fence, rejoin, stale callbacks and menus, and cleared MOTD, roster and export presentation")
end

do
    local active, activeState, activeEnv = client(fixture())
    local generation = active.Eligibility.Generation()
    activeEnv.SlashCmdList.RESTRICTEDINNKEEPER("overview")
    activeState.fire("GUILD_MOTD", "Before the unavailable interval")
    activeState.guildName = nil
    activeState.fire("PLAYER_GUILD_UPDATE", "player")
    assert(active.Eligibility.State() == "revoked" and not active.Eligibility.Allows(generation))
    assertInactive(active, activeState, activeEnv)
    activeState.guildName = "Restricted"
    activeState.fire("GUILD_ROSTER_UPDATE")
    assert(active.Eligibility.State() == "authorized" and active.InnkeeperGuild.MOTD() == "unavailable")
    assert(active.Own().sharing and activeState.named.RestrictedInnkeeperMinimapButton:IsShown())
    print("PASS temporary unknown membership suspends access and recovers without reload or cached MOTD")
end

do
    local _, state, env = client(fixture(), function(input)
        input.roster[1].online = true
    end)
    local file = env.RestrictedCraftingDB
    local function runNewestTimer(delay)
        for index = #state.timers, 1, -1 do
            local handle = state.timers[index]
            if not handle.cancelled and handle.kind == "timer" and handle.delay == delay then
                handle.cancelled = true
                state.clock = state.clock + delay
                handle.callback(handle)
                return
            end
        end
        error("Missing timer at " .. delay)
    end
    assert(file.presence == nil)
    env.SlashCmdList.RESTRICTEDINNKEEPER("presence on")
    local timerCount = #state.timers
    state.fire("CLUB_MEMBER_PRESENCE_UPDATED", 9999, {}, true)
    assert(#state.timers == timerCount)
    runNewestTimer(2)
    local records = file.presence.records
    assert(records[1].kind == "start")
    state.roster[2].online = true
    state.fire("CLUB_MEMBER_PRESENCE_UPDATED", tonumber(guildId), {}, true)
    runNewestTimer(5)
    runNewestTimer(3)
    assert(records[#records - 1].kind == "online" and records[#records].kind == "confirm")
    state.fire("PLAYER_LOGOUT")
    assert(records[#records].kind == "stop" and file.guilds[guildId] and file.upload)
    assert(not state.events.CLUB_MEMBER_PRESENCE_UPDATED)
    print("PASS opt-in command, scoped native presence event, expiry of event handlers and normal SavedVariables logout")
end
