local _, RC = ...

-- Separate wire protocol. The rate and messaging-lockdown handling follow
-- the documented-on-client behavior measured by LibGuildSync.
-- A data header needs at most 112 bytes: 24 for the guild ID, 48 for the
-- GUID, 16 for the revision and 24 for protocol fields and separators.
local sliceBytes, maxBytes = 140, 88000
local maxParts = math.ceil(maxBytes / sliceBytes)
local transferLifetime, announceEvery, requestAgain = 720, 180, 45
local maxTransfers, maxControls = 12, 16
local sync = {}
RC.sync = sync

function RC.ResetSync()
    sync.controls, sync.inbound, sync.requested = {}, {}, {}
    sync.outbound, sync.lastDelivered, sync.registered = nil, nil, false
    sync.lastSend, sync.lastAnnouncement = 0, 0
end

RC.ResetSync()

local function queue(kind, guid, stamp)
    local text = table.concat({ "1", RC.guild.id, kind, guid, stamp }, "|")
    if #sync.controls >= maxControls then return end
    for _, entry in ipairs(sync.controls) do
        if entry.text == text then return end
    end
    sync.controls[#sync.controls + 1] = { text = text, kind = kind }
end

function RC.Announce()
    local record = RC.Own()
    if not record or not RC.guild or not RC.members or not RC.members[record.guid] then return end
    local index = #sync.controls
    while index >= 1 do
        if sync.controls[index].kind == "A" then table.remove(sync.controls, index) end
        index = index - 1
    end
    queue("A", record.guid, record.updatedAt)
    sync.lastAnnouncement = RC.Now()
end

local function offer(record, now)
    if sync.outbound and sync.outbound.stamp == record.updatedAt then return end
    if sync.lastDelivered and sync.lastDelivered.stamp == record.updatedAt and now - sync.lastDelivered.at < 20 then return end
    local raw = RC.Pack(record)
    if #raw > RC.maxWireBytes then return end
    local encoded = RC.Call(C_EncodingUtil and C_EncodingUtil.EncodeBase64, raw)
    if type(encoded) ~= "string" or #encoded == 0 or #encoded > maxBytes then return end
    sync.outbound = { guid = record.guid, stamp = record.updatedAt, data = encoded,
        checksum = RC.Digest(encoded), index = 1, count = math.ceil(#encoded / sliceBytes) }
end

local function transmit(text)
    local result = RC.Plain(RC.Call(C_ChatInfo and C_ChatInfo.SendAddonMessage, RC.prefix, text, "GUILD"))
    local status = Enum and Enum.SendAddonMessageResult
    return result == true or (type(result) == "number" and (result == 0 or (status and result == status.Success)))
end

function RC.Tick()
    if not RC.CheckEligibility(RC.Eligibility.Generation()) then return end
    if not RC.guild or not RC.player or not RC.members or not RC.members[RC.player.guid] then return end
    local clock = RC.Call(GetTime) or RC.Now()
    local now = RC.Now()
    for guid, pending in pairs(sync.inbound) do
        if now - pending.last > transferLifetime then sync.inbound[guid] = nil end
    end
    if now - sync.lastAnnouncement >= announceEvery then RC.Announce() end
    if clock - sync.lastSend < 1 or RC.Call(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown) == true then return end
    if not sync.registered then
        local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
        local result = RC.Plain(RC.Call(register, RC.prefix))
        if result == nil or result == false then return end
        sync.registered = true
    end
    local control = sync.controls[1]
    local outbound = sync.outbound
    if not control and not outbound then return end
    sync.lastSend = clock
    if control then
        if transmit(control.text) then table.remove(sync.controls, 1) end
        return
    end
    local record = RC.Own()
    if not record or record.updatedAt ~= outbound.stamp then
        sync.outbound = nil
        return
    end
    local first = (outbound.index - 1) * sliceBytes + 1
    local text = table.concat({ "1", RC.guild.id, "D", outbound.guid, outbound.stamp, outbound.index,
        outbound.count, outbound.checksum, outbound.data:sub(first, first + sliceBytes - 1) }, "|")
    if #text > 255 then
        sync.outbound = nil
        return
    end
    if transmit(text) then
        outbound.index = outbound.index + 1
        if outbound.index > outbound.count then
            sync.lastDelivered = { stamp = outbound.stamp, at = now }
            sync.outbound = nil
        end
    end
end

local function senderGuid(sender)
    local name = RC.BaseName(sender)
    if not name then return nil end
    if RC.names then return RC.names[name:lower()] end
end

local function receiveData(guid, stamp, data, now)
    local index, count, checksum, chunk = data:match("^(%d+)|(%d+)|(%x%x%x%x%x%x%x%x)|([A-Za-z0-9+/=]+)$")
    index, count = tonumber(index), tonumber(count)
    if not RC.Integer(count, 1, maxParts) or not RC.Integer(index, 1, count)
        or #chunk > sliceBytes or (index < count and #chunk ~= sliceBytes) then return end

    local previous = sync.inbound[guid]
    if previous and previous.stamp > stamp then return end
    if not previous or previous.stamp < stamp then
        local inProgress = 0
        for _ in pairs(sync.inbound) do inProgress = inProgress + 1 end
        if not previous and inProgress >= maxTransfers then return end
        previous = { stamp = stamp, count = count, checksum = checksum, chunks = {}, received = 0, bytes = 0, last = now }
        sync.inbound[guid] = previous
    end
    if previous.count ~= count or previous.checksum ~= checksum then return end
    if previous.chunks[index] then
        if previous.chunks[index] ~= chunk then sync.inbound[guid] = nil end
        return
    end
    previous.chunks[index] = chunk
    previous.received = previous.received + 1
    previous.bytes = previous.bytes + #chunk
    previous.last = now
    if previous.bytes > maxBytes then sync.inbound[guid] = nil return end
    if previous.received ~= previous.count then return end

    sync.inbound[guid] = nil
    local encoded = table.concat(previous.chunks)
    if RC.Digest(encoded) ~= checksum then return end
    local payload = RC.Call(C_EncodingUtil and C_EncodingUtil.DecodeBase64, encoded)
    local record = type(payload) == "string" and RC.Unpack(payload, now)
    if not record or record.guid ~= guid or record.updatedAt ~= stamp
        or record.name:lower() ~= RC.members[guid]:lower() then return end
    RC.Accept(record)
end

function RC.Receive(prefix, text, channel, sender)
    if not RC.Eligibility.Allows() then return end
    prefix, text, channel, sender = RC.Plain(prefix), RC.Plain(text), RC.Plain(channel), RC.Plain(sender)
    if prefix ~= RC.prefix or channel ~= "GUILD" or not RC.guild or not RC.player
        or type(text) ~= "string" or #text > 255 then return end
    if not RC.CheckEligibility(RC.Eligibility.Generation()) then return end
    local source = senderGuid(sender)
    if not source or source == RC.player.guid then return end
    local version, guildId, operation, guid, stamp, tail = text:match("^(%d+)|(%d+)|([AQD])|([^|]+)|(%d+)(.*)$")
    local now = RC.Now()
    stamp = tonumber(stamp)
    if version ~= "1" or guildId ~= RC.guild.id or not RC.Guid(guid)
        or not RC.Integer(stamp, 1, now + RC.maxFutureSeconds) then return end
    if operation == "Q" then
        local record = RC.Own()
        if tail == "" and guid == RC.player.guid and record and stamp <= record.updatedAt then offer(record, now) end
        return
    end
    if guid ~= source then return end
    local known = RC.Records()[guid]
    if known and known.updatedAt >= stamp then return end
    if operation == "A" and tail == "" then
        local pending, requested = sync.inbound[guid], sync.requested[guid]
        if pending and pending.stamp == stamp and now - pending.last < requestAgain then return end
        if requested and requested.stamp == stamp and now - requested.at < requestAgain then return end
        sync.requested[guid] = { stamp = stamp, at = now }
        queue("Q", guid, stamp)
    elseif operation == "D" and tail:sub(1, 1) == "|" then
        receiveData(guid, stamp, tail:sub(2), now)
    end
end
