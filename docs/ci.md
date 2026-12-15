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

The button runs a separate **pipeline definition**, not `config.yml`: one named `rollback` whose config file path is
`.circleci/rollback.yml`. CircleCI's deploy setup (the `circleci-deploy-setup` skill) expects this layout:

- the deploy job (`deploy-release` in `config.yml`) plans and updates deploy markers itself, with a literal plan name
  (`deploy`), `RUNNING` after the deploy step, and `SUCCESS`/`FAILED` at the end;
- the rollback job is named `<deploy job>-rollback` (`deploy-release-rollback`), reads the dialog's choices from
  `pipeline.deploy.*`, plans with `--rollback`, and has a cancel job;
- both files are on the repository's **default branch**. Pipelines started from the Deploys page run there, and CircleCI
  reports "config file .circleci/config.yml could not be located in main" for a branch that does not have the file.

The target version in the dialog is the release tag a deploy made (`v<version>-build.<n>`); that tag is exactly what the deploy
markers record as the version. `rollback.yml` verifies that draft release and its IPA, re-validates the IPA, marks the release
`[CURRENT]` and logs a rollback marker, with the same steps as `action=rollback`.

To register it: **Project Settings > Project Setup > Create pipeline definition** with name `rollback`, config file path
`.circleci/rollback.yml`, this repository (no triggers). Then **Project Settings > Deploys > Rollback pipeline**: choose
`rollback` and save. If the guided rollback setup says "no deployment jobs found", skip its generate step and choose "I
already have a rollback config". Any run needs the `GITHUB_TOKEN` project variable (the repository is private).
