extends SceneTree
# The same seed harness runs under the historic writers and the new writer.
const Store:=preload("res://game/save_store.gd")
const Paid:=preload("res://game/rush_paid_state.gd")
const Progress:=preload("res://game/rush_progress.gd")
const Album:=preload("res://game/sticker_album.gd")
const Profile:=preload("res://game/player_profile.gd")
const Catalog:=preload("res://levels/level_catalog.gd")

class PausingStore extends "res://game/save_store.gd":
	var boundary:=""
	var signal_path:=""
	func stop_here() -> void:
		var f:=FileAccess.open(signal_path,FileAccess.WRITE)
		f.store_string(str(OS.get_process_id()))
		f.close()
		while true: OS.delay_msec(100)

	func publish(tmp:String,path:String) -> bool:
		if boundary=="before": stop_here()
		var ok:=super.publish(tmp,path)
		if boundary=="published" and ok: stop_here()
		return ok

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3 or not args[0].begins_with("k2_") or OS.get_environment("K2")=="": quit(2); return
	var s:=PausingStore.new(args[0])
	s.signal_path=OS.get_environment("K2").path_join(args[0]+".ready")
	var ok:=verify(s,args[1]) if args[2]=="read" else seed_profile(s,args[1])
	print("K2 ",args," success=",ok)
	quit(0 if ok else 1)

func marker(s) -> String:
	return OS.get_environment("K2").path_join(s.directory.get_file()+"-expected.json")

func seed_profile(s,phase:String) -> bool:
	if not s.save(54,600,Store.stamp(s.inspect())) or not s.ensure_inventory(): return false
	var progress:=Progress.new(s.directory)
	for i in 54:
		if not progress.complete(i): return false
	var album:=Album.new(s.directory)
	album.profile_name=s.directory.get_file()
	album.restore()
	if not album.visit(54,54,Time.get_datetime_dict_from_system(),["classic","rush"]): return false
	var token:=Store.Inventory.ticket(s.last_snapshot.revision)
	var cp:={"catalog":preload("res://game/paid_checkpoint.gd").CATALOG_ID,"level":55,"origin":"levels",
		"kind":"booster","operation":token.nonce,"removed":[],"lives":2,"errors":1,"state":"active","used_hint":false,"hint":""}
	if not phase.begins_with("legacy"):
		cp.geometry=2
		cp.catalog=FileAccess.get_sha256("res://levels/data/classic_v2.json")
	if not s.consume_classic("eraser","a03",token,cp,s.last_snapshot): return false
	if not s.inventory_operation("buy","shield",Store.Inventory.ticket(s.last_snapshot.revision)): return false
	var a=Paid.Attempt.new()
	a.reset(54)
	a.advance(.25)
	if not s.consume_rush("shield",Store.Inventory.ticket(s.last_snapshot.revision),Paid.snapshot(a),s.last_snapshot,54): return false
	if not a.activate("shield"): return false
	a.advance(.2)
	if not s.rush_turn(Paid.snapshot(a),"",s.last_snapshot): return false
	if phase!="legacy":
		var accepted:=0
		for key in a.model.ids():
			if not a.model.can_exit(key) or a.model.intersects_flight(key,a.flights): continue
			if not s.call("record_rush_turn",a,key,s.last_snapshot): return false
			a.call("launch",key,a.generation,true)
			accepted+=1
			if accepted==2: break
		if accepted!=2: return false
		if phase=="torn":
			var c=s.rush_clock
			c.stream.seek_end()
			c.stream.store_buffer(c.call("header",c.identity,c.frames).slice(0,11))
			c.stream.flush()
	var expected:Dictionary=s.last_snapshot.duplicate(true)
	if phase!="legacy":
		expected.inventory.rush_use.board=s.rush_board()
		expected.revision+=1
	var f:=FileAccess.open(marker(s),FileAccess.WRITE)
	f.store_string(JSON.stringify({"snapshot":expected,"restored":Paid.snapshot(a) if phase=="legacy" else s.rush_board(),"album":album.values}))
	f.close()
	if phase=="legacy":
		s.rush_clock.release()
		return true
	if phase in ["accepted","torn","legacy_group"]: s.stop_here()
	s.boundary=phase
	s.call("finish_rush_group")
	return false

func verify(s,phase:String) -> bool:
	var expected=JSON.parse_string(FileAccess.get_file_as_string(marker(s)))
	if s.restore()!=54 or s.spending_blocked:
		printerr("Restore blocked ",s.notice)
		return false
	var restored:Dictionary=s.resume_rush()
	if restored.is_empty() or JSON.stringify(restored)!=JSON.stringify(expected.restored):
		printerr("Rush reload ",s.notice," ",restored)
		return false
	if JSON.stringify(s.last_snapshot)!=JSON.stringify(expected.snapshot): return false
	var cp:Dictionary=s.last_snapshot.checkpoint
	var version:=1 if phase.begins_with("legacy") else 2
	if cp.get("geometry",1)!=version or restored.get("geometry",1)!=version: return false
	var live=Paid.Attempt.new()
	if not Paid.restore(live,restored) or live.geometry!=version: return false
	var progress:=Progress.new(s.directory)
	progress.restore()
	if progress.count!=54 or not progress.unlocked(54) or progress.unlocked(55): return false
	var album:=Album.new(s.directory)
	album.profile_name=s.directory.get_file()
	album.restore()
	for key in expected.album:
		if album.values.get(key)!=expected.album[key]:
			printerr("Achievement mismatch ",key)
			return false
	var profile:=Profile.new()
	if not profile.restore_profile(s.last_snapshot) or profile.can_play(56) or not profile.can_play(55): return false
	if not profile.first_clear(54,true).is_empty() or profile.coins!=500: return false
	s.rush_clock.release()
	s.restore()
	if JSON.stringify(s.resume_rush())!=JSON.stringify(restored) or JSON.stringify(s.last_snapshot)!=JSON.stringify(expected.snapshot): return false
	print("RESTORED geometry=",version," level=",cp.level," board=",restored.board," tick=",restored.tick," lives=",restored.lives," coins=",profile.coins," revision=",s.last_snapshot.revision)
	s.rush_clock.release()
	return true
