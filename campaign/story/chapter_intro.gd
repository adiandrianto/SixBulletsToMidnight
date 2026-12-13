class_name ChapterIntro
extends Resource
## The short scene shown once when a Campaign chapter starts
## (campaign/story/chapter_intro_screen.tscn). Set it on ChapterData.intro.
##
## Write the scene in `lines`, one beat per line:
##   NAME: words      someone speaks (GUNSMITH: That's Lucille's.)
##   > words          a stage direction, shown in italics
##   words            in a monologue, the Gambler's narration
## Blank lines are ignored.

enum Layout {
	## Illustration in a letterbox strip; speaker names beside their lines.
	DIALOGUE,
	## Illustration fills the screen; centred captions, one thought at a time.
	MONOLOGUE,
}

enum Kind { INTRO, SHOWDOWN, EPILOGUE }
@export var kind := Kind.INTRO

## Shown as "CHAPTER 1" above the hour.
@export_range(1, 6) var chapter_number := 1
## "Six O'Clock", "Midnight": the chapter's hour, shown large.
@export var hour := ""
## Hour the header clock shows (12 = midnight).
@export_range(1, 12) var clock_hour := 6
## "Dustwater · the Gunsmith's back room".
@export var place := ""
@export var layout := Layout.DIALOGUE
## Dialogue: 960×214 (letterbox). Monologue: 960×540 (full screen).
@export var illustration: Texture2D
@export var animated_art: PackedScene
## Use full-bleed artwork with dialogue for the finale.
@export var full_screen := false
## The chapter's one accent colour: the clock hands, the hour on the finale.
@export var accent := Color(0.937, 0.882, 0.78)
## Last button, which starts the chapter.
@export var start_label := "Start the hunt"
@export_multiline var lines := ""

## Speaker name colours. Anyone else is parchment.
const SPEAKER_COLORS := {
	"GAMBLER": Color(0.91, 0.76, 0.48),
	"VANE": Color(0.85, 0.3, 0.29),
}


## The scene as beats: {who, text, direction}. In a monologue every plain
## line is the Gambler's narration.
func beats() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for raw in lines.split("\n"):
		var line := raw.strip_edges()
		if line.is_empty():
			continue
		if line.begins_with(">"):
			result.append({"who": "", "text": line.substr(1).strip_edges(), "direction": true})
			continue
		var colon := line.find(":")
		var name := line.substr(0, colon).strip_edges() if colon > 0 else ""
		if colon > 0 and name == name.to_upper() and name.length() <= 16 and name.strip_edges() != "":
			result.append({"who": name, "text": line.substr(colon + 1).strip_edges(), "direction": false})
		else:
			result.append({"who": "", "text": line, "direction": false})
	return result


static func speaker_color(who: String) -> Color:
	return SPEAKER_COLORS.get(who, Color(0.81, 0.76, 0.663))
