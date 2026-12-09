# Packaging and release

## Build the ZIP

From the repository root:

```sh
make package
```

Add `LUA=/path/to/lua5.1 LUAC=/path/to/luac5.1` if yours have other names. This runs the checks and tests, then builds and verifies **`dist/BagMarks-<version>.zip`**. If verification fails, the previous ZIP stays. `python3 tools/package.py` builds the ZIP without the tests.

## Release from GitHub

1. Set the version in `BagMarks.toc` and add a `## <version>` section to `CHANGELOG.md`. Commit and push to `main`.
2. Tag that commit with the plain version, such as `1.8.1`, and push the tag.
3. On GitHub, draft a release from the tag and publish it.

Publishing starts [the release workflow](../.github/workflows/release.yml). It checks that the tag matches the TOC version and the changelog, runs `make package`, attaches the ZIP to the GitHub release, and uploads it to CurseForge project 1806693 for game version 1.60.1 with that version's changelog section. A prerelease uploads as Beta.

The workflow needs a repository secret named `CURSEFORGE_TOKEN` with a [CurseForge API token](https://www.curseforge.com/account/api-tokens).

**If an upload fails,** open the run in **Actions** and choose **Re-run failed jobs**. The GitHub job checks an existing ZIP by size and SHA-256. The CurseForge job skips the upload if an earlier attempt of the same run succeeded. If the connection dropped mid-upload, check [the project's files](https://www.curseforge.com/wow/addons/bagmarks/files/all) before rerunning.

## Upload to CurseForge by hand

Upload `dist/BagMarks-<version>.zip`, not GitHub's source ZIP or the Actions artifact. Choose game version **Forever 1.60.1**, not Classic or Retail. Paste that version's changelog section.

## What's in the ZIP

```text
BagMarks/
  BagMarks.toc
  Bindings.xml
  src/core/       saved data, rules, events
  src/features/   mail, selling, bank, protection
  src/ui/         settings, bag integrations, menus
  Media/
  docs/
  README.md
  CHANGELOG.md
  LICENSE
```

The game, the packager, the API audit and the tests all load scripts from the list in `BagMarks.toc`, so add any new script there. Blizzard loads `Bindings.xml` from the addon folder by itself.

The packager writes a record for each folder and standard file permissions, because CurseForge once rejected a ZIP without them. Builds are reproducible: the same commit gives the same ZIP.
