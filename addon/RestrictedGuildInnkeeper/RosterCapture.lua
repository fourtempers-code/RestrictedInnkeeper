local _, RC = ...
local Eligibility = RC.Eligibility
local Capture = {}
RC.RosterCapture = Capture

local schema = "restricted-roster-v1"
local minUnix, maxUnix = 946684800, 4102444800
local debounce, eventInterval, separation, fallbackInterval = 2, 30, 2, 900
local retryDelay, maxAttempts = 4, 3
local active

local function integer(value, minimum, maximum)
    value = RC.Plain(value)
    if RC.Integer(value, minimum, maximum) then return value end
end

local function epoch()
    return integer(RC.Call(GetServerTime), minUnix, maxUnix - 1)
end

local function monotonic()
    local value = RC.Plain(RC.Call(GetTime))
    if type(value) == "number" and value >= 0 and value < 1000000000 then return value end
end

local function visibleText(value)
    local text = RC.Text(value, 120)
    if text and not text:match("^%s") and not text:match("%s$") and text ~= UNKNOWNOBJECT then return text end
end

local function readRow(name, rankName, rankIndex, level, class, _, _, _, online, _, _, _, _, mobile, _, _, guid)
    name, rankName, class = visibleText(RC.BaseName(name)), visibleText(rankName), visibleText(class)
    rankIndex, level, guid = integer(rankIndex, 0, 99), integer(level, 1, 90), RC.Guid(guid)
    if not name or not rankName or not class or not rankIndex or not level or not guid then return nil end
    online = RC.Plain(online)
    return { guid = guid, name = name, rankName = rankName, rankIndex = rankIndex + 1, level = level, class = class },
        online, RC.Plain(mobile)
end

local function withinClubCount(context, total)
    local members = RC.Plain(RC.Call(C_Club and C_Club.GetClubMembers, context.club))
    -- Compare the independent client list count whenever the game makes it readable.
    return members == nil or (type(members) == "table" and #members == total)
end

local function readRoster(context)
    local total, onlineCount = RC.Call(GetNumGuildMembers)
    total = integer(total, 1, RC.maxMembers)
    if not total or not withinClubCount(context, total) then return nil end
    onlineCount = integer(onlineCount, 0, total)
    local rows, byGuid, names, rankNames, positions = {}, {}, {}, {}, {}
    local knownOnline, measuredOnline = 0, 0
    for index = 1, total do
        local row, online, mobile = readRow(RC.Call(GetGuildRosterInfo, index))
        if not row then return nil end
        local guidKey, nameKey = row.guid:lower(), row.name:lower()
        local knownRank = rankNames[row.rankIndex]
        if byGuid[guidKey] or names[nameKey] or (knownRank and knownRank ~= row.rankName) then return nil end
        byGuid[guidKey], names[nameKey], rankNames[row.rankIndex] = true, true, row.rankName
        positions[row.guid] = { index = index, online = online, mobile = mobile == true }
        rows[index] = row
        if type(online) == "boolean" then
            knownOnline = knownOnline + 1
            if online then measuredOnline = measuredOnline + 1 end
        end
    end
    if not byGuid[context.guid:lower()] or RC.Plain(RC.Call(GetNumGuildMembers)) ~= total then return nil end
    local at = epoch()
    if not at then return nil end
    table.sort(rows, function(left, right) return left.guid < right.guid end)
    local stable = {}
    for index, row in ipairs(rows) do
        stable[index] = table.concat({ row.guid, row.name, row.rankName, row.rankIndex }, "\031")
    end
    return { rows = rows, positions = positions, total = total, at = at, stable = table.concat(stable, "\n"),
        presenceComplete = knownOnline == total and (onlineCount == nil or onlineCount == measuredOnline),
        onlineCount = integer(onlineCount, 0, total) or (knownOnline == total and measuredOnline or nil) }
end

local function lastOnline(at, position)
    if position.online == true then return at end
    if position.online ~= false then return nil end
    local years, months, days, hours = RC.Call(GetGuildRosterLastOnline, position.index)
    years, months, days, hours = integer(years, 0, 100), integer(months, 0, 1200),
        integer(days, 0, 36600), integer(hours, 0, 1000000)
    if not years and not months and not days and not hours then return nil end
    -- The native API reports a coarse relative duration. Avoid treating an all-zero value as an exact logout time.
    local delta = (((years or 0) * 365 + (months or 0) * 30 + (days or 0)) * 24 + (hours or 0)) * 3600
    if delta > 0 and at - delta >= minUnix then return at - delta end
end

local function cancel(timer)
    if timer and timer.Cancel then timer:Cancel() end
end

function Capture.Stop()
    local session = active
    active = nil
    if not session then return end
    if session.job then cancel(session.job.timer) end
    if session.presenceJob then cancel(session.presenceJob.timer) end
    cancel(session.fallback)
end

local function valid(session)
    if active ~= session or not RC.CheckEligibility(session.generation) then return false end
    local context = Eligibility.Context()
    return active == session and context and context.id == session.guildId and context.guid == session.collectorGuid
end

local function publish(session, first, second)
    local db = RestrictedCraftingDB
    if type(db) ~= "table" or db.schema ~= 1 or not valid(session) then return end
    local previous = db.rosterSnapshot
    if type(previous) == "table" and previous.schema == schema and previous.guildId == session.guildId
        and integer(previous.collectedAt, minUnix, maxUnix - 1) and previous.collectedAt >= second.at then return end
    for _, row in ipairs(second.rows) do row.lastOnline = lastOnline(second.at, second.positions[row.guid]) end
    if not valid(session) or RestrictedCraftingDB ~= db then return end
    if not session.id then
        local millis = math.floor((monotonic() or 0) * 1000)
        session.id = string.format("%.0f-%.0f-%d", first.at, millis, session.generation)
    end
    session.sequence = session.sequence + 1
    db.rosterSnapshot = { schema = schema,
        snapshotId = session.collectorGuid .. "-" .. session.id .. "-" .. session.sequence,
        guildId = session.guildId, guildName = session.guildName, collectorGuid = session.collectorGuid,
        sessionId = session.id, sequence = session.sequence, firstCapturedAt = first.at, collectedAt = second.at,
        firstCount = #first.rows, firstGameTotal = first.total, count = #second.rows, gameTotal = second.total,
        firstDigest = RC.Digest(first.stable), secondDigest = RC.Digest(second.stable),
        onlineCount = second.onlineCount, characters = second.rows }
    session.lastStructure = second.stable
end

local probe
local function observePresence(session, captured)
    if session.presenceJob then
        cancel(session.presenceJob.timer)
        session.presenceJob = nil
    end
    if RC.Presence then RC.Presence.Observe(captured) end
end

function Capture.PresenceRead(delay)
    local session, presence = active, RC.Presence
    if not session or not presence or not presence.Active() or session.presenceJob then return end
    local job = {}
    session.presenceJob = job
    job.timer = C_Timer.NewTimer(delay, function()
        if active ~= session or session.presenceJob ~= job then return end
        session.presenceJob = nil
        if valid(session) and presence.Active() then
            observePresence(session, readRoster(Eligibility.Context()))
        end
    end)
end

function Capture.PresenceReadNow()
    local session = active
    if session and RC.Presence and RC.Presence.Active() and valid(session) then
        observePresence(session, readRoster(Eligibility.Context()))
    end
end

local function schedule(session, delay)
    if active ~= session or session.job then return end
    local job = {}
    session.job = job
    job.timer = C_Timer.NewTimer(delay, function()
        if active ~= session or session.job ~= job then return end
        session.job = nil
        if valid(session) then probe(session) end
    end)
end

local function retry(session)
    session.first = nil
    if session.attempts >= maxAttempts then
        session.attempts, session.force = 0, false
        return
    end
    schedule(session, retryDelay)
end

local function sameClasses(first, second)
    for index, row in ipairs(first.rows) do
        if row.class ~= second.rows[index].class then return false end
    end
    return true
end

probe = function(session)
    if not session.first then
        session.lastProbe = monotonic()
        session.attempts = session.attempts + 1
    end
    local captured = readRoster(Eligibility.Context())
    observePresence(session, captured)
    if not captured then retry(session) return end
    local first = session.first
    if not first then
        if not session.force and session.lastStructure == captured.stable then
            session.attempts = 0
            return
        end
        session.first = captured
        schedule(session, separation)
    elseif first.stable ~= captured.stable or first.total ~= captured.total or not sameClasses(first, captured)
        or captured.at - first.at < 1 or captured.at - first.at > 60 then
        retry(session)
    else
        session.first, session.attempts, session.force = nil, 0, false
        publish(session, first, captured)
    end
end

function Capture.RosterUpdated()
    local session = active
    if not session or not Eligibility.Allows(session.generation) then return end
    -- Guild roster events also report routine online and zone changes. Probe at most once per
    -- interval for those events, and only take the second capture if the membership/ranks changed.
    local now = monotonic()
    local wait = now and session.lastProbe and math.max(debounce, session.lastProbe + eventInterval - now) or debounce
    schedule(session, wait)
    if wait > debounce and RC.Presence then RC.Presence.RosterUpdated() end
end

function Capture.Start()
    if active or not Eligibility.Allows() then return end
    local context = Eligibility.Context()
    local session = { generation = Eligibility.Generation(), collectorGuid = context.guid, guildId = context.id,
        guildName = context.name, sequence = 0, attempts = 0, force = true }
    active = session
    session.fallback = C_Timer.NewTicker(fallbackInterval, function()
        if not valid(session) then return end
        session.force = true
        RC.InnkeeperGuild.RequestRoster()
        schedule(session, debounce)
    end)
    RC.InnkeeperGuild.RequestRoster()
    schedule(session, debounce)
end
