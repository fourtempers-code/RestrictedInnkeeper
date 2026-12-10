# Installation and Updates

The first public Beta candidate is **1.2.1-beta.2**. When installing that approved build, use the attachment `RestrictedInnkeeper-1.2.1-beta.2-forever.zip` and check that `/restrictedinnkeeper version` reports `1.2.1-beta.2`.

Choose the **World of Warcraft: Forever** installation in your addon manager. The expected addon path is `<Forever installation>/Interface/AddOns/RestrictedGuildInnkeeper/RestrictedGuildInnkeeper.toc`. Select the client in WowUp rather than assuming the game folder name. Do not rename the addon folder.

## WowUp with GitHub or WowUp Hub

1. After the guild owner approves and publishes the Beta, choose Forever in WowUp and turn off automatic updates for this addon during the pilot.
2. Open **Get Addons → Install from URL** and paste the approved repository URL. Use the repository URL to associate the install with its provider. A direct ZIP URL is a one-time installation without an update source.
3. If the Hub lists the addon, you can instead search for **RestrictedInnkeeper** in **Get Addons** with Forever selected.
4. For a **Hub** installation, right-click **RestrictedInnkeeper → Channel → Beta** if the provider offers that control. For a **direct GitHub** installation, WowUp 2.25.5 does not offer an addon-specific channel control. Set the Forever installation's default addon channel to **Beta** under **Options → Clients → Edit** if you want direct GitHub to include prereleases once stable builds also exist. This setting affects the client, so prefer a separate test installation when using it. That WowUp version can offer a prerelease even under the Stable client default if the GitHub repository has no stable releases. If the provider cannot offer the expected file, report the client version and provider.
5. Launch WoW, check the AddOns list, and verify `/restrictedinnkeeper version` on a Restricted character.

## WowUp with CurseForge

Use **WowUp with CurseForge**, enable the CurseForge provider in **Options → Addons**, and choose Forever. After CurseForge approves the Beta, search for **RestrictedInnkeeper** or use the approved CurseForge project URL in **Install from URL** if that project supports URL installation. Opt into **Beta** for this addon. If the first Beta is hidden, try the Forever client's default Beta channel on a test installation. Stay with one provider per install. A Beta can be visible publicly. WowUp's Beta setting can also select a newer stable file.

## Replace a manually installed copy

1. Fully exit WoW. Back up `WTF/Account/<account>/SavedVariables/RestrictedGuildInnkeeper.lua` and any matching `.bak` file for each affected account. Also copy the working addon folder to a backup outside `Interface/AddOns`.
2. If WowUp identifies the existing folder with the desired provider and correct addon, select its Beta channel. If it is unlinked or points to the wrong project, move only `RestrictedGuildInnkeeper` out of AddOns, rescan, and install from the approved provider. Do not delete the account's WTF folder.
3. Verify that only one `RestrictedGuildInnkeeper` folder exists and there is no separate `RestrictedInnkeeper` folder or nested copy. Check the version, the minimap launcher, roster and recipe sharing settings on a Restricted character. On a nonmember character the launcher and guild screens should stay inactive.

For very old installations using `RestrictedCrafting`, make a backup of both saves, then copy `RestrictedCrafting.lua` to `RestrictedGuildInnkeeper.lua` only if the target does not already hold settings you need. Move the old addon folder out of AddOns before launching. This migration is unnecessary for existing RC5 installs.

## Manual install or rollback

With WoW closed, extract the approved release attachment so that its one top-level folder drops directly into AddOns. GitHub's automatic source-code ZIP is not the install attachment. To roll back, pause updates for the addon, move the Beta's addon folder outside AddOns, and restore the trusted prior folder. Keep the current account SavedVariables. The first Beta and RC5 share the same formats. An older SavedVariables backup is a separate recovery option and could omit data saved since it was made.

Release source and channel behavior are described in [WowUp's install guide](https://wowup.io/guide/get-addons/overview), [client settings](https://wowup.io/guide/options/wow-clients), [addon channel guide](https://wowup.io/guide/my-addons/addons), and the [2.25.5 direct GitHub provider](https://github.com/WowUp/WowUp/blob/v2.25.5/wowup-electron/src/app/addon-providers/github-addon-provider.ts).
