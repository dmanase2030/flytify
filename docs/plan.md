# Plan

_Written from this chat. The chat so far holds only a greeting, so step 1 is the one that is still
open; the rest is what follows once it lands._

| # | Step | What it needs |
|---|---|---|
| 1 | **Pick the task.** Name the change: a bug (with the symptom and the screen it shows on), a feature, or a refactor. | One sentence from you saying what to change and where you see it. |
| 2 | **Read the ground rules.** `AGENTS.md` and `docs/tweaks.md`: which layer the change belongs to, and which of the two looks it touches. | Nothing from you — I read both before touching code. |
| 3 | **Find the code.** Search `tweak/Sources/` for the file that owns the behaviour. Behaviour shared by both looks lives in `Shared/`; Spotify's own screens are `Native/`; the mod's own look is `Redesigned/`. | The name of a class, screen, or setting key if you have it. |
| 4 | **Pin it against the app.** Confirm every class and selector against a recorded view tree (`trees/clean/`, `make session`) or the binary before hooking anything. | A recorded tree for the screen, or a phone session if there is none. |
| 5 | **Make the smallest change.** One look only; if both need it, each keeps its own copy under its own name. Imports must still run `Core <- Settings <- Shared <- Native \| Redesigned <- App`. | — |
| 6 | **Check the build.** `make quick` for a tweak-only change (seconds), `env -u MAKELEVEL gmake -C tweak clean package` to compile without the phone, `scripts/check-layers.sh` for the layer rule. | A reachable phone and signing for `make install`; otherwise the compile-only path. |
| 7 | **Check it on the phone.** Look at the screen the change affects, in the look it belongs to. | The phone, and `make log` if a `[spotifyglass]` line is the evidence. |
| 8 | **Commit.** `feat:` or `fix:` so Release Please bumps `version.txt` and fills `CHANGELOG.md`; `chore:`, `refactor:`, `docs:` stay out. | — |
| 9 | **Add the What's new line** if this ships in a release: a new block at the top of `SGWhatsNewEntries` in `tweak/Sources/App/WhatsNew/WhatsNew.m`. | A symbol, a title and a one-line subtitle per highlight. |

Steps 1 and 4 are the only ones that can stall on input from you.
