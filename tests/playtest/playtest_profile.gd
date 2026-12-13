class_name PlaytestProfile
extends RefCounted
## One simulated player: how well they play (skill), what they value
## (personality), whether they use Tricks, and how they shop between hunts.

enum Skill { RANDOM, BEGINNER, INTERMEDIATE, EXPERT }
enum Personality { NONE, AGGRESSIVE, DEFENSIVE, COMBO, BALANCED }
enum ShopPolicy { NONE, HEAL_AND_AMMO, AMMO_ONLY, HEAL_ONLY, EXPERT_STRATEGIC }

var skill := Skill.BEGINNER
var personality := Personality.BALANCED
var use_tricks := true
var shop_policy := ShopPolicy.NONE

func _init(level := Skill.BEGINNER, style := Personality.BALANCED, tricks := true, shop := ShopPolicy.NONE) -> void:
	skill = level
	personality = Personality.NONE if level == Skill.RANDOM else style
	use_tricks = tricks
	shop_policy = shop

func skill_name() -> String:
	return Skill.keys()[skill].to_lower()

func personality_name() -> String:
	return Personality.keys()[personality].to_lower()

func shop_name() -> String:
	return ShopPolicy.keys()[shop_policy].to_lower()

## Stable identifier used in file names, seeds and CSV rows.
func label() -> String:
	var text := "%s/%s/%s" % [skill_name(), personality_name(), "tricks" if use_tricks else "no_tricks"]
	if shop_policy != ShopPolicy.NONE:
		text += "/" + shop_name()
	return text

## Parses "expert/aggressive/tricks[/heal_and_ammo]".
static func parse(text: String) -> PlaytestProfile:
	var parts := text.strip_edges().to_lower().split("/")
	var profile := PlaytestProfile.new()
	if parts.size() < 3:
		return null
	var s := Skill.keys().find(parts[0].to_upper())
	var p := Personality.keys().find(parts[1].to_upper())
	if s < 0 or p < 0 or parts[2] not in ["tricks", "no_tricks"]:
		return null
	profile.skill = s as Skill
	profile.personality = Personality.NONE if s == Skill.RANDOM else p as Personality
	profile.use_tricks = parts[2] == "tricks"
	if parts.size() > 3:
		var shop := ShopPolicy.keys().find(parts[3].to_upper())
		if shop < 0:
			return null
		profile.shop_policy = shop as ShopPolicy
	return profile

## Random players plus every skill × personality, each with and without Tricks.
static func duel_matrix() -> Array[PlaytestProfile]:
	var profiles: Array[PlaytestProfile] = []
	for tricks: bool in [true, false]:
		profiles.append(PlaytestProfile.new(Skill.RANDOM, Personality.NONE, tricks))
		for level: Skill in [Skill.BEGINNER, Skill.INTERMEDIATE, Skill.EXPERT]:
			for style: Personality in [Personality.AGGRESSIVE, Personality.DEFENSIVE, Personality.COMBO, Personality.BALANCED]:
				profiles.append(PlaytestProfile.new(level, style, tricks))
	return profiles

## Bounty-run comparison: every skill with a balanced style, Tricks on/off,
## crossed with each shop policy.
static func run_matrix() -> Array[PlaytestProfile]:
	var profiles: Array[PlaytestProfile] = []
	for level: Skill in [Skill.BEGINNER, Skill.INTERMEDIATE, Skill.EXPERT]:
		for tricks: bool in [true, false]:
			for shop: ShopPolicy in [ShopPolicy.HEAL_AND_AMMO, ShopPolicy.AMMO_ONLY, ShopPolicy.HEAL_ONLY, ShopPolicy.NONE]:
				profiles.append(PlaytestProfile.new(level, Personality.BALANCED, tricks, shop))
	return profiles
