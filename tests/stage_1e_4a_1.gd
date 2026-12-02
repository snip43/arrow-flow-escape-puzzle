extends "res://tests/stage_1e_3b_2.gd"

const Bag := Store.Inventory

class FaultStore extends Store:
	var fault := ""
	func publish(tmp: String,path: String) -> bool:
		if fault=="refused": return false
		var ok := super.publish(tmp,path)
		if ok and fault=="reported_failure": return false
		if ok and fault=="unreadable":
			# Isolated QA profile. Moving the committed record aside makes
			# the immediate read-back unavailable without destroying it.
			DirAccess.rename_absolute(path,path+".isolated")
		return ok

func stage_id() -> String: return "1e_4a_1"

func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	root.size=Vector2i(540,960)
	DirAccess.make_dir_recursive_absolute(capture_directory())
	store = Fixture.make_store()
	mount()
	app.open_settings()
	app.settings.get_node("Layout/Inventory").pressed.emit()
	var base := Store.stamp(store.inspect())
	check(base.revision==1 and base.coins==50 and base.inventory==Bag.initial(),"atomic starter and no coins")
	await shot("fresh-inventory")
	app.back()
	check(app.settings.visible and not app.settings.get_node("Layout/Stock").visible,"Back returns to settings")
	var before := bytes_in(store.directory)
	check(store.ensure_inventory() and bytes_in(store.directory)==before,"no duplicate starter")
	var token := Bag.ticket(base.revision)
	check(store.inventory_operation("buy","hint",token),"purchase")
	var purchased := Store.stamp(store.inspect())
	check(purchased.coins==20 and purchased.inventory.stock.hint==2 and purchased.revision==2,"single debit and stock")
	before = bytes_in(store.directory)
	check(store.inventory_operation("buy","hint",token) and bytes_in(store.directory)==before,"duplicate callback byte-identical")
	for id in ["portal","ghost","bad-id"]:
		check(not store.inventory_operation("buy",id,Bag.ticket(2)) and bytes_in(store.directory)==before,"reject "+id)
	var gift := Bag.ticket(2)
	check(store.inventory_operation("confirmed_reward","portal",gift,1),"isolated confirmed provider")
	var rewarded := Store.stamp(store.inspect())
	check(rewarded.coins==120 and rewarded.inventory.stock.portal==2 and rewarded.inventory.reward_sequence==1,"one reward")
	check(store.inventory_operation("confirmed_reward","portal",gift,1) and not store.inventory_operation("confirmed_reward","portal",Bag.ticket(3),1),"reward callback replay")
	check(not store.inventory_operation("buy","hint",token),"expired ticket cannot be rebased")
	mount()
	check(app.session.coins==120 and app.base_snapshot==rewarded,"durable restore")
	app.open_settings()
	app.open_inventory()
	await shot("after-qa-transactions")
	var slot: String=store.directory.path_join(Store.SLOTS[store.inspect().active])
	var wire := FileAccess.get_file_as_string(slot)
	for bad in [-1,100,1.5,"2",true]:
		var row: Dictionary=JSON.parse_string(wire)
		row.inventory.stock.hint=bad
		write_text(slot,JSON.stringify(row))
		check(store.read_slot(slot).state=="invalid","invalid inventory quantity")
	write_text(slot,wire)
	var full := rewarded.duplicate(true)
	full.inventory.stock.hint=Bag.CAP
	write_text(slot,JSON.stringify(Store.document(full)))
	store.restore()
	check(not store.inventory_operation("buy","hint",Bag.ticket(full.revision)),"capacity")
	var sibling: String=store.directory.path_join(Store.SLOTS[1-store.inspect().active])
	write_text(sibling,'{"schema_version":5}')
	store.restore()
	check(store.spending_blocked and not store.inventory_operation("buy","portal",Bag.ticket(full.revision)),"future lockout")
	app.free()
	for f in [store,rush_files,preference_files]: check(Fixture.clean(f),"clean fixtures")
	migration_cases()
	paid_migration()
	paid_with_inventory()
	failed_write()
	lost_slot()
	unknown_v4()
	fault_boundaries()
	reward_limits()
	print("Inventory foundation: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func migration_cases() -> void:
	for version in [1,2,3]:
		for count in [0,17,100]:
			var s := Fixture.make_store()
			DirAccess.make_dir_recursive_absolute(s.directory)
			var path := s.directory.path_join(Store.SLOTS[0])
			var row := {"schema_version":version,"revision":53,"campaign":{"completed_count":count}}
			if version>=2: row.wallet={"coins":275}
			var old := JSON.stringify(row)
			write_text(path,old)
			s.restore()
			check(s.ensure_inventory(),"legacy migration")
			var state := s.inspect()
			check(state.revision==54 and state.count==count and state.coins==(50 if version==1 else 275) and state.inventory==Bag.initial() and FileAccess.get_file_as_string(path)==old,"preserve legacy slot and values")
			check(s.ensure_inventory() and s.inspect().revision==54,"no duplicate promotion")
			check(Fixture.clean(s),"clean old profile")

func paid_migration() -> void:
	for kind in ["hint","continue"]:
		store=Fixture.make_store()
		check(Fixture.seed_profile(store,1,240),"legacy wallet")
		mount()
		app.open_level(2)
		var g = app.game
		var id: String=g.hint_candidate()
		g.move(id)
		g.animation.custom_step(5)
		if kind=="hint":
			app.buy_hint(g.generation,g)
		else:
			var blocked: String=g.model.ids().filter(func(k): return not g.model.can_exit(k))[0]
			for i in 3: g.move(blocked)
			app.buy_continue(g.generation,g)
		var old := Store.stamp(store.inspect())
		check(old.has("checkpoint") and old.checkpoint.kind==kind and not old.has("inventory"),"real v3 paid attempt")
		var path := store.directory.path_join(Store.SLOTS[store.inspect().active])
		var bytes := FileAccess.get_file_as_bytes(path)
		check(store.ensure_inventory(),"promote paid profile")
		mount()
		var new_state := Store.stamp(store.inspect())
		check(app.screen==app.Screen.GAME and new_state.checkpoint==old.checkpoint and new_state.coins==old.coins and new_state.revision==old.revision+1 and FileAccess.get_file_as_bytes(path)==bytes,"same receipt board and wallet after cold restore")
		app.free()
		check(Fixture.clean(store),"clear isolated paid fixture")

func failed_write() -> void:
	store=Fixture.make_store()
	check(Fixture.seed_profile(store,18,200),"seed fault fixture")
	store.restore()
	var original:=Store.stamp(store.inspect())
	var tmp:=store.directory.path_join(Store.SLOTS[1]+".tmp")
	check(DirAccess.make_dir_absolute(tmp)==OK,"block staging")
	check(not store.inventory_operation("buy","eraser",Bag.ticket(original.revision)) and Store.stamp(store.inspect())==original,"I/O refusal before grant or debit")
	DirAccess.remove_absolute(tmp)
	check(store.inventory_operation("buy","eraser",Bag.ticket(original.revision)),"retry after failure")
	var bad:=store.directory.path_join(Store.SLOTS[1])
	write_text(bad,"partial slot")
	store.restore()
	check(store.spending_blocked and not store.ensure_inventory() and not Fixture.seed_profile(store,19,205),"damaged first v4 cannot regrant or spend from v3")
	check(FileAccess.get_file_as_string(bad)=="partial slot" and Fixture.clean(store),"preserve damaged evidence")

func paid_with_inventory() -> void:
	store=Fixture.make_store()
	check(Fixture.seed_profile(store,1,240),"fund legacy profile")
	store.restore()
	check(store.ensure_inventory(),"migrate before old paid actions")
	mount()
	app.open_level(2)
	var g=app.game
	app.buy_hint(g.generation,g)
	var hint:=Store.stamp(store.inspect())
	check(hint.coins==210 and hint.inventory==Bag.initial() and hint.checkpoint.kind=="hint","v4 direct Hint still charges 30 Coins")
	var blocked: String=g.model.ids().filter(func(k): return not g.model.can_exit(k))[0]
	for i in 3: g.move(blocked)
	app.buy_continue(g.generation,g)
	var resumed:=Store.stamp(store.inspect())
	check(resumed.coins==135 and resumed.inventory==hint.inventory and resumed.checkpoint.kind=="continue" and resumed.checkpoint.lives==1,"v4 Continue still charges 75 for one life")
	app.buy_continue(g.generation,g)
	check(Store.stamp(store.inspect())==resumed,"duplicate Continue cannot debit again")
	mount()
	check(app.screen==app.Screen.GAME and app.base_snapshot==resumed and app.session.coins==135,"restore migrated wallet, stock and paid board together")
	app.free()
	check(Fixture.clean(store),"clear migrated payment fixture")

func lost_slot() -> void:
	var s := Fixture.make_store()
	check(Fixture.seed_profile(s,17,150),"seed missing slot case")
	s.restore()
	check(s.inventory_operation("buy","portal",Bag.ticket(1)),"confirmed portal purchase")
	var target := s.directory.path_join(Store.SLOTS[s.inspect().active])
	check(DirAccess.rename_absolute(target,target+".isolated")==OK,"isolate only latest QA slot")
	s.restore()
	var safe := s.spending_blocked and not s.ensure_inventory()
	check(safe,"missing committed v4 must freeze stale v3 and withhold starter")
	check(DirAccess.rename_absolute(target+".isolated",target)==OK,"restore original committed bytes")
	s.restore()
	check(not s.spending_blocked and s.last_snapshot.coins==100 and s.last_snapshot.inventory.stock.portal==2,"restore exact debit and stock")
	check(Fixture.clean(s),"clear missing slot fixture")

func unknown_v4() -> void:
	var s := Fixture.make_store()
	check(Fixture.seed_profile(s,5,100),"seed previous-format wallet")
	var path := s.directory.path_join(Store.SLOTS[1])
	var unknown := '{"schema_version":4,"inventory":{"vendor":"other"}}'
	write_text(path,unknown)
	s.restore()
	check(s.notice==Store.FUTURE and not Fixture.seed_profile(s,6,105) and FileAccess.get_file_as_string(path)==unknown,"foreign v4 inventory retains future-version protection")
	check(Fixture.clean(s),"clear future fixture")

func fault_boundaries() -> void:
	for step in ["marker","refused","reported_failure","unreadable"]:
		var s := FaultStore.new(Fixture.unique_name())
		check(Fixture.seed_profile(s,17,150),"seed fault "+step)
		s.restore()
		var token := Bag.ticket(s.last_snapshot.revision)
		var path := s.directory.path_join(Store.SLOTS[1])
		if step=="marker":
			check(DirAccess.make_dir_absolute(path+".expected")==OK,"obstruct marker on disk")
		s.fault=step
		var ok := s.inventory_operation("buy","portal",token)
		if step=="reported_failure":
			check(ok and s.last_snapshot.coins==100,"read-back resolves false transport failure")
		else:
			check(not ok,"refuse unconfirmed "+step)
		if step=="unreadable":
			check(s.needs_reload and not s.ensure_inventory(),"unconfirmed publication freezes same process")
			check(DirAccess.rename_absolute(path+".isolated",path)==OK,"restore readable QA slot")
		if step=="marker": DirAccess.remove_absolute(path+".expected")
		s.fault=""
		s.restore()
		check(s.inventory_operation("buy","portal",token),"retry same operation "+step)
		check(s.last_snapshot.coins==100 and s.last_snapshot.revision==2 and s.last_snapshot.inventory.stock.portal==2,"single durable purchase "+step)
		check(Fixture.clean(s),"clean fault "+step)

func reward_limits() -> void:
	var s := Fixture.make_store()
	check(Fixture.seed_profile(s,3,Store.Economy.LIMIT-99),"seed reward upper bound")
	s.restore()
	var token := Bag.ticket(1)
	var before := bytes_in(s.directory)
	check(not s.inventory_operation("confirmed_reward","hint",token,1) and bytes_in(s.directory)==before,"reward overflow cannot grant stock")
	check(not s.inventory_operation("confirmed_reward","hint",token,2) and bytes_in(s.directory)==before,"refuse skipped provider sequence")
	check(not s.inventory_operation("buy","portal",{"base":1,"nonce":"invalid"}) and bytes_in(s.directory)==before,"malformed operation ID")
	check(Fixture.clean(s),"clean reward bounds")
