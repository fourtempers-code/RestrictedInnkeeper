# RestrictedInnkeeper

RestrictedInnkeeper gives the Restricted Alliance guild a single in-game window for its guild message of the day, a searchable roster, and optional profession and recipe sharing.

**Compatibility**

World of Warcraft: Forever 1.60.1, interface 16001. The prepared first Beta is 1.2.1-beta.2. It has no required addon dependencies. Ordinary members can use all in-game features available to their guild character without Restricted Sync, website sign-in, or Battle.net authorization.

The addon activates only after the game confirms the current character in Restricted. A matching guild name alone is insufficient. The game must report the configured Guild Club ID and a valid self-member record. Guild access is checked again when the game reports a membership or character change.

## Install and update

See [Installation and Updates](INSTALL.md) for WowUp, manual installation, upgrading a previous copy, and rollback. From a Restricted guild character, use the minimap emblem or `/restrictedinnkeeper` to open the window. `/rcraft` and `/restrictedcraft` go directly to Professions & Crafting. Use `/restrictedinnkeeper version` to verify the installed version.

## Share recipes

From Professions & Crafting, enable sharing on each character you want to list. Open each of that character's profession windows while it loads. The addon tracks learned recipes exposed by the game and marks incomplete scans as partial. Participating guildmates exchange opted-in recipe records through hidden guild addon messages. Turning sharing off queues a withdrawal. Online overlap and game delivery limits affect how quickly other copies update. **Prepare Guild Export** is available as a manual owner fallback.

See the [Privacy Notice](PRIVACY.md) for local guild records, recipe exchanges, roster review, and the optional owner collector.

## License

RestrictedInnkeeper is free of charge for personal use. Restricted-owned material is All Rights Reserved with express permission to download, install, use, back up, reinstall, and update official unmodified releases for personal gameplay. The guild emblem and branding are separately reserved. Nedyar's applicable MIT permissions are preserved. [License and Attribution](LICENSE.md)

## Interface previews

These previews use the simulated client and synthetic fixtures. [Overview](.previews/overview-simulated.png) · [Guild Roster](.previews/roster-simulated.png) · [Professions & Crafting](.previews/crafting-simulated.png)

## Support

For installation help, private issues, or privacy questions, contact the guild owner through Restricted Discord. Include the addon version, client version, and steps to reproduce. Please reproduce with synthetic examples before attaching anything to a public issue. Keep SavedVariables, guild exports, chat screenshots, and identity information out of public issues.

## Development

See the [Changelog](CHANGELOG.md) and [License and Attribution](LICENSE.md). The addon uses its own `RSTRCRAFT1` protocol and preserves the account-level `RestrictedCraftingDB` save. Test fixtures use simulated clients and synthetic characters.

```sh
for test in addon/test.lua addon/test-innkeeper-guild.lua addon/test-innkeeper-ui.lua addon/test-roster-capture.lua; do
  lua5.1 "$test" || exit
done
```
