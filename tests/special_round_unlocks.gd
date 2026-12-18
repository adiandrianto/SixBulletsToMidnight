extends "res://tests/collection_unlocks.gd"

func exercise() -> void:
	for id in ["17", "18"]:
		seed_save(func(_p: HunterProfile) -> void: pass)
		var runs := launch()
		var career := runs.campaign
		var query := career.collection
		var bullet := Collection.find(K.AMMUNITION, id) as BulletDefinition
		var first := 2 if id == "17" else 4
		check(not query.is_unlocked(K.AMMUNITION, id), id + " starts locked")
		for index in career.chapters.size():
			var chapter := career.chapters[index]
			var candidates := query.campaign_ammunition(chapter, PackedStringArray())
			check((bullet in candidates) == (index + 1 >= first), id + " availability in " + str(chapter.id))
		var target := career.chapters[first - 1]
		var veteran := HunterProfile.new()
		veteran.hunter_xp = bullet.minimum_hunter_rank.xp_threshold
		var rank_query := Collection.new(veteran, career.chapters)
		check(id not in rank_query.pending_unlocks(K.AMMUNITION), id + " rank respects chapter gate")
		veteran.unlocked_chapter_ids.append(target.id)
		check(id in rank_query.pending_unlocks(K.AMMUNITION), id + " rank guarantees unlock")
		for index in range(1, first):
			career.data.profile.unlocked_chapter_ids.append(career.chapters[index].id)
		runs.start_run(target.id)
		var original := target.reward_pool
		target.reward_pool = pool([bullet] as Array[BulletDefinition])
		await win(runs, regular_contract(runs))
		target.reward_pool = original
		check(not query.is_unlocked(K.AMMUNITION, id), id + " stays locked until claimed")
		var reward := runs.current as RewardScreen
		check(reward != null and reward.card_container.get_child(0).bullet == bullet, id + " offered")
		if reward:
			reward.choice_requested.emit(0)
		check(query.is_unlocked(K.AMMUNITION, id) and bullet in runs.data.pouch, id + " claimed")
		check(id in on_disk().profile.unlocked_ammunition_ids, id + " permanently saved")
		await close(runs)
	fixture.clean()
	print("Special round unlocks: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
