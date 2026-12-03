extends SceneTree

const Home:=preload("res://ui/neon/home.gd")
const Neon:=preload("res://ui/neon/neon.gd")
const Base:=preload("res://ui/gameplay_theme.tres")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	preload("res://ui/interface_language.gd").install("ru")
	var viewport:=SubViewport.new()
	viewport.size_2d_override_stretch=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var shell:=Control.new()
	viewport.add_child(shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var home:=Home.new()
	shell.add_child(home)
	home.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preload("res://ui/safe_layout.gd").apply(shell,home)
	var path:=OS.get_environment("ARROW_STAGE2_SHOTS")
	DirAccess.make_dir_recursive_absolute(path)
	for light in [false,true]:
		var theme:Theme=Base.duplicate(true)
		Neon.style(theme,light)
		shell.theme=theme
		home.refresh(0,0,"classic")
		home.get_node("Wallet").set_balance(50)
		for size in [Vector2i(540,960),Vector2i(432,960)]:
			viewport.size=size
			viewport.size_2d_override=Vector2i(1080,roundi(1080.0*size.y/size.x))
			await process_frame
			await process_frame
			RenderingServer.force_draw(false)
			if home.get_node("Play").get_global_rect().intersects(home.get_node("Classic").get_global_rect()) or not home.get_node("Timed").disabled:
				push_error("Pilot geometry or placeholders")
				quit(1)
				return
			var png:=viewport.get_texture().get_image()
			if png.get_size()!=size or png.save_png(path.path_join("%dx%d-%s.png" % [size.x,size.y,"light" if light else "dark"]))!=OK:
				push_error("Capture failed")
				quit(1)
				return
	print("STAGE2 PILOT PASS: four rendered views")
	quit()

