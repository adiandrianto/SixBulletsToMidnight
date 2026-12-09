# Combo Lab

Open `res://tools/combo_lab/combo_lab.tscn` and press **F6** (Run Current Scene).

1. **Edit** — double-click any cell. Untick **On** to switch a combo off.
   - Sequence: `A` Attack · `G` Guard · `R` Recovery · `F` Focus · `S` Special · `W` Wild · `P` Poison · `B` Burn · `D` Disruption · `E` Empty.
     For example, `A → G → A` (type `A->G->A`, `A G A` or just `AGA`; it is shown with arrows).
     A Wild shot fills any non-E slot. Only a real empty chamber fills E. Jams break the sequence.
   - Effect: `+4 damage`, `+6 block`, `+3 heal`, `+2 TP`, `+2 Poison`, `+2 Burn`, `+final shot damage`,
     `+200% final shot damage` (bonus 200%, so the final shot hits 3× in total), `+8 heal & cleanse`, `free trick`, `+6 damage & repeat status`,
     `percentage repeat 50%`. Extra `+N block` / `+N TP` become bonuses,
     e.g. `+8 block +2 TP`.
   - Row colours: yellow = changed, green = new, grey = off, red = can't be read (hover for why).
2. **Paste list...** — paste `Sequence  Combo  Effect` rows straight from a spreadsheet.
   Names that exist are updated, new names are added; optionally everything else is switched off.
3. **Run simulation** — choose players, enemies and battles per pairing (default 100).
   With *Compare with saved combos* on, the same battles (same seeds) are also played with
   the saved combos, so **Δ win vs saved** shows the effect of your edits. `*` marks a change
   that is unlikely to be chance (95%). The saved-combo run is reused while the settings match.
4. **Save to project...** — writes the changed combos to `res://data/combos/`, new combos as new
   `.tres` files, and the on/off list to `res://data/combos/active_combos.tres`. Nothing is written
   before you confirm. **Revert** discards unsaved edits.

**Export CSV** writes one row per battle (both runs) and a snapshot of the combo table to
`res://tools/combo_lab/results/` (ignored by Godot's importer).

The lab uses the real combat engine and the same simulated players as `tests/playtest/`; edited
combos apply only inside the lab's simulations until saved.
