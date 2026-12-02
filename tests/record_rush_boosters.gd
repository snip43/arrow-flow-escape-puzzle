extends "res://tests/stage_1e_4b_1.gd"

var trace: FileAccess
var frame := 0

func render_frames(r, count:int) -> void:
	var a:Attempt=r.attempt
	for i in count:
		r._process(1.0/30)
		trace.store_csv_line(PackedStringArray([frame,a.tick,a.phase_time(),JSON.stringify(Paid.phases(a)),a.freeze_ticks,a.slow_ticks,a.shield,a.shield_flight,a.lives,a.state,a.model.ids().size()]))
		frame+=1
		await process_frame

func run() -> void:
	root.size=Vector2i(360,640)
	trace=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	trace.store_line("frame,tick,phase_seconds,patrol_phases,freeze_ticks,slow_ticks,shield,protected_flight,lives,state,remaining")
	open_board(54,275)
	var r=app.rush
	for item in ["freeze","slow","shield"]:buy(r,item)
	r._process(0)
	await render_frames(r,39)
	use(r,"freeze")
	use(r,"shield")
	await render_frames(r,6)
	r.on_tap(r.attempt.model.ids()[0])
	await render_frames(r,150)
	check(not r.attempt.shield and r.attempt.lives==3 and not r.attempt.freeze_ticks and r.attempt.model.ids().size()==r.attempt.total-1,"shield, solid frozen hazard and complete exit")
	await render_frames(r,30)
	use(r,"slow")
	var phase:float=r.attempt.phase_time()
	await render_frames(r,450)
	check(is_equal_approx(r.attempt.phase_time()-phase,7.5) and not r.attempt.slow_ticks,"15 seconds of half speed")
	await render_frames(r,60)
	check(is_equal_approx(r.attempt.phase_time()-phase,9.5),"normal speed restored")
	trace.close()
	clean_board()
	print("Rush movie: ",frame," frames; ",checks," checks; ",failures," failures")
	quit(1 if failures else 0)
