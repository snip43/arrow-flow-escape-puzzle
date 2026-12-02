extends "res://tests/stage_1e_4b_3.gd"

var trace:FileAccess
var frame_no:=0

func record(r,item:String,count:int) -> void:
	for i in count:
		r._process(1.0/30)
		var a:Attempt=r.attempt
		trace.store_csv_line(PackedStringArray([frame_no,item,a.tick,a.hint_id,a.hint_ticks,a.hint_window,a.moving,a.lives,a.model.ids().size(),a.erased.size()]))
		frame_no+=1
		await process_frame

func run() -> void:
	root.size=Vector2i(360,640)
	trace=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	trace.store_csv_line(PackedStringArray(["frame","item","tick","hint","ticks_remaining","safe_tick","flying","lives","arrows","erasures"]))
	for item in ["hint","portal","eraser"]:
		open_board(54,150)
		var r=app.rush
		if item=="portal":
			while r.attempt.Shared.plan(r.attempt,item).is_empty() and r.attempt.tick<3000: r._process(.1)
		shared_panel(r)
		await record(r,item,24)
		r.select_item(item)
		if item=="eraser":
			await record(r,item,24)
			var blocked:Array=r.attempt.model.ids().filter(func(id):return not r.attempt.model.can_exit(id))
			r.on_tap(blocked[0])
		await record(r,item,165 if item=="hint" else 60)
		check(r.paid and store.last_snapshot.inventory.stock[item]==0,"paid movie")
		clean_board()
	trace.close()
	print("Shared Rush movie: %d frames, %d failures"%[frame_no,failures])
	quit(1 if failures else 0)
