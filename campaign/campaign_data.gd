class_name CampaignData
extends Resource

## All three sections commit together so a checkpoint and its XP cannot diverge.
## 9: first-clear Hunt XP bonuses and Last Stand XP claims.
const VERSION := 10
var save_version: int:
	get: return VERSION

enum GameMode { CAMPAIGN, LAST_STAND }

@export var profile := HunterProfile.new()
@export var campaign := CampaignState.new()
## Null until a Last Stand is started.
@export var last_stand: LastStandState
