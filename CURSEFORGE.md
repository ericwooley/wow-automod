# CurseForge Submission

## Project Name

AutoMod AI Profiles

## Summary

Save and apply Classic Era control profiles for macros, action bars, key
bindings, and selected game settings.

## Description

Copy this section into the CurseForge project description.

### Keep Your Controls Consistent

Stop rebuilding macros, action bars, and key bindings for each control setup.
AutoMod AI Profiles saves these choices as profiles that you can review and
apply.

![AutoMod AI Profiles showing two Mage control profiles](https://raw.githubusercontent.com/ericwooley/wow-automod/main/assets/screenshots/profiles.png)

AutoMod AI Profiles supports World of Warcraft Classic Era. Each character
keeps its own profiles. A profile can:

- Create or update macros.
- Place known spells and managed macros on supported action-bar slots.
- Assign keys to supported action-bar slots.
- Set Always Show Action Bars and Auto Loot.
- Include notes that explain the controls and their use.

Enter `/automod` to open AutoMod AI Profiles. Add a profile, select it, and
review every proposed change. Choose **Use This Profile**, review the plan, and
choose **Apply Changes** when you are ready.

![A Mage profile with its main controls and usage notes](https://raw.githubusercontent.com/ericwooley/wow-automod/main/assets/screenshots/mage-profile-details.png)

### Create Profiles With an AI Assistant

AutoMod AI Profiles prepares instructions that you can copy to the AI assistant
of your choice. The instructions include the current character, known
abilities, action bar, keys, and saved preferences. You copy the final profile
definition back into AutoMod AI Profiles for review.

The Character Export tab creates a copyable snapshot for questions about your
character. It can include character progress, equipment, inventory, quests,
abilities, talents, professions, reputation, effects, action bars, keys, and
macros.

### Review and Recovery

AutoMod AI Profiles applies profile changes outside combat. It saves affected
values before each apply operation and restores them when an operation fails.
If the restore cannot finish, AutoMod AI Profiles keeps the remaining repair
steps available.

AutoMod AI Profiles parses profile definitions as data and validates them before
use. It rejects unsupported settings, duplicate keys, unsafe replacements, and
macros that use `/run`, `/script`, `/dump`, `/console`, or `/click`.

Character Export can briefly open and close profession windows to refresh
missing recipe data. It does not cast combat abilities or control your
character.

### Avatar Note

The project avatar is illustrative artwork. It does not show the in-game
interface.

### Support and Source

Report problems or request features through the
[AutoMod AI Profiles issue tracker](https://github.com/ericwooley/wow-automod/issues).

View the source code in the
[AutoMod AI Profiles repository](https://github.com/ericwooley/wow-automod).

## Submission Files

- Project avatar: `assets/automod-avatar-400.png`
- Profile screenshot: `assets/screenshots/profiles.png`
- Mage details screenshot: `assets/screenshots/mage-profile-details.png`
- Addon file: `dist/AutoMod.zip`
- Project name: `AutoMod AI Profiles`
- License: `MIT License`
- Release type: `Release`
- Game version: Select the Classic Era version that matches the interface value
  in `AutoMod/AutoMod.toc`.

## Automated Release Channels

The GitHub `release` environment must contain this secret:

- `CURSEFORGE_API_TOKEN`: A CurseForge API token with access to project
  `1672419`.

Every push to `main` uploads a beta file. The workflow calculates its version
from commits after the latest stable `vX.Y.Z` tag. The GitHub beta build number
makes each beta version unique.

The release rules follow
[Conventional Commits 1.0.0](https://www.conventionalcommits.org/en/v1.0.0/):

- A breaking change selects the next major version.
- A `feat:` commit selects the next minor version.
- All other allowed commit types select the next patch version.

Run this command to see the next stable version:

```sh
./scripts/next_release_version.sh --next
```

Create and push the matching stable tag:

```sh
git tag v0.16.0
git push origin v0.16.0
```

Open **Actions**, select **Release AutoMod AI Profiles**, and select **Run
workflow**. Enter the existing tag in the `tag` field. The workflow rejects a
tag that does not match the calculated version. Pushing the tag alone does not
upload a stable file.

## Author Checks

- Confirm that you own or have permission to use all packaged code and artwork.
- Add credit for any third-party content before submission.
- Keep the avatar note if an image-generation tool helped create the artwork.
- Upload only releases with functional addon changes or required fixes.
- Keep external file download links out of the CurseForge description.
