<!-- reader: developer -->
<div align="center">
  <img src="assets/cover.svg" alt="mac-convert" width="640">
</div>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license">
</p>

Turns a file into another kind, and shows the result before it is saved: tables, documents, pictures, sound, video. Drop a file, pick what it becomes, look at it, save it. Three commands do every conversion (`zconvert`, `zdoconvert`, `zmedia`); the app asks them what is possible.

<p align="center">
  <img src="assets/screenshots/table.png" alt="A table as Excel, with the numbers that change marked" width="640">
</p>
<p align="center">
  <img src="assets/screenshots/photo.png" alt="A photo made to fit under 500 KB" width="316">
  &nbsp;
  <img src="assets/screenshots/many.png" alt="A folder of mixed files" width="316">
</p>

## Quick start

Needs macOS 14+, the Command Line Tools, and the three commands on PATH. They are not published yet; without them the window says which one is missing.

```bash
./build.sh --install                 # builds and copies to ~/Applications
mac-convert.app/Contents/MacOS/mac-convert --dump   # what the commands can do
```

| From | Run |
|---|---|
| Finder, format known | `~/Applications/mac-convert.app/Contents/MacOS/mac-convert --to csv FILE...` |
| Finder, choose in the window | `open -b dev.mac-convert.window FILE...` |
| A menu that lists formats | `mac-convert --targets FILE...` |

- What comes out different is listed before you save: sheets left out, formulas that become values, a smaller size.
- A result is saved beside the original, in Downloads or in any folder, under a free name. Nothing is ever replaced.
- A photo can be made to fit under a size, such as 500 KB.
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
