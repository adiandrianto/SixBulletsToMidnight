class_name ScreenRouter
extends RefCounted

## Owns the one screen shown in the run's scene container. Screens report back
## through signals; handlers call is_current() first so a late signal from a
## screen that has already been replaced does nothing.

signal screen_changed(screen: Node)

var container: Node
var current: Node


func _init(target: Node) -> void:
	container = target


## Instantiates a screen, lets setup configure it before it enters the tree
## (exports, data, flags), adds it, then lets bind wire signals and display data.
func open(scene: PackedScene, setup := Callable(), bind := Callable()) -> Node:
	var screen := scene.instantiate()
	if setup.is_valid():
		setup.call(screen)
	show(screen)
	if bind.is_valid():
		bind.call(screen)
	return screen


## Replaces the current screen with an already built one.
func show(next: Node) -> void:
	if current:
		container.remove_child(current)
		current.queue_free()
	current = next
	container.add_child(next)
	screen_changed.emit(next)


func is_current(screen: Node) -> bool:
	return screen != null and current == screen
