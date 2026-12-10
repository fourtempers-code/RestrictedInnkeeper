local source = arg[1] or "addon/RestrictedGuildInnkeeper"
local base = 1796880000
local collector = "Player-3101-00000001"
local other = "Player-3101-00000002"
local third = "Player-3101-00000003"
local executed = 0

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copy(item) end
    return result
end

local function setup(withPresence)
    local context = { id = "505583991", club = 505583991, name = "Restricted", guid = collector }
    local state = { clock = 100, generation = 1, authorized = true, events = {}, reads = 0, requests = 0,
        rows = {
            { guid = collector, name = "Tala Reverie-PvE", rank = "Guild Master", index = 0,
                class = "Druid", level = 60, online = true },
            { guid = other, name = "Briar Ashwood-PvE", rank = "Officer", index = 1,
                class = "Mage", level = 58, online = false, offline = { 0, 0, 2, 3 } },
        } }
    local oldCrafting = { untouched = true }
    local db = { schema = 1, guilds = oldCrafting }
    local namespace = {}
    local function timer(interval, callback, repeated)
        local item = { at = state.clock + interval, interval = interval, callback = callback, repeated = repeated }
        function item:Cancel() self.cancelled = true end
        state.events[#state.events + 1] = item
        return item
    end
    function state.advance(seconds)
        local nextClock = state.clock + seconds
        while true do
            local nextEvent
            for _, item in ipairs(state.events) do
                if not item.cancelled and item.at <= nextClock and (not nextEvent or item.at < nextEvent.at) then
                    nextEvent = item
                end
            end
            if not nextEvent then break end
            state.clock = nextEvent.at
            if nextEvent.repeated then
                nextEvent.at = nextEvent.at + nextEvent.interval
            else
                nextEvent.cancelled = true
            end
            nextEvent.callback(nextEvent)
        end
        state.clock = nextClock
    end
    local function clock()
        if state.clockUnavailable then return nil end
        return state.fixedEpoch or (base + math.floor(state.clock - 100))
    end
    local mock = {
        RestrictedCraftingDB = db,
        GetTime = function() return state.clock end,
        GetServerTime = clock,
        ReloadUI = function() error("forced reload") end,
        Logout = function() error("forced logout") end,
        C_Timer = {
            NewTimer = function(interval, callback) return timer(interval, callback, false) end,
            NewTicker = function(interval, callback) return timer(interval, callback, true) end,
        },
        C_Club = { GetClubMembers = function(club)
            assert(club == context.club)
            if state.clubTotal then
                local list = {}
                for index = 1, state.clubTotal do list[index] = index end
                return list
            end
        end },
        UnitIsConnected = function() return state.connected ~= false end,
        print = function(message)
            state.messages = state.messages or {}
            state.messages[#state.messages + 1] = message
        end,
        GetNumGuildMembers = function()
            state.reads = state.reads + 1
            if state.noTotal then return nil end
            local count = state.total or #state.rows
            if state.interrupted and state.reads % 2 == 0 then count = count + 1 end
            return count, state.onlineCount
        end,
        GetGuildRosterInfo = function(index)
            state.rowReads = (state.rowReads or 0) + 1
            local row = state.rows[index]
            if not row then return nil end
            return row.name, row.rank, row.index, row.level, row.class, "Unrelated zone",
                "Unrelated public note", "Unrelated officer note", row.online,
                nil, nil, nil, nil, row.mobile, nil, nil, row.guid
        end,
        GetGuildRosterLastOnline = function(index)
            if state.onLastOnline then state.onLastOnline() end
            return unpack(state.rows[index].offline or {})
        end,
    }
    setmetatable(mock, { __index = _G })
    setfenv(assert(loadfile(source .. "/Records.lua")), mock)("RestrictedGuildInnkeeper", namespace)
    namespace.Eligibility = {
        Allows = function(generation) return state.authorized and (not generation or state.generation == generation) end,
        Generation = function() return state.generation end,
        Context = function() if state.authorized then return context end end,
    }
    namespace.CheckEligibility = namespace.Eligibility.Allows
    namespace.InnkeeperGuild = { RequestRoster = function()
        if not state.lastRequest or state.clock - state.lastRequest >= 10 then
            state.requests = state.requests + 1
            state.lastRequest = state.clock
            return true
        end
        return false
    end }
    setfenv(assert(loadfile(source .. "/RosterCapture.lua")), mock)("RestrictedGuildInnkeeper", namespace)
    if withPresence then
        setfenv(assert(loadfile(source .. "/Presence.lua")), mock)("RestrictedGuildInnkeeper", namespace)
    end
    return namespace.RosterCapture, state, db, context, namespace.Presence
end

local function test(name, run)
    run(setup())
    executed = executed + 1
    print("PASS " .. name)
end

test("authorized login uses two separated complete captures with bounded metadata", function(capture, state, db)
    capture.Start()
    capture.Start()
    assert(state.requests == 1 and db.rosterSnapshot == nil)
    state.advance(2)
    assert(db.rosterSnapshot == nil and state.reads == 2)
    state.advance(2)
    local snapshot = assert(db.rosterSnapshot)
    assert(snapshot.schema == "restricted-roster-v1" and snapshot.sequence == 1 and db.guilds.untouched)
    assert(snapshot.guildId == "505583991" and snapshot.guildName == "Restricted" and snapshot.collectorGuid == collector)
    assert(snapshot.firstCapturedAt == base + 2 and snapshot.collectedAt == base + 4 and snapshot.onlineCount == 1)
    assert(snapshot.count == 2 and snapshot.firstCount == 2 and snapshot.gameTotal == 2 and snapshot.firstGameTotal == 2)
    assert(snapshot.firstDigest == snapshot.secondDigest and snapshot.firstDigest:match("^%x%x%x%x%x%x%x%x$"))
    local leader, member = unpack(snapshot.characters)
    assert(leader.guid == collector and leader.name == "Tala Reverie" and leader.rankIndex == 1)
    assert(leader.lastOnline == snapshot.collectedAt and member.rankIndex == 2)
    assert(member.lastOnline == snapshot.collectedAt - (2 * 24 + 3) * 3600)
    assert(member.online == nil and member.zone == nil and member.publicNote == nil and member.officerNote == nil)
end)

test("membership changes require two new matching captures", function(capture, state, db)
    capture.Start()
    state.advance(2)
    state.rows[2].guid, state.rows[2].name = third, "Juniper Oak-PvE"
    state.advance(2)
    assert(db.rosterSnapshot == nil)
    state.advance(6)
    assert(db.rosterSnapshot.characters[2].guid == third)
end)

test("count changes and rank changes cannot confirm mismatched captures", function(capture, state, db)
    capture.Start()
    state.advance(2)
    local added = copy(state.rows[2])
    added.guid, added.name = third, "Juniper Oak-PvE"
    table.insert(state.rows, added)
    state.advance(2)
    assert(db.rosterSnapshot == nil)
    state.advance(4)
    state.rows[2].rank, state.rows[2].index = "Member", 2
    state.advance(2)
    assert(db.rosterSnapshot == nil)
    state.advance(6)
    assert(db.rosterSnapshot.count == 3 and db.rosterSnapshot.characters[2].rankName == "Member")
end)

test("partial and delayed roster responses preserve prior evidence", function(capture, state, db)
    local old = { schema = "restricted-roster-v1", guildId = "505583991", collectedAt = base - 1 }
    db.rosterSnapshot = old
    state.noTotal = true
    state.total = 3
    capture.Start()
    state.advance(6)
    assert(db.rosterSnapshot == old)
    state.noTotal = false
    state.total = nil
    state.advance(6)
    assert(db.rosterSnapshot ~= old and db.rosterSnapshot.count == 2)
end)

test("interrupted reads and conflicting game totals cannot publish", function(capture, state, db)
    state.interrupted = true
    capture.Start()
    state.advance(20)
    assert(db.rosterSnapshot == nil and state.reads == 6)
    state.interrupted = false
    state.clubTotal = 3
    capture.RosterUpdated()
    state.advance(50)
    assert(db.rosterSnapshot == nil)
    state.clubTotal = 2
    capture.RosterUpdated()
    state.advance(40)
    assert(db.rosterSnapshot.count == 2)
end)

test("duplicate GUIDs, conflicting names and missing collector are rejected", function(capture, state, db)
    local previous = copy(state.rows[2])
    state.rows[2].guid = collector
    capture.Start()
    state.advance(2)
    assert(db.rosterSnapshot == nil)
    state.rows[2] = copy(previous)
    state.rows[2].name = "Tala Reverie-DifferentRealm"
    state.advance(4)
    assert(db.rosterSnapshot == nil)
    state.rows[2] = previous
    state.rows[1].guid = third
    state.advance(4)
    assert(db.rosterSnapshot == nil)
end)

test("routine presence and level changes do not invalidate a stable capture", function(capture, state, db)
    capture.Start()
    state.advance(2)
    state.rows[1].online, state.rows[2].online = false, true
    state.rows[2].level = 59
    state.onlineCount = 1
    state.advance(2)
    local previous = assert(db.rosterSnapshot)
    assert(previous.characters[2].level == 59 and previous.onlineCount == 1)
    local reads = state.reads
    for _ = 1, 20 do
        state.rows[2].online = not state.rows[2].online
        capture.RosterUpdated()
        state.advance(1)
    end
    assert(state.reads == reads and state.requests == 1)
    state.advance(25)
    assert(state.reads == reads + 2 and db.rosterSnapshot == previous)
end)

test("event captures detect after-login structural changes without duplicate requests", function(capture, state, db)
    capture.Start()
    state.advance(4)
    local previous = db.rosterSnapshot
    state.rows[2].name = "Briar Oakwood-PvE"
    for _ = 1, 20 do capture.RosterUpdated() end
    state.advance(32)
    assert(db.rosterSnapshot.sequence == 2 and db.rosterSnapshot.snapshotId ~= previous.snapshotId)
    assert(db.rosterSnapshot.characters[2].guid == previous.characters[2].guid and state.requests == 1)
end)

test("fifteen-minute fallback collects routine updates independently of roster events", function(capture, state, db)
    capture.Start()
    state.advance(4)
    local previous = db.rosterSnapshot
    state.rows[2].level = 59
    state.advance(895)
    assert(state.requests == 1 and db.rosterSnapshot == previous)
    state.advance(5)
    assert(state.requests == 2 and db.rosterSnapshot.sequence == 2 and db.rosterSnapshot.characters[2].level == 59)
end)

test("revocation invalidates pending callbacks and leaves the prior snapshot intact", function(capture, state, db)
    capture.Start()
    state.advance(4)
    local previous = db.rosterSnapshot
    state.rows[2].name = "Briar Oakwood-PvE"
    capture.RosterUpdated()
    state.advance(28)
    local interrupted = state.events[#state.events]
    state.authorized = false
    state.generation = state.generation + 1
    local beforeReads, beforeRequests = state.reads, state.requests
    capture.Stop()
    interrupted.callback(interrupted)
    state.advance(900)
    assert(state.reads == beforeReads and state.requests == beforeRequests and db.rosterSnapshot == previous)
end)

test("revocation during last-online enrichment cannot replace the prior save", function(capture, state, db)
    local previous = { schema = "restricted-roster-v1", guildId = "505583991", collectedAt = base - 1 }
    db.rosterSnapshot = previous
    capture.Start()
    state.advance(2)
    state.onLastOnline = function()
        state.authorized = false
        state.generation = state.generation + 1
        capture.Stop()
    end
    state.advance(2)
    assert(db.rosterSnapshot == previous)
end)

test("a switched character cannot activate or reuse the prior generation", function(capture, state, db)
    capture.Start()
    state.advance(4)
    local previous = db.rosterSnapshot
    state.authorized = false
    state.generation = state.generation + 1
    capture.Stop()
    capture.Start()
    capture.RosterUpdated()
    state.advance(900)
    assert(db.rosterSnapshot == previous and state.requests == 1)
    state.authorized = true
    capture.Start()
    state.advance(4)
    assert(db.rosterSnapshot.sessionId ~= previous.sessionId and db.rosterSnapshot.sequence == 1)
end)

test("missing and regressing server timestamps cannot replace eligible evidence", function(capture, state, db)
    local previous = { schema = "restricted-roster-v1", guildId = "505583991", collectedAt = base + 1 }
    db.rosterSnapshot = previous
    state.clockUnavailable = true
    capture.Start()
    state.advance(2)
    state.clockUnavailable = false
    state.fixedEpoch = base
    state.advance(16)
    assert(db.rosterSnapshot == previous)
end)

print(executed .. " automated roster collector tests passed")

local function luaValue(value)
    if type(value) == "string" then return string.format("%q", value) end
    if type(value) ~= "table" then return tostring(value) end
    local parts = {}
    for key, item in pairs(value) do parts[#parts + 1] = "[" .. luaValue(key) .. "]=" .. luaValue(item) end
    return "{" .. table.concat(parts, ",") .. "}"
end

local function fixture(path, db)
    local file = assert(io.open(path, "wb"))
    file:write("RestrictedCraftingDB=" .. luaValue(db) .. "\n")
    file:close()
end

local presenceTests = 0
local function testPresence(name, run)
    run(setup(true))
    presenceTests = presenceTests + 1
    print("PASS " .. name)
end

local function beginPresence(capture, state, db, presence)
    db.presenceCollectorEnabled = true
    presence.Start()
    capture.Start()
    state.advance(4)
    return db.presence.records
end

testPresence("opt-in is off by default and unauthorized or unknown identities cannot collect", function(capture, state, db, _, presence)
    presence.Start()
    capture.Start()
    state.advance(20)
    assert(db.presence == nil and db.rosterSnapshot)
    db.presenceCollectorEnabled = true
    state.authorized = false
    capture.Stop()
    presence.Start()
    presence.Command("on")
    capture.Start()
    presence.RosterUpdated()
    state.advance(20)
    assert(db.presence == nil)
    state.authorized = true
    db.presenceCollectorEnabled = false
    capture.Start()
    presence.Command("on")
    state.advance(4)
    assert(db.presence.records[1].kind == "start")
end)

testPresence("first complete roster anchors present characters without invented logins", function(capture, state, db, _, presence)
    state.noTotal = true
    beginPresence(capture, state, db, presence)
    assert(#db.presence.records == 0 and db.rosterSnapshot == nil)
    state.noTotal = false
    state.advance(4)
    local records = db.presence.records
    assert(#records == 2 and records[1].kind == "start" and records[2].kind == "already-online")
    assert(records[2].characterGuid == collector and records[2].name == "Tala Reverie" and records[2].at == base + 6)
    assert(records[2].zone == nil and records[2].publicNote == nil and records[2].officerNote == nil)
    assert(db.presence.guildId == "505583991" and db.presence.guildName == "Restricted" and db.presence.schema == "restricted-presence-v1")
end)

testPresence("online and offline observations retain original time and independent confirmation references", function(capture, state, db, _, presence)
    local records = beginPresence(capture, state, db, presence)
    local snapshot = db.rosterSnapshot
    state.rows[2].online = true
    capture.RosterUpdated()
    state.advance(5)
    assert(#records == 3 and records[3].kind == "online" and records[3].at == base + 9
        and records[3].characterGuid == other and records[3].sequence == 3)
    state.advance(3)
    assert(records[4].kind == "confirm" and records[4].ref == 3 and records[4].at == base + 12)
    state.rows[2].online = false
    capture.RosterUpdated()
    state.advance(8)
    assert(records[5].kind == "offline" and records[6].kind == "confirm" and records[6].ref == 5)
    assert(records[6].at - records[5].at == 3 and db.rosterSnapshot == snapshot and db.guilds.untouched)
end)

testPresence("duplicate notifications coalesce and do not repeat transitions", function(capture, state, db, _, presence)
    local records = beginPresence(capture, state, db, presence)
    local reads = state.rowReads
    state.rows[2].online = true
    for _ = 1, 100 do capture.RosterUpdated() end
    state.advance(8)
    assert(#records == 4 and state.rowReads == reads + 4)
    for _ = 1, 100 do capture.RosterUpdated() end
    state.advance(10)
    assert(#records == 4 and state.rowReads == reads + 6)
end)

testPresence("later valid opposing state contradicts the original observation", function(capture, state, db, _, presence)
    local records = beginPresence(capture, state, db, presence)
    state.rows[2].online = true
    presence.RosterUpdated()
    state.advance(5)
    state.rows[2].online = false
    state.advance(3)
    assert(#records == 4 and records[3].kind == "online" and records[4].kind == "contradict" and records[4].ref == 3)
    presence.RosterUpdated()
    state.advance(10)
    assert(#records == 4)
end)

testPresence("unreadable or absent roster rows create a coverage gap without synthetic logouts", function(capture, state, db, _, presence)
    local records = beginPresence(capture, state, db, presence)
    state.total = 4
    presence.RosterUpdated()
    state.advance(5)
    assert(#records == 3 and records[3].kind == "gap" and records[3].reason == "roster-unavailable"
        and records[3].at == base + 4)
    state.total = nil
    state.rows[2].online = true
    presence.RosterUpdated()
    state.advance(6)
    assert(#records == 6 and records[4].kind == "start" and records[4].sessionId ~= records[3].sessionId
        and records[4].sequence == 1 and records[6].kind == "already-online")
end)

testPresence("healthy five-minute heartbeats refresh coverage without a full scan or requests", function(capture, state, db, _, presence)
    local records = beginPresence(capture, state, db, presence)
    local reads, requests = state.rowReads, state.requests
    state.advance(295)
    assert(#records == 2)
    state.advance(1)
    assert(records[3].kind == "heartbeat" and records[3].at == base + 300
        and state.rowReads == reads and state.requests == requests)
    state.connected = false
    state.advance(300)
    assert(records[4].kind == "gap" and records[4].reason == "interrupted" and records[4].at == records[3].at)
    state.connected = true
    capture.RosterUpdated()
    state.advance(4)
    assert(records[5].kind == "start" and records[5].sessionId ~= records[4].sessionId)
end)

testPresence("clock loss records the last usable bound and cannot create an invented timestamp", function(capture, state, db, _, presence)
    local records = beginPresence(capture, state, db, presence)
    state.clockUnavailable = true
    capture.RosterUpdated()
    state.advance(5)
    assert(#records == 3 and records[3].reason == "clock" and records[3].at == records[2].at)
    state.clockUnavailable = false
    presence.RosterUpdated()
    state.advance(5)
    assert(records[4].kind == "start" and records[4].sequence == 1)
end)

testPresence("leaving the guild invalidates delayed reads and retains previous observations", function(capture, state, db, _, presence)
    local records = beginPresence(capture, state, db, presence)
    presence.RosterUpdated()
    local queued = state.events[#state.events]
    state.authorized, state.generation = false, state.generation + 1
    presence.Stop("eligibility-lost")
    capture.Stop()
    local reads = state.rowReads
    queued.callback(queued)
    state.advance(900)
    assert(#records == 3 and records[3].reason == "eligibility-lost" and state.rowReads == reads and not presence.Active())
end)

testPresence("logout records still-online visibility and a fresh session never reuses its prior IDs", function(capture, state, db, _, presence)
    local records = beginPresence(capture, state, db, presence)
    capture.PresenceReadNow()
    presence.Stop("logout")
    capture.Stop()
    assert(#records == 4 and records[3].kind == "still-online" and records[4].kind == "stop" and records[4].reason == "logout")
    beginPresence(capture, state, db, presence)
    assert(records[5].kind == "start" and records[5].sequence == 1 and records[5].sessionId ~= records[4].sessionId)
end)

testPresence("capacity warns at 75% and 90%, retains evidence, and pauses with a reserved gap", function(capture, state, db, _, presence)
    local records = beginPresence(capture, state, db, presence)
    local first = records[1]
    for index = #records + 1, 8999 do records[index] = { sample = true } end
    state.advance(296)
    assert(state.messages[1]:find("75%%") and #records == 9000)
    for index = #records + 1, 10799 do records[index] = { sample = true } end
    state.advance(300)
    assert(state.messages[2]:find("90%%") and #records == 10800)
    for index = #records + 1, 11999 do records[index] = { sample = true } end
    state.advance(300)
    local gap = records[12000]
    assert(gap.kind == "gap" and gap.reason == "capacity" and db.presence.paused and not presence.Active())
    state.advance(1800)
    assert(#records == 12000 and records[1] == first and records[12000] == gap and #state.messages == 3)
end)

testPresence("malformed saved section stays intact and does not block crafting or roster", function(capture, state, db, _, presence)
    local prior = { schema = "newer-schema", guildId = "505583991", records = { "retain" } }
    db.presence = prior
    beginPresence(capture, state, db, presence)
    assert(db.rosterSnapshot and db.presence == prior and not presence.Active() and prior.records[1] == "retain")
end)

testPresence("505-character event bursts share cached reads and bound saved evidence", function(capture, state, db, _, presence)
    for index = 3, 505 do
        state.rows[index] = { guid = string.format("Player-3101-%08x", index), name = string.format("Synthetic %d-PvE", index),
            rank = "Officer", index = 1, class = "Mage", level = 60, online = index % 10 == 0 }
    end
    local records = beginPresence(capture, state, db, presence)
    local count, reads = #records, state.rowReads
    assert(count == 52 and db.rosterSnapshot.count == 505)
    local started = os.clock()
    for index = 3, 102 do state.rows[index].online = not state.rows[index].online end
    for _ = 1, 200 do capture.RosterUpdated() end
    state.advance(8)
    assert(#records == count + 200 and state.rowReads - reads == 1010 and #luaValue(db.presence) < 60000)
    print(string.format("MEASURED synthetic 505-character presence burst: %d records, %d serialized bytes, %.1f ms harness CPU",
        #records, #luaValue(db.presence), (os.clock() - started) * 1000))
    for _ = 1, 65 do
        if not presence.Active() then break end
        for index = 3, 102 do state.rows[index].online = not state.rows[index].online end
        capture.RosterUpdated()
        state.advance(8)
    end
    local size = #luaValue(db.presence)
    assert(db.presence.paused and records[#records].reason == "capacity" and #records <= 12000 and size < 3000000)
    print(string.format("MEASURED synthetic cap: %d observations, %d serialized bytes", #records, size))
end)

print(presenceTests .. " automated presence collector tests passed")

if arg[2] then
    local capture, state, db = setup()
    capture.Start()
    state.advance(4)
    fixture(arg[2], db)
end

if arg[3] then
    local capture, state, db, _, presence = setup(true)
    beginPresence(capture, state, db, presence)
    state.rows[2].online = true
    capture.RosterUpdated()
    state.advance(8)
    state.rows[2].online = false
    capture.RosterUpdated()
    state.advance(8)
    state.advance(280)
    presence.Stop("logout")
    fixture(arg[3], db)
end
