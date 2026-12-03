extends Control

signal loaded(scene:PackedScene)
const APP:="res://scenes/app.tscn"
var progress:ProgressBar
var drawn:=false

func _ready() -> void:
	var art:=preload("res://ui/neon/neon.gd").image(self,"Splash",preload("res://ui/neon/assets/branding/splash_art_no_progress.png"))
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	progress=ProgressBar.new()
	progress.show_percentage=false
	progress.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(progress)
	preload("res://ui/neon/neon.gd").place(progress,Rect2(.23,.88,.54,.008))
	var err:=ResourceLoader.load_threaded_request(APP,"PackedScene")
	if err!=OK: push_error("Application scene load request failed: "+error_string(err))
	# Wait for a rendered frame, independently of asset load time.
	if DisplayServer.get_name()=="headless": drawn=true
	else: RenderingServer.frame_post_draw.connect(first_draw,CONNECT_ONE_SHOT)

func first_draw() -> void:
	drawn=true

func _process(_delta:float) -> void:
	var ratio:=[]
	var status:=ResourceLoader.load_threaded_get_status(APP,ratio)
	if not ratio.is_empty(): progress.value=ratio[0]*100.0
	if status==ResourceLoader.THREAD_LOAD_FAILED or status==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		set_process(false)
		push_error("Unable to load application scene")
	elif drawn and status==ResourceLoader.THREAD_LOAD_LOADED:
		set_process(false)
		var scene:PackedScene=ResourceLoader.load_threaded_get(APP)
		if not loaded.get_connections().is_empty(): loaded.emit(scene)
		else: get_tree().change_scene_to_packed.call_deferred(scene)

