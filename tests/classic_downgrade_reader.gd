extends SceneTree

const Fixture := preload("res://tests/save_fixture.gd")

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3 or not Fixture.valid(args[0]):
		quit(2)
		return
	var store:=Fixture.Store.new(args[0])
	var phase:=args[1]
	var folder:=args[2]
	var ok:=true
	if phase=="install":
		ok=not DirAccess.dir_exists_absolute(store.directory) and DirAccess.make_dir_recursive_absolute(store.directory)==OK
		for name in store.SLOTS:
			var source:=folder.path_join(name)
			var dest:=store.directory.path_join(name)
			ok=ok and DirAccess.copy_absolute(source,dest)==OK and FileAccess.get_sha256(dest)==FileAccess.get_sha256(source)
			var marker:=FileAccess.open(dest+".expected",FileAccess.WRITE)
			marker.close()
	store.restore()
	var before:=hashes(store)
	if phase in ["install","read"]:
		ok=ok and store.VERSION>=5 and store.document(store.last_snapshot).schema_version==5 and store.last_snapshot.checkpoint.state=="won" and store.last_snapshot.count==2 and store.last_snapshot.coins==60 and store.last_snapshot.inventory.stock.eraser==0
	else:
		ok=ok and store.VERSION==4 and store.spending_blocked and store.notice==store.FUTURE
		ok=ok and not Fixture.seed_profile(store,18,999)
	var after:=hashes(store)
	ok=ok and before==after and after.size()==2
	print(JSON.stringify({"version":store.VERSION,"phase":phase,"pid":OS.get_process_id(),"ok":ok,"before":before,"after":after,"notice":store.notice}))
	quit(0 if ok else 1)

func hashes(store) -> Dictionary:
	var result:={}
	for slot in store.SLOTS:
		var path: String=store.directory.path_join(slot)
		if FileAccess.file_exists(path): result[slot]=FileAccess.get_sha256(path)
	return result
