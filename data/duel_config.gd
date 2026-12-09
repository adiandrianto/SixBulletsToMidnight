class_name DuelConfig
extends Resource

## Shared combat rules. Combat, the run manager and objective checks all read
## this resource, so nothing has to build a combat scene to learn a setting.

const DEFAULT_PATH := "uid://csy4s1lqxpawu"  # res://data/default_duel_config.tres
static var _default: DuelConfig

@export var max_hp := 40
@export var starting_tp := 3
@export var tp_regen := 1
@export_range(1, 3) var shots_per_turn := 3
@export var victory_recovery := 5
@export_range(0, 16) var max_trinket := 3
@export_range(0, 16) var max_trick := 4

## The project-wide rules. Loaded on first use: a preload here would be a
## cyclic reference, because the resource itself uses this script.
static func default_config() -> DuelConfig:
	if _default == null:
		_default = load(DEFAULT_PATH) as DuelConfig
	return _default
