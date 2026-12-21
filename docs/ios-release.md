# iOS Releases

`asc` (the App Store Connect CLI) builds, uploads and submits. A project's own
CLAUDE.md or README wins on scheme, app ID and anything else it specifies.

Run `asc` commands that contact App Store Connect as `fish -c 'asc ...'`. The
1Password login is a fish function, so plain `asc` has no credentials. Check
flags with `asc <command> --help`.

## Version and build number

- Version is `YYYY.MM.N`: no leading zero on the month, `N` restarts at 1 each
  month. If existing tags follow another scheme, match them.
- Use the version Joe gives. Otherwise suggest the next one and wait for a yes.
- The build number is separate. Get it from
  `asc builds next-build-number --app APP_ID --version VERSION`.
- The app and every extension carry the same version and build number.
- Bump on a `release/VERSION` branch and merge it before archiving.

## Build and upload

1. Archive a clean checkout of `main` with the production scheme:
   `asc xcode archive --clean --configuration Release --destination 'generic/platform=iOS'`.
   Send the output to a log file. Keep the archive out of temporary folders: it
   holds the symbols needed to read crash reports.
2. Run `asc xcode export-options generate`, then stop Xcode renumbering the build:
   `plutil -insert manageAppVersionAndBuildNumber -bool NO PLIST`.
3. Export with `asc xcode export --export-options PLIST --ipa-path IPA`. If it
   fails with "Copy failed", put `/usr/bin` first on `PATH`: Homebrew's `rsync`
   breaks the export.
4. Upload only when asked: `asc builds upload --app APP_ID --ipa IPA --wait`.

## Submit

Run `asc validate`, then `asc review submit --dry-run`, and show Joe the result.
Submit with `--confirm` only after Joe approves that version and build.

## Tag

- Once the build is submitted to App Review, tag the commit it was archived
  from, which may not be `HEAD`. If a rejection leads to a new build, ask before
  moving the tag.
- TestFlight-only builds get `VERSION-beta.N` or `VERSION-rc.N`.
- Use an annotated tag. Group the changelog by what changed for users: Major
  Features, Improvements, Bug Fixes, Technical Details, Related Issues. Leave
  out empty groups.
- Read each issue before citing it in the changelog.
- For Jira links, get the site address from `acli jira workitem view KEY --json`,
  or ask. Never guess it from the repo or company name.
- Show the changelog before tagging, and ask before pushing the tag.
