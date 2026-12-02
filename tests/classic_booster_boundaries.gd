extends "res://tests/stage_1e_4a_2.gd"

func run() -> void:
	start_board()
	var g=app.game
	# A legal model with no exit, isolated from the immutable solvable catalogue.
	check(g.model.load_level(Vector2i(4,1),{
		"east":[Vector2i(0,0),Vector2i(1,0)],
		"west":[Vector2i(3,0),Vector2i(2,0)]}),"construct mutually blocked QA board")
	app.open_boosters()
	var before:=store.last_snapshot.duplicate(true)
	for item in ["hint","portal"]:
		check(g.free_target()=="" and app.boosters.buttons[item].disabled,"no eligible "+item)
		app.select_booster(item)
		check(store.last_snapshot==before and app.boosters.visible,"no stock or coin loss without target")
	app.booster_back()
	end_board()
	for balance in [Store.Economy.LIMIT-2,Store.Economy.LIMIT]:
		start_board(1,balance)
		g=app.game
		var order: Array=app.catalog.get_level(2).solution
		for i in order.size()-1:
			g.move(order[i])
			g.animation.custom_step(5)
		choose("portal")
		check(store.last_snapshot.coins==Store.Economy.LIMIT and store.last_snapshot.checkpoint.assist.reward==Store.Economy.LIMIT-balance,"capped base reward")
		mount()
		g=app.game
		check(g.complete.visible and g.reward_ticket==g.generation,"cold terminal receipt")
		g.next_level()
		check(g.level_id==3 and not store.last_snapshot.has("checkpoint") and store.last_snapshot.count==2,"Next clears completed receipt")
		check(store.last_snapshot.coins==Store.Economy.LIMIT and store.last_snapshot.inventory.stock.portal==0,"Next keeps stock and capped wallet")
		end_board()
	print("Classic boundaries: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
