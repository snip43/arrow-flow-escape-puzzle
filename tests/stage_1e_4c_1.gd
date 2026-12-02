extends "res://tests/stage_1e_4b_1.gd"

const Inventory := preload("res://game/booster_inventory.gd")
const ShopText := preload("res://ui/rush_text.gd")

func stage_id() -> String: return "1e_4c_1"

func photograph(label: String) -> void:
	if not capture: return
	await super.photograph(label)
	# Rendered QA runs in a hidden window. Replay the foreground notification
	# and a fresh pointer press before the next scripted foreground gesture.
	if app.unfocused: app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	app._input(press)

func stock_matrix() -> void:
	for id in Inventory.ITEMS:
		var price: int = Inventory.ITEMS[id][0]
		for quantity in [0, 1, 98, 99]:
			for coins in [price-1, price]:
				var s := Fixture.make_store()
				check(Fixture.seed_profile(s, 1, coins), "seed wallet")
				var bag := Inventory.initial()
				bag.stock[id] = quantity
				check(s.save_profile(1, coins, s.last_snapshot, {}, bag, true), "seed stock")
				var before := bytes_in(s.directory)
				var token := Inventory.ticket(s.last_snapshot.revision)
				var allowed: bool = quantity < Inventory.CAP and coins >= price
				check(s.inventory_operation("buy", id, token) == allowed, "bounds " + id)
				if allowed:
					var after := bytes_in(s.directory)
					check(s.last_snapshot.inventory.stock[id] == quantity + 1 and s.last_snapshot.coins == coins-price, "one purchase")
					check(s.inventory_operation("buy", id, token) and bytes_in(s.directory) == after, "one receipt")
					check(s.last_snapshot.inventory.receipt == Inventory.receipt(token, "buy", id, 0), "bound item")
				else: check(bytes_in(s.directory) == before, "refusal byte-identical")
				check(Fixture.clean(s), "clean quantity case")

func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	root.size = Vector2i(432,960) if "--tall" in OS.get_cmdline_user_args() else Vector2i(540,960)
	DirAccess.make_dir_recursive_absolute(capture_directory())
	if not capture:
		stock_matrix()
		refusals()
	store = Fixture.make_store()
	check(Fixture.seed_profile(store,1,500), "funded profile")
	mount()
	app.menu.get_node("Shop").pressed.emit()
	var shop = app.shop
	check(shop.visible and shop.cards.size()==9 and shop.wallet.text=="500 Coins", "entry and catalog")
	await photograph("shared")
	shop.scroll.scroll_vertical = 9999
	await photograph("rush-special")
	shop.quote("ghost")
	check(shop.item=="ghost" and shop.confirmation_action.is_valid(), "selected quote visible")
	if not shop.confirmation_action.is_valid():
		quit(1)
		return
	var obsolete: Callable = shop.confirmation_action
	await photograph("confirm")
	app.request_back()
	shop.quote("hint")
	obsolete.call()
	check(shop.item=="hint" and store.last_snapshot.coins==500, "old dialog callback")
	shop.confirm.pressed.emit()
	shop.confirm.pressed.emit()
	check(shop.item=="" and app.session.coins==470 and store.last_snapshot.inventory.stock.hint==2, "double callback")
	await photograph("receipt")
	shop.quote("hint")
	shop.confirm.pressed.emit()
	check(app.session.coins==440 and store.last_snapshot.inventory.stock.hint==3, "repeat with new ticket")
	shop.quote("freeze")
	shop.confirm.pressed.emit()
	check(app.session.coins==390 and store.last_snapshot.inventory.stock.freeze==1, "Rush purchase from menu")
	shop.quote("shield")
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	app.cancel_activation=false
	shop.confirm.pressed.emit()
	check(shop.item=="" and app.session.coins==390, "background cancels quote")
	app.cancel_activation=true
	shop.quote("pulse")
	check(shop.item=="", "swipe or multitouch cancels input")
	app.cancel_activation=false
	app.request_back()
	check(app.menu.is_visible_in_tree(), "menu return")
	check(app.open_level(2), "Classic level")
	app.open_boosters()
	app.boosters.shop_button.pressed.emit()
	check(shop.visible and app.game.process_mode==Node.PROCESS_MODE_DISABLED, "Classic stays paused")
	app.request_back()
	check(app.boosters.visible and store.last_snapshot.inventory.stock.hint==3, "exact Classic return")
	app.select_booster("hint")
	check(app.game.board.hinted!="" and store.last_snapshot.inventory.stock.hint==2 and app.session.coins==390, "Classic consumes bought stock once")
	app.request_back()
	app.confirm_back()
	app.open_rush()
	app.enter_rush_board(0)
	var r = app.rush
	r.set_process(false)
	r.open_panel()
	r.panel.shop_button.pressed.emit()
	var tick: int = r.attempt.tick
	r._process(3)
	check(shop.visible and r.attempt.paused and r.attempt.tick==tick, "Rush stays paused in shop")
	await photograph("rush-shop")
	shop.quote("shield")
	shop.confirm.pressed.emit()
	app.request_back()
	check(r.panel.is_visible_in_tree() and r.attempt.paused and r.attempt.tick==tick and r.panel_base.coins==290, "exact Rush return")
	r.select_item("freeze")
	check(r.attempt.freeze_ticks==600 and app.session.coins==290 and store.last_snapshot.inventory.stock.freeze==0, "Rush consumes bought stock once")
	await photograph("rush-use")
	r.open_panel()
	r.panel.shop_button.pressed.emit()
	var paid_board := store.resume_rush()
	var held_tick: int = r.attempt.tick
	shop.quote("eraser")
	shop.confirm.pressed.emit()
	r._process(3)
	check(app.session.coins==215 and store.last_snapshot.inventory.stock.eraser==2 and store.resume_rush()==paid_board, "shop preserves paid checkpoint")
	check(r.attempt.tick==held_tick, "paid time frozen during purchase")
	app.request_back()
	mount()
	check(app.rush.paid and app.session.coins==215 and store.last_snapshot.inventory.stock.shield==1 and store.resume_rush()==paid_board, "cold recovery")
	for language in ["ru","en","zh-CN"]:
		for id in Inventory.ITEMS: check(ShopText.label(id,language)!="" and ShopText.label(id+"_help",language)!="", "localized card")
	clean_board()
	print("Booster shop: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func refusals() -> void:
	for mode in ["write", "stale", "short", "full"]:
		var s = preload("res://tests/stage_1e_4a_1.gd").FaultStore.new(Fixture.unique_name())
		store = s
		var coins := 29 if mode=="short" else 150
		check(Fixture.seed_profile(store,1,coins), "fault wallet")
		var stock := Inventory.initial()
		if mode=="full": stock.stock.hint=99
		check(store.save_profile(1,coins,store.last_snapshot,{},stock,true), "fault inventory")
		mount()
		app.open_shop()
		var shop=app.shop
		var previous:=store.last_snapshot.duplicate(true)
		if mode in ["short","full"]:
			check(shop.cards.hint.disabled, "card disabled for "+mode)
			shop.quote("hint")
			check(shop.item=="" and store.last_snapshot==previous, "refused before confirmation")
		else:
			shop.quote("hint")
			if mode=="write":
				s.fault="refused"
			else:
				var other:=Store.new(store.directory.get_file())
				other.restore()
				check(other.inventory_operation("buy","shield",Inventory.ticket(other.last_snapshot.revision)), "sibling committed")
			shop.confirm.pressed.emit()
			check(shop.item=="" and shop.notice.text==ShopText.label("shop_failed") and app.session.coins==coins, "failed purchase has no optimistic wallet")
			var reader:=Store.new(store.directory.get_file())
			reader.restore()
			check(reader.last_snapshot.inventory.stock.hint==1, "no hint granted")
			check(reader.last_snapshot.coins==(50 if mode=="stale" else coins), "durable wallet after refusal")
		clean_board()
