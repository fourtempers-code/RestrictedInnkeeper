local guildId = "505583991"
local alice = "Player-3101-0abcef01"
local bob = "Player-3101-0abcef02"
local roster = { { "Alice Moonstone-ShardPvE", alice }, { "Bob Oakroot-ShardPvE", bob } }
local base = 1796659200
local addonName = "RestrictedGuildInnkeeper"
local addonPath = arg[1] or ("addon/" .. addonName)

local function client(guid, name, saved, path)
    local state = { now = base, sent = {}, timers = {}, own = true, roster = roster, guild = "Restricted", ready = true }
    local namespace, mock = {}, { RestrictedCraftingDB = saved, SlashCmdList = {}, date = os.date, time = os.time }
    mock.GetServerTime = function() return state.now end
    mock.GetTime = function() return state.now - base + 100 end
    mock.UnitGUID = function() return guid end
    mock.IsLoggedIn = function() return true end
    mock.UnitName = function() return name:match("^(%S+) (.+)$") end
    mock.GetNormalizedRealmName = function() return "ShardPvE" end
    mock.IsInGuild = function() return state.guild ~= nil end
    mock.GetGuildInfo = function() return state.guild end
    mock.C_Club = {
        GetGuildClubId = function() return tonumber(guildId) end,
        GetMemberInfoForSelf = function() return { isSelf = true, guid = guid } end,
    }
    mock.GetNumGuildMembers = function() return #state.roster end
    mock.GetGuildRosterInfo = function(index)
        local entry = state.roster[index]
        return unpack({ [1] = entry[1], [17] = entry[2] }, 1, 17)
    end
    mock.GetProfessions = function() return 1, nil, 2 end
    mock.GetProfessionInfo = function(index)
        if index == 1 then return "Alchemy", nil, 225, 300, nil, nil, 171 end
        return "Cooking", nil, 45, 75, nil, nil, 185
    end
    mock.C_TradeSkillUI = {
        IsTradeSkillReady = function() return state.ready end,
        IsTradeSkillLinked = function() return not state.own end,
        GetBaseProfessionInfo = function() return { professionID = 171 } end,
        GetAllRecipeIDs = function() return state.ids or { 100, 200, 300 } end,
        GetRecipeInfo = function(id)
            if id == 100 then return { name = 'Elixir of Steel; 60% "Bright"', learned = true } end
            if id == 200 then return { name = "Unused formula", learned = false } end
            return { name = "Bright Crystal", learned = true, isDummyRecipe = id == 300 }
        end,
        GetRecipeItemLink = function(id) return "|Hitem:" .. (id + 1) .. "|h[Crafted Potion]|h" end,
        GetProfessionInfoByRecipeID = function() return { professionID = 171 } end,
    }
    -- A reversible text stand-in isolates the simulated transport from native codecs.
    mock.C_EncodingUtil = {
        EncodeBase64 = function(value) return (value:gsub(".", function(byte) return string.format("%02x", byte:byte()) end)) end,
        DecodeBase64 = function(value) return (value:gsub("(%x%x)", function(code) return string.char(tonumber(code, 16)) end)) end,
    }
    mock.C_ChatInfo = {
        RegisterAddonMessagePrefix = function(prefix) assert(prefix == "RSTRCRAFT1") return 0 end,
        InChatMessagingLockdown = function() return state.lockdown == true end,
        SendAddonMessage = function(prefix, message, channel)
            assert(prefix == "RSTRCRAFT1" and channel == "GUILD" and #message <= 255)
            state.sent[#state.sent + 1] = message
            return 0
        end,
    }
    mock.C_Timer = {
        NewTimer = function(_, callback) state.timers[#state.timers + 1] = callback return { Cancel = function() end } end,
        NewTicker = function() return { Cancel = function() end } end,
    }
    mock.CreateFrame = function()
        return { RegisterEvent = function() end, UnregisterEvent = function() end,
            SetScript = function(self, script, callback)
                assert(script == "OnEvent")
                state.event = function(...) callback(self, ...) end
            end }
    end
    setmetatable(mock, { __index = _G })
    path = path or addonPath
    for line in io.lines(path .. "/" .. addonName .. ".toc") do
        local file = line:match("^([%w_]+%.lua)%s*$")
        if file then
            local chunk = assert(loadfile(path .. "/" .. file))
            setfenv(chunk, mock)(addonName, namespace)
        end
    end
    state.event("ADDON_LOADED", addonName)
    state.event("PLAYER_ENTERING_WORLD", true, false)
    return namespace, state, mock
end

local first, one = client(alice, "Alice Moonstone")
local second, two, secondEnv = client(bob, "Bob Oakroot", nil, arg[2])
secondEnv.GetNormalizedRealmName = function() return nil end
assert(second.Player().realm == "")
assert(first.Own() == nil and second.Own() == nil)
first.Scan(true)
first.Tick()
assert(#one.sent == 0 and first.Records()[alice] == nil)
assert(first.SetOwn(true, {}))
one.own = false
first.Scan(true)
assert(#first.Own().professions == 2 and not first.Own().professions[1].complete)
one.own = true
first.Scan(true)
local alchemy = first.Own().professions[1]
assert(alchemy.skill == 225 and alchemy.complete and #alchemy.recipes == 1 and alchemy.recipes[1].itemId == 101)
assert(#first.Own().professions[2].recipes == 0 and not first.Own().professions[2].complete)
first.Scan(false, { [400] = true })
assert(#first.Own().professions[1].recipes == 2 and not first.Own().professions[1].complete)
first.Scan(true)
assert(#first.Own().professions[1].recipes == 1 and first.Own().professions[1].complete)
print("PASS default opt-out, profession index holes, linked-window rejection and learned recipe events")

one.now = base + 10
two.now = one.now
one.lockdown = true
first.Tick()
assert(#one.sent == 0)
one.lockdown = false
first.Tick()
local announcement = one.sent[1]
assert(announcement and announcement:find("|A|", 1, true))
second.Receive("DifferentPrefix", announcement, "GUILD", "Alice Moonstone")
second.Receive(second.prefix, announcement, "PARTY", "Alice Moonstone")
second.Receive(second.prefix, announcement, "GUILD", "Unknown Person")
second.Receive(second.prefix, announcement, "GUILD", "Bob Oakroot")
second.Tick()
assert(#two.sent == 0)
second.Receive(second.prefix, announcement, "GUILD", "Alice Moonstone")
second.Tick()
local request = two.sent[1]
assert(request and request:find("|Q|", 1, true))
first.Receive(first.prefix, request, "GUILD", "Bob Oakroot")
for offset = 11, 40 do
    one.now = base + offset
    first.Tick()
end
assert(#one.sent >= 4)
local final = #one.sent
two.now = one.now
second.Receive(second.prefix, one.sent[2]:gsub("|D|", "|D|invalid"), "GUILD", "Alice Moonstone")
for index = final, 3, -1 do
    second.Receive(second.prefix, one.sent[index], "GUILD", "Alice Moonstone")
    second.Receive(second.prefix, one.sent[index], "GUILD", "Alice Moonstone")
end
assert(second.Records()[alice] == nil)
second.Receive(second.prefix, one.sent[2], "GUILD", "Alice Moonstone")
assert(second.Records()[alice].professions[1].recipes[1].name == 'Elixir of Steel; 60% "Bright"')
assert(second.Own() == nil)
print("PASS guild-only transfer, prefix and sender verification, lockdown, malformed chunks, out-of-order buffered completion and duplicate delivery")

local function copySave(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, entry in pairs(value) do copy[key] = copySave(entry) end
    return copy
end

local restored, three = client(bob, "Bob Oakroot", copySave(secondEnv.RestrictedCraftingDB))
assert(restored.Records()[alice].sharing)
assert(restored.SetOwn(true, {}))
restored.Scan(false)
assert(restored.Records()[alice].professions[1].recipes[1].id == 100)
assert(restored.Own().guid == bob and restored.Own().professions[1].recipes[1] == nil)
local json, nextPage, count = restored.ExportPage({ alice, bob }, 1)
assert(count == 2 and nextPage == nil)
assert(json:find('"schema":"restricted-crafting-v1"', 1, true))
assert(json:find('"characterGuid":"' .. bob .. '"', 1, true))
assert(json:find('Elixir of Steel; 60% \\"Bright\\"', 1, true))
local newestVersion = math.max(restored.Records()[alice].updatedAt, restored.Own().updatedAt)
assert(json:find('"exportedAt":' .. newestVersion, 1, true))
print("PASS recovery from SavedVariables, isolated characters and importer envelope")

one.now = base + 100
two.now = one.now
assert(first.SetOwn(false, {}))
first.Tick()
second.Receive(second.prefix, one.sent[#one.sent], "GUILD", "Alice Moonstone")
second.Tick()
first.Receive(first.prefix, two.sent[#two.sent], "GUILD", "Bob Oakroot")
for offset = 101, 110 do
    one.now = base + offset
    first.Tick()
end
two.now = one.now
second.Receive(second.prefix, one.sent[#one.sent], "GUILD", "Alice Moonstone")
assert(not second.Records()[alice].sharing and #second.Records()[alice].professions == 0)
for index = 2, final do second.Receive(second.prefix, one.sent[index], "GUILD", "Alice Moonstone") end
assert(not second.Records()[alice].sharing)
local withdrawal = assert(second.ExportPage({ alice }, 1))
assert(withdrawal:find('"sharing":false,"professions":[]', 1, true))
three.roster = { roster[2] }
three.event("GUILD_ROSTER_UPDATE")
local _, _, remaining = restored.ExportPage({ alice, bob }, 1)
assert(remaining == 1)
print("PASS opt-out withdrawal, old-state replay rejection and departed member filtering")

assert(second.Own() == nil and second.SetOwn(true, {}))
two.event("PLAYER_LOGOUT")
local saved = secondEnv.RestrictedCraftingDB
local upload = assert(saved.upload)
assert(upload.guildId == guildId and upload.guildName == "Restricted" and upload.characterGuid == bob)
assert(upload.eligibleGuids[alice] and upload.eligibleGuids[bob])
assert(saved.guilds[guildId].records[alice].sharing == false and #saved.guilds[guildId].records[alice].professions == 0)
local nextLogin, four = client(bob, "Bob Oakroot", saved)
assert(saved.upload == upload and nextLogin.Records()[alice].sharing == false)
four.roster = { roster[2] }
four.event("GUILD_ROSTER_UPDATE")
four.event("PLAYER_LOGOUT")
assert(saved.upload.eligibleGuids[bob] and not saved.upload.eligibleGuids[alice])
local lastEligibleUpload = saved.upload
local lost, lostState = client(bob, "Bob Oakroot", saved)
lostState.guild = nil
lostState.event("PLAYER_GUILD_UPDATE", "player")
lostState.event("PLAYER_LOGOUT")
assert(saved.upload == lastEligibleUpload and not lost.ExportPage({ alice, bob }, 1))
print("PASS eligible upload scope, preserved withdrawals, and unchanged last eligible upload on guild loss")
