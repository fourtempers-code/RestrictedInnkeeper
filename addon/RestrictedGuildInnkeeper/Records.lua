local _, RC = ...

RC.guildName = "Restricted"
RC.prefix = "RSTRCRAFT1"
RC.maxWireBytes = 65536
RC.maxRecipes = 1500
RC.maxProfessions = 16
RC.maxMembers = 1000
RC.maxFutureSeconds = 300

function RC.Plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function checked(ok, ...)
    if ok then return ... end
end

function RC.Call(method, ...)
    if type(method) == "function" then return checked(pcall(method, ...)) end
end

function RC.Integer(value, minimum, maximum)
    return type(value) == "number" and value >= minimum and value <= maximum and value == math.floor(value)
end

function RC.Text(value, limit)
    value = RC.Plain(value)
    if type(value) == "string" and #value > 0 and #value <= limit and not value:find("[%z\1-\31\127]") then
        return value
    end
end

function RC.Guid(value)
    value = RC.Text(value, 48)
    local server, serial
    if value then server, serial = value:match("^Player%-([1-9]%d*)%-(%x+)$") end
    if server and #server <= 10 and #serial <= 16 then return value end
end

function RC.GuildId(value)
    value = RC.Plain(value)
    if RC.Integer(value, 1, 9007199254740991) then value = string.format("%.0f", value) end
    if type(value) == "string" and #value <= 24 and value:match("^[1-9]%d*$") then return value end
end

function RC.Now()
    return RC.Call(GetServerTime) or time()
end

function RC.BaseName(full)
    full = RC.Text(full, 120)
    if full then return full:match("^([^%-]+)") end
end

function RC.Roster()
    if not RC.Eligibility.Allows() then return nil end
    local count = RC.Plain(RC.Call(GetNumGuildMembers))
    if not RC.Integer(count, 1, RC.maxMembers) then return nil end
    local members, all = {}, true
    local function row(name, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, guid)
        return RC.BaseName(name), RC.Guid(guid)
    end
    for index = 1, count do
        local name, guid = row(RC.Call(GetGuildRosterInfo, index))
        if name and guid then members[guid] = name else all = false end
    end
    return members, all
end

function RC.Player()
    if not RC.Eligibility.Allows() then return nil end
    local guid = RC.Guid(RC.Call(UnitGUID, "player"))
    if not guid then return nil end
    local realm = RC.Text(RC.Call(GetNormalizedRealmName), 96) or RC.Text(RC.Call(GetRealmName), 96) or ""
    local name, surname = RC.Call(UnitName, "player")
    name, surname = RC.Text(name, 100), RC.Text(surname, 100)
    local rosterName = RC.members and RC.members[guid]
    if rosterName then
        name = rosterName
    elseif name and surname and not name:find(" ", 1, true)
        and surname:gsub("%s+", "") ~= realm:gsub("%s+", "") then
        name = name .. " " .. surname
    end
    if name then return { guid = guid, name = name, realm = realm } end
end

local function escape(value)
    return (tostring(value):gsub("[%%|;%z\1-\31\127]", function(byte)
        return string.format("%%%02X", string.byte(byte))
    end))
end

local function unescape(value)
    return (value:gsub("%%(%x%x)", function(byte) return string.char(tonumber(byte, 16)) end))
end

local function split(value, delimiter, maximum)
    local fields, start = {}, 1
    while true do
        local first = value:find(delimiter, start, true)
        if not first then
            fields[#fields + 1] = value:sub(start)
            return fields
        end
        if #fields >= maximum - 1 then return nil end
        fields[#fields + 1] = value:sub(start, first - 1)
        start = first + 1
    end
end

function RC.Digest(value)
    local hash = 5381
    for i = 1, #value do hash = (hash * 33 + value:byte(i)) % 4294967296 end
    return string.format("%08x", hash)
end

local function timestamp(value, now)
    return RC.Integer(value, 1420070400, now + RC.maxFutureSeconds)
end

function RC.CleanRecord(record, now)
    if type(record) ~= "table" then return nil end
    local guid, name = RC.Guid(record.guid), RC.Text(record.name, 75)
    local realm = record.realm == "" and "" or RC.Text(record.realm, 96)
    if not guid or not name or not name:match("^%S+ %S+$") or not realm or not timestamp(record.updatedAt, now)
        or type(record.sharing) ~= "boolean" or type(record.professions) ~= "table"
        or #record.professions > RC.maxProfessions or (not record.sharing and #record.professions ~= 0) then
        return nil
    end
    local professions, seen, total = {}, {}, 0
    for _, value in ipairs(record.professions) do
        if type(value) ~= "table" then return nil end
        local id, professionName = value.id, RC.Text(value.name, 80)
        if not RC.Integer(id, 1, 2147483647) or seen[id] or not professionName
            or not RC.Integer(value.skill, 0, 5000) or not timestamp(value.observedAt, now)
            or value.observedAt > record.updatedAt or type(value.complete) ~= "boolean" or type(value.recipes) ~= "table"
            or #value.recipes + total > RC.maxRecipes then return nil end
        seen[id] = true
        local recipes, seenRecipe = {}, {}
        for _, recipe in ipairs(value.recipes) do
            if type(recipe) ~= "table" then return nil end
            local recipeId, recipeName = recipe.id, RC.Text(recipe.name, 160)
            if not RC.Integer(recipeId, 1, 2147483647) or seenRecipe[recipeId] or not recipeName then return nil end
            if recipe.itemId ~= nil and not RC.Integer(recipe.itemId, 1, 2147483647) then return nil end
            local itemName = RC.Text(recipe.itemName, 160)
            if recipe.itemName ~= nil and not itemName then return nil end
            seenRecipe[recipeId] = true
            recipes[#recipes + 1] = { id = recipeId, name = recipeName, itemId = recipe.itemId, itemName = itemName }
        end
        total = total + #recipes
        table.sort(recipes, function(a, b) return a.id < b.id end)
        professions[#professions + 1] = {
            id = id, name = professionName, skill = value.skill, observedAt = value.observedAt,
            complete = value.complete, recipes = recipes,
        }
    end
    table.sort(professions, function(a, b) return a.id < b.id end)
    return { guid = guid, name = name, realm = realm, updatedAt = record.updatedAt, sharing = record.sharing, professions = professions }
end

function RC.Pack(record)
    local lines = { table.concat({ record.guid, escape(record.name), escape(record.realm), record.updatedAt, record.sharing and 1 or 0 }, ";") }
    for _, value in ipairs(record.professions) do
        lines[#lines + 1] = table.concat({ "p", value.id, escape(value.name), value.skill, value.observedAt, value.complete and 1 or 0 }, ";")
        local previousId = 0
        for _, recipe in ipairs(value.recipes) do
            lines[#lines + 1] = table.concat({ "r", recipe.id - previousId, escape(recipe.name),
                recipe.itemId or "", recipe.itemName and escape(recipe.itemName) or "" }, ";")
            previousId = recipe.id
        end
    end
    return table.concat(lines, "\n")
end

function RC.Unpack(payload, now)
    if #payload > RC.maxWireBytes then return nil end
    local rows = split(payload, "\n", RC.maxRecipes + RC.maxProfessions + 1)
    local head = rows and split(rows[1], ";", 5)
    if not head or #head ~= 5 or (head[5] ~= "0" and head[5] ~= "1") then return nil end
    local record = { guid = head[1], name = unescape(head[2]), realm = unescape(head[3]),
        updatedAt = tonumber(head[4]), sharing = head[5] == "1", professions = {} }
    local current, previousId
    for index = 2, #rows do
        local fields = split(rows[index], ";", 6)
        if fields and fields[1] == "p" and #fields == 6 and (fields[6] == "0" or fields[6] == "1") then
            current = { id = tonumber(fields[2]), name = unescape(fields[3]), skill = tonumber(fields[4]),
                observedAt = tonumber(fields[5]), complete = fields[6] == "1", recipes = {} }
            record.professions[#record.professions + 1] = current
            previousId = 0
        elseif fields and fields[1] == "r" and #fields == 5 and current then
            local delta = tonumber(fields[2])
            local itemId = tonumber(fields[4])
            if not RC.Integer(delta, 1, 2147483647) or (fields[4] ~= "" and not itemId) then return nil end
            previousId = previousId + delta
            current.recipes[#current.recipes + 1] = { id = previousId, name = unescape(fields[3]), itemId = itemId,
                itemName = fields[5] ~= "" and unescape(fields[5]) or nil }
        else
            return nil
        end
    end
    return RC.CleanRecord(record, now)
end

local function jsonString(value)
    return '"' .. value:gsub('[%z\1-\31\\"]', function(byte)
        if byte == '"' or byte == "\\" then return "\\" .. byte end
        return string.format("\\u%04x", string.byte(byte))
    end) .. '"'
end

local function jsonArray(values, encode)
    local result = {}
    for index, value in ipairs(values) do result[index] = encode(value) end
    return "[" .. table.concat(result, ",") .. "]"
end

local function jsonRecipe(value)
    return '{"id":' .. value.id .. ',"name":' .. jsonString(value.name)
        .. (value.itemId and ',"itemId":' .. value.itemId or "")
        .. (value.itemName and ',"itemName":' .. jsonString(value.itemName) or "") .. "}"
end

local function jsonProfession(value)
    return '{"id":' .. value.id .. ',"name":' .. jsonString(value.name) .. ',"skill":' .. value.skill
        .. ',"observedAt":' .. value.observedAt .. ',"complete":' .. tostring(value.complete)
        .. ',"recipes":' .. jsonArray(value.recipes, jsonRecipe) .. "}"
end

local function jsonCharacter(value)
    return '{"guid":' .. jsonString(value.guid) .. ',"name":' .. jsonString(value.name)
        .. ',"realm":' .. jsonString(value.realm) .. ',"updatedAt":' .. value.updatedAt
        .. ',"sharing":' .. tostring(value.sharing) .. ',"professions":' .. jsonArray(value.professions, jsonProfession) .. "}"
end

function RC.Export(guild, source, records, now)
    for _, record in ipairs(records) do now = math.max(now, record.updatedAt) end
    return '{"schema":"restricted-crafting-v1","guild":{"id":' .. jsonString(guild.id)
        .. ',"name":' .. jsonString(guild.name) .. '},"source":{"characterGuid":' .. jsonString(source)
        .. '},"exportedAt":' .. now .. ',"characters":' .. jsonArray(records, jsonCharacter) .. "}"
end
