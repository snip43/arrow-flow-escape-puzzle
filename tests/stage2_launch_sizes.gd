extends SceneTree

const Fixture:=preload("res://tests/save_fixture.gd")
const Prefs:=preload("res://game/settings_store.gd")
var ready_scene:PackedScene
var errors:=0
var out:=OS.get_environment("ARROW_STAGE2_SHOTS")

func _initialize() -> void:
	call_deferred("run")

func check(ok:bool,message:String) -> void:
	if not ok:
		errors+=1
		push_error(message)

func snap(view:SubViewport,id:String) -> void:
	RenderingServer.force_draw(false)
	var pixels:=view.get_texture().get_image()
	check(pixels.get_size()==view.size and pixels.save_png(out.path_join(id+".png"))==OK,id)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var view:=SubViewport.new()
	view.size_2d_override_stretch=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	for size in [Vector2i(360,640),Vector2i(540,960),Vector2i(432,960),Vector2i(1080,2400)]:
		view.size=size
		view.size_2d_override=Vector2i(1080,roundi(1080.0*size.y/size.x))
		for theme in ["light","dark"]:
			var tag:="%dx%d-%s" % [size.x,size.y,theme]
			ready_scene=null
			var start:=preload("res://scenes/startup.tscn").instantiate()
			start.loaded.connect(func(scene): ready_scene=scene)
			view.add_child(start)
			await process_frame
			snap(view,tag+"-loading")
			for frame in 600:
				if ready_scene: break
				await process_frame
			if not ready_scene:
				check(false,"No loaded production scene")
				quit(1)
				return
			start.free()
			var profile=Fixture.make_store()
			var prefs=Fixture.make_store()
			var rush=Fixture.make_store()
			var app=ready_scene.instantiate()
			app.store=profile
			app.feedback.output_enabled=false
			app.feedback.preferences=Prefs.new(prefs.directory)
			app.display.folder=prefs.directory
			app.display.restore()
			check(app.display.write_option("appearance",theme),"isolated display preference")
			app.rush_progress=preload("res://game/rush_progress.gd").new(rush.directory)
			view.add_child(app)
			await process_frame
			check(app.menu.is_visible_in_tree() and app.display.values.appearance==theme,"live home ready")
			snap(view,tag+"-ready")
			app.free()
			for fixture in [profile,prefs,rush]: check(Fixture.clean(fixture),"temporary profile cleanup")
	print("STAGE2 LAUNCH: 8 launches, ",errors," failures")
	quit(1 if errors else 0)
