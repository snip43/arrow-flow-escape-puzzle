extends Control

signal levels_requested
const Progress := preload("res://game/rush_progress.gd")
var progress: Progress
var initial_board := 0
var publication_ticket := -1
var saved := false
signal board_started
signal outcome(won:bool)
signal winning
var challenge_sequence := 0
var advice := ""
var logical_block := false
signal back_requested
signal settings_requested
signal cue(key: String)
var attempt := preload("res://game/rush_attempt.gd").new()
@onready var board = $Layout/Board
var skip_resume_frame := false
var navigation_allowed: Callable
const PaidState := preload("res://game/rush_paid_state.gd")
const ItemPanel := preload("res://ui/rush_boosters.gd")
const Text := preload("res://ui/rush_text.gd")
var selection := ""
var choosing_ghost: bool:
	get: return selection=="ghost"
var ghost_token := {}
var ghost_base := {}
const Store := preload("res://game/save_store.gd")
signal profile_changed
var store: Store
var panel := ItemPanel.new()
var panel_token := {}
var panel_base := {}
var panel_epoch := -1
var external_pause := false
var paid := false
var recovery_failed := false
var restore_paid := false
var result_view:=preload("res://ui/neon/result.gd").new()
var strip := preload("res://ui/booster_strip.gd").new()
var coins := preload("res://ui/coin_balance.gd").new()

func _ready() -> void:
	add_child(result_view)
	strip.expanded = true
	$Layout.add_child(strip)
	strip.selected.connect(quick_item)
	coins.name = "RushWallet"
	coins.theme_type_variation = &"Caption"
	coins.add_theme_font_size_override("font_size",36)
	$Layout.add_child(coins)
	panel.heading="Бустеры Rush"
	panel.item_names={"freeze":"❄ Заморозка","slow":"🐌 Замедление","shield":"🛡 Щит"}
	panel.descriptions={"freeze":"Остановить патрули на 5 секунд","slow":"Замедлить патрули вдвое на 15 секунд","shield":"Защитить один выход при столкновении"}
	add_child(panel)
	panel.hide()
	panel.selected.connect(select_item)
	panel.buy_confirmed.connect(buy_item)
	panel.dismissed.connect(panel_back)
	panel.page_changed.connect(refresh_panel)
	$Layout/Boosters.pressed.connect(func():
		if selection.is_empty(): open_panel()
		elif allowed(): cancel_ghost()
	)
	board.attempt = attempt
	board.model = attempt.model
	board.tapped.connect(on_tap)
	board.gesture_cancelled.connect(cancel_ghost)
	attempt.feedback.connect(on_feedback)
	$Layout/Footer/Back.pressed.connect(navigate.bind("back"))
	$Layout/Footer/Restart.pressed.connect(navigate.bind("restart"))
	$Layout/Footer/Settings.pressed.connect(navigate.bind("settings"))
	$Layout/HeaderSettings.pressed.connect(navigate.bind("settings"))
	$Layout/Next.pressed.connect(navigate.bind("next"))
	resized.connect(layout_board)
	layout_board()
	preload("res://ui/neon/game_frame.gd").install($Layout,board,true)
	for label in [$Layout/Instruction, $Layout/ActiveEffects]:
		label.minimum_size_changed.connect(fit_header, CONNECT_DEFERRED)
		label.visibility_changed.connect(fit_header, CONNECT_DEFERRED)
	$Layout.resized.connect(fit_header, CONNECT_DEFERRED)
	fit_header()
	start(initial_board)
	if restore_paid and store!=null:
		paid=true
		var recovered:=store.resume_rush()
		if recovered.is_empty() or not PaidState.restore(attempt,recovered):
			lock_recovery()
		elif attempt.state==attempt.State.WON:
			publish_win(attempt.generation)
		refresh()

func fit_header() -> void:
	var top := 378.0
	for label: Label in [$Layout/Instruction, $Layout/ActiveEffects]:
		if label.visible:
			top = maxf(top, label.offset_top + label.get_combined_minimum_size().y + 18)
	board.offset_top = top

func _exit_tree() -> void:
	if store!=null: store.rush_clock.release()

func layout_board() -> void:
	preload("res://ui/safe_layout.gd").apply(self,$Layout,1200)

func start(index: int) -> void:
	if progress == null or not progress.unlocked(index): return
	if paid and not discard_paid():return
	saved = false
	cancel_ghost()
	advice = ""
	board.reset_view()
	attempt.reset(index)
	board_started.emit()
	refresh()

func allowed() -> bool:
	return not recovery_failed and not attempt.paused and (not navigation_allowed.is_valid() or navigation_allowed.call())

func navigate(action: String) -> void:
	if not allowed(): return
	if not selection.is_empty():
		cancel_ghost()
		if action=="back": return
	match action:
		"back": back_requested.emit()
		"settings": settings_requested.emit()
		"restart":
			cue.emit("click")
			start(attempt.index)
		"next":
			if attempt.state != attempt.State.WON: return
			cue.emit("click")
			if not saved:
				publish_win(attempt.generation,true)
			elif attempt.index + 1 < progress.IDS.size():
				start(attempt.index + 1)
			else:
				levels_requested.emit()

func on_tap(id: String) -> void:
	if not allowed(): return
	if not selection.is_empty():
		if choosing_ghost: launch_selected_ghost(id)
		else: erase_selected(id)
		return
	if paid:
		if attempt.state!=attempt.State.ACTIVE or not id in attempt.model.ids():return
		if not store.rush_turn(PaidState.snapshot(attempt),id,store.last_snapshot):
			write_refused()
			return
		profile_changed.emit()
	logical_block = attempt.state == attempt.State.ACTIVE and not attempt.model.can_exit(id)
	attempt.launch(id,attempt.generation)
	logical_block = false
	refresh()

func on_feedback(key: String) -> void:
	if key=="shield":
		advice="Щит сработал. Выход защищён до конца."
		cue.emit("click")
		refresh()
		return
	if key == "blocked":
		advice = "Path blocked. Clear the arrow in front." if logical_block else "Patrol hit. Wait for the red arrow to pass."
	elif key == "exit":
		advice = ""
	elif key == "victory":
		publish_win(attempt.generation)
	if attempt.state == attempt.State.LOST: outcome.emit(false)
	cue.emit(key)
	refresh()

func publish_win(ticket: int, retry := false) -> void:
	if attempt.state != attempt.State.WON or ticket != attempt.generation or saved: return
	if ticket == publication_ticket and not retry: return
	publication_ticket = ticket
	winning.emit()
	saved = progress.complete(attempt.index)
	if saved: outcome.emit(true)
	refresh()

func freeze(value: bool) -> void:
	if value: cancel_ghost()
	external_pause=value
	value=value or panel.visible or recovery_failed
	if value == attempt.paused: return
	attempt.paused = value
	board.clear_contacts()
	skip_resume_frame = not value

func leave() -> void:
	attempt.close()
	board.tap.clear()
	set_process(false)

func _process(delta: float) -> void:
	if skip_resume_frame:
		skip_resume_frame = false
		return
	if attempt.paused: return
	if attempt.state not in [attempt.State.ACTIVE,attempt.State.MOVING] and attempt.flash.is_empty(): return
	attempt.advance(delta)
	if paid and attempt.state==attempt.State.ACTIVE and not store.rush_clock.advance(attempt.tick):
		var recovered:=store.resume_rush()
		if not recovered.is_empty(): PaidState.restore(attempt,recovered)
		lock_recovery()
		return
	if paid:show_effects()
	board.queue_redraw()

func refresh() -> void:
	var cleared: int = attempt.total - attempt.model.ids().size()
	$Layout/Heading.text = "Rush"
	$Layout/Info.text = tr("Board %d / %d    ·    %d / %d cleared") % [attempt.index+1,progress.IDS.size(),cleared,attempt.total]
	$Layout/Lives.set_lives(attempt.lives)
	var message := "Wait for the red arrow to pass."
	if attempt.index == 0:
		message = "Tap the straight up arrow when the top lane is clear." if "A" in attempt.model.ids() else "Follow each tip. Check its path and time the tail."
	if not advice.is_empty(): message = advice
	if attempt.state == attempt.State.WON:
		if not saved: message = "Progress could not be saved. Retry to unlock."
		elif attempt.index + 1 == progress.IDS.size(): message = "Rush complete · All boards cleared"
		else: message = tr("Board cleared · Board %d unlocked") % [attempt.index+2]
	if attempt.state == attempt.State.LOST: message = tr("Out of lives. ") + tr(advice)
	$Layout/Instruction.text = message
	$Layout/Next.visible = attempt.state == attempt.State.WON
	$Layout/Next.text = "Retry save" if not saved else ("Levels" if attempt.index+1 == progress.IDS.size() else "Next board")
	$Layout/Footer/Restart.tooltip_text = tr("Replay") if saved else tr("Restart")
	board.locked = attempt.state != attempt.State.ACTIVE
	$Layout/Boosters.visible=store!=null and attempt.state in [attempt.State.ACTIVE,attempt.State.MOVING] and not recovery_failed
	$Layout/Boosters.disabled=attempt.state!=attempt.State.ACTIVE
	strip.visible = store!=null and attempt.state in [attempt.State.ACTIVE,attempt.State.MOVING]
	strip.set_interactive($Layout/Boosters.visible and not $Layout/Boosters.disabled and selection.is_empty() and not attempt.paused)
	coins.visible = store != null
	if store != null:
		strip.refresh(store.last_snapshot.get("inventory",{}).get("stock",{}),store.last_snapshot.get("revision",0))
		coins.set_balance(store.last_snapshot.get("coins",0))
		coins.add_theme_font_size_override("font_size",28 if coins.text.length()>12 else 36)
	$Layout/Boosters.text = Text.label("shop_cancel") if not selection.is_empty() else tr("Бустеры")
	show_effects()
	if attempt.state in [attempt.State.WON,attempt.State.LOST]:
		var won:bool=attempt.state==attempt.State.WON
		result_view.notice.text=tr("Retry save") if won and not saved else ""
		result_view.present(won,attempt.index+1,"0 Coins" if won else "",true,false,false,tr("%d / %d cleared") % [cleared,attempt.total])
		if won and not saved: result_view.buttons.next.text=tr("Retry save")
		elif won and attempt.index+1==progress.IDS.size(): result_view.buttons.next.text=tr("Levels")
	else: result_view.hide()
	board.queue_redraw()

func show_effects() -> void:
	var marks:=PackedStringArray()
	if attempt.hint_ticks>0:
		if attempt.tick<attempt.hint_window:
			marks.append(Text.label("hint_wait") % (float(attempt.hint_window-attempt.tick)/attempt.HZ))
		elif attempt.tick<=attempt.hint_window+attempt.Shared.WINDOW_TICKS: marks.append(Text.label("safe_now"))
		else: marks.append(Text.label("hint_late"))
	if attempt.patrol!=null and attempt.patrol.reversed: marks.append("↶  "+Text.label("reversed"))
	if attempt.ghost_flight: marks.append(Text.label("ghost"))
	if attempt.pulse_ticks>0:
		var name:=Text.label("returning") if attempt.pulse_ticks<=attempt.HZ else Text.label("pulse")
		marks.append(tr("%s · %d s") % [name,ceili(float(attempt.pulse_ticks)/attempt.HZ)])
	if attempt.freeze_ticks>0: marks.append(tr("❄  %d s")%ceili(float(attempt.freeze_ticks)/attempt.HZ))
	if attempt.slow_ticks>0: marks.append(tr("½×  %d s")%ceili(float(attempt.slow_ticks)/attempt.HZ))
	if attempt.shield or attempt.shield_flight: marks.append("🛡  "+tr("Exit protected" if attempt.shield_flight else "Shield ready"))
	$Layout/ActiveEffects.text="   ·   ".join(marks)
	$Layout/ActiveEffects.visible=not marks.is_empty() and attempt.state in [attempt.State.ACTIVE,attempt.State.MOVING]
	$Layout/Instruction.visible = not $Layout/ActiveEffects.visible or not selection.is_empty()
	if not selection.is_empty(): $Layout/ActiveEffects.hide()

func quick_item(item:String) -> void:
	if not strip.is_visible_in_tree() or not allowed() or not selection.is_empty(): return
	open_panel()
	if not panel.visible: return
	for group in strip.PAGES.size():
		if item in strip.PAGES[group]: panel.page=[2,0,1][group]
	refresh_panel()
	select_item(item)

func open_panel() -> void:
	if store==null or not allowed() or attempt.state!=attempt.State.ACTIVE:return
	if not selection.is_empty():
		advice=Text.label("finish_selection")
		refresh()
		return
	if not store.ensure_inventory():
		write_refused()
		return
	profile_changed.emit()
	panel_epoch=attempt.generation
	panel_base=store.last_snapshot.duplicate(true)
	panel_token=store.Inventory.ticket(panel_base.revision)
	panel.purchase=""
	panel.page=0
	panel.show()
	$Layout.hide()
	freeze(external_pause)
	refresh_panel()

func refresh_panel(notice:="") -> void:
	var unavailable:={}
	for id in panel.item_names:
		unavailable[id]=not attempt.effects_compatible(id)
	if notice=="" and panel.page==1:
		if attempt.shield: notice=Text.label("shield_conflict")
		elif attempt.patrol.reversed or attempt.pulse_ticks+attempt.freeze_ticks+attempt.slow_ticks>0: notice=Text.label("timing_conflict")
	if panel.page==2:
		for id in ["hint","portal"]:
			unavailable[id]=attempt.Shared.plan(attempt,id).is_empty()
		if notice=="" and panel.purchase=="":
			var reasons:=PackedStringArray()
			if attempt.shield: reasons.append(Text.label("portal_shield"))
			elif unavailable.portal: reasons.append(Text.label("no_window"))
			if unavailable.hint and attempt.hint_ticks==0: reasons.append(Text.label("hint_no_window"))
			notice=" ".join(reasons)
	panel.refresh(panel_base.inventory.stock,panel_base.coins,true,true,notice,unavailable)

func panel_allowed() -> bool:
	return panel.visible and not external_pause and not recovery_failed and panel_epoch==attempt.generation and attempt.state==attempt.State.ACTIVE and (not navigation_allowed.is_valid() or navigation_allowed.call())

func close_panel() -> void:
	panel.hide()
	panel.purchase=""
	panel_token={}
	$Layout.show()
	freeze(external_pause)
	$Layout/Boosters.grab_focus()
	refresh()

func panel_back() -> void:
	if not panel_allowed():return
	if panel.purchase!="":
		panel.purchase=""
		refresh_panel()
	else:close_panel()

func select_item(item:String) -> void:
	if not panel_allowed() or panel.purchase!="" or not panel.buttons.has(item) or not panel.buttons[item].visible or panel.buttons[item].disabled:return
	var target:=""
	if item in ["hint","portal"]:
		var plan:=attempt.Shared.plan(attempt,item)
		if plan.is_empty():
			refresh_panel(Text.label("no_window"))
			return
		target=plan.id
	if panel_base.inventory.stock[item]==0:
		panel.purchase=item
		refresh_panel()
		return
	if item in ["ghost","eraser"]:
		ghost_token=panel_token.duplicate(true)
		ghost_base=panel_base.duplicate(true)
		close_panel()
		selection=item
		advice=Text.label(item+"_help")
		refresh()
		return
	var before:=PaidState.snapshot(attempt)
	if not store.consume_rush(item,panel_token,before,panel_base,progress.count,target):
		if store.needs_reload:
			close_panel()
			lock_recovery()
		else:refresh_panel("Применение не подтверждено.")
		return
	var fraction:=attempt.remainder
	paid=true
	profile_changed.emit()
	if item=="portal":
		close_panel()
		attempt.shared=true
		attempt.extended=true
		attempt.launch(target,attempt.generation)
		cue.emit(item)
		refresh()
		return
	if not PaidState.restore(attempt,store.rush_board()):
		close_panel()
		lock_recovery()
		return
	attempt.remainder=fraction
	close_panel()
	cue.emit(item)

func cancel_ghost() -> void:
	if selection.is_empty(): return
	selection=""
	ghost_token={}
	ghost_base={}
	advice=Text.label("cancelled")
	refresh()

func erase_selected(id:String) -> void:
	if not id in attempt.model.ids(): return
	var fraction:=attempt.remainder
	var ok:=store.consume_rush("eraser",ghost_token,PaidState.snapshot(attempt),ghost_base,progress.count,id)
	cancel_ghost()
	if not ok:
		write_refused()
		return
	paid=true
	profile_changed.emit()
	if not PaidState.restore(attempt,store.rush_board()):
		lock_recovery()
		return
	attempt.remainder=fraction
	advice=""
	cue.emit("eraser")
	if attempt.state==attempt.State.WON: publish_win(attempt.generation)
	refresh()

func launch_selected_ghost(id:String) -> void:
	if not attempt.model.can_exit(id):
		advice=Text.label("blocked")
		refresh()
		return
	var ok:=store.consume_rush("ghost",ghost_token,PaidState.snapshot(attempt),ghost_base,progress.count,id)
	cancel_ghost()
	if not ok:
		write_refused()
		return
	paid=true
	profile_changed.emit()
	if not attempt.launch_ghost(id):
		lock_recovery()
		return
	advice=Text.label("ghost")
	cue.emit("ghost")
	refresh()

func buy_item() -> void:
	if not panel_allowed() or panel.purchase=="" or panel_base.inventory.stock[panel.purchase]!=0:return
	if panel.purchase in ["hint","portal"] and attempt.Shared.plan(attempt,panel.purchase).is_empty():
		refresh_panel(Text.label("no_window"))
		return
	if not store.inventory_operation("buy",panel.purchase,panel_token):
		refresh_panel("Покупка не подтверждена.")
		return
	profile_changed.emit()
	close_panel()
	cue.emit("click")

func discard_paid() -> bool:
	if not paid:return true
	var committed:=store.rush_board()
	if committed.is_empty():return false
	if committed.state==attempt.State.WON and not progress.complete(PaidState.Boards.IDS.find(committed.board)):
		advice="Не удалось записать победу. Повторите выход."
		refresh()
		return false
	if not store.clear_rush(store.last_snapshot):
		write_refused()
		return false
	paid=false
	profile_changed.emit()
	return true

func write_refused() -> void:
	if store.needs_reload:lock_recovery()
	else:
		advice="Действие не сохранено. Попробуйте ещё раз."
		refresh()

func lock_recovery() -> void:
	recovery_failed=true
	advice="Оплаченное состояние недоступно. Откройте игру заново."
	freeze(external_pause)
	refresh()
