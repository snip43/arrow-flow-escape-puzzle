extends Control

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
	start(0)

func layout_board() -> void:
	preload("res://ui/safe_layout.gd").apply(self,$Layout,1200)

func start(index: int) -> void:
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
			if attempt.state == attempt.State.WON and attempt.index < 2:
				cue.emit("click")
				start(attempt.index + 1)

func on_tap(id: String) -> void:
	if allowed(): attempt.launch(id,attempt.generation)
	refresh()

func on_feedback(key: String) -> void:
	cue.emit(key)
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
	$Layout/Heading.text = "Rush Preview"
	$Layout/Info.text = "Board %d / 3    ·    %d / %d cleared" % [attempt.index+1,cleared,attempt.total]
	$Layout/Lives.text = "%d / 3 lives" % attempt.lives
	var message := "Wait for the red arrow to pass.\nA collision costs one life."
	if attempt.state == attempt.State.WON: message = "Board cleared" if attempt.index < 2 else "Rush Preview complete"
	if attempt.state == attempt.State.LOST: message = "Out of lives"
	$Layout/Instruction.text = message
	$Layout/Next.visible = attempt.state == attempt.State.WON and attempt.index < 2
	board.locked = attempt.state != attempt.State.ACTIVE
	board.queue_redraw()
