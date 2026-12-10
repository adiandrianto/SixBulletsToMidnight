extends HideoutModule

const CARD := preload("uid://c0yipxck6fuwt")  # res://run/rewards/bullet_reward_card.tscn

func display(campaign: CampaignManager, _loadout: StartingLoadout) -> void:
	for i in DuelCatalog.BULLETS.size():
		var bullet := DuelCatalog.BULLETS[i]
		var card: BulletRewardCard
		if i < %Contents.get_child_count():
			card = %Contents.get_child(i)
		else:
			card = CARD.instantiate() as BulletRewardCard
			card.interactive = false
			%Contents.add_child(card)
		card.display(bullet)
		var availability := "Unavailable"
		if bullet.requires_redesign:
			availability = "Pending redesign"
		elif bullet.minimum_hunter_rank:
			var unlocked := str(bullet.id) in campaign.data.profile.unlocked_ammunition_ids
			var status := "Unlocked" if unlocked else "Locked"
			availability = "%s  /  %s" % [status, bullet.minimum_hunter_rank.display_name]
		card.set_context(availability, str(bullet.id) not in campaign.data.profile.unlocked_ammunition_ids)
		card.set_action("", availability)
