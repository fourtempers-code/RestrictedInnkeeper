local _, RC = ...
local Eligibility = RC.Eligibility
local Guild = {}
RC.InnkeeperGuild = Guild

local snapshot, completeSnapshot, motd, lastBroadcast
local lastRequest, revision = nil, 0
local emptyRows = { rows = {}, byKey = {}, online = 0, classes = {}, ranks = {} }
local function withStatus(data, status)
    return { status = status, rows = data.rows, byKey = data.byKey, online = data.online,
        classes = data.classes, ranks = data.ranks, updatedAt = data.updatedAt }
end
local unavailable = withStatus(emptyRows, "unavailable")
function Guild.Reset()
    snapshot, completeSnapshot, motd, lastBroadcast, lastRequest = nil, nil, nil, nil, nil
end

local function number(value, minimum, maximum)
    value = RC.Plain(value)
    if RC.Integer(value, minimum, maximum) then return value end
end

function Guild.Character()
    local context = Eligibility.Context()
    if not context then return { status = "unavailable" } end
    local name, surname = RC.Call(UnitName, "player")
    name, surname = RC.Text(name, 120), RC.Text(surname, 100)
    if name == UNKNOWNOBJECT then name = nil end
    -- Forever's Camelot NameUtil uses the second UnitName return as the surname.
    local unitName = name
    local separator = Constants and Constants.CharacterNameSeparatorConsts
    separator = separator and RC.Text(separator.CHARACTERNAME_SURNAME_SEPARATOR, 8) or " "
    if name and surname and not name:find(separator, 1, true) then unitName = name .. separator .. surname end
    local class, classFile = RC.Call(UnitClass, "player")
    class, classFile = RC.Text(class, 100), RC.Text(classFile, 30)
    local level = number(RC.Call(UnitLevel, "player"), 1, 1000)
    return { name = unitName, class = class, classFile = classFile, level = level, guild = context.name, rank = context.rank,
        status = (unitName or class or level) and "live" or "unavailable" }
end

local function canReadChat()
    return RC.Plain(RC.Call(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown)) ~= true
end

local function plainMOTD(value)
    value = RC.Plain(value)
    if type(value) == "string" then
        -- Keep the guild's line breaks. The display suppresses game markup.
        return value:gsub("[%z\1-\8\11\12\14-\31\127]", "")
    end
end

local function nativeBroadcast(club)
    -- The Forever Communities chat UI uses the selected club's broadcast as its MOTD.
    -- The restricted C_GuildInfo.GetMOTD getter is deliberately never called.
    local guildType = Enum and Enum.ClubType and Enum.ClubType.Guild
    local id = RC.GuildId(club)
    if not guildType or not id or not canReadChat() then return nil end
    local info = RC.Plain(RC.Call(C_Club and C_Club.GetClubInfo, club))
    if type(info) == "table" and RC.Plain(info.clubType) == guildType and RC.GuildId(info.clubId) == id then
        return plainMOTD(info.broadcast)
    end
end

function Guild.MOTD()
    local context = Eligibility.Context()
    if not context or not canReadChat() then return "unavailable" end
    if motd ~= nil then return "live", motd end
    local broadcast = nativeBroadcast(context.club)
    if broadcast ~= nil then lastBroadcast = broadcast end
    if broadcast and broadcast ~= "" then return "live", broadcast end
    -- A blank broadcast can mean the client has not received the MOTD yet.
    return "unavailable"
end

function Guild.Invalidate(event, value)
    local context = Eligibility.Context()
    if not context then return false end
    if event == "GUILD_MOTD" then
        motd = canReadChat() and plainMOTD(value) or nil
        lastBroadcast = nativeBroadcast(context.club)
        return true
    end
    if event == "PLAYER_GUILD_UPDATE" then
        local unit = RC.Plain(value)
        if unit and unit ~= "player" then return false end
    end
    if event == "GUILD_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_GUILD_UPDATE" then
        snapshot = nil
        return true
    end
    if event == "CLUB_UPDATED" then
        if RC.GuildId(value) ~= context.id then return false end
        local broadcast = nativeBroadcast(context.club)
        if broadcast ~= nil then
            if lastBroadcast ~= nil and broadcast ~= lastBroadcast then
                -- An empty club broadcast may be a loading placeholder. Only GUILD_MOTD confirms an empty message.
                if broadcast ~= "" then
                    motd = broadcast
                elseif motd ~= "" then
                    motd = nil
                end
            end
            lastBroadcast = broadcast
        end
        return true
    end
    return true
end

function Guild.RequestRoster()
    if not Eligibility.Allows() then return false end
    local request = C_GuildInfo and C_GuildInfo.GuildRoster
    local now = RC.Plain(RC.Call(GetTime))
    if type(request) ~= "function" or type(now) ~= "number" or (lastRequest and now - lastRequest < 10) then
        return false
    end
    lastRequest = now
    local ok = pcall(request)
    return ok
end

local function readRosterRow(index, name, rank, rankIndex, level, class, zone, _, _, online, _, classFile, _, _, _, _, _, guid)
    name = RC.Text(name, 120)
    if not name or name == UNKNOWNOBJECT then return nil end
    guid, online = RC.Guid(guid), RC.Plain(online)
    if type(online) ~= "boolean" then online = nil end
    class, rank = RC.Text(class, 100), RC.Text(rank, 100)
    local key = guid or ("session-row:" .. revision .. ":" .. index)
    return { key = key, guid = guid, name = name, rank = rank, rankIndex = number(rankIndex, 0, 1000),
        level = number(level, 1, 1000), class = class, classFile = RC.Text(classFile, 30), zone = RC.Text(zone, 120),
        online = online, index = index, searchText = (name .. "\n" .. (class or "") .. "\n" .. (rank or "")):lower() }
end

local function listOfKeys(values)
    local keys = {}
    for value in pairs(values) do keys[#keys + 1] = value end
    table.sort(keys, function(a, b)
        local lowerA, lowerB = a:lower(), b:lower()
        if lowerA == lowerB then return a < b end
        return lowerA < lowerB
    end)
    return keys
end

function Guild.Roster()
    local context = Eligibility.Context()
    if not context then return unavailable end
    if snapshot then return snapshot end
    local count = number(RC.Call(GetNumGuildMembers), 1, RC.maxMembers)
    local rows, byKey, classes, ranks, online = {}, {}, {}, {}, 0
    revision = revision + 1
    for index = 1, count or 0 do
        -- The legacy roster getter returns note slots. This projection skips them.
        local row = readRosterRow(index, RC.Call(GetGuildRosterInfo, index))
        if row and not byKey[row.key] then
            rows[#rows + 1], byKey[row.key] = row, row
            if row.class then classes[row.class] = true end
            if row.rank then ranks[row.rank] = true end
            if row.online then online = online + 1 end
        end
    end
    if #rows == 0 then
        snapshot = completeSnapshot and withStatus(completeSnapshot, "cached") or unavailable
        return snapshot
    end
    local status = (#rows == count and byKey[context.guid]) and "live" or "partial"
    snapshot = { rows = rows, byKey = byKey, online = online, classes = listOfKeys(classes), ranks = listOfKeys(ranks),
        status = status, updatedAt = number(RC.Call(GetServerTime), 1, 9007199254740991)
            or number(RC.Call(time), 1, 9007199254740991) }
    if status == "live" then completeSnapshot = snapshot end
    return snapshot
end

local sortValues = {
    name = function(row) return row.name:lower() end,
    class = function(row) return row.class and row.class:lower() end,
    level = function(row) return row.level end,
    rank = function(row) return row.rankIndex end,
    online = function(row)
        if row.online == true then return 0 end
        if row.online == false then return 1 end
    end,
}

function Guild.Filter(rows, filters)
    local shown = {}
    if not Eligibility.Allows() then return shown end
    local search = (filters.search or ""):lower():match("^%s*(.-)%s*$")
    for _, row in ipairs(rows) do
        local onlineMatches = not filters.online or
            (filters.online == "online" and row.online == true) or (filters.online == "offline" and row.online == false)
        if onlineMatches and (not filters.class or filters.class == row.class) and
            (not filters.rank or filters.rank == row.rank) and (search == "" or row.searchText:find(search, 1, true)) then
            shown[#shown + 1] = row
        end
    end
    local valueOf = sortValues[filters.sort] or sortValues.name
    table.sort(shown, function(a, b)
        local first, second = valueOf(a), valueOf(b)
        if first ~= second then
            if first == nil then return false end
            if second == nil then return true end
            if filters.descending then return first > second end
            return first < second
        end
        if filters.sort == "rank" and a.rank ~= b.rank then
            if not a.rank then return false end
            if not b.rank then return true end
            local rankA, rankB = a.rank:lower(), b.rank:lower()
            if rankA ~= rankB then
                if filters.descending then return rankA > rankB end
                return rankA < rankB
            end
        end
        local nameA, nameB = a.name:lower(), b.name:lower()
        if nameA ~= nameB then return nameA < nameB end
        return a.key < b.key
    end)
    return shown
end

local durationUnits = { { "year", 300 }, { "month", 1200 }, { "day", 40000 }, { "hour", 1000000 } }
local function relativeDuration(...)
    local parts = {}
    for index, unit in ipairs(durationUnits) do
        local value = number(select(index, ...), 0, unit[2])
        if value and value > 0 then parts[#parts + 1] = value .. " " .. unit[1] .. (value == 1 and "" or "s") end
    end
    if #parts > 0 then return table.concat(parts, ", ") .. " ago" end
    if number(select(4, ...), 0, durationUnits[4][2]) == 0 then return "Less than an hour ago" end
end

function Guild.Detail(row)
    if not Eligibility.Allows() then return nil end
    local roster = Guild.Roster()
    local current = roster.byKey[row.key]
    if not current then return nil end
    if current.online == false and current.guid and roster.status ~= "cached" then
        local confirmed = readRosterRow(current.index, RC.Call(GetGuildRosterInfo, current.index))
        if confirmed and confirmed.guid == current.guid and confirmed.online == false then
            local lastOnline = relativeDuration(RC.Call(GetGuildRosterLastOnline, current.index))
            if lastOnline then
                local detail = {}
                for key, value in pairs(current) do detail[key] = value end
                detail.lastOnline = lastOnline
                return detail
            end
        end
    end
    return current
end
