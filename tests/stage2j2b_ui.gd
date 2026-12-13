extends "res://tests/stage2j_ui.gd"

func verify_nav(host:Control) -> void:
	for id in ["Home","Shop","Collection","Settings"]:
		var tab:Button=host.get_node(id)
		check(tab.size.is_equal_approx(app.menu.get_node("Home").size),"consistent area "+id)
		var label:Label=tab.get_node("Title")
		check(label.get_combined_minimum_size().x<=tab.size.x,"localized nav fits "+id)

func verify_board(layout:Control,strip:Control,is_rush:bool) -> void:
	check_hud(layout,strip,is_rush)
	var wallet=layout.get_node("RushWallet" if is_rush else "Wallet")
	var y:float=layout.get_node("HeaderSettings").get_rect().get_center().y
	for node in [layout.get_node("Heading" if is_rush else "Level"),wallet]:
		check(is_equal_approx(node.get_rect().get_center().y,y),"HUD common axis")
	check(is_equal_approx(layout.get_node("Tier").get_rect().get_center().x,layout.size.x/2),"difficulty centered")
	var amount:int=wallet.previous
	for n in [0,65,1000000000]:
		wallet.set_balance(n)
		await process_frame
		RenderingServer.force_draw(false)
		check(wallet.content_rect.position.x>=0 and wallet.content_rect.end.x<=wallet.size.x+0.01,"wallet fits "+str(n))
	wallet.set_balance(amount)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	view.size_2d_override_stretch=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	size_view(Vector2i(405,720))
	store=Fixture.make_store()
	check(Fixture.seed_profile(store,2,65),"isolated Classic profile with 65 coins")
	store.restore()
	check(store.ensure_inventory(),"initialize real starter inventory")
	var bag:Dictionary=store.last_snapshot.inventory.duplicate(true)
	bag.stock.eraser=0
	check(store.write_profile(2,65,store.last_snapshot,{},bag,true),"fixture with depleted eraser")
	mount()
	app.display.write_option("language","ru")
	app.Language.install("ru")
	app.display.write_option("appearance","light")
	app.update_appearance()
	app.show_menu()
	theme_name="light"
	await shot("home")
	verify_nav(app.menu)
	var safe:=preload("res://ui/safe_layout.gd").mobile_margins(Vector2(1080,2400),Rect2(0,0,360,800),Rect2(0,47,360,720))
	check(safe==Vector4(48,163,48,111),"camera + navigation guard")
	app.menu.get_node("Settings").pressed.emit()
	await process_frame
	check(app.settings.get_node("Layout/SectionNav").get_child(0).size.is_equal_approx(app.menu.get_node("Home").size),"fixed nav geometry")
	check(app.settings.visible and not app.settings.get_node("Layout/Inventory").visible,"settings route")
	await shot("settings")
	app.settings.display_buttons.language.pressed.emit()
	await shot("languages")
	app.request_back()
	check(app.settings.get_node("Layout/SectionNav").get_child(0).size.is_equal_approx(app.menu.get_node("Home").size),"fixed nav geometry")
	check(app.settings.visible and not app.settings.language_modal.visible,"Back from language picker")
	app.close_settings()
	var pointer:=InputEventScreenTouch.new()
	app._input(pointer)
	check(app.menu.get_node("Settings").get_theme_stylebox("focus") is StyleBoxEmpty,"touch focus is visually clear")
	app._input(InputEventKey.new())
	await process_frame
	await process_frame
	check(app.menu.get_node("Settings").get_theme_stylebox("focus") is StyleBoxFlat,"keyboard focus indicator")
	app._input(pointer)
	for mode in ["Classic","Rush"]:
		var classic:bool=mode=="Classic"
		app.menu.get_node(mode).pressed.emit()
		var hub=app.rush_hub
		check(hub.visible and not hub.levels and hub.get_node("Title").text==mode,"matching mode "+mode)
		await shot(mode+"-hub")
		hub.get_node("Levels").pressed.emit()
		var panel:Control=app.selector if classic else hub
		check(panel.visible and not panel.has_node("CampaignTabs"),"single catalog "+mode)
		await shot(mode+"-levels")
		verify_nav(panel.get_node("SectionNav"))
		var last:Button=app.cards[100] if classic else hub.cards[99]
		check(last.disabled,"locked level "+mode)
		var scroll:ScrollContainer=app.scroll if classic else hub.get_node("Scroll")
		scroll.scroll_vertical=420
		var previous:int=scroll.scroll_vertical
		app.system_back()
		check(hub.visible and not hub.levels,"catalog Back "+mode)
		app.request_back()
		check(app.menu.visible,"mode Back "+mode)
		app.menu.get_node(mode).pressed.emit()
		hub.get_node("Levels").pressed.emit()
		for i in 4: await process_frame
		check(previous>0 and scroll.scroll_vertical==previous,"remember scroll "+mode)
		await preload("res://ui/neon/catalog.gd").align_row(scroll,last)
		await process_frame
		await process_frame
		var clipped:=false
		for grid in scroll.find_children("*","GridContainer",true,false):
			for cell in grid.get_children():
				var rect:Rect2=cell.get_global_rect()
				if rect.position.y<scroll.global_position.y-1 and rect.end.y>scroll.global_position.y+1: clipped=true
		check(not clipped,"first visible row intact "+mode)
		check(last.get_global_rect().end.y<=scroll.get_global_rect().end.y+1,"last level accessible "+mode)
		scroll.scroll_vertical=0
		var first:Button=app.cards[1] if classic else hub.cards[0]
		first.pressed.emit()
		check(app.screen==(app.Screen.GAME if classic else app.Screen.RUSH),"open unlocked "+mode)
		app.request_back()
		check(panel.visible,"back from level to list "+mode)
		app.request_back()
		app.request_back()
	app.menu.get_node("Classic").pressed.emit()
	app.rush_hub.play()
	var g=app.game
	await shot("classic")
	await verify_board(g.get_node("Layout"),g.strip,false)
	var blocked:String=g.model.ids().filter(func(k):return not g.model.can_exit(k))[0]
	g.move(blocked)
	g.get_node("Layout/Restart").pressed.emit()
	check(app.confirmation.visible and g.lives==2,"Classic reset deferred")
	await shot("restart")
	app.request_back()
	check(g.visible and g.lives==2 and not app.confirmation.visible,"Classic Back is cancel")
	app.request_restart()
	app.confirm_back()
	check(g.lives==3 and not app.confirmation.visible,"Classic confirmed restart")
	app.request_back()
	app.request_back()
	app.menu.get_node("Rush").pressed.emit()
	app.rush_hub.play()
	var r=app.rush
	r.set_process(false)
	r._process(0)
	r._process(3)
	await shot("rush")
	await verify_board(r.get_node("Layout"),r.strip,true)
	r.strip.slots[3].pressed.emit()
	check(r.attempt.paused and r.panel.grid.get_children().filter(func(card):return card.visible).size()==6,"six Rush items")
	app.request_back()
	check(r.strip.items.slice(0,3)==["hint","portal","eraser"],"shared controls")
	r.strip.slots[0].pressed.emit()
	r._process(0)
	var slots:Array=r.strip.slots.duplicate()
	r.on_tap("A")
	r.on_tap("C")
	check(r.paid and r.attempt.flights.size()==2,"paid parallel Rush")
	check(slots==r.strip.slots and r.strip.is_visible_in_tree(),"no slot rebuild")
	var before_pause:=store.last_snapshot.duplicate(true)
	var tick:int=r.attempt.tick
	r.get_node("Layout/Footer/Restart").pressed.emit()
	r._process(.2)
	check(app.confirmation.visible and r.attempt.paused and tick==r.attempt.tick,"pause in prompt")
	app.confirmation.get_node("Choices/Stay").pressed.emit()
	check(r.attempt.flights.size()==2 and not r.attempt.paused and store.last_snapshot==before_pause,"cancel preserves paid flights")
	app.request_restart()
	app.confirm_back()
	var restarted:=store.last_snapshot.duplicate(true)
	app.confirm_back()
	check(r.attempt.flights.is_empty() and not r.paid and restarted.coins==65 and restarted==store.last_snapshot,"single restart without refund")
	app.request_back()
	app.request_back()
	check(app.menu.current_mode=="rush" and app.menu.get_node("Play").theme_type_variation==&"Ember","Rush continuation accent")
	app.menu.get_node("Play").pressed.emit()
	check(app.screen==app.Screen.RUSH,"continue latest campaign")
	app.request_back()
	app.request_back()
	app.menu.get_node("Shop").pressed.emit()
	var shop=app.shop
	shop.set_filter("Classic")
	check(not shop.sections.shop_rush[1].visible and shop.cards.hint.is_visible_in_tree(),"Classic filter")
	shop.set_filter("Rush")
	check(shop.cards.shield.is_visible_in_tree() and not shop.cards.hint.is_visible_in_tree(),"Rush specials only")
	shop.set_filter("All")
	await shot("shop")
	var before:Dictionary=store.last_snapshot.duplicate(true)
	shop.cards.eraser.pressed.emit()
	check(shop.confirm.disabled and "10" in shop.question.text,"explicit 10 coin shortfall")
	shop.confirm.pressed.emit()
	check(before==store.last_snapshot,"insufficient purchase cannot debit")
	await shot("shop-shortfall")
	app.request_back()
	shop.cards.hint.pressed.emit()
	shop.confirm.pressed.emit()
	check(store.last_snapshot.coins==35 and store.last_snapshot.inventory.stock.hint==before.inventory.stock.hint+1,"shop debits once")
	app.request_back()
	app.open_collection()
	await shot("achievements")
	var overlap:=false
	for card in app.collection.grid.get_children():
		var labels:Array=card.find_children("*","Label",false,false)
		for i in [0,1]:
			if labels[i].get_rect().end.y>labels[i+1].position.y+1: overlap=true
	check(not overlap,"achievement captions clear progress")
	check(app.collection.grid.get_child_count()==21 and app.collection.grid.get_child(0).has_node("Art"),"inline achievements")
	app.request_back()
	app.open_level(1)
	var game=app.game
	for id in game.catalog.get_level(1).solution:
		game.move(id)
		game.animation.pause()
		game.animation.custom_step(5)
	check(game.result_view.visible,"victory panel")
	check(game.result_view.stars[0].modulate.a==0,"stars begin hidden")
	var rewarded:Dictionary=store.last_snapshot.duplicate(true)
	await create_timer(1.12).timeout
	check(store.last_snapshot==rewarded,"star animation performs no transaction")
	await shot("victory")
	check(game.result_view.stars.all(func(star):return star.is_visible_in_tree() and star.scale.is_equal_approx(Vector2.ONE) and star.modulate.a==1),"stars finish visible")
	check(not game.result_view.get_node("Atmosphere").visible and game.result_view.color==Color.WHITE,"white result")
	game.result_view.buttons.home.pressed.emit()
	size_view(Vector2i(414,920))
	app.open_settings()
	app.change_display("appearance","dark")
	theme_name="dark"
	app.settings.chosen_language.emit("zh_CN")
	app.close_settings()
	await shot("home-zh")
	verify_nav(app.menu)
	app.open_settings()
	app.settings.chosen_language.emit("en")
	app.close_settings()
	app.open_shop()
	await shot("shop-en")
	verify_nav(app.shop.layout.get_node("SectionNav"))
	app.request_back()
	var disk=Store.new(store.directory.get_file())
	disk.restore()
	check(disk.last_snapshot==store.last_snapshot,"profile survives reopen")
	app.free()
	for owner in [store,rush_files,preference_files]: check(Fixture.clean(owner),"clean isolated fixture")
	print("STAGE 2J.2B: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
