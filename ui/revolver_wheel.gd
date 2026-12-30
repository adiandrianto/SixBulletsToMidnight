class_name RevolverWheel
extends Control

## The tutorial follows the same art and chamber positions that the editor shows.
func focus_bounds() -> Rect2:
	var cylinder: Sprite2D = $CylinderArt
	var bounds := cylinder.transform * cylinder.get_rect()
	for chamber in get_children():
		if chamber is TextureButton:
			bounds = bounds.merge(chamber.get_rect())
	return bounds
