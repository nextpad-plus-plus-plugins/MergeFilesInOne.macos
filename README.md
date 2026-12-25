# Merge files in one (macOS)

macOS port of **Merge files in one** 1.2.0 by G. Singh for Nextpad++ —
a line-by-line zip-merge of two open documents (238k downloads on Windows).
No upstream license file exists; the author emailed port permission to
Andrey on 2026-12-24 (bead nppmac-8i0.100, `licenseOK`).

How it works (same flow as Windows):

1. With the first file active, run **Plugins → Merge files in one**.
   The dialog captures that document and shows
   "<file> is selected — switch to the second file now".
2. Switch to the second file in the editor, then click the dialog again —
   it captures the second document and reveals the **Merge files in one**
   button.
3. Merge opens a NEW document where line N of file 1 and line N of file 2
   are joined with the upstream sentinel separator
   `3f5456cfsd661lld33dGuid9CA0F324` (kept byte-for-byte — longtime users
   find&replace it with their real separator). **Vorbose Output**
   (upstream's label, verbatim) swaps the two sides.

Merge semantics are a faithful port of the quirky WinForms implementation,
validated by a 10-check offline harness (`probe/test_merge.mm`):
the pair count equals file 2's line count; when file 2 is longer the extra
pairs get an empty left side; when file 1 is longer its unmerged tail is
appended verbatim; the joined result is `TrimEnd()`-ed (which also eats the
sentinel's trailing space on a trailing empty pair).

## Deliberate divergences

- Output lines join with LF (WinForms joined with CRLF).
- .NET `Regex.Replace(line, "$", sep + other)` substitution quirks are not
  reproduced: a `$0`/`$1` inside *user text* no longer expands (plain
  concatenation, which is what the upstream intended).
- The Windows build's write-only ini bookkeeping
  (`Merge files in one.ini`: a dead "message bus" flag and an unused
  `SomeSection/SomeKey`) is not reproduced — the plugin keeps no state.
- Install folder is `MergeFilesInOne` (no spaces); the menu and dialog keep
  the original "Merge files in one" name.

## Build

```sh
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j8
cmake --install build
```

Universal (arm64 + x86_64), minOS 11.0, version 1.0.0. Uses only
long-supported host API (`NPPM_GETFILENAME`, `NPPM_GETCURRENTSCINTILLA`,
`NPPM_MENUCOMMAND`, buffer-id polling after the asynchronous FILE_NEW) —
no 1.1.5 gating needed.

## Testing

- `probe/test_merge.mm` — offline merge-semantics harness (10 checks).
- `probe/MfoProbe.mm` + `probe/PROBE.md` — in-app probe, run by the
  orchestrator (marker-driven, needs an AX driver for the panel clicks).
