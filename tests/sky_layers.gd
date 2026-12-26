extends Node
## Verify the original compositions and a full period of each cloud strip.
## Pass -- --capture-skies with a graphical renderer to save the comparison.

var failures := 0


func _ready() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		failures += 1


func run() -> void:
	var capture := "--capture-skies" in OS.get_cmdline_user_args()
	var preview := Image.create_empty(968, 6 * 140, false, Image.FORMAT_RGB8)
	var view := SubViewport.new()
	view.size = Vector2i(484, 274)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var display := TextureRect.new()
	display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.add_child(display)
	for i in range(12):
		var chapter: ChapterData = load("res://campaign/chapters/chapter_0%d.tres" % (1 + i / 2))
		var boss := i % 2 == 1
		var plate := chapter.boss_background if boss else chapter.regular_background
		var sky := chapter.boss_sky if boss else chapter.regular_sky
		var file := plate.resource_path.get_file()
		var original := Image.load_from_file("res://tools/noir_review/opaque/" + file)
		original.convert(Image.FORMAT_RGB8)
		var image := Image.create_empty(484, 274, false, Image.FORMAT_RGBA8)
		var bounds := Rect2i(Vector2i.ZERO, image.get_size())
		check((sky == null) == (i == 11), file + " sky assignment")
		if sky:
			sky = sky.duplicate()
			image.fill(sky.get_shader_parameter("sky_color"))
			var disc: Texture2D = sky.get_shader_parameter("celestial")
			check((disc == null) == (i == 2 or i == 3), file + " sun or moon assignment")
			if disc:
				image.blend_rect(disc.get_image(), bounds, Vector2i.ZERO)
			for layer in ["far", "near"]:
				var texture: Texture2D = sky.get_shader_parameter(layer + "_clouds")
				var strip := texture.get_image()
				check(strip.get_size() == bounds.size and strip.detect_alpha() == Image.ALPHA_BIT, file + " " + layer + " format")
				for y in strip.get_height():
					var left := strip.get_pixel(0, y)
					var right := strip.get_pixel(483, y)
					check(left == right or (left.a == 0 and right.a == 0), file + " seam at row %d" % y)
				if sky.get_shader_parameter("show_clouds"):
					image.blend_rect(strip, bounds, Vector2i.ZERO)
				sky.set_shader_parameter(layer + "_cycles_per_hour", 0)
		var front := plate.get_image()
		check(front.detect_alpha() == (Image.ALPHA_NONE if i == 11 else Image.ALPHA_BIT), file + " transparency")
		front.convert(Image.FORMAT_RGBA8)
		image.blend_rect(front, bounds, Vector2i.ZERO)
		image.convert(Image.FORMAT_RGB8)
		check(image.get_data() == original.get_data(), file + " reconstructed pixels")
		if not capture:
			continue
		display.texture = plate
		display.material = sky
		for offset in [Vector2.ZERO, Vector2(484, 968), Vector2(91, 174)]:
			if sky:
				sky.set_shader_parameter("cloud_offsets_px", offset)
			await RenderingServer.frame_post_draw
			var frame := view.get_texture().get_image()
			frame.convert(Image.FORMAT_RGB8)
			if offset.x == 91:
				preview.blit_rect(frame, Rect2i(0, 0, 484, 140), Vector2i(i % 2 * 484, i / 2 * 140))
			else:
				check(frame.get_data() == original.get_data(), file + " rendered offset " + str(offset))
	if capture:
		preview.save_png("res://tools/noir_review/shifted.png")
	print("Combat skies: 12 locations, %d failures" % failures)
	get_tree().quit(int(failures > 0))
