local _, RC = ...

-- Restricted's Club ID is pinned to the guild scope from the owner's accepted crafting export.
-- Forever shard labels can change. They are not a substitute for the exact Club ID.
local restrictedClubId = "505583991"
local Eligibility = {}
RC.Eligibility = Eligibility

local state, context, generation = "unknown", nil, 0
local previouslyAuthorized = false
local removalPending, removedPlayer
local sessionEnded

function Eligibility.IsRestrictedClub(value)
    return RC.GuildId(value) == restrictedClubId
end

function Eligibility.State()
    return state
end

function Eligibility.Context()
    return context
end

function Eligibility.Generation()
    return generation
end

function Eligibility.Allows(expectedGeneration)
    return state == "authorized" and (expectedGeneration == nil or expectedGeneration == generation)
end

local function inspect(player)
    if not player then return "unknown" end
    local inGuild = RC.Plain(RC.Call(IsInGuild))
    if inGuild == false then return "unauthorized" end
    if inGuild ~= true then return "unknown" end
    local name, rank = RC.Call(GetGuildInfo, "player")
    name, rank = RC.Text(name, 120), RC.Text(rank, 100)
    if not name then return "unknown" end
    if name ~= RC.guildName then return "unauthorized" end

    local club = RC.Plain(RC.Call(C_Club and C_Club.GetGuildClubId))
    local id = RC.GuildId(club)
    if not id then return "unknown" end
    if id ~= restrictedClubId then return "unauthorized" end
    -- No roster scan is needed for eligibility. Wait for the game's self member record.
    local selfInfo = RC.Plain(RC.Call(C_Club.GetMemberInfoForSelf, club))
    if type(selfInfo) ~= "table" or RC.Plain(selfInfo.isSelf) ~= true then return "unknown" end
    local selfGuid = RC.Plain(selfInfo.guid)
    if selfGuid ~= nil and RC.Guid(selfGuid) ~= player then return "unknown" end
    return "authorized", { id = id, club = club, name = name, guid = player, rank = rank }
end

local function update(nextState, nextContext)
    local previousState, previousContext = state, context
    if nextContext then
        previouslyAuthorized = true
    elseif previouslyAuthorized then
        nextState = "revoked"
    end
    state, context = nextState, nextContext
    if state ~= previousState or (context and previousContext and context.guid ~= previousContext.guid) then
        generation = generation + 1
        if Eligibility.Changed then Eligibility.Changed(state, previousState, context, previousContext) end
    end
    return state, context
end

function Eligibility.Refresh(event, value)
    if sessionEnded then return state, context end
    local player = RC.Guid(RC.Call(UnitGUID, "player"))
    if event == "CLUB_REMOVED" and Eligibility.IsRestrictedClub(value) then
        removalPending, removedPlayer = true, player or (context and context.guid)
        return update("unauthorized")
    end

    local nextState, nextContext = inspect(player)
    if removalPending then
        -- A removal event can arrive before the synchronous lookup stops returning the old club.
        -- Keep access suspended until the game reports a settled departure, an actual add, or a different character.
        if nextState == "unauthorized" or (removedPlayer and player and removedPlayer ~= player)
            or (event == "CLUB_ADDED" and Eligibility.IsRestrictedClub(value)) then
            removalPending, removedPlayer = nil, nil
        else
            return update("unauthorized")
        end
    end
    return update(nextState, nextContext)
end

function Eligibility.EndSession()
    sessionEnded = true
    return update("unknown")
end
