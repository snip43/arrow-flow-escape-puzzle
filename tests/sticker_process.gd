extends "res://tests/stage_1e_3b_2.gd"

const ProfileProbe = preload("res://tests/inventory_process.gd").PausingStore
const RushProbe = preload("res://tests/rush_publication.gd").Probe

class ReplayAlbum extends "res://game/sticker_album.gd":
	var marker:=""
	var boundary:=""
	var mode:=""
	func publish_slot(tmp:String,path:String) -> bool:
		var row:=read_record(tmp)
		var hit:bool=not marker.is_empty() and not row.is_empty() and row["values"][mode+"_finished"]==1
		if hit and boundary=="before": pause_writer()
		var ok:=super.publish_slot(tmp,path)
		if ok and hit and boundary=="renamed": pause_writer()
		return ok
	func pause_writer() -> void:
		var file:=FileAccess.open(marker,FileAccess.WRITE)
		file.store_string(str(OS.get_process_id()))
		file.close()
		while true: OS.delay_msec(50)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [5,6] or not Fixture.valid(args[1]):
		quit(2)
		return
	var mode := args[2]
	var boundary := args[3]
	var folder := args[4]
	var replay:=args.size()==6 and args[5]=="replay"
	var writer := args[0]=="writer"
	var classic := ProfileProbe.new(args[1])
	var progress_store := RushProbe.new(folder.path_join("rush"))
	if writer and not replay:
		classic.signal_path = folder.path_join("ready")
		classic.boundary = boundary
		progress_store.marker = classic.signal_path
		progress_store.boundary = "after" if boundary=="renamed" else boundary
	app = load("res://scenes/app.tscn").instantiate()
	if replay:
		if writer:
			if mode=="classic": check(Fixture.seed_profile(classic,1,50),"seed previously cleared Classic")
			else: check(progress_store.complete(0),"seed previously cleared Rush")
		var album:=ReplayAlbum.new()
		album.mode=mode
		album.marker=folder.path_join("ready") if writer else ""
		album.boundary=boundary
		app.album=album
	app.store = classic
	app.rush_progress = progress_store
	app.feedback.preferences = Prefs.new(folder.path_join("preferences"))
	app.feedback.output_enabled = false
	root.add_child(app)
	if writer:
		if mode=="classic":
			app.open_level(1)
			for id in app.game.catalog.get_level(1).solution:
				app.game.move(id)
				app.game.animation.pause()
				app.game.animation.custom_step(5)
		else:
			app.open_rush()
			app.enter_rush_board(0)
			await settle_board(app.rush)
		quit(3)
		return
	var count:int = app.session.completed_count() if mode=="classic" else progress_store.count
	var row:Dictionary = app.album.values
	var won := boundary=="renamed"
	var ok:bool = count==(1 if replay else int(won)) and row[mode+"_finished"]==int(won) and row[mode+"_streak"]==int(won)
	ok = ok and row.clean==int(won) and row.unassisted==int(won) and row.fast==int(won)
	var hours:int = row.day+row.morning+row.night
	ok = ok and hours==int(won) and app.session.coins==(55 if won and mode=="classic" and not replay else 50)
	var hashes := {}
	for path in [app.album.slot(0),app.album.slot(1),progress_store.slot(0),progress_store.slot(1)]:
		if FileAccess.file_exists(path): hashes[path.get_file()]=FileAccess.get_sha256(path)
	for slot in classic.SLOTS:
		var path:String = classic.directory.path_join(slot)
		if FileAccess.file_exists(path): hashes[slot]=FileAccess.get_sha256(path)
	print(JSON.stringify({"pid":OS.get_process_id(),"count":count,"coins":app.session.coins,"album":row,"files":hashes,"ok":ok}))
	quit(0 if ok else 1)
