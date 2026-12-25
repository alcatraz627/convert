<!-- reader: developer -->
# How it works

## Who owns what

| Thing | Owner | The app |
|---|---|---|
| Formats, endings, pairs, options | The command (`--capabilities`) | Shows them |
| Whether a file can be converted, and why not | The command's answer | Shows the message and the fix buttons |
| What comes out different | The command (`changes` in its answer) | Shows it, losses first |
| A table's rows before and after | The command (`--preview 100`) | Draws them, with the changed cells marked |
| Making it | The command (`IN --to FMT --out-dir`) | Runs it |
| Where it is saved, under what name | The app | Copies the result there under a free name |

The one table in the app is the three command names (`Engine/Tools.swift`) and the words for a few formats (`Engine/Catalog.swift`).

## What a run looks like

```
pick a format ──▶ CMD IN --to FMT --out-dir OWN [options] [--offline] --json
  a table also ──▶ CMD IN --to FMT [options] --preview 100 --json     writes nothing
change a setting ▶ the same again; the older result is thrown away
Save           ──▶ OWN/result is copied to its place, under a free name
```

- Working folder: the input's folder. PATH: Homebrew and `~/.local/bin` added.
- OWN is a folder in the system's temporary folder, one for each running copy. It goes when the file is closed or the app quits, and the next start clears what a crash left.
- Three files at a time, the one on screen first; films one by one.
- A document whose pictures go in a folder beside it is made again where it is saved, because its text names that folder.
- `--offline` is passed to a command whose capabilities list it, so the pasted line fetches nothing either.
- A fix button adds its `args` and asks again. A fix marked `"network": true` is not a button: its command can be copied.
- Stop sends SIGTERM to the command's process group, then SIGKILL after 5 seconds.

## Entry points

| Call | Does |
|---|---|
| `mac-convert FILE...` / `open -b dev.mac-convert.window FILE...` | The window with the files |
| `mac-convert --to FMT FILE...` | Converts with no window, one notification, exit 1 if any file was not made |
| `mac-convert --targets FILE...` | What all the files can become, one a line |
| `mac-convert --dump` | Every command and pair |
| `mac-convert --self-test` | The checks, through the installed commands |
| `mac-convert --rehearse DIR STEPS` | The window driven out of sight, with pictures |

## Limits

- The commands report no progress: a running file shows elapsed time.
- Cmd-Q and closing while saving ask first, then stop the command. A force quit leaves the command running to its end.
- A folder is read as the files in it, up to 500. WebM, MKV and e-books are made and not shown. A file whose ending no command knows has nothing to pick.
