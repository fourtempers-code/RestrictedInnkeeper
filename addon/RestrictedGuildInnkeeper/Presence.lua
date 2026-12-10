local _, RC = ...
local Eligibility = RC.Eligibility
local Presence = {}
RC.Presence = Presence

local schema, capacity = "restricted-presence-v1", 12000
local interval, wakeDelay, minimumReadInterval, recentRosterSeconds = 300, 2, 5, 930
local minimumEpoch, maximumEpoch = 946684800, 4102444799
local monitor

local function clock()
    local at = RC.Plain(RC.Call(GetServerTime))
    local ticks = RC.Plain(RC.Call(GetTime))
    if RC.Integer(at, minimumEpoch, maximumEpoch) and type(ticks) == "number" and ticks >= 0 and ticks < 1000000000 then
        return at, ticks
    end
end

local function saved()
    local db = RestrictedCraftingDB
    if not Eligibility.Allows() or type(db) ~= "table" or db.schema ~= 1 then return nil end
    return db
end

local function scopeValid(current)
    if not current or monitor ~= current or not Eligibility.Allows(current.generation) then return false end
    local context, db = Eligibility.Context(), saved()
    return db == current.db and db.presence == current.data and context
        and context.id == current.data.guildId and context.guid == current.collectorGuid
end

function Presence.Active()
    return scopeValid(monitor) and not monitor.data.paused
end

local function warnCapacity(previous, count)
    if previous < capacity * 0.9 and count >= capacity * 0.9 then
        print("RestrictedInnkeeper: Presence storage is 90% full. Review the acknowledged history before continuing.")
    elseif previous < capacity * 0.75 and count >= capacity * 0.75 then
        print("RestrictedInnkeeper: Presence storage is 75% full.")
    end
end

local function append(current, session, at, entries)
    local records = current.data.records
    local before = #records
    for _, entry in ipairs(entries) do
        session.sequence = session.sequence + 1
        entry.sessionId, entry.sequence, entry.collectorGuid, entry.at = session.id, session.sequence, current.collectorGuid, at
        records[#records + 1] = entry
    end
    session.lastAt = at
    warnCapacity(before, #records)
end

local function finishGap(current, reason, at)
    local session = current.session
    current.session = nil
    if session and #current.data.records < capacity then
        -- A clock failure sets an uncertainty boundary at the last usable timestamp.
        append(current, session, at or session.lastAt, { { kind = "gap", reason = reason } })
    end
end

local function pause(current, at)
    finishGap(current, "capacity", at)
    current.data.paused = true
    print("RestrictedInnkeeper: Presence collection is paused. Existing observations were kept for the next normal game save.")
end

local function hasSpace(current, entries)
    return #current.data.records + #entries < capacity
end

local function updateHealthClock(current, at, ticks)
    if not at then return false end
    if current.timeAnchor then
        local elapsed = ticks - current.timeAnchor.ticks
        local delta = at - current.timeAnchor.at
        if elapsed < 0 or delta < 0 or math.abs(elapsed - delta) > 15 then return false end
    else
        current.timeAnchor = { at = at, ticks = ticks }
    end
    return true
end

local function gapTime(current, at)
    local session = current.session
    return at and session and math.max(at, session.lastAt) or session and session.lastAt
end

local function uncertain(current, reason, at)
    finishGap(current, reason, gapTime(current, at))
end

local function knownRoster(captured, collector)
    if not captured or not captured.presenceComplete then return nil end
    local states, identities = {}, {}
    for _, row in ipairs(captured.rows) do
        local position = captured.positions[row.guid]
        if not position.mobile then
            states[row.guid] = { name = row.name, online = position.online }
            identities[#identities + 1] = row.guid
        end
    end
    if not states[collector] or not states[collector].online then return nil end
    return states, table.concat(identities, "\n")
end

local function characterEvent(kind, guid, state)
    return { kind = kind, characterGuid = guid, name = state.name }
end

local function begin(current, states, captured, identities)
    local entries = { { kind = "start" } }
    for _, row in ipairs(captured.rows) do
        local state = states[row.guid]
        if state and state.online then entries[#entries + 1] = characterEvent("already-online", row.guid, state) end
    end
    if not hasSpace(current, entries) then pause(current, captured.at) return end
    local serial = current.db.presenceCollectorSerial
    if not RC.Integer(serial, 0, 999999999) then serial = 0 end
    -- The serial persists across reloads. Clock and millisecond fields distinguish restarts before a normal save.
    local session = { id = string.format("%.0f-%.0f-%d-%d", captured.at, current.lastRead * 1000,
        current.generation, serial + 1), sequence = 0, pending = {}, states = states, identities = identities,
        total = captured.total, onlineCount = captured.onlineCount,
        lastSampleAt = captured.at, lastHealthAt = captured.at }
    current.db.presenceCollectorSerial = serial + 1
    current.session = session
    append(current, session, captured.at, entries)
end

local function recordChanges(current, states, captured)
    local session, at = current.session, captured.at
    local entries, keepChecking = {}, false
    for _, row in ipairs(captured.rows) do
        local guid = row.guid
        local state = states[guid]
        if state then
            local previous, pending = session.states[guid], session.pending[guid]
            if pending then
                if state.online ~= pending.online or at - pending.at >= 2 then
                    entries[#entries + 1] = { kind = state.online == pending.online and "confirm" or "contradict",
                        ref = pending.sequence }
                    session.pending[guid] = nil
                else
                    keepChecking = true
                    -- Keep the prior state until a distinct sample can resolve the transition.
                    state.online = previous.online
                end
            elseif state.online ~= previous.online then
                entries[#entries + 1] = characterEvent(state.online and "online" or "offline", guid, state)
                session.pending[guid] = { at = at, online = state.online, sequence = session.sequence + #entries }
                keepChecking = true
            end
        end
    end
    if not hasSpace(current, entries) then pause(current, at) return end
    session.states, session.total, session.onlineCount, session.lastSampleAt = states, captured.total, captured.onlineCount, at
    if #entries > 0 then append(current, session, at, entries) end
    if keepChecking then RC.RosterCapture.PresenceRead(3) end
end

local function receive(current, captured)
    local at, ticks = clock()
    if not updateHealthClock(current, at, ticks) then uncertain(current, "clock") return end
    current.lastRead = ticks
    local connected = RC.Plain(RC.Call(UnitIsConnected, "player"))
    local states, identities = knownRoster(captured, current.collectorGuid)
    if connected == false or not states then
        uncertain(current, connected == false and "interrupted" or "roster-unavailable",
            current.session and math.max(current.session.lastSampleAt, current.session.lastHealthAt))
        return
    end
    local session = current.session
    if session and at - session.lastHealthAt > interval + 60 then
        uncertain(current, "interrupted", session.lastHealthAt)
    elseif session and session.identities ~= identities then
        -- A changed view cannot tell us how the missing characters left observation.
        uncertain(current, "roster-unavailable", math.max(session.lastSampleAt, session.lastHealthAt))
    end
    if not current.session then begin(current, states, captured, identities)
    else recordChanges(current, states, captured) end
end

function Presence.Observe(captured)
    local current = monitor
    if not Presence.Active() then return end
    local ok = pcall(receive, current, captured)
    if not ok and scopeValid(current) then uncertain(current, "processing") end
end

function Presence.RosterUpdated()
    if not Presence.Active() then return end
    local _, ticks = clock()
    local delay = ticks and monitor.lastRead and math.max(wakeDelay, monitor.lastRead + minimumReadInterval - ticks) or wakeDelay
    RC.RosterCapture.PresenceRead(delay)
end

local function heartbeat(current)
    if monitor ~= current or not RC.CheckEligibility(current.generation) or not Presence.Active() then return end
    local session = current.session
    if not session then return end
    local at, ticks = clock()
    if not updateHealthClock(current, at, ticks) then uncertain(current, "clock") return end
    if at - session.lastHealthAt > interval + 60 or RC.Plain(RC.Call(UnitIsConnected, "player")) == false then
        uncertain(current, "interrupted", session.lastHealthAt)
        return
    end
    local total, online = RC.Call(GetNumGuildMembers)
    total, online = RC.Plain(total), RC.Plain(online)
    if total ~= session.total or (type(online) == "number" and online ~= session.onlineCount)
        or at - session.lastSampleAt > recentRosterSeconds then
        uncertain(current, "roster-unavailable", math.max(session.lastSampleAt, session.lastHealthAt))
        Presence.RosterUpdated()
        return
    end
    local entries = { { kind = "heartbeat" } }
    if not hasSpace(current, entries) then pause(current, at) return end
    session.lastHealthAt = at
    append(current, session, at, entries)
end

function Presence.Start()
    local db, context = saved(), Eligibility.Context()
    if monitor or not db or db.presenceCollectorEnabled ~= true or not context then return end
    if db.presence == nil then
        db.presence = { schema = schema, guildId = context.id, guildName = context.name, records = {} }
    end
    local data = db.presence
    if type(data) ~= "table" or data.schema ~= schema or data.guildId ~= context.id or data.guildName ~= context.name
        or type(data.records) ~= "table" or (data.paused ~= nil and type(data.paused) ~= "boolean") or data.paused then return end
    local current = { db = db, data = data, collectorGuid = context.guid, generation = Eligibility.Generation() }
    monitor = current
    current.timer = C_Timer.NewTicker(interval, function()
        local ok = pcall(heartbeat, current)
        if not ok and scopeValid(current) then uncertain(current, "processing") end
    end)
end

function Presence.Stop(reason)
    local current = monitor
    monitor = nil
    if not current then return end
    current.timer:Cancel()
    local session = current.session
    if not session then return end
    local at, ticks = clock()
    if reason == "eligibility-lost" then
        uncertain(current, reason, math.max(session.lastSampleAt, session.lastHealthAt))
        return
    end
    if not updateHealthClock(current, at, ticks) then uncertain(current, "clock") return end
    local entries, guids = {}, {}
    for guid, state in pairs(session.states) do
        if state.online and not session.pending[guid] then guids[#guids + 1] = guid end
    end
    table.sort(guids)
    for _, guid in ipairs(guids) do
        entries[#entries + 1] = characterEvent("still-online", guid, session.states[guid])
    end
    entries[#entries + 1] = { kind = "stop", reason = reason }
    if #current.data.records + #entries > capacity then pause(current, at) return end
    append(current, session, at, entries)
    if #current.data.records == capacity then pause(current, at) end
end

function Presence.Command(action)
    local db = saved()
    if not db then return end
    if action == "on" then
        db.presenceCollectorEnabled = true
        Presence.Start()
        Presence.RosterUpdated()
    elseif action == "off" then
        if Presence.Active() then RC.RosterCapture.PresenceReadNow() end
        Presence.Stop("manual")
        db.presenceCollectorEnabled = false
    elseif action ~= "status" and action ~= "" then
        print("RestrictedInnkeeper: /restrictedinnkeeper presence [on | off | status]")
        return
    end
    local data = type(db.presence) == "table" and db.presence
    local count = data and type(data.records) == "table" and #data.records or 0
    local state = db.presenceCollectorEnabled ~= true and "off"
        or (data and data.paused and "paused at capacity") or (monitor and monitor.session and "observing") or "waiting for valid guild presence"
    print(string.format("RestrictedInnkeeper: Local presence collection %s. %d/%d observations in addon data.", state, count, capacity))
end
