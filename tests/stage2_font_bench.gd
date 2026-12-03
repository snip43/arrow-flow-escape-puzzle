extends SceneTree

const Palette:=preload("res://ui/flow_palette.gd")
const Words:=preload("res://ui/interface_language.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var view:=SubViewport.new()
	view.size=Vector2i(540,960)
	view.size_2d_override=Vector2i(1080,1920)
	view.size_2d_override_stretch=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var app=load("res://scenes/app.tscn").instantiate()
	app.feedback.output_enabled=false
	view.add_child(app)
	app.open_settings()
	if "--warm" in OS.get_cmdline_user_args():
		for i in 600:
			if preload("res://ui/neon/font_warmup.gd").complete: break
			await process_frame
		print("FONT_WARM_COMPLETE ",preload("res://ui/neon/font_warmup.gd").complete)
	var samples:=[]
	for lang in ["ru","zh_CN","ru","zh_CN","ru","zh_CN","ru"]:
		var start:=Time.get_ticks_usec()
		Words.install(lang)
		var installed:=Time.get_ticks_usec()
		var palette:=Palette.create("dark")
		var styled:=Time.get_ticks_usec()
		Palette.apply(app,palette)
		app.settings.refresh_display({"appearance":"dark","language":lang})
		await process_frame
		RenderingServer.force_draw(false)
		samples.append({"language":lang,"catalog_us":installed-start,"theme_us":styled-installed,"frame_us":Time.get_ticks_usec()-styled,"total_us":Time.get_ticks_usec()-start})
	print("FONT_SAMPLES "+JSON.stringify(samples))
	quit()
