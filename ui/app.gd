extends Control

const Game := preload("res://scenes/game.tscn")
const Session := preload("res://game/player_profile.gd")
const Economy := Session.Economy
const Catalog := preload("res://levels/level_catalog.gd")
enum Screen { MENU, LEVELS, GAME, RUSH, RUSH_HUB, RUSH_LEVELS, CLASSIC_HUB }
var rush_origin := Screen.RUSH_HUB
var rush_progress := preload("res://game/rush_progress.gd").new()
@onready var rush_hub = $Layout/RushHub
const RushPreview := preload("res://ui/rush_preview.gd")
var rush: RushPreview

@onready var menu: Control = $Layout/Menu
@onready var selector: Control = $Layout/Selector
@onready var scroll: ScrollContainer = $Layout/Selector/Scroll
var feedback := preload("res://ui/feedback.gd").new()
const Palette := preload("res://ui/flow_palette.gd")
const Language := preload("res://ui/interface_language.gd")
var display := preload("res://game/display_preferences.gd").new()
var last_campaign := preload("res://game/last_campaign.gd").new()
var album := preload("res://game/sticker_album.gd").new()
var collection := preload("res://ui/sticker_collection.gd").new()
var palette:Theme
var settings: Control
var boosters := preload("res://ui/classic_boosters.gd").new()
var shop := preload("res://ui/booster_shop.gd").new()
var booster_token := {}
var booster_generation := -1
var session := Session.new()
var store := preload("res://game/save_store.gd").new()
var terminal_home_pending:=false
var dirty := false
var suspended := false
var unfocused := false
var base_snapshot := {}
var catalog := Catalog.new(2)
var restarting:=false
var cards := {}
var screen := Screen.MENU
var origin := Screen.MENU
var game
var fingers := {}
var cancel_activation := false
var last_system_back_frame := -1
@onready var confirmation: Control = $BackConfirmation

func _ready() -> void:
	get_tree().node_added.connect(bind_button_motion)
	for node in find_children("*","Button",true,false): bind_button_motion(node)
	add_child(feedback)
	display.folder = feedback.preferences.folder
	display.restore()
	last_campaign.folder = display.folder
	last_campaign.restore()
	if OS.get_name()=="Android":
		DisplayServer.set_system_theme_change_callback(system_appearance_changed)
	Language.install(display.values.language)
	add_child(boosters)
	boosters.hide()
	boosters.selected.connect(select_booster)
	boosters.buy_confirmed.connect(confirm_booster_purchase)
	boosters.dismissed.connect(booster_back)
	boosters.shop_requested.connect(open_shop)
	add_child(shop)
	shop.hide()
	shop.store = store
	shop.permitted = func(): return not suspended and not unfocused and not cancel_activation
	shop.purchased.connect(rush_profile_changed)
	shop.dismissed.connect(close_shop)
	menu.get_node("Classic").pressed.connect(show_classic_hub)
	menu.get_node("Shop").pressed.connect(open_shop)
	settings = preload("res://scenes/settings.tscn").instantiate()
	settings.hide()
	add_child(settings)
	settings.requested.connect(change_option)
	settings.display_requested.connect(change_display)
	settings.chosen_language.connect(func(code): change_display("language",code))
	settings.dismissed.connect(close_settings)
	settings.inventory_requested.connect(open_inventory)
	menu.get_node("Settings").pressed.connect(open_settings)
	get_tree().quit_on_go_back = false
	var choices:VBoxContainer=confirmation.get_node("Choices")
	choices.draw.connect(func():
		if restarting:
			choices.draw_style_box(choices.get_theme_stylebox("panel","PanelContainer"),Rect2(Vector2.ZERO,choices.size).grow(34)))
	confirmation.get_node("Choices/Stay").pressed.connect(cancel_back)
	confirmation.get_node("Choices/Leave").pressed.connect(confirm_back)
	menu.get_node("Rush").pressed.connect(open_rush)
	menu.get_node("Play").pressed.connect(continue_campaign)
	preload("res://ui/neon/catalog.gd").install(selector)
	selector.get_node("Back").pressed.connect(button_back)
	resized.connect(update_margins)
	update_margins()
	rush_progress.restore()
	rush_hub.progress = rush_progress
	rush_hub.board_requested.connect(enter_rush_board)
	rush_hub.classic_requested.connect(open_level)
	rush_hub.levels_requested.connect(open_rush_levels)
	rush_hub.back_requested.connect(button_back)
	store.restore()
	base_snapshot = store.last_snapshot.duplicate()
	session.restore_profile(base_snapshot)
	add_child(collection)
	add_child(collection.toast)
	collection.hide()
	if store.notice==store.FUTURE:
		# Unknown geometry must not start an attempt or reconcile a stale reward.
		update_appearance()
		show_menu()
		for key in ["Classic","Rush","Play","Shop","Collection","Settings"]:
			menu.get_node(key).disabled=true
		return
	album.folder = display.folder
	album.profile_name = store.directory.get_file()
	collection.dismissed.connect(close_collection)
	album.unlocked.connect(collection.announce)
	var classic_cp:Dictionary = base_snapshot.get("checkpoint",{})
	var rush_cp:Dictionary = store.rush_board()
	var recovered_modes := []
	if not classic_cp.is_empty(): recovered_modes.append("classic")
	if not rush_cp.is_empty(): recovered_modes.append("rush")
	album.visit(session.completed_count(),rush_progress.count,Time.get_datetime_dict_from_system(),recovered_modes)
	album.reconcile("classic",session.completed_count(),not classic_cp.is_empty() and classic_cp.state!="won",base_snapshot.revision if classic_cp.get("state")=="won" else 0,base_snapshot.revision if classic_cp.is_empty() else 0,true)
	album.reconcile("rush",rush_progress.count,not rush_cp.is_empty() and rush_cp.state!=preload("res://game/rush_attempt.gd").State.WON)
	var calendar:=Timer.new()
	calendar.wait_time=60
	add_child(calendar)
	calendar.timeout.connect(func():
		if not suspended and not unfocused: album.visit(session.completed_count(),rush_progress.count,Time.get_datetime_dict_from_system()))
	calendar.start()
	album.unlocked.connect(func(_keys): feedback.queue_achievement())
	menu.get_node("Collection").pressed.connect(open_collection)
	for host in [self,settings,shop,collection]: preload("res://ui/neon/neon.gd").backdrop(host)
	add_section_nav(selector,"Home")
	add_section_nav(rush_hub,"Home")
	add_section_nav(shop.layout,"Shop")
	add_section_nav(collection.layout,"Collection")
	add_section_nav(settings.layout,"Settings")
	update_appearance()
	show_menu()
	if DisplayServer.get_name() != "headless": add_child(preload("res://ui/neon/font_warmup.gd").new())
	var pending_rush:=rush_cp
	var pending_index:=rush_progress.IDS.find(pending_rush.get("board"))
	if not pending_rush.is_empty() and not store.spending_blocked and rush_progress.unlocked(pending_index):
		show_rush_hub(true)
		enter_rush_board(pending_index)
	elif base_snapshot.has("checkpoint"):
		var cp: Dictionary = base_snapshot.checkpoint
		if cp.origin=="levels": screen = Screen.LEVELS
		enter_level(cp.level)
		game.restore_checkpoint(cp)
		if cp.state=="won" and game.challenge_sequence>0:
			# An existing paid terminal checkpoint proves this win. A retained
			# journal already credited any recorded timing information above.
			album.finish("classic",game.challenge_sequence,true,session.completed_count(),cp.errors==0,-1,-1,true)

func bind_button_motion(node:Node) -> void:
	if not node is Button or not is_ancestor_of(node): return
	var button:=node as Button
	button.button_down.connect(func():
		button.pivot_offset=button.size*.5
		button.scale=Vector2(.975,.975))
	button.button_up.connect(func(): button.create_tween().tween_property(button,"scale",Vector2.ONE,.13))
	button.visibility_changed.connect(func(): button.scale=Vector2.ONE)

func add_section_nav(host:Control,active:String) -> void:
	var bar:=Control.new()
	bar.name="SectionNav"
	host.add_child(bar)
	if host is Container:
		bar.custom_minimum_size.y=preload("res://ui/neon/neon.gd").NAV_HEIGHT
	else:
		preload("res://ui/neon/neon.gd").place(bar,Rect2(0,1,1,0))
		bar.offset_top=-preload("res://ui/neon/neon.gd").NAV_HEIGHT
	var tabs:=preload("res://ui/neon/navigation.gd").build(bar,active)
	for key in tabs:
		if key!=active or key=="Home": tabs[key].pressed.connect(switch_section.bind(key))

func switch_section(key:String) -> void:
	if suspended or unfocused or cancel_activation or screen in [Screen.GAME,Screen.RUSH]: return
	if shop.visible:
		if not shop.item.is_empty(): return
		shop.back()
	if settings.visible: close_settings()
	if collection.visible: close_collection()
	show_menu()
	match key:
		"Shop": open_shop()
		"Collection": open_collection()
		"Settings": open_settings()

func update_margins() -> void:
	preload("res://ui/safe_layout.gd").apply(self,$Layout,1200)

func open_collection() -> void:
	if screen != Screen.MENU or not menu.is_visible_in_tree() or cancel_activation: return
	$Layout.hide()
	collection.open(album)

func close_collection() -> void:
	collection.hide()
	$Layout.show()
	menu.get_node("Collection").grab_focus()

func record_classic_win(source:Control,prepare_only:=false,spend_revision:=0) -> void:
	var seconds := -1.0 if source.challenge_started<0 else (Time.get_ticks_msec()-int(source.challenge_started))/1000.0
	var used_booster:bool = spend_revision>0 or source.used_hint or not source.assistance.is_empty()
	if prepare_only:
		album.prepare_win("classic",source.challenge_sequence,source.level_id,source.blocked_moves==0,seconds,Time.get_time_dict_from_system().hour,used_booster,base_snapshot.has("checkpoint") or spend_revision>0,spend_revision,session.completed_count(),base_snapshot.revision+1 if base_snapshot.has("checkpoint") and spend_revision==0 else 0)
		return
	album.finish("classic",source.challenge_sequence,true,session.completed_count(),source.blocked_moves==0,seconds,Time.get_time_dict_from_system().hour,used_booster)

func system_appearance_changed() -> void:
	if is_node_ready() and display.values.appearance=="system":
		update_appearance()

func update_appearance() -> void:
	if collection.is_node_ready(): collection.cancel_effects()
	palette = Palette.create(display.values.appearance)
	Palette.apply(self,palette)
	preload("res://ui/neon/neon.gd").set_keyboard_focus(palette,preload("res://ui/neon/neon.gd").keyboard_focus)
	settings.refresh_display(display.values)
	if is_instance_valid(rush):
		rush.board.static_key.clear()
		rush.board.moving_key.clear()
		rush.board.queue_redraw()

func change_display(key:String,chosen:="") -> void:
	if not settings.visible or cancel_activation or not display.CHOICES.has(key): return
	var options:Array = display.CHOICES[key]
	var next:String = options[(options.find(display.values[key])+1)%options.size()] if chosen.is_empty() else chosen
	if next not in options: return
	if not display.write_option(key,next):
		settings.refresh(feedback.preferences.values,tr("Could not save settings. Try again."))
		return
	Language.install(display.values.language)
	update_appearance()
	if screen == Screen.MENU:
		show_menu()
		$Layout.hide()
	elif screen == Screen.RUSH: rush.refresh()
	elif screen == Screen.GAME:
		game.update_progress()
		game.get_node("Layout/Lives").set_lives(game.lives)
	settings.refresh(feedback.preferences.values)

func show_menu() -> void:
	retry_save()
	screen = Screen.MENU
	$Layout.show()
	selector.hide()
	menu.show()
	rush_hub.hide()
	menu.refresh(session.completed_count(),rush_progress.count,last_campaign.values.mode)
	menu.get_node("Wallet").set_balance(session.coins)

func continue_campaign() -> void:
	if screen != Screen.MENU or shop.visible or settings.visible or confirmation.visible or cancel_activation: return
	if last_campaign.values.mode=="rush":
		open_rush()
		if rush_progress.count < rush_progress.IDS.size(): rush_hub.play()
		else: open_rush_levels()
	elif session.completed_count() == Session.LAST:
		open_selector()
	else:
		play()

func show_classic_hub() -> void:
	if cancel_activation or settings.visible or shop.visible or confirmation.visible: return
	screen=Screen.CLASSIC_HUB
	$Layout.show()
	selector.hide()
	menu.hide()
	rush_hub.get_node("Wallet").set_balance(session.coins)
	rush_hub.refresh(false,session.completed_count())
	rush_hub.show()
	preload("res://ui/neon/neon.gd").reveal(rush_hub)

func open_rush() -> void:
	if screen != Screen.MENU or shop.visible or settings.visible or confirmation.visible or cancel_activation: return
	show_rush_hub(false)
	feedback.cue("click")

func show_rush_hub(levels: bool) -> void:
	screen = Screen.RUSH_LEVELS if levels else Screen.RUSH_HUB
	$Layout.show()
	menu.hide()
	selector.hide()
	rush_hub.get_node("Wallet").set_balance(session.coins)
	rush_hub.refresh(levels)
	rush_hub.show()
	preload("res://ui/neon/neon.gd").reveal(rush_hub)

func open_rush_levels() -> void:
	if screen==Screen.CLASSIC_HUB and not cancel_activation:
		show_selector()
		feedback.cue("click")
	elif screen == Screen.RUSH_HUB and not cancel_activation:
		show_rush_hub(true)
		feedback.cue("click")

func enter_rush_board(index: int) -> void:
	if screen not in [Screen.RUSH_HUB,Screen.RUSH_LEVELS] or cancel_activation or not rush_progress.unlocked(index): return
	var pending:=store.rush_board()
	if not pending.is_empty() and pending.board!=rush_progress.IDS[index]: return
	last_campaign.write_option("mode","rush")
	rush_origin = screen
	screen = Screen.RUSH
	$Layout.hide()
	rush = preload("res://scenes/rush_preview.tscn").instantiate()
	rush.initial_board = index
	rush.progress = rush_progress
	rush.store=store
	rush.restore_paid=not pending.is_empty()
	rush.board_started.connect(func():
		collection.cancel_effects()
		rush.challenge_sequence = album.begin("rush",rush.restore_paid and rush.attempt.generation==1))
	rush.winning.connect(func():
		album.prepare_win("rush",rush.challenge_sequence,rush.attempt.index+1,rush.attempt.lives==3,float(rush.attempt.tick)/rush.attempt.HZ,Time.get_time_dict_from_system().hour,rush.paid,rush.paid,0,rush_progress.count))
	rush.outcome.connect(func(won):
		album.finish("rush",rush.challenge_sequence,won,rush_progress.count,rush.attempt.lives==3,float(rush.attempt.tick)/rush.attempt.HZ,Time.get_time_dict_from_system().hour,rush.paid))
	rush.restart_requested.connect(request_restart)
	rush.profile_changed.connect(rush_profile_changed)
	rush.levels_requested.connect(leave_rush_board.bind(true))
	rush.navigation_allowed = func(): return not cancel_activation and not suspended and not unfocused and not settings.visible and not confirmation.visible
	rush.cue.connect(feedback.cue)
	rush.back_requested.connect(button_back)
	rush.settings_requested.connect(open_settings)
	add_child(rush)
	Palette.apply(rush,palette)
	rush.result_view.action.connect(terminal_action.bind(rush))
	rush.panel.shop_requested.connect(open_shop)
	rush.freeze(suspended or unfocused)
	feedback.cue("click")

func rush_profile_changed() -> void:
	base_snapshot=store.last_snapshot.duplicate(true)
	session.restore_profile(base_snapshot)
	update_notice()

func open_shop() -> void:
	if shop.visible or settings.visible or confirmation.visible or suspended or unfocused or cancel_activation or dirty: return
	match screen:
		Screen.MENU:
			$Layout.hide()
		Screen.GAME:
			if not panel_allowed() or boosters.purchase != "": return
			boosters.hide()
		Screen.RUSH:
			if not rush.panel_allowed() or rush.panel.purchase != "": return
			rush.freeze(true)
			rush.hide()
		_: return
	move_child(shop, -1)
	shop.store = store
	shop.catalog_nav_allowed=screen==Screen.MENU
	shop.open()
	if not shop.locked: rush_profile_changed()
	feedback.cue("click")

func close_shop() -> void:
	match screen:
		Screen.MENU:
			$Layout.show()
			menu.get_node("Shop").grab_focus()
		Screen.GAME:
			booster_token = store.Inventory.ticket(base_snapshot.revision)
			boosters.show()
			refresh_boosters()
			boosters.shop_button.grab_focus()
		Screen.RUSH:
			rush.panel_base = store.last_snapshot.duplicate(true)
			rush.panel_token = store.Inventory.ticket(rush.panel_base.revision)
			rush.show()
			rush.freeze(suspended or unfocused)
			rush.refresh_panel()
			rush.panel.shop_button.grab_focus()
	feedback.cue("click")

func open_settings() -> void:
	if boosters.visible or shop.visible: return
	if is_instance_valid(rush) and rush.panel.visible:return
	if settings.visible or confirmation.visible or cancel_activation or (is_instance_valid(game) and game.purchase_pending): return
	if screen == Screen.RUSH:
		rush.freeze(true)
		rush.hide()
	elif screen == Screen.GAME:
		game.invalidate_purchase_input()
		if game.state == game.Attempt.EXITING: game.pause_flights(true)
		game.hide()
		game.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		$Layout.hide()
	move_child(settings,-1)
	settings.refresh(feedback.preferences.values)
	settings.show_options(screen==Screen.MENU)
	settings.layout.get_node("SectionNav").visible=screen==Screen.MENU
	settings.show()
	settings.get_node("Layout/Back").grab_focus()
	feedback.cue("click")

func close_settings() -> void:
	if not settings.visible or cancel_activation: return
	if settings.language_modal.visible:
		settings.close_languages()
		return
	if settings.get_node("Layout/Stock").visible:
		settings.show_options(screen==Screen.MENU)
		settings.get_node("Layout/Inventory").grab_focus()
		return
	settings.hide()
	if screen == Screen.RUSH:
		rush.show()
		rush.freeze(suspended or unfocused)
		rush.get_node("Layout/HeaderSettings").grab_focus()
	elif screen == Screen.GAME:
		game.process_mode = Node.PROCESS_MODE_INHERIT
		game.show()
		if game.state == game.Attempt.EXITING: game.pause_flights(false)
		game.get_node("Layout/HeaderSettings").grab_focus()
	else:
		$Layout.show()
		menu.get_node("Settings").grab_focus()
	feedback.cue("click")

func open_inventory() -> void:
	if screen!=Screen.MENU or not settings.visible or cancel_activation or dirty: return
	if not store.ensure_inventory():
		settings.show_inventory(tr("Не удалось подтвердить сохранение инвентаря."))
		return
	base_snapshot = store.last_snapshot.duplicate(true)
	var stock: Dictionary = base_snapshot.inventory.stock
	var lines := PackedStringArray([tr("Balance · %d") % base_snapshot.coins])
	for item in store.Inventory.ITEMS: lines.append("%s: %d" % [preload("res://ui/rush_text.gd").label(item),stock[item]])
	settings.show_inventory("\n".join(lines))

func change_option(key: String, enabled: bool) -> void:
	if not settings.visible: return
	var message := ""
	if not cancel_activation:
		if feedback.preferences.set_option(key,enabled):
			feedback.apply()
			feedback.cue("click")
		else:
			message = "Could not save settings. Try again."
	settings.refresh(feedback.preferences.values,message)

func gameplay_cue(key: String, source: Control) -> void:
	if source == game and source.is_visible_in_tree():
		if key=="blocked" and game.state==game.Attempt.FAILED:
			album.finish("classic",game.challenge_sequence,false,0,false,-1,0,false)
		if key=="victory" and game.state==game.Attempt.WON and not dirty:
			record_classic_win(game)
		feedback.cue(key,key=="victory" and game.assistance.get("reward",0)>0)

func play() -> void:
	if screen == Screen.MENU:
		open_level(session.next_incomplete())

func open_selector() -> void:
	if screen == Screen.MENU and not shop.visible and not settings.visible and not confirmation.visible and not cancel_activation:
		show_selector()
		feedback.cue("click")

func show_selector() -> void:
	screen = Screen.LEVELS
	$Layout.show()
	menu.hide()
	rush_hub.hide()
	selector.get_node("Title").text="Classic"
	selector.show()
	preload("res://ui/neon/neon.gd").reveal(selector)
	retry_save()
	if cards.is_empty():
		build_cards()
	selector.get_node("Progress").text = tr("%d / 100 completed") % session.completed_count()
	for id in cards:
		var card: Button = cards[id]
		card.disabled = not session.can_play(id)
		card.focus_mode = Control.FOCUS_NONE if card.disabled else Control.FOCUS_ALL
		var status := "Locked"
		if session.is_completed(id): status = "Cleared"
		elif not card.disabled: status = "Open"
		card.get_node("Content/Status").text = ""
		preload("res://ui/neon/catalog.gd").card_state(card,id,status)
		card.theme_type_variation = &"Primary" if status == "Open" else &"Button"
		var ink := card.get_theme_color("muted","Flow")
		var caption := ink
		if status == "Cleared":
			ink = card.get_theme_color("paper","Flow")
			caption = card.get_theme_color("mint","Flow")
		elif status == "Open":
			ink = card.get_theme_color("bg","Flow")
			caption = ink
		if status=="Open": ink=card.get_theme_color("font_color","Primary")
		card.get_node("Content/Number").add_theme_color_override("font_color",ink)
		card.get_node("Content/Status").add_theme_color_override("font_color",caption)
	selector.get_node("CampaignProgress").value=session.completed_count()
	preload("res://ui/neon/catalog.gd").align_row(scroll,cards[mini(100,session.next_incomplete())])

func build_cards() -> void:
	var groups := scroll.get_node("Groups")
	var tier := ""
	var grid: GridContainer
	for entry in catalog.entries():
		if tier != entry.tier:
			tier = entry.tier
			grid=preload("res://ui/neon/catalog.gd").group(groups,tier,{"Tutorial":"mint","Easy":"accent","Normal":"gold","Hard":"coral","Very hard":"ghost","Expert":"patrol"}.get(tier,"paper"))
		var card := Button.new()
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.name = "Level%d" % entry.id
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(150,148)
		grid.add_child(card)
		var content := VBoxContainer.new()
		content.name = "Content"
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(content)
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		content.add_theme_constant_override("separation",0)
		for part in ["Number","Status"]:
			var label := Label.new()
			label.name = part
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.add_theme_font_size_override("font_size",52 if part=="Number" else 32)
			content.add_child(label)
		content.get_node("Number").text = "%02d" % entry.id
		card.pressed.connect(card_pressed.bind(entry.id))
		cards[entry.id] = card

func card_pressed(id: int) -> void:
	if screen == Screen.LEVELS:
		open_level(id)

func open_level(id: int) -> bool:
	if shop.visible or settings.visible or confirmation.visible or screen not in [Screen.MENU,Screen.LEVELS,Screen.CLASSIC_HUB] or cancel_activation or not session.can_play(id):
		return false
	var opened := enter_level(id)
	if opened: feedback.cue("click")
	return opened

func enter_level(id: int) -> bool:
	last_campaign.write_option("mode","classic")
	origin = screen
	screen = Screen.GAME
	$Layout.hide()
	game = Game.instantiate()
	game.gameplay_feedback.connect(gameplay_cue.bind(game))
	game.navigation_feedback.connect(feedback.cue.bind("click"))
	game.catalog = catalog
	game.geometry=int(base_snapshot.get("checkpoint",{}).get("geometry",1)) if base_snapshot.has("checkpoint") else 2
	game.level_id = id
	game.board_started.connect(func():
		collection.cancel_effects()
		var cold:bool = game.generation==1 and base_snapshot.has("checkpoint")
		game.challenge_sequence = album.begin("classic",cold)
		game.challenge_started = -1 if cold else Time.get_ticks_msec())
	game.attempt_changed.connect(update_notice)
	game.stable_changed.connect(save_stable_attempt)
	game.hint_requested.connect(buy_hint.bind(game))
	game.continue_requested.connect(buy_continue.bind(game))
	game.completed.connect(level_completed.bind(game))
	game.restart_requested.connect(request_restart)
	game.back_requested.connect(button_back)
	game.allow_next = allow_next
	add_child(game)
	Palette.apply(game,palette)
	game.result_view.action.connect(terminal_action.bind(game))
	game.result_view.buttons["continue"].button_down.connect(func(): game.continue_ticket=game.generation)
	game.get_node("Layout/HeaderSettings").show()
	game.get_node("Layout/HeaderSettings").pressed.connect(open_settings)
	game.before_reset = clear_attempt
	game.strip.selected.connect(func(item):
		if not game.strip.is_visible_in_tree(): return
		if game.choosing_eraser:
			open_boosters()
			return
		open_boosters()
		if boosters.visible: select_booster(item)
	)
	game.eraser_selected.connect(erase_target)
	game.clock_running=func(): return not suspended and not unfocused and game.is_visible_in_tree() and not boosters.visible and not shop.visible
	var back_button: Button = game.get_node("%Back")
	back_button.tooltip_text = "Return to %s. An unfinished board starts over on re-entry." % ("Levels" if origin == Screen.LEVELS else "the menu")
	back_button.show()
	update_notice()
	return true

func allow_next(id: int) -> bool:
	return screen == Screen.GAME and not cancel_activation and session.can_play(id)

func level_completed(id: int, source: Control) -> void:
	if not is_instance_valid(game) or source != game or source.level_id != id or not source.complete.visible:
		return
	if source.reward_ticket == source.generation: return
	source.reward_ticket = source.generation
	record_classic_win(source,true)
	var perfect: bool = source.blocked_moves == 0 and not source.used_hint
	var paid := base_snapshot.has("checkpoint")
	var recipient := session
	if paid:
		recipient = Session.new()
		recipient.restore_profile(base_snapshot)
	var reward := recipient.first_clear(id,perfect)
	if paid:
		game.purchase_pending = true
		var ok := commit_profile(recipient.completed_count(),recipient.coins,{})
		game.purchase_pending = false
		if not ok:
			rollback_move()
			return
		session.restore_profile(base_snapshot)
	var receipt: Label = source.get_node("Layout/Overlay/Reward")
	receipt.show()
	if reward.is_empty():
		receipt.text = "Already cleared"
		if not dirty: record_classic_win(source)
		if not dirty: feedback.cue("victory")
		return
	receipt.text = tr("+%d coins") % reward.base
	if reward.bonus > 0: receipt.text += tr("   ·   Perfect +%d") % reward.bonus
	if not paid:
		dirty = true
		retry_save()
	if not dirty: feedback.cue("victory",reward.base + reward.bonus > 0)
	if not dirty: record_classic_win(source)

func retry_save() -> void:
	if dirty:
		dirty = not store.save(session.completed_count(),session.coins,base_snapshot)
		if not dirty:
			base_snapshot = store.last_snapshot.duplicate()
			album.reconcile("classic",session.completed_count(),base_snapshot.has("checkpoint"))
	update_notice()

func commit_profile(count: int, coins: int, checkpoint: Dictionary) -> bool:
	if not store.save(count,coins,base_snapshot,checkpoint): return false
	base_snapshot = store.last_snapshot.duplicate(true)
	return true

func save_stable_attempt() -> void:
	if not base_snapshot.has("checkpoint"): return
	var previous: Dictionary = base_snapshot.checkpoint
	var cp: Dictionary = game.checkpoint(previous.origin,previous.kind,previous.operation)
	game.purchase_pending = true
	var ok := commit_profile(session.completed_count(),session.coins,cp)
	game.purchase_pending = false
	if not ok: rollback_move()

func rollback_move() -> void:
	if store.notice==store.UNSAVED: store.notice = "Move not saved. Retry your move."
	game.restore_checkpoint(base_snapshot.checkpoint)
	game.recovery_locked = store.needs_reload
	update_notice()

func clear_attempt() -> bool:
	if not base_snapshot.has("checkpoint"): return true
	game.purchase_pending = true
	var ok := commit_profile(session.completed_count(),session.coins,{})
	game.purchase_pending = false
	if not ok:
		if store.notice==store.UNSAVED: store.notice = "Board still saved. Retry Back or Restart."
		update_notice()
	return ok

func purchase_checkpoint(kind: String) -> Dictionary:
	var operation := Crypto.new().generate_random_bytes(16).hex_encode()
	return game.checkpoint("levels" if origin==Screen.LEVELS else "menu",kind,operation)

func purchase_allowed(ticket: int, source: Variant, price: int) -> bool:
	return (screen == Screen.GAME and is_instance_valid(source) and source == game
		and source.is_inside_tree() and source.is_visible_in_tree() and ticket == game.generation
		and not settings.visible and not game.purchase_pending and not suspended and not unfocused and not cancel_activation
		and not dirty and not store.spending_blocked and session.coins >= price)

func debit(price: int, item: String, checkpoint: Dictionary) -> bool:
	var remaining := session.coins - price
	if not commit_profile(session.completed_count(),remaining,checkpoint):
		if store.needs_reload and base_snapshot.has("checkpoint"): game.recovery_locked = true
		if store.notice == store.UNSAVED:
			store.notice = "%s not purchased. Please retry." % item
		return false
	session.coins = remaining
	return true

func buy_hint(ticket: int, source: Variant) -> void:
	if is_instance_valid(game) and not game.assistance.is_empty(): return
	if not purchase_allowed(ticket,source,Economy.HINT): return
	var id: String = game.hint_candidate()
	if id.is_empty(): return
	game.purchase_pending = true
	var cp := purchase_checkpoint("hint")
	cp.used_hint = true
	cp.hint = id
	if debit(Economy.HINT,"Hint",cp):
		feedback.cue("click")
		game.used_hint = true
		game.board.hinted = id
		game.board.queue_redraw()
	game.purchase_pending = false
	update_notice()

func open_boosters() -> void:
	if game.choosing_eraser:
		game.choosing_eraser=false
		booster_token={}
		update_notice()
		return
	if not purchase_allowed(game.generation,game,0) or game.state!=game.Attempt.ACTIVE or game.level_id<2 or game.recovery_locked: return
	if not store.ensure_inventory():
		update_notice()
		return
	base_snapshot=store.last_snapshot.duplicate(true)
	booster_token=store.Inventory.ticket(base_snapshot.revision)
	booster_generation=game.generation
	game.invalidate_purchase_input()
	game.process_mode=Node.PROCESS_MODE_DISABLED
	move_child(boosters,-1)
	boosters.purchase=""
	boosters.show()
	refresh_boosters()

func refresh_boosters(notice := "") -> void:
	var free: bool=game.free_target()!=""
	boosters.refresh(base_snapshot.inventory.stock,session.coins,free,game.board.hinted=="" and free,notice)

func close_boosters() -> void:
	boosters.hide()
	boosters.purchase=""
	game.show()
	game.process_mode=Node.PROCESS_MODE_INHERIT
	game.board.tap.clear()
	game.strip.slots[0].grab_focus()
	update_notice()

func booster_back() -> void:
	if not boosters.visible or cancel_activation: return
	if boosters.purchase!="":
		boosters.purchase=""
		refresh_boosters()
	else: close_boosters()

func panel_allowed() -> bool:
	return boosters.visible and screen==Screen.GAME and booster_generation==game.generation and game.state==game.Attempt.ACTIVE and not suspended and not unfocused and not cancel_activation and not dirty and not game.purchase_pending and not game.recovery_locked and not store.spending_blocked

func select_booster(item: String) -> void:
	if not panel_allowed() or boosters.purchase!="" or not boosters.NAMES.has(item): return
	if item in ["hint","portal"] and game.free_target()=="": return
	if item=="hint" and game.board.hinted!="": return
	if base_snapshot.inventory.stock[item]==0:
		boosters.purchase=item
		refresh_boosters()
		return
	close_boosters()
	if item=="eraser":
		game.choosing_eraser=true
		update_notice()
	else:
		use_booster(item,game.free_target())

func confirm_booster_purchase() -> void:
	if not panel_allowed() or boosters.purchase=="": return
	var item: String=boosters.purchase
	if base_snapshot.inventory.stock[item]!=0: return
	if not store.inventory_operation("buy",item,booster_token):
		refresh_boosters("Покупка не подтверждена.")
		return
	base_snapshot=store.last_snapshot.duplicate(true)
	session.restore_profile(base_snapshot)
	booster_token={}
	close_boosters()
	feedback.cue("click")

func erase_target(id: String) -> void:
	if game.choosing_eraser: use_booster("eraser",id)

func use_booster(item: String, target: String) -> void:
	if target=="" or booster_token.is_empty() or game.state!=game.Attempt.ACTIVE or not purchase_allowed(booster_generation,game,0): return
	var before: Dictionary=game.checkpoint("levels" if origin==Screen.LEVELS else "menu","booster",booster_token.nonce)
	game.purchase_pending=true
	if item in ["portal","eraser"] and game.model.ids().size()==1 and target in game.model.ids():
		record_classic_win(game,true,base_snapshot.revision+1)
	var ok := store.consume_classic(item,target,booster_token,before,base_snapshot)
	game.purchase_pending=false
	game.choosing_eraser=false
	booster_token={}
	if ok:
		base_snapshot=store.last_snapshot.duplicate(true)
		session.restore_profile(base_snapshot)
		album.used("classic",game.challenge_sequence)
		game.show_assisted_action(base_snapshot.checkpoint)
		feedback.cue(item)
	elif store.needs_reload: game.recovery_locked=true
	elif store.notice==store.UNSAVED: store.notice="Действие не сохранено. Попробуйте ещё раз."
	update_notice()

func buy_continue(ticket: int, source: Variant) -> void:
	if not purchase_allowed(ticket,source,Economy.CONTINUE_COST) or game.state != game.Attempt.FAILED:
		return
	game.purchase_pending = true
	game.invalidate_purchase_input()
	var cp := purchase_checkpoint("continue")
	cp.state = "active"
	cp.lives = Economy.CONTINUE_LIVES
	cp.hint = ""
	if debit(Economy.CONTINUE_COST,"Continue",cp):
		game.resume_board()
		feedback.cue("click")
	game.purchase_pending = false
	update_notice()

func update_notice() -> void:
	for panel in [menu, selector]:
		panel.get_node("Wallet").set_balance(session.coins)
		panel.get_node("Wallet").show()
		panel.get_node("SaveNotice").text = store.notice
		panel.get_node("SaveNotice").visible = not store.notice.is_empty()
	scroll.offset_top=262 if store.notice.is_empty() else 416
	scroll.anchor_bottom=1
	scroll.offset_bottom=-preload("res://ui/neon/neon.gd").NAV_HEIGHT-20
	if is_instance_valid(game):
		var label: Label = game.get_node("Layout/SaveNotice")
		label.text = store.notice
		var failed: bool = game.state == game.Attempt.FAILED
		var price := Economy.CONTINUE_COST if failed else Economy.HINT
		var legacy: bool=base_snapshot.has("checkpoint") and not base_snapshot.checkpoint.has("assist")
		if (failed or legacy) and store.notice.is_empty() and game.level_id > 1 and not game.complete.visible and session.coins < price:
			label.text = tr("Need %d more coins") % (price-session.coins)
		label.visible = not label.text.is_empty()
		game.get_node("Layout/Tutorial").visible = game.level_id == 1 and not game.complete.visible and store.notice.is_empty()
		var wallet: Label = game.get_node("Layout/Wallet")
		wallet.set_balance(session.coins)
		wallet.show()
		var hint: Button = game.get_node("%Hint")
		hint.text = tr("Hint · %d") % Economy.HINT
		hint.visible = not failed and legacy
		if game.choosing_eraser:
			game.get_node("Layout/Tutorial").hide()
			label.text=tr("Choose an arrow to erase")
			label.show()
		game.get_node("Layout/Level").show()
		game.get_node("Layout/Tier").show()
		var blocked: bool = game.purchase_pending or suspended or unfocused or dirty or store.spending_blocked
		var resume: Button = game.get_node("%Continue")
		resume.disabled = not failed or blocked or session.coins < Economy.CONTINUE_COST
		if failed:
			var info: Label = game.get_node("Layout/Failed/Panel/Description")
			info.text = "Restart for free to try again." if resume.disabled else tr("Resume this board with %d life.") % Economy.CONTINUE_LIVES
		hint.disabled = blocked or session.coins < Economy.HINT or game.hint_candidate().is_empty()
		var strip_blocked:bool=blocked or game.recovery_locked or game.level_id==1 or game.state not in [game.Attempt.ACTIVE,game.Attempt.EXITING]
		game.strip.visible = game.state in [game.Attempt.ACTIVE,game.Attempt.EXITING]
		game.strip.offset_bottom=-154 if hint.visible else -10
		game.strip.offset_top=game.strip.offset_bottom-212
		game.board.offset_bottom=game.strip.offset_top-32
		game.strip.set_interactive(not strip_blocked and (not label.visible or legacy or game.choosing_eraser))
		if game.strip.visible: game.strip.refresh(base_snapshot.get("inventory",{}).get("stock",{}),base_snapshot.get("revision",0))
		if failed or game.state==game.Attempt.WON:
			var receipt:Label=game.get_node("Layout/Overlay/Reward")
			var coins:=receipt.text if receipt.visible and "+" in receipt.text else "0 Coins"
			game.result_view.notice.text=label.text
			game.result_view.present(not failed,game.level_id,coins if not failed else "",game.level_id<100,true,not resume.disabled,game.get_node("Layout/Count").text)
		else: game.result_view.hide()

func terminal_action(id:String,source:Control) -> void:
	if suspended or unfocused or cancel_activation or confirmation.visible or not source.is_visible_in_tree(): return
	if source!=game and source!=rush: return
	if not source.result_view.is_visible_in_tree(): return
	if id=="home":
		if source==game and base_snapshot.has("checkpoint"):
			game.board.reset_view()
			terminal_home_pending=true
			request_back()
		else:
			back()
			if not is_instance_valid(game) and not is_instance_valid(rush): show_menu()
	elif source==game:
		match id:
			"next": game.next_level()
			"retry": request_restart()
			"continue":
				var resume:Button=game.get_node("%Continue")
				if not resume.disabled: game.request_continue()
	else:
		if id=="retry": request_restart()
		elif id=="next": rush.navigate("next")

func button_back() -> void:
	if not cancel_activation:
		request_back()

func request_restart() -> void:
	if cancel_activation or suspended or unfocused or confirmation.visible or shop.visible or settings.visible: return
	if screen==Screen.GAME:
		if game.purchase_pending or boosters.visible: return
	elif screen==Screen.RUSH:
		if not rush.allowed(): return
	else: return
	restarting=true
	confirmation.get_node("Choices/Question").text="Restart this level?"
	var detail:=confirmation.get_node("Choices/Detail") as Label
	detail.show()
	detail.text="Progress in this attempt and active effects will be lost. Spent coins and boosters will not be refunded."
	confirmation.get_node("Choices/Stay").text="Cancel"
	confirmation.get_node("Choices/Leave").text="Start over"
	pause_for_prompt()

func pause_for_prompt() -> void:
	collection.cancel_effects()
	confirmation.color=Color("071329a6") if restarting else get_theme_color("bg","Flow")
	confirmation.get_node("Choices").queue_redraw()
	if screen==Screen.MENU: $Layout.hide()
	elif screen==Screen.RUSH:
		rush.freeze(true,restarting)
		if restarting: rush.process_mode=Node.PROCESS_MODE_DISABLED
		else: rush.hide()
	else:
		if not restarting: game.invalidate_purchase_input()
		game.pause_flights(true)
		game.board.clear_contacts()
		if not restarting: game.hide()
		game.process_mode=Node.PROCESS_MODE_DISABLED
	confirmation.show()
	move_child(confirmation,-1)
	confirmation.get_node("Choices/Stay").grab_focus()

func request_back() -> void:
	if confirmation.visible:
		cancel_back()
		return
	if collection.visible:
		close_collection()
		return
	if shop.visible:
		shop.back()
		return
	if is_instance_valid(rush) and not rush.selection.is_empty():
		rush.cancel_ghost()
		return
	if is_instance_valid(rush) and rush.panel.visible:
		rush.panel_back()
		return
	if boosters.visible:
		booster_back()
		return
	if is_instance_valid(game) and game.choosing_eraser:
		game.choosing_eraser=false
		booster_token={}
		update_notice()
		return
	if settings.visible:
		back()
		return
	if screen == Screen.GAME and is_instance_valid(game) and game.board.reset_view(): return
	if is_instance_valid(rush) and rush.is_visible_in_tree() and rush.board.reset_view(): return
	if is_instance_valid(game) and game.purchase_pending: return
	if screen == Screen.MENU or (screen == Screen.GAME and base_snapshot.has("checkpoint")) or (screen==Screen.RUSH and rush.paid and not rush.recovery_failed):
		var exiting := screen == Screen.MENU
		confirmation.get_node("Choices/Question").text = "Exit Arrow Flow?" if exiting else "Leave this attempt?"
		var detail: Label = confirmation.get_node("Choices/Detail")
		detail.visible = not exiting
		detail.text = "Leaving clears this paid attempt. Spent Coins are not refunded."
		confirmation.get_node("Choices/Leave").text = "Exit" if exiting else "Leave"
		confirmation.get_node("Choices/Stay").text="Stay"
		pause_for_prompt()
		return
	back_from_screen()

func cancel_back() -> void:
	terminal_home_pending=false
	if not confirmation.visible or cancel_activation: return
	restore_after_confirmation()
	feedback.cue("click")

func restore_after_confirmation() -> void:
	restarting=false
	confirmation.hide()
	if screen==Screen.RUSH:
		rush.process_mode=Node.PROCESS_MODE_INHERIT
		rush.show()
		rush.freeze(suspended or unfocused)
		return
	if screen == Screen.GAME:
		game.process_mode = Node.PROCESS_MODE_INHERIT
		game.show()
		if game.state == game.Attempt.EXITING: game.pause_flights(false)
		game.get_node("%Back").grab_focus()
	else:
		$Layout.show()

func confirm_back() -> void:
	if not confirmation.visible or cancel_activation or suspended or unfocused: return
	if restarting:
		restore_after_confirmation()
		if screen==Screen.RUSH: rush.navigate("restart")
		else: game.restart_from_button()
		return
	if screen == Screen.MENU:
		retry_save()
		if dirty:
			confirmation.get_node("Choices/Detail").show()
			confirmation.get_node("Choices/Detail").text = "Progress could not be saved. Stay and retry."
			return
		confirmation.hide()
		get_tree().quit()
	else:
		restore_after_confirmation()
		if terminal_home_pending:
			terminal_home_pending=false
			back()
			if not is_instance_valid(game): show_menu()
		else: back_from_screen()

func back_from_screen() -> void:
	var terminal := false
	if screen == Screen.GAME: terminal = game.state in [game.Attempt.WON,game.Attempt.FAILED]
	if screen == Screen.RUSH: terminal = rush.attempt.state in [rush.attempt.State.WON,rush.attempt.State.LOST]
	back(terminal)

func back(to_levels := false) -> void:
	if collection.visible:
		close_collection()
		return
	if shop.visible:
		shop.back()
		return
	if settings.visible:
		cancel_activation = false
		close_settings()
		return
	if screen == Screen.RUSH:
		leave_rush_board(to_levels or rush_origin == Screen.RUSH_LEVELS)
		return
	if screen == Screen.RUSH_LEVELS:
		show_rush_hub(false)
		feedback.cue("click")
		return
	if screen == Screen.RUSH_HUB:
		show_menu()
		menu.get_node("Rush").grab_focus()
		feedback.cue("click")
		return
	if is_instance_valid(game) and game.purchase_pending: return
	if screen == Screen.GAME:
		if not clear_attempt(): return
		feedback.cue("click")
		game.leave()
		game.hide()
		remove_child(game)
		game.queue_free()
		game = null
		if to_levels or origin == Screen.LEVELS:
			show_selector()
		else:
			show_classic_hub()
	elif screen == Screen.LEVELS:
		show_classic_hub()
		feedback.cue("click")
	elif screen==Screen.CLASSIC_HUB:
		show_menu()
		menu.get_node("Classic").grab_focus()
		feedback.cue("click")

func leave_rush_board(levels: bool) -> void:
	if screen != Screen.RUSH: return
	var returning_to_classic: bool=rush.paid and base_snapshot.has("checkpoint")
	if not rush.recovery_failed and not rush.discard_paid(): return
	rush.leave()
	remove_child(rush)
	rush.queue_free()
	rush = null
	if returning_to_classic and not store.needs_reload:
		var cp: Dictionary=base_snapshot.checkpoint
		screen=Screen.LEVELS if cp.origin=="levels" else Screen.MENU
		enter_level(cp.level)
		game.restore_checkpoint(cp)
		return
	show_rush_hub(levels)
	feedback.cue("click")

func system_back() -> void:
	var frame := Engine.get_process_frames()
	if frame == last_system_back_frame or suspended or unfocused: return
	last_system_back_frame = frame
	cancel_activation = false
	request_back()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready() and store.notice!=store.FUTURE:
		album.visit(session.completed_count(),rush_progress.count,Time.get_datetime_dict_from_system())
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_node_ready() and display.values.appearance == "system":
		update_appearance()
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED]:
		suspended = what == NOTIFICATION_APPLICATION_PAUSED
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN]:
		unfocused = what == NOTIFICATION_APPLICATION_FOCUS_OUT
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_instance_valid(game):
		game.invalidate_purchase_input()
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED] and is_node_ready():
		if shop.visible and not shop.item.is_empty() and (suspended or unfocused): shop.cancel_quote()
		if is_instance_valid(rush): rush.freeze(suspended or unfocused or settings.visible or shop.visible or confirmation.visible)
		if is_instance_valid(game) and game.state==game.Attempt.EXITING:
			if suspended or unfocused or settings.visible or confirmation.visible: game.pause_flights(true)
			else: game.pause_flights(false)
		feedback.set_foreground(not suspended and not unfocused)
		update_notice()
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_WM_CLOSE_REQUEST] and is_node_ready() and dirty:
		retry_save()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		system_back()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		fingers.clear()
		cancel_activation = true

func _input(event: InputEvent) -> void:
	if palette != null:
		var art:=preload("res://ui/neon/neon.gd")
		var key_input:=event is InputEventKey or event is InputEventJoypadButton
		if (key_input or event is InputEventScreenTouch or event is InputEventMouseButton) and art.keyboard_focus!=key_input:
			art.set_keyboard_focus(palette,key_input)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if OS.get_name() != "Android": system_back()
		elif fingers.is_empty():
			last_system_back_frame = -1
			cancel_activation = false
	elif event is InputEventScreenTouch and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			last_system_back_frame = -1
			cancel_activation = not fingers.is_empty()
			fingers[event.index] = event.position
		else:
			fingers.erase(event.index)
			cancel_activation = cancel_activation or event.canceled
	elif event is InputEventScreenDrag and fingers.has(event.index):
		if event.position.distance_to(fingers[event.index]) > 24:
			cancel_activation = true
	elif event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		last_system_back_frame = -1
		cancel_activation = not fingers.is_empty()
