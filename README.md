<!-- reader: developer -->
<div align="center">
  <img src="assets/cover.svg" alt="Convert" width="640">
</div>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license">
</p>

A small Mac app and a Finder entry that turn a file into another kind: tables, documents, pictures, sound, video. Three commands do every conversion (`zconvert`, `zdoconvert`, `zmedia`); the app asks them what is possible and shows the command it runs.

<p align="center">
  <img src="assets/screenshots/empty-dark.png" alt="Empty window" width="360">
  &nbsp;
  <img src="assets/screenshots/many-mixed-dark.png" alt="Many files" width="360">
</p>

## Quick start

Needs macOS 14+, the Command Line Tools, and the three commands on PATH. They are not published yet; without them the window says which one is missing.

```bash
./build.sh --install                 # builds and copies to ~/Applications
Convert.app/Contents/MacOS/Convert --dump   # what the commands can do
```

| From | Run |
|---|---|
| Finder, format known | `~/Applications/Convert.app/Contents/MacOS/Convert --to csv FILE...` |
| Finder, choose in the window | `open -b dev.convert.mac FILE...` |
| A menu that lists formats | `Convert --targets FILE...` |

- Results go beside the original under a free name; the original is never changed.
- Nothing is sent over the network. A document's web pictures are left out and said.
- The window closing ends the app. No menu bar icon, no login item.

## Docs

| Document | Holds |
|---|---|
| [How it works](docs/how-it-works.md) | The contract with the commands, the entry points, the limits |
| [AGENTS.md](AGENTS.md) | Layout, build, test, what to check, constraints |
| [CHANGELOG.md](CHANGELOG.md) | Versions |

## License

[MIT](LICENSE)
