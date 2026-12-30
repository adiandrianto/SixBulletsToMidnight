class_name DuelDialog
extends ColorRect

@onready var body: VBoxContainer = %Body
@onready var close_button: Button = %CloseButton

func show_header(title: String, on_close: Callable) -> void:
	%Heading.text = title
	%Header.show()
	close_button.pressed.connect(on_close)
	close_button.grab_focus()

func clear_body() -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()

func line(value: String, heading := false) -> Label:
	var label := ($Templates/Heading if heading else $Templates/Line).duplicate() as Label
	label.text = value
	body.add_child(label)
	return label

func row() -> HBoxContainer:
	var container := $Templates/Row.duplicate() as HBoxContainer
	body.add_child(container)
	return container

func button(parent: Container, title: String, action: Callable) -> Button:
	var b := ($Templates/Choice if parent == body else $Templates/Button).duplicate() as Button
	b.text = title
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func choices(parent: Container, items: PackedStringArray, initial := 0) -> OptionButton:
	var menu := $Templates/Options.duplicate() as OptionButton
	for item in items:
		menu.add_item(item)
	parent.add_child(menu)
	menu.select(initial)
	return menu

func number(parent: Container, value: int, low: int, high: int) -> SpinBox:
	var spin := $Templates/Number.duplicate() as SpinBox
	spin.min_value = low
	spin.max_value = high
	spin.value = value
	parent.add_child(spin)
	return spin
