-- Profession-session selection and learned-recipe handling adapted from
-- Nedyar's MIT-licensed Guild Professions & Recipes Scanner.lua.
local _, RC = ...

local TradeSkill = C_TradeSkillUI or {}
local refreshAfter = 6 * 60 * 60

local function professionId(info)
    if type(info) ~= "table" then return nil end
    local parent = RC.Plain(info.parentProfessionID)
    if RC.Integer(parent, 1, 2147483647) then return parent end
    local id = RC.Plain(info.professionID)
    if RC.Integer(id, 1, 2147483647) then return id end
end

local function ownSession()
    if RC.Call(TradeSkill.IsTradeSkillReady) ~= true or RC.Call(TradeSkill.IsDataSourceChanging) == true then
        return false
    end
    return RC.Call(TradeSkill.IsTradeSkillLinked) ~= true and RC.Call(TradeSkill.IsTradeSkillGuild) ~= true
        and RC.Call(TradeSkill.IsTradeSkillGuildMember) ~= true and RC.Call(TradeSkill.IsNPCCrafting) ~= true
end

local function readProfessionLevels(professions, now, ...)
    local changed = false
    for index = 1, select("#", ...) do
        local slot = RC.Plain(select(index, ...))
        if type(slot) == "number" then
            local name, _, skill, _, _, _, id = RC.Call(GetProfessionInfo, slot)
            name, skill, id = RC.Text(name, 80), RC.Plain(skill), RC.Plain(id)
            if name and RC.Integer(skill, 0, 5000) and RC.Integer(id, 1, 2147483647) then
                local previous = professions[id]
                if not previous then
                    professions[id] = { id = id, name = name, skill = skill, observedAt = now, complete = false, recipes = {} }
                    changed = true
                elseif previous.skill ~= skill or previous.name ~= name then
                    previous.skill, previous.name = skill, name
                    changed = true
                end
            end
        end
    end
    return changed
end

local function recipeData(id, info)
    local name = type(info) == "table" and RC.Text(info.name, 160)
    name = name or RC.Text(RC.Call(C_Spell and C_Spell.GetSpellName, id), 160)
    if not name then return nil end
    local itemId, itemName
    local link = RC.Plain(RC.Call(TradeSkill.GetRecipeItemLink, id))
    if type(link) == "string" then
        itemId = tonumber(link:match("|Hitem:(%d+)"))
        itemName = RC.Text(link:match("|h%[(.-)%]|h"), 160)
    end
    if not itemId then
        local schematic = RC.Call(TradeSkill.GetRecipeSchematic, id, false)
        if type(schematic) == "table" then itemId = RC.Plain(schematic.outputItemID) end
    end
    if not RC.Integer(itemId, 1, 2147483647) then itemId = nil end
    if itemId and not itemName then itemName = RC.Text(RC.Call(C_Item and C_Item.GetItemNameByID, itemId), 160) end
    return { id = id, name = name, itemId = itemId, itemName = itemName }
end

local function sameRecipes(left, right)
    if #left ~= #right then return false end
    for index, recipe in ipairs(left) do
        local other = right[index]
        if recipe.id ~= other.id or recipe.name ~= other.name
            or recipe.itemId ~= other.itemId or recipe.itemName ~= other.itemName then return false end
    end
    return true
end

function RC.CombineRecipes(previous, current)
    local index, result = {}, {}
    for _, list in ipairs({ previous, current }) do
        for _, recipe in ipairs(list) do index[recipe.id] = recipe end
    end
    for _, recipe in pairs(index) do result[#result + 1] = recipe end
    table.sort(result, function(left, right) return left.id < right.id end)
    return result
end

local function readOwnWindow(professions, now)
    if not ownSession() then return false end
    local child = RC.Call(TradeSkill.GetChildProfessionInfo)
    local base = RC.Call(TradeSkill.GetBaseProfessionInfo)
    local id = professionId(child) or professionId(base)
    local profession = id and professions[id]
    if not profession then return false end
    local ids = RC.Call(TradeSkill.GetAllRecipeIDs)
    local complete = type(ids) == "table" and #ids > 0
    if not complete then ids = RC.Call(TradeSkill.GetFilteredRecipeIDs) end
    if type(ids) ~= "table" or #ids == 0 or #ids > 7500 then return false end

    local recipes, seen = {}, {}
    for _, recipeId in ipairs(ids) do
        recipeId = RC.Plain(recipeId)
        if not RC.Integer(recipeId, 1, 2147483647) then complete = false
        elseif not seen[recipeId] then
            seen[recipeId] = true
            local info = RC.Call(TradeSkill.GetRecipeInfo, recipeId)
            local learned = type(info) == "table" and RC.Plain(info.learned)
            if type(info) ~= "table" or type(learned) ~= "boolean" then complete = false
            elseif learned and RC.Plain(info.isDummyRecipe) ~= true then
                local recipe = recipeData(recipeId, info)
                if recipe then
                    recipes[#recipes + 1] = recipe
                else
                    complete = false
                end
            end
        end
    end
    if not complete then
        if #recipes == 0 then return false end
        recipes = RC.CombineRecipes(profession.recipes, recipes)
    else
        table.sort(recipes, function(left, right) return left.id < right.id end)
    end
    if not complete and profession.complete and sameRecipes(recipes, profession.recipes) then return false end
    if profession.complete == complete and sameRecipes(recipes, profession.recipes)
        and now - profession.observedAt < refreshAfter then return false end
    profession.observedAt, profession.complete, profession.recipes = now, complete, recipes
    return true
end

local function markLearned(professions, recipeId, now)
    if not RC.Integer(recipeId, 1, 2147483647) then return false end
    local info = RC.Call(TradeSkill.GetProfessionInfoByRecipeID, recipeId)
    local id = professionId(info)
    if not id then
        local skill, _, parent = RC.Call(TradeSkill.GetTradeSkillLineForRecipe, recipeId)
        parent, skill = RC.Plain(parent), RC.Plain(skill)
        id = RC.Integer(parent, 1, 2147483647) and parent or skill
    end
    local profession = id and professions[id]
    if not profession then return false end
    for _, recipe in ipairs(profession.recipes) do
        if recipe.id == recipeId then return false end
    end
    local recipe = recipeData(recipeId, RC.Call(TradeSkill.GetRecipeInfo, recipeId))
    if not recipe then return false end
    profession.recipes = RC.CombineRecipes(profession.recipes, { recipe })
    profession.observedAt, profession.complete = now, false
    return true
end

function RC.Scan(includeWindow, learned)
    local current = RC.Own()
    if not current or not current.sharing then return end
    local now, professions = RC.Now(), {}
    for _, previous in ipairs(current.professions) do
        professions[previous.id] = {
            id = previous.id, name = previous.name, skill = previous.skill,
            observedAt = previous.observedAt, complete = previous.complete, recipes = previous.recipes,
        }
    end
    local changed = readProfessionLevels(professions, now, RC.Call(GetProfessions))
    if learned then
        for recipeId in pairs(learned) do
            changed = markLearned(professions, recipeId, now) or changed
        end
    end
    if includeWindow then changed = readOwnWindow(professions, now) or changed end
    if changed then
        local values = {}
        for _, profession in pairs(professions) do values[#values + 1] = profession end
        RC.SetOwn(true, values)
    end
end
