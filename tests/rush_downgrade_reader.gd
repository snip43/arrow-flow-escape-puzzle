extends SceneTree
const F:=preload("res://tests/save_fixture.gd")
func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or not F.valid(args[0]):
		quit(2)
		return
	var s:=F.Store.new(args[0])
	s.restore()
	var ok:=true
	if args[1] in ["old","old6","old7"]:
		ok=s.VERSION=={"old":5,"old6":6,"old7":7}[args[1]] and s.spending_blocked and s.notice==s.FUTURE and not F.seed_profile(s,2,999)
	else:
		# Dynamic dispatch also lets the previous project's parser load this reader.
		var board:Dictionary=s.call("resume_rush")
		var expanded:=args[1]=="read7"
		var item:="reverse" if expanded else "freeze"
		ok=s.VERSION>=6 and board.get("tick")==197
		if args[1]=="read8":
			item="eraser"
			ok=ok and s.VERSION>=8 and board.get("erased",[]).size()==1 and board.erased[0].id==s.last_snapshot.inventory.rush_use.target
		else:
			ok=ok and (s.VERSION>=7 and board.get("reverse")==true if expanded else board.get("freeze")==559 and not board.has("reverse"))
		ok=ok and s.last_snapshot.checkpoint.assist.item=="eraser" and s.last_snapshot.inventory.stock[item]==0
	print(JSON.stringify({"pid":OS.get_process_id(),"version":s.VERSION,"notice":s.notice,"ok":ok}))
	quit(0 if ok else 1)
