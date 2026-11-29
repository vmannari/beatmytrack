# Unnamed test-drive draft recovery (2026-11-29)

UDR01 restores the owner's unnamed Pine track from today's completed-test document to the missing WIP path, without overwriting any existing file. It has 13 road pieces and 18 objects. Source and restored SHA-256 both equal `8EACDB9D778BC0A8F39385F940C41FC6A2FAB3BDCF661D3732DEA609ACF0C919`. A separate recovery copy is retained in `evidence/unnamed-test-draft-2026-11-29/recovered-track.json`.

UDR02 adds **Keep autosave** to editor departure, allowing an unnamed draft to remain in Load track. A failed save prevents departure. The destructive choice now reads **Delete autosave** for a never-saved original, explains that it removes the entire draft, and reads **Discard changes** for an existing original. Explicit naming retains its existing flow. The explanation and name field share a vertical container.

The tested document existed while the WIP JSON and named original were absent; the WIP creation marker remained. The existing Discard branch reproduces this file state by deleting the WIP of a never-saved track. There is no action log proving that Discard caused this particular incident, and test completion itself contains no WIP deletion.

Changed source: `game/core/features/editor.gd`. Regression: `game/tests/test_unnamed_draft_departure.gd`. The test invokes the real departure dialog with an isolated library; its save override uses real WIP persistence and an injected write failure rather than running the full editor or driving a lap.

Commands run with `C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe`:

- `--headless --path game --script res://tests/test_unnamed_draft_departure.gd`: final 10 checks, zero failures.
- `--path game --rendering-method gl_compatibility --script res://tests/test_unnamed_draft_departure.gd`: final 11 checks, zero failures; [native dialog](evidence/unnamed-test-draft-2026-11-29/departure.png) visually reviewed. The first capture exposed text overlap; the final layout fixes it and asserts separation.
- A read-only temporary SceneTree probe calls `TrackLibrary.editable_entries()` on the restored library and checks the recovered ID.
- `git diff --check -- game/core/features/editor.gd game/tests/test_unnamed_draft_departure.gd`.

Owner confirmation that this is the missing track and a fresh full editor/test-drive round trip remain open. Physical Android testing was not performed. No running owner process was restarted. Other working changes are preserved.
