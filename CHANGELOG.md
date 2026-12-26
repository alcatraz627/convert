# Changelog

## Unreleased

### Added
- Text opens as a page: headings, lists, tasks, tables and coloured code. Source shows the file itself, with colours and line numbers.
- A Word file is shown on its sheet at reading size, with its own styles. One with pictures is shown by Quick Look.
- Each format has its own mark, colour and a word on what it is for.

### Changed
- The whole look: type, colours, fields and buttons, on parts shared with mac-reclaim.
- Settings takes the place of the window instead of opening another.
- The app is called mac-convert, everywhere. It was Convert.

## 0.2.0 (2026-12-26)

The window is built again around the file. Needs zconvert, zdoconvert and zmedia of the same date.

### Added
- The result is made as soon as you pick, and shown beside the file as it was: rows with the changed cells marked, pictures, pages, film, sound.
- What changes, listed before saving. A sheet, page or formula that is left out is in red.
- Every sheet of a workbook comes out. Untick the ones you do not want.
- "Under 500 KB" and any other size, for pictures.
- A name and a place for the result: beside the original, Downloads, the Desktop or any folder. Many files go to a folder of their own.
- Recent, with "Same again".
- "Move to Trash" for a result saved before the choice was changed.
- A folder can be dropped.

### Changed
- Settings, Keys and About are in a window of their own, with the banner.
- Nothing is written beside your file until you press Save.

### Fixed
- A workbook with several sheets gave only the first one, and did not say so.
- A name that is taken is shown as the one the file will really get, before saving.
- Picking a kind for the rest of a pile keeps what was already saved.
- A file that cannot be read says why at once, before anything is picked.
- Move to Trash is off for a file that was changed since it was saved.

## 0.1.0 (2026-12-25)

### Added
- A window that turns files into another kind, using zconvert, zdoconvert and zmedia.
- What each target loses is on its button, and the command is shown and can be copied.
- Many files at once, with one choice for each kind. Paste a file or a picture.
- `mac-convert --to FMT FILE...` for Finder quick actions, with one notification.
- In the Dock and app switcher while its window is open, unless switched off.
