RestrictedCraftingDB = {
    ["schema"] = 1,
    ["guilds"] = {
        ["1459008"] = {
            ["consent"] = { ["Player-3101-0abcef02"] = true },
            ["records"] = {
                ["Player-3101-0abcef01"] = {
                    ["guid"] = "Player-3101-0abcef01", ["name"] = "Alice Moonstone",
                    ["realm"] = "ShardPvE", ["sharing"] = false, ["updatedAt"] = 1796659300, ["professions"] = {},
                },
                ["Player-3101-0abcef02"] = {
                    ["guid"] = "Player-3101-0abcef02", ["name"] = "Bob Oakroot",
                    ["realm"] = "ShardPvE", ["sharing"] = true, ["updatedAt"] = 1796659311,
                    ["professions"] = {
                        [1] = {
                            ["id"] = 171, ["name"] = "Alchemy", ["skill"] = 225, ["complete"] = true,
                            ["observedAt"] = 1796659310,
                            ["recipes"] = {
                                [1] = { ["id"] = 100, ["name"] = 'Elixir of Steel; 60% "Bright"',
                                    ["itemId"] = 101, ["itemName"] = "Crafted Potion" },
                            },
                        },
                        [2] = {
                            ["id"] = 185, ["name"] = "Cooking", ["skill"] = 45, ["complete"] = false,
                            ["observedAt"] = 1796659310, ["recipes"] = {},
                        },
                    },
                },
            },
        },
    },
    ["upload"] = {
        ["guildId"] = "1459008", ["guildName"] = "Restricted", ["characterGuid"] = "Player-3101-0abcef02",
        ["eligibleGuids"] = { ["Player-3101-0abcef01"] = true, ["Player-3101-0abcef02"] = true },
    },
}
