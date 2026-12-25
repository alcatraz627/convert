<!-- reader: developer -->
# How it works

## Who owns what

| Thing | Owner | The app |
|---|---|---|
| Formats, endings, pairs, what each loses, options | The command (`--capabilities`) | Shows it |
| Whether a file can be converted, and why not | The command (`--dry-run --json`) | Shows the message and the fix buttons |
| Doing it, naming the result, never replacing | The command (`IN --to FMT`) | Runs it |
| Grouping, order on screen, colour, progress, stop | The app | |

The one table in the app is the three command names (`Engine/Tools.swift`) and the group titles of the empty screen.

## What a run looks like

```
pick a format ──▶ CMD IN --to FMT [options] [--offline] --dry-run --json
Convert        ──▶ CMD IN --to FMT [options] [--offline] --json
```

- Working folder: the input's folder. PATH: Homebrew and `~/.local/bin` added.
- The line at the foot of the window is the command's own `command` field.
- `--offline` is passed to a command whose capabilities list it, so the pasted line fetches nothing either.
- A fix button adds its `args` and asks again. A fix that needs the network (`--fetch`) is not a button: its command can be copied.
- Stop sends SIGTERM to the command's process group, then SIGKILL after 5 seconds.

## Entry points

| Call | Does |
|---|---|
| `Convert FILE...` / `open -b dev.convert.mac FILE...` | The window with the files |
| `Convert --to FMT FILE...` | Converts with no window, one notification, exit 1 if any file was not made |
| `Convert --targets FILE...` | What all the files can become, one a line |
| `Convert --dump` | Every command and pair |
| `Convert --self-test` | The checks, through the installed commands |
| `Convert --rehearse DIR STEPS` | The window driven out of sight, with pictures |

## Limits

- The commands report no progress: a running file shows elapsed time.
- Two converts of the same folder from two places (window and Finder) can race for one name in `zconvert` and `zdoconvert`.
- Folders are not converted. A file whose ending no command knows has nothing to pick.
