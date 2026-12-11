extends SceneTree

func _initialize() -> void:
	var d := Duel.new()
	for i in 12:
		d.pouch.append(preload("uid://cp2yt4niei8so"))  # res://data/bullets/attack.tres
	d.start(preload("uid://dyj3bjf1q5m24"), 40, 1)  # res://data/enemies/chapter 1/drifter.tres
	var a := d.ammo.chambers[0].bullet
	d.use_skill(preload("uid://dca6hn2e6ba88"))  # res://data/tricks/switcheroo.tres
	d.target(false, 0)
	d.target(false, 0)
	var ok := d.tp == 3 and d.state == Duel.State.SELECT_SKILL_TARGET
	d.cancel_target()
	ok = ok and d.tp == 3
	d.use_skill(preload("uid://dca6hn2e6ba88"))  # res://data/tricks/switcheroo.tres
	d.target(false, 0)
	d.target(false, 1)
	ok = ok and d.ammo.chambers[1].bullet == a and d.ammo.chambers[0].modifier == Chamber.Modifier.GOLDEN
	var reserve := d.ammo.hand[0]
	d.use_skill(preload("uid://c8f0xa0an3xxw"))  # res://data/tricks/quick_load.tres
	d.target(true, 0)
	d.target(false, 1)
	ok = ok and d.ammo.hand[0] == a and d.ammo.chambers[1].bullet == reserve
	d.use_skill(preload("uid://cljnwtte56686"))  # res://data/tricks/eject.tres
	d.target(false, 1)
	ok = ok and d.ammo.discard.has(reserve) and d.ammo.chambers[1].bullet == null and not d.can_use(preload("uid://p841mij68rn2"))  # res://data/tricks/chamber_reroll.tres
	d.tp = 1
	d.use_skill(preload("uid://p841mij68rn2"))  # res://data/tricks/chamber_reroll.tres
	d.target(false, 6)
	ok = ok and d.tp == 1 and d.ammo.chambers[1].bullet == null
	d.target(false, 1)
	ok = ok and d.ammo.loaded_count() == 6 and d.tp == 0 and d.ammo.chambers[1].bullet != reserve
	d.tp = 1
	var loaded := d.ammo.chambers[0].bullet
	d.use_skill(preload("uid://p841mij68rn2"))  # res://data/tricks/chamber_reroll.tres
	d.cancel_target()
	ok = ok and d.tp == 1 and d.ammo.chambers[0].bullet == loaded
	d.use_skill(preload("uid://p841mij68rn2"))  # res://data/tricks/chamber_reroll.tres
	d.target(false, 0)
	ok = ok and d.tp == 0 and d.ammo.discard.has(loaded) and d.ammo.chambers[0].bullet != loaded and d.ammo.chambers[0].modifier == Chamber.Modifier.GOLDEN
	d.tp = 1
	d.ammo.draw_pile.clear()
	d.ammo.discard.clear()
	loaded = d.ammo.chambers[0].bullet
	d.use_skill(preload("uid://p841mij68rn2"))  # res://data/tricks/chamber_reroll.tres
	d.target(false, 0)
	ok = ok and d.tp == 1 and d.state == Duel.State.PLAYER_PREPARATION and d.ammo.chambers[0].bullet == loaded
	d.free()
	print("Targeting check ", ok)
	quit(0 if ok else 1)
