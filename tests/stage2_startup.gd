extends SceneTree

var packed:PackedScene

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var view:=SubViewport.new()
	view.size=Vector2i(540,960)
	view.size_2d_override=Vector2i(1080,1920)
	view.size_2d_override_stretch=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var start=load("res://scenes/startup.tscn").instantiate()
	start.loaded.connect(func(scene):packed=scene)
	view.add_child(start)
	await process_frame
	RenderingServer.force_draw(false)
	var out:=OS.get_environment("ARROW_STAGE2_SHOTS")
	DirAccess.make_dir_recursive_absolute(out)
	var image:=view.get_texture().get_image()
	if image.save_png(out.path_join("540x960-loading.png"))!=OK:
		quit(2)
		return
	for i in 500:
		if packed: break
		await process_frame
	if packed==null or packed.resource_path!="res://scenes/app.tscn":
		push_error("Application scene did not load")
		quit(1)
		return
	start.free()
	var app:=packed.instantiate()
	view.add_child(app)
	await process_frame
	RenderingServer.force_draw(false)
	if not app.menu.is_visible_in_tree() or view.get_texture().get_image().save_png(out.path_join("540x960-ready.png"))!=OK:
		quit(1)
		return
	print("STAGE2 STARTUP PASS: actual loader and interactive main")
	quit()

