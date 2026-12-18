extends Node

const RESERVE := preload("uid://ckx11l15fv85a")  # res://prefabs/reserve_prefab.tscn
const COMBAT := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn

var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("run_checks")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func run_checks() -> void:
	var shader := load("uid://dhpd4s1dru4wa") as Shader  # res://prefabs/reserve_hover_outline.gdshader
	check(shader.get_shader_uniform_list().size() == 2, "Reserve outline shader did not compile")
	var first := RESERVE.instantiate() as Reserve
	var second := RESERVE.instantiate() as Reserve
	add_child(first)
	add_child(second)
	first.setup(DuelCatalog.BULLETS[0])
	second.setup(preload("res://data/bullets/guard.tres"))
	check(first.texture_normal == BulletPresentation.CATEGORY_ART[BulletDefinition.Category.ATTACK], "Reserve Attack does not use side-view art")
	check(second.texture_normal == BulletPresentation.CATEGORY_ART[BulletDefinition.Category.GUARD], "Reserve Guard does not use side-view art")
	check((not first.has_node("%RarityFrame") or not first.get_node("%RarityFrame").visible) and (not second.has_node("%RarityFrame") or not second.get_node("%RarityFrame").visible), "Combat reserve rarity frame is visible")
	check(first.material != second.material, "Reserve slots share a hover material")
	first.mouse_entered.emit()
	check((first.material as ShaderMaterial).get_shader_parameter("hovered") and not (second.material as ShaderMaterial).get_shader_parameter("hovered"), "Hover does not outline only the pointed reserve")
	var outline_color: Color = (first.material as ShaderMaterial).get_shader_parameter("outline_color")
	check(outline_color.is_equal_approx(Color("#d9ae5f")), "Hover outline has the wrong color: %s" % outline_color)
	first.mouse_exited.emit()
	check(not (first.material as ShaderMaterial).get_shader_parameter("hovered"), "Hover outline did not clear")
	first.queue_free()
	second.queue_free()
	var screen := COMBAT.instantiate() as CombatScreen
	add_child(screen)
	screen.launch(DuelCatalog.ENEMIES[0], 20, 123)
	await get_tree().process_frame
	await get_tree().process_frame
	for slot in screen.hand:
		check((not slot.has_node("%RarityFrame") or not slot.get_node("%RarityFrame").visible), "Combat reserve shows a rarity border")
		if slot.bullet:
			check(slot.texture_normal == BulletPresentation.side_art(slot.bullet), "Combat reserve does not use side-view art")
	check(not screen.hand[0].get_global_rect().intersects(screen.hand[1].get_global_rect()), "Larger reserve icons overlap")
	screen.queue_free()
	await get_tree().process_frame
	print("Reserve visual checks: %d, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)
