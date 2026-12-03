extends "res://tests/stage_1e_3b_2.gd"

func run() -> void:
	store=Fixture.make_store()
	mount()
	await check_portrait_flow()
	app.open_rush()
	app.rush_hub.play()
	for size in [Vector2i(360,640),Vector2i(412,915)]:
		root.size=size
		await settle()
		layout_check(app.rush)
	app.free()
	for owner in [store,rush_files,preference_files]: check(Fixture.clean(owner),"clean fixture")
	print("STAGE2 TOUCH: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
