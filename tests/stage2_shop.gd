extends "res://tests/stage2_views.gd"

func screens() -> void:
	app.open_shop()
	var shop=app.shop
	check(shop.cards.size()==9,"all nine SKUs")
	for item in shop.cards:
		check(shop.cards[item].get_node("Art").texture.resource_path.ends_with("/"+item+".png"),"provided art "+item)
	var before:Dictionary=store.last_snapshot.duplicate(true)
	await shot("shop")
	shop.cards.portal.pressed.emit()
	check(shop.item=="portal" and shop.detail_art.texture==shop.Art.booster("portal"),"real quote and art")
	await shot("portal")
	shop.back()
	check(store.last_snapshot==before,"cancel leaves inventory and money unchanged")
	shop.scroll.scroll_vertical=shop.scroll.get_v_scroll_bar().max_value
	await shot("rush-items")
	shop.back()

