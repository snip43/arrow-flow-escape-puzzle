extends Control

signal gameplay_feedback(cue: String)
signal navigation_feedback
signal completed(id: int)
signal back_requested
signal stable_changed
signal attempt_changed
signal hint_requested(ticket: int)
signal continue_requested(ticket: int)
signal eraser_selected(id: String)
enum Attempt { ACTIVE, EXITING, FAILED, WON, LEFT }
const Economy := preload("res://game/economy.gd")
var state := Attempt.ACTIVE
var lives := 0
var continue_ticket := -1
var navigation_presses := {}
var purchase_pending := false
var recovery_locked := false
var before_reset: Callable
var removed_ids := []
var blocked_moves := 0
var used_hint := false
var hint_ticket := -1
var reward_ticket := -1
const HINT_SECONDS := 5.0
var assistance := {}
var hint_seconds := 0.0
var choosing_eraser := false
var assisted_animation := false
var clock_running: Callable

const Model := preload("res://game/board_model.gd")
const Level := preload("res://levels/level_1.gd")
@onready var board = %Board
@onready var complete: Label = %Complete
var model := Model.new()
const SPEED := 25.0 # cells per second
const Catalog := preload("res://levels/level_catalog.gd")
var catalog := Catalog.new(2)
var geometry := 2
var level_id := 1
var total := 0
var allow_next: Callable
var generation := 0
var animation: Tween
signal board_started
var challenge_sequence := 0
var challenge_started := -1
var result_view:=preload("res://ui/neon/result.gd").new()
var strip := preload("res://ui/booster_strip.gd").new()

signal restart_requested

func _ready() -> void:
	add_child(result_view)
	$Layout.add_child(strip)
	board.tapped.connect(move)
	connect_navigation(%Restart,restart_requested.emit)
	connect_navigation(%Next,next_level)
	connect_navigation(%Back,back_requested.emit)
	%Hint.button_down.connect(func(): hint_ticket = generation)
	%Hint.pressed.connect(request_hint)
	%Continue.text = tr("Continue · %d") % Economy.CONTINUE_COST
	%Continue.button_down.connect(func(): continue_ticket = generation)
	%Continue.pressed.connect(request_continue)
	resized.connect(update_safe_margins)
	update_safe_margins()
	preload("res://ui/neon/game_frame.gd").install($Layout,board,false)
	restart()

func connect_navigation(button: Button, action: Callable) -> void:
	button.button_down.connect(func(): navigation_presses[button] = [generation,state])
	button.pressed.connect(func():
		# Programmatic activation has no pointer-down. For a real gesture,
		# the board behind the release must still be the one pressed.
		var valid: bool = navigation_presses.get(button,[generation,state]) == [generation,state]
		navigation_presses.erase(button)
		if valid and not purchase_pending: action.call()
	)

func next_level() -> void:
	if complete.visible and level_id < 100 and (not allow_next.is_valid() or allow_next.call(level_id + 1)):
		if load_level(level_id + 1): navigation_feedback.emit()

func restart_from_button() -> void:
	if load_level(level_id): navigation_feedback.emit()

func restart() -> void:
	load_level(level_id)

func load_level(id: int) -> bool:
	if purchase_pending or state == Attempt.LEFT: return false
	return rebuild_level(id,true,geometry if generation==0 else 2)

func rebuild_level(id: int, discard_saved := false, version:=2) -> bool:
	var data := (catalog if catalog.revision==version else Catalog.new(version)).get_level(id)
	if data.has("error"):
		push_warning(str(data.error))
		return false
	if discard_saved and before_reset.is_valid() and not before_reset.call(): return false
	if not model.load_level(data.size,data.paths):
		return false
	geometry=version
	hint_ticket = -1
	continue_ticket = -1
	state = Attempt.ACTIVE
	lives = Economy.ATTEMPT_LIVES if id > 1 else 0
	$Layout/Lives.visible = id > 1
	$Layout/Lives.set_lives(lives)
	$Layout/Track.offset_left=0
	$Layout/Failed.hide()
	removed_ids.clear()
	recovery_locked = false
	blocked_moves = 0
	used_hint = false
	assistance={}
	hint_seconds=0.0
	choosing_eraser=false
	assisted_animation=false
	board.hinted = ""
	$Layout/Overlay/Reward.hide()
	level_id = id
	generation += 1
	cancel_flights()
	board.reset_visuals()
	board.reset_view()
	board.model = model
	total = model.ids().size()
	update_progress()
	$Layout/Level.text = tr("Level %d") % id
	$Layout/Tier.text = data.tier
	$Layout/Tutorial.visible = id == 1
	$Layout/Overlay.hide()
	board.set_process_input(true)
	complete.text = "ALL LEVELS COMPLETE" if id == 100 else "LEVEL COMPLETE"
	complete.visible = false
	%Next.visible = false
	if discard_saved: board_started.emit()
	attempt_changed.emit()
	return true

func cancel_flights() -> void:
	for flight in board.flights.values(): flight.tween.kill()
	board.flights.clear()
	if animation: animation.kill()
	strip.set_moving(false)
	strip.clear_wait()

func pause_flights(value:bool) -> void:
	var tweens:=[animation] if assisted_animation else []
	for flight in board.flights.values(): tweens.append(flight.tween)
	for tween in tweens:
		if value: tween.pause()
		else: tween.play()

func move(id: String) -> void:
	if purchase_pending or recovery_locked or assisted_animation or state not in [Attempt.ACTIVE,Attempt.EXITING] or model.path_for(id).is_empty():
		return
	if board.flights.has(id): return
	if model.intersects_flight(id,board.flights):
		strip.show_wait()
		return
	if choosing_eraser:
		eraser_selected.emit(id)
		return
	if not model.can_exit(id):
		var ticket := generation
		blocked_moves += 1
		board.reject(id)
		if level_id > 1:
			lives -= 1
			$Layout/Lives.set_lives(lives)
			if lives == 0:
				state = Attempt.FAILED
				cancel_flights()
				invalidate_purchase_input()
				board.hinted = ""
				hint_seconds = 0.0
				board.set_process_input(false)
				$Layout/Failed.show()
			ticket = generation
			stable_changed.emit()
			attempt_changed.emit()
		if generation == ticket: gameplay_feedback.emit("blocked")
		return
	hint_ticket = -1
	state = Attempt.EXITING
	strip.set_moving(true)
	# Legacy untimed hints must remain valid if an obstacle is tapped
	# before this exit commits the first removal to the checkpoint.
	if hint_seconds>0.0 and board.hinted==id:
		board.hinted = ""
		hint_seconds = 0.0
	var flight:=model.flight(id)
	board.flights[id]=flight
	animation=create_tween()
	flight.tween=animation
	var travel:float=flight.motion.travel
	animation.tween_method(advance_flight.bind(id),0.0,travel,travel/SPEED)
	animation.tween_callback(finish_move.bind(id,generation))
	attempt_changed.emit()

func advance_flight(value:float,id:String) -> void:
	board.flights[id].distance=value
	board.queue_redraw()

func finish_move(id: String, ticket: int) -> void:
	if state != Attempt.EXITING or ticket != generation or not board.flights.has(id):
		return
	var removed := model.remove(id)
	if hint_seconds<=0.0: board.hinted=""
	board.flights.erase(id)
	board.queue_redraw()
	complete.visible = removed and model.ids().is_empty()
	if board.flights.is_empty():
		strip.set_moving(false)
		state = Attempt.WON if complete.visible else Attempt.ACTIVE
	else:
		animation=board.flights.values().back().tween
	%Next.visible = complete.visible and level_id < 100
	if removed:
		removed_ids.append(id)
		update_progress()
	if complete.visible:
		strip.clear_wait()
		board.tap.clear()
		board.set_process_input(false)
		$Layout/Tutorial.hide()
		$Layout/Overlay.show()
		completed.emit(level_id)
	elif removed:
		stable_changed.emit()
		if generation == ticket: gameplay_feedback.emit("exit")
	attempt_changed.emit()
	if not removed:
		push_error("Could not commit exit: " + id)

func hint_candidate() -> String:
	if not is_inside_tree() or level_id == 1 or state != Attempt.ACTIVE or not board.hinted.is_empty() or process_mode == Node.PROCESS_MODE_DISABLED:
		return ""
	return free_target()

func free_target() -> String:
	var ids := model.ids()
	ids.sort()
	for id in ids:
		if model.can_exit(id): return id
	return ""

func request_hint() -> void:
	hint_requested.emit(hint_ticket)
	hint_ticket = -1

func request_continue() -> void:
	var ticket := continue_ticket
	continue_ticket = -1
	continue_requested.emit(ticket)

func invalidate_purchase_input() -> void:
	choosing_eraser=false
	for button in navigation_presses:
		navigation_presses[button] = []
	hint_ticket = -1
	continue_ticket = -1
	board.tap.clear()
	# Failed intervals get distinct command tickets, including after a retry.
	# Never invalidate an exit tween waiting to commit its arrow.
	if state == Attempt.FAILED:
		generation += 1

func resume_board() -> void:
	if not purchase_pending or state != Attempt.FAILED: return
	state = Attempt.ACTIVE
	lives = Economy.CONTINUE_LIVES
	$Layout/Lives.set_lives(lives)
	$Layout/Failed.hide()
	board.reset_visuals()
	board.set_process_input(true)
	attempt_changed.emit()

func checkpoint(origin: String, kind: String, operation: String) -> Dictionary:
	var cp := {"catalog":preload("res://game/paid_checkpoint.gd").CATALOG_ID,"level":level_id,
		"origin":origin,"kind":kind,"operation":operation,"removed":removed_ids.duplicate(),
		"lives":lives,"errors":blocked_moves,"state":"failed" if state==Attempt.FAILED else "active",
		"used_hint":used_hint,"hint":board.hinted}
	if geometry==2:
		cp.geometry=2
		cp.catalog=Catalog.V2_ID
	if not assistance.is_empty():
		cp.assist=assistance.duplicate(true)
		cp.assist.timed=hint_seconds>0.0 and board.hinted!=""
	return cp

func restore_checkpoint(cp: Dictionary) -> void:
	# The store already validated this history against the same catalogue.
	if not rebuild_level(cp.level,false,int(cp.get("geometry",1))):
		recovery_locked=true
		return
	assistance=cp.get("assist",{}).duplicate(true)
	for id in cp.removed:
		if id in assistance.get("erased",[]): model.erase(id)
		else: model.remove(id)
	removed_ids = cp.removed.duplicate()
	lives = cp.lives
	blocked_moves = cp.errors
	used_hint = cp.used_hint
	board.hinted = cp.hint
	hint_seconds=HINT_SECONDS if assistance.get("timed",false) and cp.hint!="" else 0.0
	state = Attempt.FAILED if cp.state=="failed" else Attempt.ACTIVE
	if cp.state=="won":
		state=Attempt.WON
		complete.show()
		$Layout/Overlay.show()
		%Next.visible=level_id<100
		$Layout/Overlay/Reward.text="Already cleared" if assistance.reward<0 else tr("+%d coins")%assistance.reward
		$Layout/Overlay/Reward.show()
		reward_ticket=generation
	$Layout/Failed.visible = state==Attempt.FAILED
	board.set_process_input(state==Attempt.ACTIVE)
	$Layout/Lives.set_lives(lives)
	update_progress()
	board.queue_redraw()
	attempt_changed.emit()

func _process(delta: float) -> void:
	if hint_seconds<=0 or (clock_running.is_valid() and not clock_running.call()): return
	hint_seconds=maxf(0,hint_seconds-delta)
	if hint_seconds==0:
		board.hinted=""
		board.queue_redraw()
		attempt_changed.emit()

func show_assisted_action(cp: Dictionary) -> void:
	if cp.assist.item=="hint":
		restore_checkpoint(cp)
		gameplay_feedback.emit("click")
		return
	# The journal already holds the post-action board. The pre-action model
	# remains only to draw the selected path until its presentation finishes.
	var id: String=cp.assist.target
	board.reset_visuals()
	if cp.hint=="":
		board.hinted=""
		hint_seconds=0
	choosing_eraser=false
	assisted_animation=true
	strip.set_moving(true)
	state=Attempt.EXITING
	board.locked=true
	animation=create_tween()
	if cp.assist.item=="portal":
		board.exiting=id
		board.motion=board.Motion.new(model.path_for(id),model.size)
		animation.tween_method(board.advance,0.0,board.motion.travel,board.motion.travel/SPEED)
	else:
		board.erasing=id
		animation.tween_method(board.fade_arrow,1.0,0.0,0.22)
	animation.tween_callback(finish_assistance.bind(cp,generation))
	attempt_changed.emit()

func finish_assistance(cp: Dictionary, ticket: int) -> void:
	if not assisted_animation or generation!=ticket: return
	var remaining := hint_seconds
	restore_checkpoint(cp)
	if cp.assist.timed:
		hint_seconds=remaining
		if remaining<=0: board.hinted=""
	gameplay_feedback.emit("victory" if state==Attempt.WON else "exit")

func update_progress() -> void:
	$Layout/Level.text=tr("Level %d") % level_id
	var cleared := total - model.ids().size()
	$Layout/Count.text = tr("%d / %d cleared") % [cleared,total]
	$Layout/Track.max_value = total
	$Layout/Track.value = cleared

func update_safe_margins() -> void:
	preload("res://ui/safe_layout.gd").apply(self,$Layout)

func leave() -> void:
	if purchase_pending: return
	state = Attempt.LEFT
	continue_ticket = -1
	hint_ticket = -1
	board.hinted = ""
	generation += 1
	cancel_flights()
	board.reset_visuals()
	board.set_process_input(false)
	process_mode = Node.PROCESS_MODE_DISABLED
