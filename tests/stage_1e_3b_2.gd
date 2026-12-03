extends "res://tests/capture_stage_1e_3b_1.gd"

const RushSave := preload("res://game/rush_progress.gd")
const Prefs := preload("res://game/settings_store.gd")
var rush_files := Fixture.make_store()
var preference_files := Fixture.make_store()

func stage_id() -> String: return "1e_3b_2"

func mount() -> void:
	if is_instance_valid(app): app.free()
	app = load("res://scenes/app.tscn").instantiate()
	app.feedback.output_enabled = false # Real output is verified by the mixer suite.
	app.store = store
	app.rush_progress = RushSave.new(rush_files.directory)
	app.feedback.preferences = Prefs.new(preference_files.directory)
	root.add_child(app)

func write_text(path: String, data: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(data)
	file.close()

func bytes_in(folder: String) -> Dictionary:
	var result := {}
	if DirAccess.dir_exists_absolute(folder):
		for name in DirAccess.get_files_at(folder): result[name] = FileAccess.get_file_as_bytes(folder.path_join(name))
	return result

func store_tests() -> void:
	var tmp := Fixture.make_store()
	var p := RushSave.new(tmp.directory)
	p.restore()
	check(p.count==0 and p.unlocked(0) and not p.unlocked(1) and not p.unlocked(-1),"fresh default")
	check(not p.complete(1) and not p.complete(3),"no skips or fourth")
	check(p.complete(0) and p.complete(1) and p.active==1 and p.revision==2,"sequential publication")
	var previous := bytes_in(tmp.directory)
	check(p.complete(1) and bytes_in(tmp.directory)==previous,"repeat callback byte-identical")
	for bad in ["{","[]",'{"version":1,"revision":"2","completed":["perimeter_01","perimeter_02"]}',
			'{"version":1,"revision":2,"completed":["perimeter_01","perimeter_03"]}',
			'{"version":1,"revision":1,"completed":[{}]}','{"version":[],"completed":[],"revision":1}']:
		write_text(p.slot(1),bad)
		p.restore()
		check(p.count==1 and p.unlocked(1) and not p.unlocked(2),"invalid slot fallback "+bad)
	write_text(p.slot(1),'{"version":2}')
	p.restore()
	check(p.count==1 and not p.complete(1),"protect incompatible slot")
	write_text(p.slot(1),"broken")
	write_text(p.slot(0),"broken")
	p.restore()
	check(p.count==0 and p.complete(0),"both corrupt safely rebuilt")
	check(Fixture.clean(tmp),"store cleanup")

func settle_board(r) -> void:
	var a: Attempt = r.attempt
	for id in a.model.ids():
		check(a.model.can_exit(id),"legal solution "+id)
		var motion := Attempt.Motion.new(a.model.path_for(id),a.model.size)
		var duration := (motion.travel+0.75)/a.EXIT_SPEED
		var deadline := a.tick+1500
		while a.patrol.swept(motion,0,float(a.tick)/a.HZ,duration,a.EXIT_SPEED) and a.tick<deadline: r._process(0.05)
		tap_arrow(id)
		while a.state==a.State.MOVING: r._process(1.0/a.HZ)
	check(a.state==a.State.WON,"won with actual game rules")

func layout_check(panel: Control) -> void:
	for child in panel.find_children("*","Button",true,false):
		if child.get_parent().name == &"Cards":
			check(child.size.y>=132 and child.size.x<=panel.size.x,"scroll target dimensions")
			continue
		if child.is_visible_in_tree():
			check(root.get_visible_rect().encloses(child.get_global_rect()) and child.size.y>=132,"visible target %s %s in %s" % [child.get_path(),child.get_global_rect(),root.get_visible_rect()])
	if panel==app.rush:
		var board = app.rush.board
		for i in 121:
			var cell = app.rush.attempt.patrol.point(i*app.rush.attempt.patrol.perimeter/120)
			check(Rect2(Vector2.ZERO,board.size).grow(-board.spacing()*0.32).has_point(board.center(cell)),"track safe")

func check_portrait_flow() -> void:
	for dims in [Vector2i(360,640),Vector2i(412,915)]:
		root.size = dims
		await settle()
		layout_check(app.menu)
		app.open_rush()
		await settle()
		layout_check(app.rush_hub)
		app.open_rush_levels()
		await settle()
		layout_check(app.rush_hub)
		app.back()
		app.back()
	root.size = Vector2i(540,960)
	await settle()

func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	root.size = Vector2i(540,960)
	if capture: check(DirAccess.make_dir_recursive_absolute(capture_directory())==OK,"make evidence dir")
	store_tests()
	store=Fixture.make_store()
	mount()
	var total: int = app.rush_progress.IDS.size()
	check(app.screen==app.Screen.MENU and app.menu.get_node("Rush/Detail").text=="0 / %d" % total,"menu entry")
	await check_portrait_flow()
	await shot("01_main")
	app.open_rush()
	check(app.screen==app.Screen.RUSH_HUB,"fresh hub")
	await shot("02_hub")
	app.rush_hub.get_node("Levels").pressed.emit()
	check(app.screen==app.Screen.RUSH_LEVELS and app.rush_hub.get_node("Scroll/Cards/Board2").disabled,"lock")
	app.enter_rush_board(2)
	check(app.rush==null,"locked direct routing")
	await shot("03_locked")
	app.rush_hub.select(0)
	var r = app.rush
	var a: Attempt = r.attempt
	r.set_process(false)
	await shot("04_tutorial")
	tap_arrow("B")
	check(a.lives==2 and r.get_node("Layout/Instruction").text.begins_with("Path blocked"),"logical tutorial feedback")
	r.navigate("restart")
	var target := fposmod((3.0-a.patrol.initial)/a.patrol.speed-1.0/a.EXIT_SPEED,12)
	r._process(target)
	tap_arrow("A")
	while a.state==a.State.MOVING: r._process(1.0/a.HZ)
	check(a.lives==2 and r.get_node("Layout/Instruction").text.begins_with("Patrol hit"),"patrol tutorial feedback")
	await shot("05_collision")
	r.navigate("restart")
	tap_arrow("A")
	r._process(0.04)
	app.back()
	check(app.screen==app.Screen.RUSH_LEVELS and a.state==a.State.CLOSED,"Back during exit to entry")
	app.rush_hub.select(0)
	r=app.rush
	a=r.attempt
	r.set_process(false)
	for dims in [Vector2i(360,640),Vector2i(412,915)]:
		root.size=dims
		await settle()
		layout_check(r)
	root.size=Vector2i(540,960)
	await settle()
	var tmp: String = app.rush_progress.slot(0)+".tmp"
	check(DirAccess.make_dir_recursive_absolute(tmp)==OK,"obstruct actual update")
	settle_board(r)
	check(not r.saved and not app.rush_progress.unlocked(1) and r.get_node("Layout/Next").text=="Retry save","no false unlock")
	await shot("06_retry")
	check(DirAccess.remove_absolute(tmp)==OK,"remove test obstruction")
	r.publish_win(a.generation)
	check(not r.saved and app.rush_progress.count==0,"duplicate callback cannot publish on failure")
	r.navigate("next")
	check(r.saved and app.rush_progress.count==1 and a.index==0,"retry durably unlocks")
	await shot("07_victory")
	var initial := bytes_in(rush_files.directory)
	r.publish_win(a.generation)
	check(bytes_in(rush_files.directory)==initial,"double victory does not write")
	var stale := a.generation
	r.navigate("restart")
	r.publish_win(stale,true)
	check(bytes_in(rush_files.directory)==initial and not r.saved,"stale generation ignored")
	for i in 3: tap_arrow("B")
	check(a.state==a.State.LOST and bytes_in(rush_files.directory)==initial,"replay defeat preserves win")
	check(bytes_in(store.directory).is_empty() and app.session.coins==50,"absent Classic profile untouched")
	check(app.feedback.preferences.set_option("music",true),"independent preferences fixture")
	mount()
	check(app.feedback.preferences.values.music and app.rush_progress.count==1 and app.game==null,"restore domains independently")
	app.open_rush()
	app.open_rush_levels()
	await shot("08_reopened")
	app.rush_hub.select(0)
	await shot("09_replay")
	app.back()
	app.back()
	check(app.screen==app.Screen.RUSH_HUB,"levels Back to hub")
	check(Fixture.seed_profile(store,1,96),"existing Classic profile")
	mount()
	var classic_bytes := bytes_in(store.directory)
	app.open_rush()
	app.rush_hub.play()
	r=app.rush
	r.set_process(false)
	check(r.attempt.index==1,"continue goes to board two")
	settle_board(r)
	r.navigate("next")
	check(r.attempt.index==2,"unlocked board three")
	settle_board(r)
	check(app.rush_progress.count==3 and app.rush_progress.unlocked(3),"old prefix unlocks fourth")
	for index in range(3,total):
		r.navigate("next")
		check(r.attempt.index==index,"next board follows catalog")
		settle_board(r)
	check(app.rush_progress.count==total and not app.rush_progress.unlocked(total),"campaign complete")
	await shot("10_complete")
	r.navigate("next")
	check(app.screen==app.Screen.RUSH_LEVELS,"final action to Levels")
	app.back()
	check(app.rush_hub.get_node("Play").text.contains("Replay"),"final hub")
	await shot("11_final_hub")
	app.rush_hub.play()
	check(app.rush.attempt.index==0,"final replay")
	app.back()
	check(app.screen==app.Screen.RUSH_HUB,"board Back to hub")
	app.back()
	check(app.menu.get_node("Rush/Detail").text=="%d / %d" % [total,total] and app.menu.get_node("Play").visible,"Classic remains available")
	check(bytes_in(store.directory)==classic_bytes and app.session.coins==96,"existing Classic unchanged")
	app.play()
	await shot("12_classic")
	app.buy_hint(app.game.generation,app.game)
	var paid := bytes_in(store.directory)
	mount()
	check(app.screen==app.Screen.GAME and app.game.used_hint and app.rush==null and app.rush_progress.count==total and bytes_in(store.directory)==paid,"paid Classic checkpoint priority")
	app.free()
	for f in [store,rush_files,preference_files]: check(Fixture.clean(f),"clean fixture")
	print("STAGE 1E.3B.2: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
