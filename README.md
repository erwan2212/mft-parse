# MFT Parse (`mft-win32`)

A Windows command-line utility for parsing the NTFS Master File Table (MFT). It enumerates file records from a live volume or an offline MFT dump, reconstructs file paths, extracts metadata (timestamps, attributes, sizes), and exports the results to the console, CSV, or a SQLite database. It can also walk the data runs of a file to display or carve its cluster allocation.

## Features

- **Live and offline modes** — parse the MFT directly from a mounted drive, or from a previously dumped MFT file.
- **Full directory-tree reconstruction** — resolves each file's path by recursively walking parent-directory records.
- **Metadata extraction** — record number, parent reference, file name, path, size, creation/change/write/access timestamps, resident/non-resident status, on-disk location, record flags, and file attributes.
- **Deleted-file enumeration** — filter for records whose flags indicate the record is no longer in use.
- **Data-run analysis** — decode the run list of a non-resident `$DATA` attribute (VCN → LCN mapping, cluster counts).
- **File carving / restoration** — dump the clusters of a matching file into `_<filename>`.
- **Multiple output formats** — console (pipe-delimited), CSV with a configurable separator, or SQLite (`mft.db3`) with UTF-8 or UTF-16 encoding.
- **MFT backup** — write the MFT to `mft.dmp` for offline analysis.

## Building

The project is written in Object Pascal and compiled with Lazarus/FPC:

```bat
build.cmd
```

Dependencies:

- `..\rcmdline-master\rcmdline.pas` — command-line parser
- `utils.pas`, `utilsdb.pas` — NTFS helpers and SQLite persistence
- `sqlite3.dll` (bundled) — SQLite runtime for PowerShell and DB export

## Usage

```
mft-win32.exe [options]
mft-win32.exe --help
```

### Options

| Option | Short | Type | Description |
|---|---|---|---|
| `--drive=<string>` | `-d` | string | Drive/partition to dump the MFT for. In offline mode it is only used to build paths. Default: `c:` |
| `--filter=<string>` | `-f` | string | Optional pattern to filter files (case-insensitive substring match). `*` means no filter. |
| `--mft_filename=<string>` | `-o` | string | Optional path to an offline MFT dump to parse instead of the live volume. |
| `--first_record=<int>` | | int | Optional first MFT record to start enumerating. Default: `16` |
| `--last_record=<int>` | | int | Optional last MFT record to stop enumerating. Default: `0` (last record) |
| `--record=<int>` | `-r` | int | Optional single specific record to process. Default: `-1` (disabled) |
| `--sqlite` | | flag | Dump records to a SQLite database (default file `mft.db3`) |
| `--encoding=<string>` | | string | SQLite encoding. Default: `utf-8`; use `UTF-16` for characters above ASCII 127 |
| `--csv` | | flag | Dump records to a CSV file (default file `mft.csv`) |
| `--separator=<string>` | | string | Replace the default `\|` CSV separator with another character |
| `--datarun` | | flag | Display data runs (clusters used by a file). Requires `--filter` or `--record` |
| `--carve` | | flag | Carve the file's clusters into `_<filename>`. Requires `--datarun` (not supported in offline mode) |
| `--deleted` | | flag | Display deleted files only |
| `--all` | | flag | Start enumeration at record 0 (includes system records such as `$MFT`) |
| `--mft_backup` | | flag | Backup the MFT (default file `mft.dmp`). Not supported in offline mode or when the MFT is fragmented |
| `--out=<file>` | | string | Output file for `--csv` / `--sqlite` / `--mft_backup` |

Backward-compatible aliases: `--db3` = `--sqlite`, `--dr` = `--datarun`, `--dr_backup` = `--carve`, `--dt` = `--deleted`.

Invalid combinations are rejected with an error (e.g. `--carve` without `--datarun`, `--mft_backup` with an offline dump).

## Output Fields

Records are emitted with the following fields:

```
mft_record_no | ParentReferenceNo | fileName | filepath | FileSize |
FileCreationTime | FileChangeTime | LastWriteTime | LastAccessTime |
CurrentRecordLocator | resident | location | flags
```

### Long names vs. 8.3 short names

An MFT record can hold several `$FILE_NAME` entries, each tagged with a name-type (namespace) byte:

| Value | Namespace | Meaning |
|---|---|---|
| `0x00` | POSIX | Original name, no 8.3 alias generated |
| `0x01` | Win32 | The original long filename most files carry |
| `0x02` | DOS | Auto-generated 8.3 short-name alias (e.g. `SSHLPR~1.BAK`) |
| `0x03` | Win32+DOS | Combined entry used when the name is already 8.3-legal (e.g. `pagefile.sys`) |

The parser scans every `$FILE_NAME` entry of a record and keeps the **original** name (namespace `0x01`, `0x00` or `0x03`), falling back to the generated 8.3 alias (`0x02`) only when the record has no original entry. Ties are broken by the longest name. `FileName` and the reconstructed `FilePath` therefore show long names whenever the MFT stores them.

Caveat: a few records — typically directories created by tools that only write the DOS name — store *only* the 8.3 alias in the MFT (the long name exists solely in the parent directory's index). For those, the 8.3 form is all the record contains and cannot be recovered from the record itself.

## Understanding the Timestamp Fields

- **FileCreationTime** — when the record was created on the partition. Moving a file to a different partition updates this value while the content stays unchanged, so it can legitimately be *later* than the change time.
- **FileChangeTime** — when the file content was last updated. The most reliable timestamp of the set.
- **LastWriteTime** — like the change time, but also updated on metadata changes (attributes, ACLs). Refers to the last change of the MFT record itself; not normally shown to end users.
- **LastAccessTime** — unreliable: last-access updates can be disabled, and settings differ across Windows versions. Treat with caution.

> **Note:** Datetimes are stored as text using the regional settings of the machine. In the SQLite database, do not apply date/time functions to these columns — use string functions instead. A future version may store dates in ISO 8601 (`YYYY-MM-DD HH:MM:SS.SSS`).

## File Attributes

| Value | Meaning |
|---|---|
| `0x0001` | Read-only |
| `0x0002` | Hidden |
| `0x0004` | System |
| `0x0020` | Archive |
| `0x0040` | Device |
| `0x0080` | Normal |
| `0x0100` | Temporary |
| `0x0200` | Sparse file |
| `0x0400` | Reparse point |
| `0x0800` | Compressed |
| `0x1000` | Offline |
| `0x2000` | Content not indexed |
| `0x4000` | Encrypted |

## Record Flags

| Flag | Meaning |
|---|---|
| `0x00` | Record is not in use (deleted) |
| `0x01` | Record is in use |
| `0x02` | Deleted directory (in-use record + file-name index present) |
| `0x04` | Record is an extension (set for records in `$Extend`) |
| `0x08` | Special index present (set for non-directory records containing an index: `$Secure`, `$ObjID`, `$Quota`, `$Reparse`) |

Combinations: `0x03` = in-use directory (0x01 | 0x02), `0x06` = deleted directory, `0x0C` = deleted directory with a special index. Note `--deleted` matches only flags exactly `0`, so it skips deleted directories (flags `0x02`).

## Typical Workflows

### Non-fragmented MFT (simple case)

```bat
mft-win32.exe --drive=f:
```

### Fragmented MFT — backup and work offline

If the MFT is fragmented, back it up first and parse the dump:

```bat
extents-win64.exe f:\$MFT c:\temp\mft.dmp
```

Or, using this tool itself:

```bat
mft-win32.exe --drive=f: --filter=$mft --first_record=0 --last_record=15 --datarun --carve
:: $MFT is always record 0:
mft-win32.exe --drive=f: --record=0 --datarun --carve
```

Then parse the carved `_$MFT` file from the current folder:

```bat
mft-win32.exe --drive=f: --mft_filename=_$MFT --db3
```

(Skip `--db3` to dump to the console instead.)

### Restore a file from its data runs

Carve a specific record's clusters into `_<filename>`:

```bat
mft-win32.exe --drive=f: --record=26375 --datarun --carve
```

`--carve` writes `_<filename>` into the current folder.

### Deleted-file enumeration

```bat
mft-win32.exe --drive=f: --dt
```

## SQLite Schema (`mft.db3`)

The `--sqlite` dump creates a single table named `files`. Every new scan **flushes the previous database first**: the old file (plus any leftover `-journal`/`-wal`/`-shm` files) is deleted before the new scan starts, and the scan aborts with an error if the old file cannot be deleted — so a scan can never mix results with a stale database.

| Column | Type | Description |
|---|---|---|
| `ID` | INTEGER PRIMARY KEY | Auto-increment row identifier (not the MFT record number) |
| `MFT_Record_No` | INTEGER | MFT record number of the file |
| `ParentReferenceNo` | INTEGER | Record number of the parent directory (low word of the file-name attribute's directory reference) |
| `FileName` | TEXT | File name — often the 8.3 short (DOS) name, e.g. `WINDOW~1.VDI` |
| `FilePath` | TEXT | Full path reconstructed from the directory tree; `*` means a parent could not be resolved |
| `FileSize` | INTEGER | File size in bytes (from the `$DATA` attribute) |
| `FileCreationTime` | TEXT | Record creation time — local time, regional text format |
| `FileChangeTime` | TEXT | Last content change — the most reliable timestamp of the set |
| `LastWriteTime` | TEXT | Last change of the MFT record itself (metadata included) |
| `LastAccessTime` | TEXT | Unreliable: last-access updates can be disabled |
| `FileAttributes` | INTEGER | Standard-information attributes (see the *File Attributes* table above) |
| `Flags` | INTEGER | Record flags (see the *Record Flags* table above): `0` = deleted file, `1` = in use, `2` = deleted directory, `3` = in-use directory |

### Notes and caveats

- **`FileName` holds the original long name** when the MFT record stores one (see *Long names vs. 8.3 short names* above); the generated 8.3 alias is used only as a fallback. A small number of directories still show 8.3 names because their records contain no long-name entry.
- **Datetimes are text**, formatted with the regional settings of the machine. Do not apply SQLite date/time functions to these columns — use string functions instead.
- **Deleted records are included in every scan** — the store condition is `(bdeleted=false) or ((bdeleted=true) and (Flags=0))`, so without `--deleted` everything passes: records that are deleted but still have a name and a `$DATA` attribute are stored too, which can inflate size totals and "biggest files" lists. `--deleted` narrows the scan to flags exactly `0` (it skips deleted directories, flags `0x02`/`0x06`). For in-use entries only, query with `WHERE (Flags & 1) = 1`.
- **Duplicate rows — fixed:** earlier builds computed `record_number * BytesPerFileRecord` in 32-bit arithmetic. On the i386 target the product wraps at record 2,097,152, so on a full C: scan, records 2,097,152 and above (517,632 positions) were read from the wrong location and inserted twice, and the MFT tail was never read correctly. Record locators now use `Int64` arithmetic; the rebuilt full C: scan (2,614,784 records) yields 2,577,599 rows with zero duplicates. Verify any scan with:
  ```sql
  SELECT COUNT(*), COUNT(DISTINCT MFT_Record_No) FROM files;
  ```

## Querying the SQLite Database

The `select-*.ps1` scripts query `mft.db3` via PowerShell. Download **System.Data.SQLite** for PowerShell (recommended: `sqlite-netFx46-binary-bundle-x64-2015-1.0.119.0`) from <https://www.sqlite.org/download.html>.

| Script | Purpose |
|---|---|
| `select.ps1` | General example of querying `mft.db3` |
| `select-BIG25.ps1` | Top 25 largest files |
| `select-OLD25.ps1` | Top 25 oldest files |
| `select-SIZEBEFORE2020.ps1` | Sum of file sizes changed before 2020 |
| `select-SIZEPERYEAR.ps1` | Sum of file sizes per year |
| `select-COMPRESSED.ps1` | Files with the compressed flag set |
| `select-CSV.ps1` | Export all files prior to 2020 from the DB to CSV |
| `select-delete-file.ps1` | Delete all records prior to 1996 from the DB |

## Compatibility Notes

- Both **MBR** and **GPT** partition layouts are supported.
- The parser refuses to run if the MFT itself is sparse, encrypted, or compressed, since the data structures would not be reliable.
- When the MFT is fragmented and no backup is taken, results may be inconsistent — the tool warns about this at startup.