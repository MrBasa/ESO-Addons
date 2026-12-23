# LibScanner

Scan enabled ESO add-ons for missing dependencies, outdated API versions, and potentially unused libraries — works standalone or hosted inside `BasaTools`.

## Features

- **Libraries Report:** Lists broken/missing dependencies and candidate unused `Lib*` folders in a selectable, copyable multiline report.
- **Versions Table:** Sortable list of enabled non-library add-ons showing up-to-date status, author version, and missing dependencies.
- **TSV Export:** Chunked snapshot saved to `LibScannerSavedVars.lastExportChunks` (compatible with `scripts/merge_libscan_tsv.py` after `/reloadui`).
- **Standalone Window:** Resizable window via `/libscan` (or `/scan`), persisting position, size, and active inner tab.
- **Optional Settings Panel:** Registers a quick settings panel under **Settings → Addons** when `LibAddonMenu-2.0` is installed.

## Slash Commands

| Command | Action |
| :--- | :--- |
| `/libscan` *(or `/scan`)* | Run dependency scan and open Versions / Libraries |
| `/libscanexport` | Run scan and persist chunked TSV snapshot to SavedVariables |
| `/libscandebug` | Toggle verbose debug chat output (off by default) |

## Live Client Note

In the live ESO client, Lua's `io` library is unavailable, so `## OptionalDependsOn` lines in add-on manifests cannot be read directly from disk. Libraries declared only as optional may therefore appear under unused candidates — always double-check manifests before deleting any library folder.

## Dependencies

- **Optional:** `LibAddonMenu-2.0` (`>=38`), `LibDebugLogger`

## License

MIT — see `LICENSE`.
