class_name CampaignData
extends Resource

## All three sections commit together so a checkpoint and its XP cannot diverge.
const VERSION := 8
var save_version: int:
	get: return VERSION

enum GameMode { CAMPAIGN, LAST_STAND }

@export var profile := HunterProfile.new()
@export var campaign := CampaignState.new()
## Null until a Last Stand is started.
@export var last_stand: LastStandState
