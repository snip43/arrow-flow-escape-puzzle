extends "res://tests/stage_1e_4b_1.gd"

func stage_id() -> String: return "night04"

func legacy_album() -> void:
	var fixture := Fixture.make_store()
	var old := preload("res://game/sticker_album.gd").new(fixture.directory)
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	var values := old.defaults()
	for key in old.CLOCK_FIELDS: values.erase(key)
	for mode in old.MODES:
		values.erase(mode+"_replay_clear")
		for field in old.VICTORY_FIELDS: values.erase(mode+field)
	values.classic = 50
	values.rush = 10
	values.best = 5
	values.classic_sequence = 11
	values.classic_finished = 10
	values.daily_best = 7
	var file := FileAccess.open(old.slot(0),FileAccess.WRITE)
	file.store_string(JSON.stringify({"version":1,"revision":14,"values":values}))
	file.close()
	var original := FileAccess.get_sha256(old.slot(0))
	old.restore()
	check(old.revision==14 and old.values.classic_sequence==11 and old.values.classic_goal==0,"read original sticker schema")
	check("best_5" in old.earned(old.values) and "daily_best_7" in old.earned(old.values),"previous awards retained")
	check(old.begin("classic",true)==11 and FileAccess.get_sha256(old.slot(0))==original,"cold legacy album stays byte-identical")
	check(old.prepare_win("classic",11,51,true,22,15,false,false),"publish new fields to alternate slot")
	old.reconcile("classic",51,false)
	check(old.values.classic_finished==11 and old.values.classic==51 and old.values.daily_best==7,"old album upgraded after real progress")
	check(Fixture.clean(fixture),"legacy fixture cleanup")

func run() -> void:
	legacy_album()
	capture = "--capture" in OS.get_cmdline_user_args()
	if capture: DirAccess.make_dir_recursive_absolute(capture_directory())
	var tmp := Fixture.make_store()
	var album := preload("res://game/sticker_album.gd").new(tmp.directory)
	var date := {"year":2026,"month":9,"day":1}
	var sample:={"wall":30000000,"mono":480,"scope":1}
	album.clock_sample=func():return sample
	var gains := []
	album.unlocked.connect(func(keys): gains.append_array(keys))
	check(album.visit(50,10,date,["classic","rush"]),"migrate actual progress")
	for mode in ["classic","rush"]:
		var initial:int = album.begin(mode,true)
		check(initial==1,"pre-album paid attempt receives stable sequence")
		album.visit(50,10,date,[mode])
		check(album.begin(mode,true)==initial and album.revision==1,"legacy resume does not create another attempt")
	check("classic_50" in gains and "rush_10" in gains and "first_1" in gains,"milestones")
	var revision := album.revision
	album.visit(50,10,date)
	check(revision == album.revision,"same day no write")
	for d in range(2,31):
		date.day = d
		sample.wall+=1440
		sample.mono+=1440
		album.visit(50,10,date)
	check(album.values.daily==30 and gains.count("daily_best_30")==1,"daily milestones")
	date.day = 2
	album.visit(50,10,date)
	check(album.values.daily==30 and gains.count("daily_best_30")==1,"rollback ignored")
	for mode in ["classic","rush"]:
		for i in 10:
			var seq := album.begin(mode,false)
			album.finish(mode,seq,true,60+i,true,24,7,false)
			revision = album.revision
			album.finish(mode,seq,true,60+i,true,24,7,false)
			check(revision == album.revision,"receipt replay no write")
		var seq := album.begin(mode,false)
		check(album.begin(mode,true)==seq,"paid recovery reuses sequence")
		album.finish(mode,seq,false,0,false,-1,0,true)
		check(album.values[mode+"_streak"]==0,"loss resets only active mode")
	check(gains.count("best_10")==1 and gains.count("unassisted_1")==1 and gains.count("fast_1")==1,"unique stickers")
	for mode in ["classic","rush"]:
		var seq := album.begin(mode,false)
		check(album.prepare_win(mode,seq,80,false,12,22,true,true),"journal captures victory facts")
		var cold := preload("res://game/sticker_album.gd").new(tmp.directory)
		cold.reconcile(mode,79,false)
		check(cold.values[mode+"_finished"]<seq,"unpublished campaign cannot award")
		cold.reconcile(mode,80,true)
		check(cold.values[mode+"_finished"]<seq,"uncommitted paid move cannot award")
		cold.reconcile(mode,80,false)
		check(cold.values[mode+"_finished"]==seq and cold.values.night==1 and cold.values[mode+"_goal"]==0,"cold reader credits committed victory")
		var after := cold.revision
		cold.reconcile(mode,80,false)
		check(cold.revision==after,"second cold reader is idempotent")
	check(Fixture.clean(tmp),"cleanup")
	open_board(0,45)
	app.back()
	while app.screen!=app.Screen.MENU: app.back()
	app.open_collection()
	check(app.collection.visible and app.collection.grid.get_child_count()==21,"catalogue of 21 stickers")
	await photograph("sticker-album")
	app.request_back()
	check(app.menu.is_visible_in_tree() and not app.collection.visible and app.session.coins==45,"Back and wallet")
	clean_board()
	print("Night04 stickers: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
