# MergeFilesInOne in-app probe — orchestrator instructions

The porting fork did NOT touch the app.

1. Install the plugin: `cmake --install build` from the repo root.
2. Build + install the probe:
   ```sh
   cd probe
   clang++ -std=c++17 -fobjc-arc -ObjC++ -dynamiclib -O2 -arch arm64 -arch x86_64 \
     -I ../../../notepad-plus-plus-macos/src \
     -I ../../../notepad-plus-plus-macos/scintilla/include \
     -framework Cocoa MfoProbe.mm -o MfoProbe.dylib
   mkdir -p ~/Library/Application\ Support/Nextpad++/plugins/MfoProbe
   cp MfoProbe.dylib ~/Library/Application\ Support/Nextpad++/plugins/MfoProbe/
   ```
3. Seed fixtures:
   ```sh
   mkdir -p /tmp/claude-502/cs-probe
   printf 'a1\na2\na3' > /tmp/claude-502/cs-probe/mfo-a.txt
   printf 'b1\nb2'     > /tmp/claude-502/cs-probe/mfo-b.txt
   rm -f /tmp/claude-502/cs-probe/mfo-want-* /tmp/claude-502/cs-probe/mfo-panel-open \
         /tmp/claude-502/cs-probe/mfo-merge-done /tmp/claude-502/cs-probe/mfo-probe-done
   ```
4. Quit the app fully, launch, then run an AX driver that:
   - waits for `/tmp/claude-502/cs-probe/mfo-want-panel`, then clicks
     Plugins → Merge files in one → Merge files in one, waits ~1 s,
     and touches `mfo-panel-open`;
   - waits for `mfo-want-merge`, then raises/clicks the
     "Merge files in one" PANEL window (it must become key so it captures
     file 2 — e.g. `perform action "AXRaise"` + a click inside it), waits
     ~0.5 s, clicks its "Merge files in one" button, waits ~1 s, and touches
     `mfo-merge-done`.
5. Wait for `mfo-probe-done`; read `/tmp/claude-502/cs-probe/mfo-probe.log`.

Expected: 4 PASS —
- DOOPEN mfo-a.txt (file 1)
- DOOPEN mfo-b.txt (file 2)
- merged output matches WinForms semantics byte-for-byte
  (`a1 <sentinel> b1 / a2 <sentinel> b2 / a3`)
- sentinel separator present (upstream contract)
RESULT: ALL PASS

Also worth a manual glance: the hint label while file 1 is still current, the
"Vorbose Output" checkbox swapping the order, About box.

Cleanup: remove the MfoProbe plugin folder and /tmp fixtures; close the panel.

Offline unit harness (already run by the fork, 10/10 PASS):
`probe/test_merge.mm` — build line in its header.
