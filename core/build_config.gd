class_name BuildConfig
extends RefCounted

## Temporary release switch. Preserve unlock progress and suspended runs.
const LAST_STAND_ENABLED := false

static func allows_last_stand() -> bool:
	return LAST_STAND_ENABLED and not is_demo

## Selected once at startup. Editor builds also accept -- --demo for tests.
static var is_demo: bool = OS.has_feature("demo") or (OS.has_feature("editor") and (
	ProjectSettings.get_setting("application/config/demo_in_editor", false) == true
	or "--demo" in OS.get_cmdline_user_args()))
static var max_chapter := 2 if is_demo else 6
static var save_path := "user://campaign_demo.json" if is_demo else "user://campaign.json"

static func allows_chapter(id: StringName) -> bool:
	for number in range(1, max_chapter + 1):
		if id == &"chapter_%02d" % number:
			return true
	return false

## Only resolve resources available in the current pack.
static func load_chapters() -> Array[ChapterData]:
	var chapters: Array[ChapterData] = []
	for number in range(1, max_chapter + 1):
		chapters.append(load("res://campaign/chapters/chapter_%02d.tres" % number))
	return chapters

static func allows_condition(condition: UnlockCondition) -> bool:
	return not is_demo or condition.kind != UnlockCondition.Kind.CAMPAIGN_MILESTONE \
		or condition.chapter_id.is_empty() or allows_chapter(condition.chapter_id)
