# Contributing

Bug reports from other Macs help most, because Noonday has only been run on one. Include your Mac model and macOS version.

## Before a pull request

`./check.sh` has to pass. It generates the Xcode project, runs the tests and then drives the real app, so a popover appears for a few seconds. Don't type while it is open.

Change `project.yml`, never `Noonday.xcodeproj`: the project file is generated and git ignores it.

## Seeing every state

The app can run on invented events, without touching your calendars or settings:

```bash
./build.sh
app=build/Noonday.app/Contents/MacOS/Noonday
$app --demo busy --dark
$app --demo denied --light
$app --demo busy --settings 0
```

The other options are listed at the top of `Sources/Noonday/App/Demo.swift`.

## Signing with your own certificate

The default build is signed to run locally. macOS may treat each new build as a different app and ask for calendar access again. To avoid that, create `Local.xcconfig` as described in `Config.xcconfig`. Git ignores that file.

## Making a release

Update the version in `project.yml` and the changelog, then run `./tools/release.sh`. The files land in `build/release`. Upload all four to a GitHub release tagged `v` plus the version: installed copies read `appcast.xml` from the latest release, so a release without it breaks updating.

Updates are signed with a private key called `noonday` in the maintainer's keychain. Only builds signed with it are accepted as updates. The script signs without a certificate on purpose, since an Apple Development signature contains the developer's email address, and it stops if it finds personal data in the app.
