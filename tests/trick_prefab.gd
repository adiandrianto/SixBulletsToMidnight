extends SceneTree

const SWITCH := preload("uid://dca6hn2e6ba88")  # res://data/tricks/switcheroo.tres
const QUICK := preload("uid://c8f0xa0an3xxw")  # res://data/tricks/quick_load.tres
const EJECT := preload("uid://cljnwtte56686")  # res://data/tricks/eject.tres
const REROLL := preload("uid://p841mij68rn2")  # res://data/tricks/chamber_reroll.tres

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var screen := preload("uid://ooj15esij3i").create(root)  # res://tests/combat_fixture.gd
	screen.launch(DuelCatalog.ENEMIES[0], 20, 123)
	var d := screen.duel
	await process_frame
	check(d.max_trick == 4 and screen.tricks.size() == 4, "Default combat loads four trick prefabs")
	for trick in screen.tricks:
		check(trick is TextureButton and trick.get_node_or_null("TPCost") is Label, "Tricks display an icon with the TP cost overlay")
		check(trick.tp_cost == trick.def.cost and trick.tp_cost_label.text == str(trick.tp_cost), "Exported TP cost and overlay match combat cost")
		check(trick.tp_cost_label.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Cost overlay leaves clicks and hover to the icon")
		check(trick.tooltip_text.contains(trick.def.description) and trick.tooltip_text.contains("1 TP"), "Hover tooltip describes the trick and cost")
		check(trick.texture_normal != null and not trick.disabled, "Equipped tricks have an icon and are usable")
		check(screen.get_global_rect().encloses(trick.get_global_rect()), "Trick icons stay within the combat screen")

	d.max_trick = 2
	check(d.tricks.size() == 2 and screen.tricks.size() == 2, "Lowering max_trick caps both combat and displayed slots")
	check(not d.assign_tricks([SWITCH, QUICK, EJECT]), "An oversized loadout is rejected")
	check(not d.assign_tricks([QUICK, QUICK]) and not d.assign_tricks([QUICK, null]), "Duplicate and empty definitions are rejected")
	check(d.assign_tricks([QUICK, EJECT]), "A custom loadout can be assigned")
	check(screen.tricks[0].def == QUICK and screen.tricks[1].def == EJECT, "Prefab order follows the assigned loadout")
	check(not d.can_use(SWITCH), "Unequipped tricks cannot be used")

	var reserve := d.ammo.hand[0]
	var chamber := d.ammo.chambers[1].bullet
	screen.tricks[0].pressed.emit()
	check(d.active_skill == QUICK and screen.fire.disabled and not screen.hand[0].disabled, "Clicking the icon starts its targeting")
	screen.hand[0].pressed.emit()
	screen.chambers[1].pressed.emit()
	check(d.ammo.hand[0] == chamber and d.ammo.chambers[1].bullet == reserve and d.tp == d.starting_tp - QUICK.cost, "Quick Load swaps its targets and pays TP once")

	d.player_status.free_trick = true
	d.tp = 0
	d.changed.emit()
	check(not screen.tricks[1].disabled and screen.tricks[1].tooltip_text.contains("Free"), "Free trick updates tooltip and usability")
	check(screen.tricks[1].tp_cost == 0 and screen.tricks[1].tp_cost_label.text == "0", "Free trick updates the exported cost and overlay")
	screen.tricks[1].pressed.emit()
	d.cancel_target()
	check(d.player_status.free_trick and d.tp == 0, "Cancellation preserves a free trick")
	screen.tricks[1].pressed.emit()
	screen.chambers[1].pressed.emit()
	check(d.ammo.chambers[1].bullet == null and not d.player_status.free_trick and d.tp == 0, "Eject consumes the free trick only on completion")
	check(screen.tricks[1].disabled, "Unaffordable icons become disabled")
	check(screen.tricks[1].tp_cost == EJECT.cost and screen.tricks[1].tp_cost_label.text == str(EJECT.cost), "Paid cost returns after the free trick is spent")

	d.tp = 3
	d.changed.emit()
	screen.tricks[0].pressed.emit()
	d.max_trick = 0
	check(screen.tricks.is_empty() and d.tricks.is_empty() and d.active_skill == null and d.state == Duel.State.PLAYER_PREPARATION, "Zero slots removes tricks and cancels targeting")
	check(not d.assign_tricks([REROLL]) and not d.can_use(REROLL), "Zero slots prevents equipping or using tricks")
	d.max_trick = 1
	check(d.assign_tricks([REROLL]), "Slots can be equipped again after raising the limit")

	# Array mutations must not bypass the combat limit even without the setter.
	d.tricks.append(SWITCH)
	d.changed.emit()
	check(screen.tricks.size() == 1 and not d.can_use(SWITCH), "Appending an extra definition cannot bypass max_trick")
	d.tricks = [REROLL]
	d.phase(Duel.State.SPINNING)
	check(not d.assign_tricks([SWITCH]) and screen.tricks[0].disabled, "Loadout changes and trick use are locked during firing")
	d.phase(Duel.State.PLAYER_PREPARATION)
	screen.refresh_tricks(true)
	check(screen.tricks[0].disabled, "Reloading locks trick icons")
	screen.tricks[0].pressed.emit()
	check(d.active_skill == null, "Disabled trick icons cannot start targeting")
	screen.refresh_tricks(false)
	check(not screen.tricks[0].disabled, "Reload completion restores usable icons")

	var custom := REROLL.duplicate() as TrickDefinition
	custom.icon = preload("uid://h4fplgfygyo7")  # res://icon.svg
	check(d.assign_tricks([custom]), "Resource instances can be assigned")
	check(screen.tricks[0].texture_normal == custom.icon, "The prefab uses the assigned definition's icon")
	check(screen.tricks[0].icon == custom.icon, "The equipped icon populates the exported field")
	await process_frame
	await process_frame
	check(screen.tricks[0].size == Vector2(16, 16), "Large source images retain the icon slot size")
	screen.restart()
	check(d.tricks.size() == 1 and d.tricks[0] == custom and screen.tricks[0].def == custom, "Restart preserves the selected loadout")

	screen.free()
	await process_frame
	print("Trick prefab failures: ", failures)
	quit(1 if failures else 0)
