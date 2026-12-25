# Convert agent guide

Reader: an agent about to change this repo.

## Intent

A file in, the kind the owner needs out, in two presses, saying beforehand what is lost. Comfortable density. The focal element is the row of things a file can become.

## Layout

| Part | Code | Job |
|---|---|---|
| Contract | `Sources/convert/Engine/Contract.swift` | The JSON the commands speak |
| Catalog | `Engine/Catalog.swift` | What each file can become, and the arguments |
| Commands | `Engine/Tools.swift` | Finding the three commands, running and stopping them |
| State | `Store.swift` | The files, the choices, the queue |
| Entry points | `main.swift`, `Flags.swift`, `Headless.swift`, `AppDelegate.swift` | Window, Finder, flags |
| Window | `UI/` | Banner, pages, cards, rows, keys, icon |
| Checks | `SelfTest.swift`, `Rehearsal.swift`, `tests/live.sh` | |
| Shared kit | `Vendor/` (copy of `../claude-mac-kit`; edit the kit, run its `scripts/kit-sync.sh`) | |

## Build, run, test

```bash
./build.sh --test                      # self-test, must end in ALL PASS
./build.sh --install                   # release build into ~/Applications
bash tests/live.sh                     # the installed app, out of sight: open, take a file, close, no process
.build/debug/convert --rehearse DIR "load; add /path/a.csv; key 2; settle; shot x"
```

A bare `swift build` fails on `@State` with the newest SDK; source `tools/sdk.sh` first (`build.sh` does).

## Before calling a change done

1. `--self-test` ends in ALL PASS, and `tests/live.sh` too.
2. For a window change, read `--rehearse` pictures in dark and light.
3. If the change needs something a command lacks, change the command in `~/Code/Claude/its-my-config/shell/zcmd` with a test there. No rule about formats goes in Swift.

## Release

`VERSION`, a `CHANGELOG.md` entry, `./build.sh --install`, checks, tag. Parent pushes.

## Constraints

- The commands own what is possible; the app asks each for `--capabilities` and keeps no format table.
- Every action shows the command, from the command's own answer.
- The original is never changed or replaced; results go beside it under a free name.
- No network. No update check, no download button.
- Closed, no process is left. No menu bar icon, widget, login item or scheduled job.
- UI copy is a state in short words, never a sentence about what the app is doing.
- Flair to keep: the press banner (sheets drifting through, faster while converting, stepping round the pointer), the drawn icon, the fanned sheets of the empty window that open under a held file, the tick that draws itself, the size bars, the choice mark that travels.
- Dock and app switcher: on unless switched off in Settings (no menu bar icon to find it by).
