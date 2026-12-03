extends "res://tests/stage_1e_4b_1.gd"

const Words = preload("res://ui/rush_text.gd")

func stage_id() -> String: return "night04"

func buttons_fit(panel:Control,locale:String) -> void:
	for b in panel.find_children("*","Button",true,false):
		if not b.is_visible_in_tree() or b.text.is_empty(): continue
		var font:Font = b.get_theme_font("font")
		var font_size:int = b.get_theme_font_size("font_size")
		var style:StyleBox = b.get_theme_stylebox("normal")
		var usable:float = b.size.x-style.get_margin(SIDE_LEFT)-style.get_margin(SIDE_RIGHT)
		var measured:float = font.get_string_size(b.tr(b.text),HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		check(measured<=usable+1,"%s %s actual text fits %.1f / %.1f" % [locale,b.text,measured,usable])
		check(b.get_global_rect().position.x>=-1 and b.get_global_rect().end.x<=root.get_visible_rect().size.x+1,"button within viewport "+b.name)

func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	root.size = Vector2i(360,640)
	if capture: DirAccess.make_dir_recursive_absolute(capture_directory())
	open_board(0,271)
	app.back()
	while app.screen!=app.Screen.MENU: app.back()
	for locale in ["ru","en","zh_CN"]:
		if app.display.values.language!=locale:
			app.open_settings()
			app.settings.display_buttons.language.pressed.emit()
			app.close_settings()
		await settle()
		check(TranslationServer.get_locale()==locale,"active locale "+locale)
		check(app.menu.get_node("Play").text==tr("Continue") and "/ 100" in app.menu.get_node("Progress").text,"localized home action and separate campaign progress")
		buttons_fit(app.menu,locale)
		app.open_shop()
		await settle()
		for item in app.shop.cards:
			var item_name = app.shop.titles[item]
			check(item_name.tr(item_name.text)==Words.label(item,locale),"translated item "+item)
		buttons_fit(app.shop,locale)
		app.shop.cards.portal.pressed.emit()
		await settle()
		check(app.shop.confirm.text==Words.label("shop_confirm",locale)%50,"localized quoted price")
		check(app.shop.question.text.contains(Words.label("portal",locale)),"localized confirmation")
		buttons_fit(app.shop,locale)
		await photograph(locale+"-portal-quote")
		app.request_back()
		app.request_back()
		app.open_selector()
		await settle()
		var status:Label = app.cards[1].get_node("Content/Status")
		check(status.tr(status.text)=={"ru":"Пройден","en":"Cleared","zh_CN":"已完成"}[locale],"Classic localized cleared status")
		buttons_fit(app.selector,locale)
		app.back()
		app.open_rush()
		app.open_rush_levels()
		await settle()
		check(app.rush_hub.get_node("Scroll/Cards/Board1").text==("%02d\n%s" % [1,tr("Open")]),"Rush localized first card")
		buttons_fit(app.rush_hub,locale)
		app.back()
		app.back()
		app.open_collection()
		await settle()
		check(app.collection.heading.text==tr("Sticker album") and app.collection.grid.get_child_count()==21,"collection")
		buttons_fit(app.collection,locale)
		app.request_back()
		app.open_level(1)
		await settle()
		var tutorial:Label = app.game.get_node("Layout/Tutorial")
		var intro:String = {"ru":"Нажмите на стрелку","en":"Tap an arrow","zh_CN":"点击前方畅通的箭头"}[locale]
		check(tutorial.is_visible_in_tree() and tutorial.tr(tutorial.text).begins_with(intro),"tutorial")
		for id in app.game.catalog.get_level(1).solution:
			app.game.move(id)
			app.game.animation.pause()
			app.game.animation.custom_step(5)
		await settle()
		check(app.game.complete.visible and app.game.complete.tr(app.game.complete.text)==tr("LEVEL COMPLETE"),"victory")
		buttons_fit(app.game,locale)
		await photograph(locale+"-classic-victory")
		app.back()
		while app.screen!=app.Screen.MENU: app.back()
		check(app.session.coins==271,"replayed tutorial keeps wallet")
	clean_board()
	print("Night04 locales: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
