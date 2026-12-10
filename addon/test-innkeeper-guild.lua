local source = "addon/RestrictedGuildInnkeeper/"
local clubId = 505583991
local player = "Player-3101-0abcef01"
local other = "Player-3101-0abcef02"
local third = "Player-3101-0abcef03"
local secret = {}

local function member(name, rank, rankIndex, level, class, classFile, online, guid)
    return { [1] = name, [2] = rank, [3] = rankIndex, [4] = level, [5] = class, [6] = "Duskwood",
        [7] = "Public text not requested", [8] = "Officer text not requested", [9] = online,
        [11] = classFile, [17] = guid }
end

local function client()
    local state = {
        first = "Alice", surname = "Moonstone", player = player, class = "Druid", level = 41,
        inGuild = true, guildName = "Restricted", guildRank = "Guild Master", clubId = clubId,
        clock = 50, timestamp = 1796880000, requests = 0, rosterReads = 0, lastOnlineReads = 0,
        rows = {
            member("Alice Moonstone", "Guild Master", 0, 41, "Druid", "DRUID", true, player),
            member("Bob Oakroot", "Raider", 2, 60, "Warrior", "WARRIOR", false, other),
            member("Talia Brightfox", "Raider", 2, nil, "Druid", "DRUID", nil, third),
        },
    }
    local env = {
        Enum = { ClubType = { Guild = 2 } },
        IsInGuild = function() return state.inGuild end,
        GetGuildInfo = function() return state.guildName, state.guildRank end,
        UnitGUID = function() return state.player end,
        UnitName = function() return state.first, state.surname end,
        UnitClass = function() return state.class, state.class and "DRUID" end,
        UnitLevel = function() return state.level end,
        GetTime = function() return state.clock end,
        GetServerTime = function() return state.timestamp end,
        C_ChatInfo = { InChatMessagingLockdown = function() return state.lockdown end },
        C_GuildInfo = {
            GuildRoster = function() state.requests = state.requests + 1 end,
            GetMOTD = function() error("restricted MOTD getter must never be called") end,
        },
        C_Club = {
            GetGuildClubId = function() return state.clubId end,
            GetClubInfo = function(id) assert(id == state.clubId) return state.clubInfo end,
            GetMemberInfoForSelf = function(id)
                assert(id == state.clubId)
                return { isSelf = true, guid = state.player }
            end,
        },
        GetNumGuildMembers = function() return state.count or #state.rows end,
        GetGuildRosterInfo = function(index)
            state.rosterReads = state.rosterReads + 1
            return unpack(state.rows[index] or {}, 1, 17)
        end,
        GetGuildRosterLastOnline = function()
            state.lastOnlineReads = state.lastOnlineReads + 1
            if state.lastOnline then return unpack(state.lastOnline, 1, 4) end
        end,
        issecretvalue = function(value) return value == secret end,
        UNKNOWNOBJECT = "Unknown Entity",
    }
    setmetatable(env, { __index = _G })
    local RC = {}
    for _, name in ipairs({ "Records.lua", "Eligibility.lua", "InnkeeperGuild.lua" }) do
        setfenv(assert(loadfile(source .. name)), env)("RestrictedGuildInnkeeper", RC)
    end
    state.refreshEligibility = function()
        local prior = RC.Eligibility.Generation()
        RC.Eligibility.Refresh()
        if RC.Eligibility.Generation() ~= prior then RC.InnkeeperGuild.Reset() end
    end
    state.refreshEligibility()
    return state, RC.InnkeeperGuild
end

local checks = 0
local function test(name, check)
    local ok, message = pcall(check)
    assert(ok, name .. ": " .. tostring(message))
    checks = checks + 1
end

test("Forever character data and surname", function()
    local state, Guild = client()
    local data = Guild.Character()
    assert(data.name == "Alice Moonstone" and data.class == "Druid" and data.classFile == "DRUID")
    assert(data.level == 41 and data.guild == "Restricted" and data.rank == "Guild Master" and data.status == "live")
    state.first = "Alice Moonstone"
    assert(Guild.Character().name == "Alice Moonstone")
    state.first, state.surname = "Alice", nil
    assert(Guild.Character().name == "Alice")
    state.first, state.class, state.level = "Unknown Entity", secret, secret
    assert(Guild.Character().status == "unavailable")
end)

test("Character and guild data are inaccessible without a guild", function()
    local state, Guild = client()
    state.inGuild = false
    state.refreshEligibility()
    local data = Guild.Character()
    assert(data.name == nil and data.status == "unavailable" and data.guild == nil and data.rank == nil)
    assert(#Guild.Roster().rows == 0 and Guild.MOTD() == "unavailable" and not Guild.RequestRoster())
end)

test("MOTD initial fallback is current and guild scoped", function()
    local state, Guild = client()
    assert(Guild.MOTD() == "unavailable")
    state.clubInfo = { clubId = clubId, clubType = 2, broadcast = "Remember the Thursday run" }
    local status, text = Guild.MOTD()
    assert(status == "live" and text == "Remember the Thursday run")
    state.clubInfo.clubId = 454
    assert(Guild.MOTD() == "unavailable")
    state.clubInfo.clubId, state.clubInfo.clubType = clubId, 1
    assert(Guild.MOTD() == "unavailable")
end)

test("Live MOTD updates override fallback and can confirm an empty message", function()
    local state, Guild = client()
    state.clubInfo = { clubId = clubId, clubType = 2, broadcast = "" }
    assert(Guild.MOTD() == "unavailable")
    Guild.Invalidate("GUILD_MOTD", "One\nTwo\0")
    local status, text = Guild.MOTD()
    assert(status == "live" and text == "One\nTwo")
    state.clubInfo.broadcast = "Old"
    Guild.Invalidate("GUILD_MOTD", "")
    status, text = Guild.MOTD()
    assert(status == "live" and text == "")
end)

test("Matching club updates can refresh the live MOTD", function()
    local state, Guild = client()
    state.clubInfo = { clubId = clubId, clubType = 2, broadcast = "First" }
    Guild.Invalidate("GUILD_MOTD", "First")
    state.clubInfo.broadcast = "Updated"
    assert(not Guild.Invalidate("CLUB_UPDATED", 456))
    assert(select(2, Guild.MOTD()) == "First")
    assert(Guild.Invalidate("CLUB_UPDATED", clubId))
    assert(select(2, Guild.MOTD()) == "Updated")
    state.clubInfo.broadcast = ""
    Guild.Invalidate("CLUB_UPDATED", clubId)
    assert(Guild.MOTD() == "unavailable")
    Guild.Invalidate("GUILD_MOTD", "")
    assert(select(2, Guild.MOTD()) == "")
end)

test("Restricted MOTD responses remain unavailable", function()
    local state, Guild = client()
    Guild.Invalidate("GUILD_MOTD", "Before")
    state.lockdown = true
    assert(Guild.MOTD() == "unavailable")
    Guild.Invalidate("GUILD_MOTD", secret)
    state.lockdown = false
    assert(Guild.MOTD() == "unavailable")
end)

test("Guild and character changes discard in-session observations", function()
    local state, Guild = client()
    Guild.Invalidate("GUILD_MOTD", "Private to this guild")
    assert(Guild.Roster().status == "live")
    state.clubId, state.guildName, state.count = 456, "Neighbor Guild", 0
    state.refreshEligibility()
    Guild.Invalidate("PLAYER_GUILD_UPDATE", "player")
    assert(Guild.MOTD() == "unavailable" and Guild.Roster().status == "unavailable")
    Guild.Invalidate("GUILD_MOTD", "Same character only")
    state.player = other
    state.refreshEligibility()
    Guild.Invalidate("PLAYER_ENTERING_WORLD")
    assert(Guild.MOTD() == "unavailable")
end)

test("Roster allowlist, full names, and unknown online status", function()
    local _, Guild = client()
    local roster = Guild.Roster()
    local row = roster.byKey[player]
    assert(roster.status == "live" and #roster.rows == 3 and roster.online == 1)
    assert(row.name == "Alice Moonstone" and row.rank == "Guild Master" and row.zone == "Duskwood")
    assert(row.publicNote == nil and row.officerNote == nil and roster.byKey[third].online == nil)
    assert(table.concat(roster.classes, ",") == "Druid,Warrior" and table.concat(roster.ranks, ",") == "Guild Master,Raider")
end)

test("Roster filtering, sorting, and clear filters", function()
    local state, Guild = client()
    local rows = Guild.Roster().rows
    assert(#Guild.Filter(rows, { search = "mOOnstone", class = "Druid", rank = "Guild Master", online = "online" }) == 1)
    assert(#Guild.Filter(rows, { search = "raider", class = "Druid", rank = "Raider", online = "offline" }) == 0)
    local offline = Guild.Filter(rows, { online = "offline" })
    assert(#offline == 1 and offline[1].name == "Bob Oakroot")
    assert(Guild.Filter(rows, { sort = "level", descending = true })[1].level == 60)
    assert(Guild.Filter(rows, { sort = "class", descending = true })[1].class == "Warrior")
    assert(Guild.Filter(rows, { sort = "online", descending = true })[1].online == false)
    assert(Guild.Filter(rows, { sort = "rank" })[1].rankIndex == 0)
    assert(#Guild.Filter(rows, {}) == 3)
    state.rows[1][3], state.rows[2][3] = nil, nil
    Guild.Invalidate("GUILD_ROSTER_UPDATE")
    rows = Guild.Roster().rows
    assert(Guild.Filter(rows, { sort = "rank", descending = true })[2].rank == "Raider")
end)

test("Cached and partial rosters report the actual coverage", function()
    local state, Guild = client()
    local live = Guild.Roster()
    state.count, state.timestamp = 0, state.timestamp + 100
    Guild.Invalidate("GUILD_ROSTER_UPDATE")
    local cached = Guild.Roster()
    assert(cached.status == "cached" and #cached.rows == 3 and cached.updatedAt == live.updatedAt)
    state.count, state.rows[3] = 3, nil
    Guild.Invalidate("GUILD_ROSTER_UPDATE")
    local partial = Guild.Roster()
    assert(partial.status == "partial" and #partial.rows == 2 and partial.updatedAt == state.timestamp)
end)

test("Character details check the roster row before querying last online", function()
    local state, Guild = client()
    state.lastOnline = { 0, 1, 2, 0 }
    local roster = Guild.Roster()
    assert(Guild.Detail(roster.byKey[other]).lastOnline == "1 month, 2 days ago")
    assert(state.lastOnlineReads == 1 and Guild.Detail(roster.byKey[player]).lastOnline == nil)
    state.rows[2], state.rows[3] = state.rows[3], state.rows[2]
    assert(Guild.Detail(roster.byKey[other]).lastOnline == nil and state.lastOnlineReads == 1)
    state.count = 0
    Guild.Invalidate("GUILD_ROSTER_UPDATE")
    assert(Guild.Detail(roster.byKey[other]).lastOnline == nil and state.lastOnlineReads == 1)
end)

test("Roster requests are on demand and throttled", function()
    local state, Guild = client()
    Guild.Roster()
    assert(state.requests == 0 and Guild.RequestRoster())
    state.clock = state.clock + 9
    assert(not Guild.RequestRoster())
    state.clock = state.clock + 1
    assert(Guild.RequestRoster() and state.requests == 2)
end)

test("Large rosters reuse a snapshot and retain ambiguous names", function()
    local state, Guild = client()
    for index = 4, 599 do
        state.rows[index] = member("Character " .. index, "Member", 5, 30, "Mage", "MAGE", false,
            "Player-3101-" .. string.format("%08x", index))
    end
    state.rows[600] = member("Talia Brightfox", "Member", 5, 30, "Mage", "MAGE", nil)
    local roster = Guild.Roster()
    assert(#roster.rows == 600 and roster.status == "live" and state.rosterReads == 600)
    local duplicateNames = Guild.Filter(roster.rows, { search = "talia", sort = "name" })
    assert(#duplicateNames == 2 and duplicateNames[1].key ~= duplicateNames[2].key)
    assert(Guild.Roster() == roster and state.rosterReads == 600)
    Guild.Invalidate("GUILD_ROSTER_UPDATE")
    local updated = Guild.Roster()
    assert(updated.byKey[third] and not updated.byKey[roster.rows[600].key])
end)

print(checks .. " Innkeeper guild data tests passed")
