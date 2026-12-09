class_name ComboSet
extends Resource

## The combos that can trigger in combat. Combos not listed here stay in
## res://data/combos/ but never activate. Edit in the Inspector or with the
## Combo Lab (res://tools/combo_lab/combo_lab.tscn).
@export var combos: Array[ComboDefinition] = []
