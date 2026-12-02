extends "res://tests/stage_1e_4b_1.gd"

func stage_id() -> String: return "night04"

func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	if capture: DirAccess.make_dir_recursive_absolute(capture_directory())
	var tmp := Fixture.make_store()
	var album := preload("res://game/sticker_album.gd").new(tmp.directory)
	var date := {"year":2026,"month":9,"day":1}
	var gains := []
	album.unlocked.connect(func(keys): gains.append_array(keys))
	check(album.visit(50,10,date),"migrate actual progress")
	check("classic_50" in gains and "rush_10" in gains and "first_1" in gains,"milestones")
	var revision := album.revision
	album.visit(50,10,date)
	check(revision == album.revision,"same day no write")
	for d in range(2,31):
		date.day = d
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
