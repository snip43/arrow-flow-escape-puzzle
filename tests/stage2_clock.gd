extends "res://tests/stage_1e_4b_1.gd"

func run() -> void:
	var files:=Fixture.make_store()
	var album:=preload("res://game/sticker_album.gd").new(files.directory)
	var sample:={"wall":30000000,"mono":550,"scope":1}
	album.clock_sample=func():return sample
	var date:={"year":2026,"month":12,"day":1}
	album.visit(0,0,date)
	for day in range(2,31):
		date.day=day
		sample.wall+=1440
		album.visit(0,0,date)
	check(album.values.daily_best==1,"fast date changes do not unlock 30 days")
	var cold:=preload("res://game/sticker_album.gd").new(files.directory)
	cold.clock_sample=func():return sample
	cold.visit(0,0,date)
	check(cold.values.daily==1 and cold.values.daily_best==1,"same boot cold anchor")
	date.day=2
	sample.wall=30000001
	sample.mono=551
	cold.visit(0,0,date)
	check(cold.values.daily==1,"timezone change with one minute elapsed")
	sample.wall=30001440
	sample.mono=1990
	cold.visit(0,0,date)
	check(cold.values.daily==2,"ordinary next day")
	var revision:=cold.revision
	cold.visit(0,0,date)
	date.day=1
	cold.visit(0,0,date)
	check(revision==cold.revision,"duplicate day and rollback do not write")
	date.day=3
	sample.scope=2
	sample.mono=0
	sample.wall+=1440
	cold.visit(0,0,date)
	check(cold.values.daily==2,"unverified boot deferred")
	for mode in ["classic","rush"]:
		var seq:=cold.begin(mode,false)
		cold.prepare_win(mode,seq,1,true,10,9,false,false,0,10)
		cold.reconcile(mode,10,false)
		check(cold.values[mode+"_finished"]<seq,"old campaign maximum is no receipt")
		cold.finish(mode,seq,true,10,true,10,9,false)
		check(cold.values[mode+"_finished"]==seq,"observed replay credited")
	check(Fixture.clean(files),"clean isolated clock fixture")
	print("STAGE2 CLOCK: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

