extends "res://tests/inventory_process.gd"

func _initialize() -> void:
	run_shop.call_deferred()

func run_shop() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=5 or not Fixture.valid(args[1]) or args[2]!="shop":
		quit(2)
		return
	var s := PausingStore.new(args[1])
	var folder := args[4]
	var token_file := folder.path_join("ticket.json")
	s.signal_path = folder.path_join("ready")
	s.restore()
	var ok := false
	match args[0]:
		"seed":
			var bag := Store.Inventory.initial()
			bag.stock.pulse = 98
			ok = s.save_profile(1,200,s.last_snapshot,{},bag,true)
		"write":
			# Exercise the confirmation from the same screen the game instantiates.
			var shop = preload("res://ui/booster_shop.gd").new()
			root.add_child(shop)
			shop.store=s
			shop.permitted=func(): return true
			shop.open()
			shop.cards.pulse.pressed.emit()
			var file := FileAccess.open(token_file,FileAccess.WRITE)
			file.store_string(JSON.stringify(shop.ticket))
			file.close()
			s.boundary=args[3]
			shop.confirm.pressed.emit()
			if s.last_snapshot.coins==0: s.cross("confirmed")
		"contend":
			ok = not s.inventory_operation("confirmed_reward","hint",Store.Inventory.ticket(s.last_snapshot.revision),1)
		"read":
			var stock: Dictionary=s.last_snapshot.inventory.stock
			ok = s.last_snapshot.revision==1 and s.last_snapshot.coins==200 and stock.pulse==98
			if args[3]!="before":
				var token: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(token_file))
				token.base=int(token.base)
				var before:=s.last_snapshot.duplicate(true)
				ok=s.last_snapshot.revision==2 and s.last_snapshot.coins==0 and stock.pulse==99
				ok=ok and s.inventory_operation("buy","pulse",token) and s.last_snapshot==before
		"upgrade": ok=s.ensure_inventory()
		"cleanup": ok=Fixture.clean(s)
	var hashes:={}
	for name in Store.SLOTS:
		var path:=s.directory.path_join(name)
		if FileAccess.file_exists(path): hashes[name]=FileAccess.get_sha256(path)
	print(JSON.stringify({"pid":OS.get_process_id(),"ok":ok,"slots":hashes,"phase":args[0],"revision":s.last_snapshot.get("revision",0)}))
	quit(0 if ok else 1)
