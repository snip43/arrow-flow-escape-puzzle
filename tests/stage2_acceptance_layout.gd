extends "res://tests/stage2_views.gd"

func layout_frames() -> void:
	for i in 5:
		await process_frame

func screens() -> void:
	for locale in ["ru", "en", "zh_CN"]:
		app.display.write_option("language", locale)
		app.Language.install(locale)
		app.update_appearance()
		app.show_menu()
		app.open_level(2)
		await layout_frames()
		var gear: Button = app.game.get_node("Layout/HeaderSettings")
		var gears := 0
		for button in app.game.find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and "Settings" in str(button.name):
				gears += 1
		check(gears == 1, "one visible Classic settings control")
		gear.pressed.emit()
		check(app.settings.is_visible_in_tree(), "header opens settings")
		app.close_settings()
		check(gear.has_focus() and app.game.is_visible_in_tree(), "focus returns to visible gear")
		if locale == "ru" and view.size.x == 360:
			await shot("classic-settings")
		app.back()
		app.show_menu()

		app.open_rush()
		app.rush_hub.play()
		var rush = app.rush
		rush.set_process(false)
		await layout_frames()
		var frame: Control = rush.get_node("Layout/BoardFrame")
		var instruction: Label = rush.get_node("Layout/Instruction")
		check(instruction.is_visible_in_tree() and instruction.get_line_count() > 0, "live Rush lesson")
		check(instruction.get_global_rect().end.y + 4 <= frame.global_position.y, "tutorial clears board " + locale)
		if view.size.x == 360:
			await shot("tutorial-" + locale)
		rush.attempt.slow_ticks = 180
		rush.attempt.shield = true
		rush.show_effects()
		await layout_frames()
		var effects: Label = rush.get_node("Layout/ActiveEffects")
		check(effects.is_visible_in_tree() and not instruction.visible and effects.get_global_rect().end.y + 4 <= frame.global_position.y, "active effects clear board")
		app.leave_rush_board(false)
		app.show_menu()

		app.open_shop()
		var shop = app.shop
		await layout_frames()
		for item in shop.cards:
			var help: Label = shop.descriptions[item]
			var card: Button = shop.cards[item]
			var stock: Label = shop.counts[item]
			check(help.text == shop.Text.label(item + "_help", locale) and not help.text.is_empty(), "complete localized description " + item)
			var ink := help.get_theme_color("font_color").srgb_to_linear().get_luminance()
			for state in ["normal", "disabled"]:
				var style: StyleBoxFlat = card.get_theme_stylebox(state)
				var face := style.bg_color.srgb_to_linear().get_luminance()
				check((maxf(ink, face) + .05) / (minf(ink, face) + .05) >= 4.5, "description contrast " + state + " " + item)
			check(help.max_lines_visible == -1 and help.get_visible_line_count() == help.get_line_count(), "all lines visible " + item)
			check(help.size.y >= help.get_minimum_size().y and help.get_theme_font_size("font_size") * view.size.x / 1080.0 >= 12, "legible font " + item)
			check(help.position.y >= shop.titles[item].get_rect().end.y and help.get_rect().end.y + 4 <= stock.position.y and stock.get_rect().end.y <= card.size.y, "card text separated " + item)
		if view.size.x == 360:
			await shot("shop-" + locale)
		shop.back()
