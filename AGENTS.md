# mac-convert agent guide

Reader: an agent about to change this repo.

## Intent

A file in, the kind the person needs out, seen before it is saved. Comfortable density. The focal element is the file itself, before and after.

## Jobs

A change is judged by these, done from start to end in the window, not by whether each control works.

| Job | Starts with | Ends with |
|---|---|---|
| C1 | A csv | Excel, its first rows seen, named and placed, in two presses |
| C2 | A photo for a form | "Under 500 KB", the picture seen at that size |
| C3 | A folder of mixed files | One choice a kind, one place for all, what could not be made counted and first |
| C4 | A video | A GIF, played, with its size, before saving |
| C5 | The wrong kind was saved | The right one made, the wrong one moved to the Trash |
| C6 | Yesterday's job | One press in Recent |
| C7 | A workbook with three sheets | Every sheet, unless told otherwise |

## Layout

| Part | Code | Job |
|---|---|---|
| Contract | `Sources/mac-convert/Engine/Contract.swift` | The JSON the commands speak |
| Catalog | `Engine/Catalog.swift` | What each file can become, and the arguments |
| Commands | `Engine/Tools.swift` | Finding the three commands, running and stopping them |
| State | `Store.swift` | The files, what they become, making, saving, what was done before |
| Entry points | `main.swift`, `Flags.swift`, `Headless.swift`, `AppDelegate.swift` | Window, Finder, flags |
| Window | `UI/MainView.swift`, `Stage.swift`, `SidePanel.swift` | The frame, list and foot; the file before and after; what it becomes and what changes |
| Reading a file | `UI/Reader.swift`, `Markdown.swift`, `WordFile.swift` | Text as a page or its source, with colours and line numbers; a Word file on its sheet with its own styles |
| Look | `UI/Theme.swift`, `FormatMark.swift` | What belongs to files. Buttons, fields, cards and colours come from the kit's `KitLook.swift`: change them there |
| Settings | `UI/SettingsView.swift`, `PressBanner.swift` | Takes the place of the window. The banner, General, Commands, Keys, About |
| Checks | `SelfTest.swift`, `Rehearsal.swift`, `tests/live.sh` | |
| Shared kit | `Vendor/` (copy of `../claude-mac-kit`; edit the kit, run its `scripts/kit-sync.sh`) | |

## Build, run, test

```bash
./build.sh --test                      # self-test, must end in ALL PASS
./build.sh --install                   # release build into ~/Applications
bash tests/live.sh                     # the installed app, out of sight: open, take a file, close, no process
.build/debug/mac-convert --rehearse DIR "load; add /path/a.csv; key 2; settle; shot x; key return; saved"
```

A bare `swift build` fails on `@State` with the newest SDK; source `tools/sdk.sh` first (`build.sh` does).

## Before calling a change done

1. `--self-test` ends in ALL PASS, and `tests/live.sh` too.
2. For a window change, do the jobs above with `--rehearse`, by keys and clicks, and read the pictures in dark and light. A web page is not drawn there; `web` prints its words.
3. If the change needs something a command lacks, change the command in `~/Code/Claude/its-my-config/shell/zcmd` with a test there. No rule about formats goes in Swift.

## Release

`VERSION`, a `CHANGELOG.md` entry, `./build.sh --install`, checks, tag. Parent pushes.

## Constraints

- The commands own what is possible; the app asks each for `--capabilities` and keeps no format table.
- What a file loses is the command's own list (`changes`). The app adds colour and order to it, never words.
- A pick makes the result in a folder of the app's own. Only Save puts a file anywhere, under a free name; nothing is ever replaced.
- "Copy command" gives the line that makes the same file from a terminal.
- Nothing is remembered from a pick that was only looked at. A saved one is.
- No network. No update check, no download button, and a web page is shown with its links blocked and no scripts.
- Film and sound never play by themselves; a film starts silent.
- Closed, no process is left. No menu bar icon, widget, login item or scheduled job.
- UI copy is a state in short words, never a sentence about what the app is doing.
- Flair to keep: the press banner in Settings (sheets drifting through, faster while converting, stepping round the pointer), the drawn icon, the fanned sheets of the empty window that open under a held file, the tick that draws itself.
- Dock and app switcher: on unless switched off in Settings (no menu bar icon to find it by).
