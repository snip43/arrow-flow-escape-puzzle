extends Control

signal levels_requested
const Progress := preload("res://game/rush_progress.gd")
var progress: Progress
var initial_board := 0
var publication_ticket := -1
var saved := false
var advice := ""
var logical_block := false
signal back_requested
signal settings_requested
signal cue(key: String)
var attempt := preload("res://game/rush_attempt.gd").new()
@onready var board = $Layout/Board
var skip_resume_frame := false
var navigation_allowed: Callable

func _ready() -> void:
	board.attempt = attempt
	board.model = attempt.model
	board.tapped.connect(on_tap)
	attempt.feedback.connect(on_feedback)
	$Layout/Footer/Back.pressed.connect(navigate.bind("back"))
	$Layout/Footer/Restart.pressed.connect(navigate.bind("restart"))
	$Layout/Footer/Settings.pressed.connect(navigate.bind("settings"))
	$Layout/Next.pressed.connect(navigate.bind("next"))
	resized.connect(layout_board)
	layout_board()
	start(initial_board)

func layout_board() -> void:
	preload("res://ui/safe_layout.gd").apply(self,$Layout,1200)

func start(index: int) -> void:
	if progress == null or not progress.unlocked(index): return
	saved = false
	advice = ""
	board.tap.clear()
	attempt.reset(index)
	refresh()

func allowed() -> bool:
	return not attempt.paused and (not navigation_allowed.is_valid() or navigation_allowed.call())

func navigate(action: String) -> void:
	if not allowed(): return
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
	logical_block = attempt.state == attempt.State.ACTIVE and not attempt.model.can_exit(id)
	attempt.launch(id,attempt.generation)
	logical_block = false
	refresh()

func on_feedback(key: String) -> void:
	if key == "blocked":
		advice = "Path blocked. Clear the arrow in front." if logical_block else "Patrol hit. Wait for the red arrow to pass."
	elif key == "exit":
		advice = ""
	elif key == "victory":
		publish_win(attempt.generation)
	cue.emit(key)
	refresh()

func publish_win(ticket: int, retry := false) -> void:
	if attempt.state != attempt.State.WON or ticket != attempt.generation or saved: return
	if ticket == publication_ticket and not retry: return
	publication_ticket = ticket
	saved = progress.complete(attempt.index)
	refresh()

func freeze(value: bool) -> void:
	if value == attempt.paused: return
	attempt.paused = value
	board.tap.clear()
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
	board.queue_redraw()

func refresh() -> void:
	var cleared: int = attempt.total - attempt.model.ids().size()
	$Layout/Heading.text = "Rush"
	$Layout/Info.text = "Board %d / %d    ·    %d / %d cleared" % [attempt.index+1,progress.IDS.size(),cleared,attempt.total]
	$Layout/Lives.text = "%d / 3 lives" % attempt.lives
	var message := "Wait for the red arrow to pass."
	if attempt.index == 0:
		message = "Tap the straight up arrow when the top lane is clear." if "A" in attempt.model.ids() else "Follow each tip. Check its path and time the tail."
	if not advice.is_empty(): message = advice
	if attempt.state == attempt.State.WON:
		if not saved: message = "Progress could not be saved. Retry to unlock."
		elif attempt.index + 1 == progress.IDS.size(): message = "Rush complete · All boards cleared"
		else: message = "Board cleared · Board %d unlocked" % [attempt.index+2]
	if attempt.state == attempt.State.LOST: message = "Out of lives. " + advice
	$Layout/Instruction.text = message
	$Layout/Next.visible = attempt.state == attempt.State.WON
	$Layout/Next.text = "Retry save" if not saved else ("Levels" if attempt.index+1 == progress.IDS.size() else "Next board")
	$Layout/Footer/Restart.text = "Replay" if saved else "Restart"
	board.locked = attempt.state != attempt.State.ACTIVE
	board.queue_redraw()
