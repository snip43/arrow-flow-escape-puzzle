extends "res://tests/rush_parallel_paid.gd"

const ClassicCatalog:=preload("res://levels/level_catalog.gd")
const ClassicState:=preload("res://game/paid_checkpoint.gd")

func base(level:int, geometry:int, token:Dictionary) -> Dictionary:
	var cp:={"level":level,"kind":"booster","operation":token.nonce,"origin":"levels",
		"hint":"","used_hint":false,"state":"active","removed":[],"lives":3,"errors":0,
		"catalog":ClassicState.CATALOG_ID}
	if geometry==2:
		cp.geometry=2
		cp.catalog=ClassicCatalog.V2_ID
	return cp

func dual(classic:int,rush:int) -> void:
	var s:=Fixture.make_store()
	check(Fixture.seed_profile(s,54,500) and s.ensure_inventory(),"mixed wallet")
	var token:=Store.Inventory.ticket(s.last_snapshot.revision)
	var cp:=base(55,classic,token)
	check(s.consume_classic("eraser","a03",token,cp,s.last_snapshot),"erase Classic")
	var classic_paid:Dictionary=s.last_snapshot.checkpoint.duplicate(true)
	var a:=Attempt.new()
	a.reset(54,rush)
	var hint:=a.Shared.plan(a,"hint")
	check(not hint.is_empty(),"Rush target")
	var snap:=Paid.snapshot(a)
	var rush_token:=Store.Inventory.ticket(s.last_snapshot.revision)
	check(s.consume_rush("hint",rush_token,snap,s.last_snapshot,54,hint.id),"paid Rush hint")
	var both:=s.last_snapshot.duplicate(true)
	var key:=s.rush_clock.identity
	var board:=s.rush_board()
	var other:=Attempt.new()
	other.reset(54,3-rush)
	check(not s.record_rush_turn(other,other.model.ids()[0],both),"wrong live geometry")
	check(key!=s.rush_clock.key(both.inventory.rush_use.receipt,Paid.snapshot(other)),"clocks differ")
	s.rush_clock.release()
	s.restore()
	check(s.resume_rush()==board and s.last_snapshot==both,"independent reload %d/%d"%[classic,rush])
	check(Paid.restore(a,board) and a.geometry==rush and a.patrol.companion!=null,"two patrols")
	check(s.clear_rush(s.last_snapshot) and s.last_snapshot.checkpoint==classic_paid,"clear only Rush")
	check(s.save(54,500,s.last_snapshot,{}),"clear only Classic")
	s.restore()
	check(s.rush_board().is_empty() and not s.last_snapshot.has("checkpoint") and s.last_snapshot.inventory.stock.hint==0 and s.last_snapshot.inventory.stock.eraser==0,"no free refill")
	check(Fixture.clean(s),"dual cleanup")

func last_arrow(item:String, cleared:int) -> void:
	var s:=Fixture.make_store()
	check(Fixture.seed_profile(s,cleared,100) and s.ensure_inventory(),"final arrow wallet")
	var token:=Store.Inventory.ticket(s.last_snapshot.revision)
	var cp:=base(55,2,token)
	var solution:Array=ClassicCatalog.new(2).get_level(55).solution
	cp.removed=solution.slice(0,-1)
	var prior:=s.last_snapshot.duplicate(true)
	check(s.consume_classic(item,solution[-1],token,cp,prior),"last "+item)
	var credit:=110 if cleared==54 else 100
	var after:=s.last_snapshot.duplicate(true)
	check(after.count==55 and after.coins==credit and after.inventory.stock[item]==0,"original payout table")
	check(s.consume_classic(item,solution[-1],token,cp,prior) and s.last_snapshot==after,"idempotent receipt")
	s.restore()
	check(s.last_snapshot==after and s.last_snapshot.checkpoint.state=="won","terminal restoration")
	check(s.save(55,credit,s.last_snapshot,{}),"confirmed exit")
	check(not s.consume_classic(item,solution[-1],token,cp,prior) or s.last_snapshot.coins==credit,"no repeat")
	check(Fixture.clean(s),"payout cleanup")

func corrupt(field:String) -> void:
	var s:=Fixture.make_store()
	check(Fixture.seed_profile(s,54,500) and s.ensure_inventory(),"corrupt seed")
	var token:=Store.Inventory.ticket(s.last_snapshot.revision)
	var b:=base(55,2,token)
	check(s.consume_classic("hint",ClassicCatalog.new(2).get_level(55).solution[0],token,b,s.last_snapshot),"Classic hint")
	var a:=Attempt.new()
	a.reset(54)
	var id:String=a.model.ids()[0]
	check(s.consume_rush("eraser",Store.Inventory.ticket(s.last_snapshot.revision),Paid.snapshot(a),s.last_snapshot,54,id),"Rush eraser")
	s.rush_clock.release()
	var path:String=s.directory.path_join(Store.SLOTS[s.inspect().active])
	var row=JSON.parse_string(FileAccess.get_file_as_string(path))
	match field:
		"text": row.checkpoint.geometry="2"
		"classic": row.checkpoint.geometry=17
		"rush": row.inventory.rush_use.board.geometry=17
		"missing": row.inventory.rush_use.board.erase("geometry")
		"catalog": row.checkpoint.catalog=ClassicState.CATALOG_ID
		"binding": row.binding="0".repeat(64)
		"mix": row.geometry.rush=1
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify(row))
	f.close()
	var digest:=FileAccess.get_sha256(path)
	s.restore()
	check(s.spending_blocked and s.resume_rush().is_empty(),"reject "+field)
	check(not s.inventory_operation("buy","freeze",Store.Inventory.ticket(s.last_snapshot.revision)),"no debit")
	check(not s.save(55,510,s.last_snapshot) and FileAccess.get_sha256(path)==digest,"no publication "+field)
	check(Fixture.clean(s),"reject cleanup")

func run() -> void:
	root.size=Vector2i(405,720)
	dual(1,2)
	dual(2,1)
	dual(2,2)
	for name in ["text","classic","rush","missing","catalog","binding","mix"]: corrupt(name)
	for item in ["eraser","portal"]:
		for cleared in [54,55]: last_arrow(item,cleared)
	fault_cases()
	damaged()
	for item in Store.Inventory.ITEMS: await booster(item)
	print("K2 COMPAT ",checks," failures ",failures)
	quit(1 if failures else 0)
