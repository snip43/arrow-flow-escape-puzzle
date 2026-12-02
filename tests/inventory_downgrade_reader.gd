extends SceneTree

# Run against an isolated copy of the accepted Gate A project, with the
# same user data root as the B1 writer. Uses only APIs present in Gate A.
const Fixture := preload("res://tests/save_fixture.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or not Fixture.valid(args[0]):
		quit(2)
		return
	var store := Fixture.Store.new(args[0])
	store.restore()
	var refused := store.notice==store.FUTURE and store.spending_blocked
	var before := hashes(store)
	var wrote := Fixture.seed_profile(store,18,999)
	var after := hashes(store)
	print(JSON.stringify({"old_version":store.VERSION,"pid":OS.get_process_id(),"future":refused,
		"write_refused":not wrote,"before":before,"after":after}))
	quit(0 if store.VERSION==3 and refused and not wrote and before==after and before.size()==2 else 1)

func hashes(store: RefCounted) -> Dictionary:
	var result := {}
	for name in store.SLOTS:
		var path: String=store.directory.path_join(name)
		if FileAccess.file_exists(path): result[name]=FileAccess.get_sha256(path)
	return result
