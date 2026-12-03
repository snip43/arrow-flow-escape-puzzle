extends "res://tests/stage2_views.gd"

func screens() -> void:
	app.open_settings()
	for locale in ["ru","en","zh_CN"]:
		while app.display.values.language!=locale: app.settings.display_buttons.language.pressed.emit()
		check(TranslationServer.get_locale()==locale,"actual locale "+locale)
		var title:Label=app.settings.get_node("Layout/Title")
		check(title.tr(title.text)==tr("Settings"),"settings title matches current locale")
		var button:Button=app.settings.display_buttons.language
		check(button.is_visible_in_tree() and button.size.x>0,"language selector visible")
		if locale=="zh_CN":
			check(button.get_theme_font("font").has_char("语".unicode_at(0)),"Chinese glyph present")
		await shot("settings-"+locale)
	app.close_settings()
