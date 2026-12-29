extends Node

## The Cabin look of the Hideout: every page stays on screen, no text is cut, and
## the keyboard or controller reaches every page's controls and Continue.
## Scene-launched (tests/hideout_cabin.tscn) so autoloads exist.

const SCREEN := Rect2(0, 0, 480, 270)
var fixture := CampaignFixture.new()
var failures := 0
var checks := 0
var runs: RunManager
var home: HuntersHideout


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _ready() -> void:
	exercise.call_deferred()


func settle() -> void:
	for i in 3:
		await get_tree().process_frame


func exercise() -> void:
	var preview := preload("res://hideout/hideout.tscn").instantiate() as HuntersHideout
	add_child(preview)
	await settle()
	check(not preview.campaign.storage.writable and preview.get_node("%StartHunt").disabled, "F6 preview cannot write saves or start a run")
	for index in preview.navigation.tab_count:
		preview.navigation.current_tab = index
		await settle()
		check(preview.host.get_child_count() == 1 and preview.module.is_visible_in_tree(), "Standalone hideout page %d" % index)
	preview.queue_free()
	await settle()
	var game := fixture.game()
	add_child(game)
	await settle()
	runs = game.get_node("RunManager")
	await visit("New save")
	check(home.module.posters[0].get_node("%Paper").texture != home.module.posters[1].get_node("%Paper").texture, "Open and locked posters have different sprites")
	check(home.module.posters[0].get_node("%Highlight").visible, "Selected poster shows its highlight")
	check(home.module.get_script() != null and home.get_node("%Modes").visible, "Hunts opens first")
	check(home.module.posters[0].state == WantedPoster.State.OPEN and home.module.posters[1].state == WantedPoster.State.LOCKED, "Only Chapter 1 is known on a new save")
	home.navigation.current_tab = 2
	await settle()
	check("150 XP" in home.module.get_node("%Hint").text, "A Drifter is told when swaps unlock")
	# Everything unlocked: the fullest pages.
	var career := runs.campaign
	for chapter in career.chapters:
		if chapter.id not in career.data.profile.unlocked_chapter_ids:
			career.data.profile.unlocked_chapter_ids.append(chapter.id)
		career.data.profile.completed_chapter_ids.append(chapter.id)
	for bullet in DuelCatalog.BULLETS:
		career.data.profile.unlocked_ammunition_ids.append(str(bullet.id))
	for revolver in DuelCatalog.REVOLVERS:
		if String(revolver.id) not in career.data.profile.unlocked_revolver_ids:
			career.data.profile.unlocked_revolver_ids.append(String(revolver.id))
	career.apply_hunt_xp(3000)
	career.data.emit_changed()
	await visit("Full save")
	await hunts_notes()
	await armory_notes()
	await pouch()
	await keys()
	await mouse()
	game.queue_free()
	await settle()
	fixture.clean()
	print("Hideout cabin: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))


## Opens every page and checks its layout.
func visit(save: String) -> void:
	home = runs.current as HuntersHideout
	for tab in home.navigation.tab_count:
		home.navigation.current_tab = tab
		await settle()
		var page := "%s, %s" % [save, home.navigation.get_tab_title(tab)]
		check(home.get_node("%Modes").visible == (tab == 0), page + ": New Campaign only on Hunts")
		on_screen(home, page)
	home.navigation.current_tab = 0
	await settle()


func on_screen(node: Node, page: String) -> void:
	for child in node.get_children():
		if child is ScrollContainer or child is Window or (child is CanvasItem and not child.visible):
			continue
		if child is Label or child is BaseButton or child is PanelContainer or child is TabBar:
			var area: Rect2 = child.get_global_rect()
			check(SCREEN.encloses(area), "%s: %s is on screen %s" % [page, child.name, area])
		if child is Label:
			whole(child, page)
		on_screen(child, page)


func whole(label: Label, page: String) -> void:
	if label.autowrap_mode != TextServer.AUTOWRAP_OFF:
		check(label.get_visible_line_count() >= label.get_line_count(), "%s: all lines of '%s'" % [page, label.text])
	elif label.clip_text:
		var font := label.get_theme_font("font")
		var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		check(width <= label.size.x + 1, "%s: '%s' is not cut (%.0f of %.0f)" % [page, label.text, width, label.size.x])


func hunts_notes() -> void:
	home.navigation.current_tab = 0
	for poster: WantedPoster in home.module.posters:
		poster.pressed.emit()
		await settle()
		check(poster.chosen and poster.chapter.town_name in home.module.get_node("%Heading").text, "Notes follow " + poster.chapter.display_name)
		on_screen(home.module, "Notes on " + poster.chapter.display_name)
		var notes: Rect2 = home.module.get_node("Notes").get_global_rect()
		check(notes.end.y <= home.navigation.get_global_rect().position.y, "Notes stay above the tabs")


func armory_notes() -> void:
	home.navigation.current_tab = 1
	await settle()
	for peg: RevolverPeg in home.module.pegs:
		peg.pressed.emit()
		await settle()
		check(peg.inspected and home.module.get_node("%Contents").text == peg.revolver.display_name, "Panel follows " + peg.revolver.display_name)
		on_screen(home.module, "Armory " + peg.revolver.display_name)
		check(home.module.get_node("Notes").get_global_rect().end.y <= 240, "Panel stays above the tabs")
	home.module.equip.pressed.emit()
	await settle()
	var last: RevolverPeg = home.module.pegs.back()
	check(last.get_node("%State").text == "Equipped" and home.module.equip.disabled, "Equip updates the wall")


func pouch() -> void:
	home.navigation.current_tab = 2
	await settle()
	var page: HideoutModule = home.module
	check(page.get_node("%Slots").get_child_count() == StartingPouch.default_ids().size(), "Every round stands on the shelf")
	page.get_node("%Slots").get_child(7).pressed.emit()
	var heavy := DuelCatalog.bullet_by_id("2")
	page.cards[heavy].pressed.emit()
	await settle()
	check(page.draft[7] == "2" and page.get_node("%Slots").get_child(7).modified and not page.get_node("%Save").disabled, "A swap is marked and can be saved")
	check(page.cards[heavy].button_pressed and page.cards[heavy].get_node("%Cost").text == "In slot", "The packed round is highlighted")
	page.cards[heavy].pressed.emit()
	check(page.cards[heavy].button_pressed, "Pressing the packed round keeps it packed")
	on_screen(page, "Swapped pouch")
	page.get_node("%Restore").pressed.emit()
	check(not page.get_node("%Slots").get_child(7).get_node("%RaisedMark").visible, "Reset hides the swap sprite")
	check(not page.get_node("%Slots").get_child(7).modified, "Reset clears the mark")


## Walks the focus graph from the tabs, as a keyboard or controller would.
func keys() -> void:
	for tab in home.navigation.tab_count:
		home.navigation.current_tab = tab
		await settle()
		var seen: Dictionary[Control, bool] = {}
		var queue: Array[Control] = [home.navigation]
		while not queue.is_empty():
			var control: Control = queue.pop_back()
			if not control or control in seen:
				continue
			seen[control] = true
			for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				queue.append(control.find_valid_focus_neighbor(side))
		var title := home.navigation.get_tab_title(tab)
		check(home.get_node("%StartHunt") in seen and home.get_node("%Quit") in seen, title + ": Continue and Quit can be reached")
		for button: BaseButton in home.module.find_children("*", "BaseButton", true, false):
			if button.is_visible_in_tree() and not button.disabled:
				check(button in seen, "%s: %s can be reached" % [title, button.name])


func click(control: Control) -> void:
	var viewport := control.get_viewport()
	var at := control.get_global_transform_with_canvas() * (control.size / 2.0)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	viewport.push_input(motion, true)
	for down: bool in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = down
		press.position = at
		viewport.push_input(press, true)
	await settle()


## Real clicks, so nothing decorative lies on top of a control.
func mouse() -> void:
	home.navigation.current_tab = 0
	await settle()
	for poster: WantedPoster in home.module.posters:
		await click(poster)
		check(poster.chosen, "Click opens " + poster.chapter.display_name)
	home.navigation.current_tab = 1
	await settle()
	for peg: RevolverPeg in home.module.pegs:
		await click(peg)
		check(peg.inspected, "Click inspects " + peg.revolver.display_name)
	await click(home.module.pegs[0])
	await click(home.module.equip)
	check(home.module.pegs[0].get_node("%State").text == "Equipped", "Click equips")
	home.navigation.current_tab = 2
	await settle()
	for index: int in [0, 7, home.module.draft.size() - 1]:
		await click(home.module.get_node("%Slots").get_child(index))
		check(home.module.selected == index, "Click picks slot %d" % (index + 1))
	home.navigation.current_tab = 0
	await settle()
	await click(home.get_node("%StartHunt"))
	check(runs.current is TownHub, "Click on the red button starts the hunt")
	runs.return_to_menu(runs.current)
	await settle()
	home = runs.current as HuntersHideout
	check(home.get_node("%StartHunt").text == "Continue" and home.new_campaign_button.is_visible_in_tree(), "Back in the Hideout: Continue and New Campaign")
	await click(home.new_campaign_button)
	check(home.confirm_new_campaign.visible, "New Campaign still asks first")
	home.confirm_new_campaign.hide()
