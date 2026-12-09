class_name GameLimits
extends RefCounted

## Largest integer that survives a JSON round trip unchanged (2^53 - 1).
## Every saved or run-scoped counter (money, Favors, XP) is capped here so a
## value can never be written that the save file cannot read back exactly.
const MAX_SAFE_INT := 9007199254740991

## True when adding amount to current stays within MAX_SAFE_INT.
static func can_add(current: int, amount: int) -> bool:
	return amount >= 0 and amount <= MAX_SAFE_INT - current
