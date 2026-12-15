# CircleCI: build, deploy, rollback

The CircleCI config (`.circleci/config.yml`, branch `circleci-build-main`) has one pipeline with three actions.
Start any of them from CircleCI: open the project, choose **Trigger Pipeline**, pick the branch
`circleci-build-main`, and add parameters. Parameter type is **string** for all of them.

| Want | action | ipa_url | rollback_tag |
| --- | --- | --- | --- |
| Lint only (what every push runs) | leave out | leave out | leave out |
| Build + validate an IPA, no GitHub release | `build` (or leave out) | direct link to your decrypted Spotify IPA | leave out |
| Build + validate + publish a release | `deploy` | direct link to your decrypted Spotify IPA | leave out |
| Go back to an earlier release | `rollback` | leave out | e.g. `v1.0.0-beta.13-build.42` |

## One-time setup: GITHUB_TOKEN

Deploy and rollback talk to GitHub. In CircleCI go to **Project Settings > Environment Variables > Add Environment
Variable** and add `GITHUB_TOKEN`. Create it at GitHub > Settings > Developer settings > Fine-grained tokens, for the
repository `dmanase2030/vitrine` only, permission **Contents: Read and write**. Nothing else is needed. Build and
lint never use it. Deploy fails in the first seconds ("GITHUB_TOKEN is not set") if it is missing.

## Build

`action=build` (the default) with `ipa_url` set runs `build-ipa` (Mac, `make release`) and then
`validate-release`. The IPA is under the `build-ipa` job's **Artifacts** as `vitrine-ipa/vitrine-<version>.ipa`.
Rename `.zip` to `.ipa` if your browser did.

## Release validation

`validate-release` runs `scripts/validate-ipa.py` on the built IPA. The job fails (so a deploy stops) if:

- the size is outside 20 MB to 1900 MB (GitHub allows 2 GB per file),
- it is not a valid zip, has unsafe paths, or has a file named like the old Premium spoofer,
- there is not exactly one `Payload/*.app`, or `Info.plist` does not parse or lacks the bundle id, executable and version,
- the file is not named `vitrine-<version>.ipa` with the version in `version.txt`, or the tweak dylib does not contain that version,
- `Frameworks/spotifyglass.dylib` is missing, or the Spotify executable has no load command for it (the tweak was not injected),
- any `SGPremium` string is in the app's binaries, or `SPTPremiumService` in the tweak's own binaries. Spotify's own
  binary may name its own classes, so that second string is only checked in what this project adds.

`tweak-lint` also runs `scripts/check-no-premium.sh`, which fails if `SGPremium` or `SPTPremiumService` is in the source.

## Deploy

`action=deploy` with `ipa_url`: `tweak-lint` and `preflight-release` (token, tag, ipa_url), then `build-ipa`, then
`validate-release`, then `deploy-release`. That creates a **draft prerelease** on GitHub named
`v<version>-build.<pipeline number>` (for example `v1.0.0-beta.13-build.42`) with the IPA attached, marks it `[CURRENT]`,
and logs a CircleCI deploy marker (component `vitrine`, environment `sideload`, target version = that tag) that goes
pending > running > success, or failed with a reason. Find it under **Deploys** in CircleCI.

The release is a draft on purpose. The repository is public and the IPA contains Spotify's app, so **never click
Publish**. Open the draft (GitHub > Releases, only you can see it) to download the IPA, or use the build's CircleCI artifact.

## Rollback

`action=rollback` with `rollback_tag` set to the tag of an earlier deploy. `rollback-release` checks the release exists and
has a fully uploaded `.ipa`, downloads it and validates it again, moves the `[CURRENT]` marker to it, and logs a rollback
deploy marker for that tag. The IPA is also attached to the run as an artifact (`vitrine-ipa`) to download and sideload.
Drafts cannot be GitHub's "latest release", which is why current is shown by the `[CURRENT]` name prefix.

## The Rollback button on CircleCI's Deploys page

The button runs a separate **pipeline definition**, not `config.yml`. This repo has the file for it: `.circleci/rollback.yml`.
Its job `deploy-release-rollback` reads what you pick in the dialog (`pipeline.deploy.target_version`, the component,
environment, current version and reason) and runs the same steps as `action=rollback`. The target version it expects is the
release tag a deploy made (`v<version>-build.<n>`), which is exactly what the deploy markers record as the version.
It fetches its scripts from the `circleci-build-main` branch itself, so it does not depend on which branch it starts on.

To register it: **Project Settings > Deploys**. Make a pipeline definition named `rollback` (config file path
`.circleci/rollback.yml`, same GitHub repository) under **Project Settings > Project Setup**, then choose it on the
**Rollback pipeline** card and save. Skip the wizard's "generate rollback config" step (choose "I already have a rollback
config"); the wizard builds its config from a deploy job it finds in `config.yml` and fails with "no deployment jobs found"
when it cannot find one. Pipelines started from the Deploys page run on the project's default branch (`main`), which has no
`.circleci` folder, so if the button does nothing, run the rollback with Trigger Pipeline on `circleci-build-main` instead.
