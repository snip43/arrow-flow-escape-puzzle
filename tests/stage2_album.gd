extends "res://tests/stage2_views.gd"

func screens() -> void:
	app.open_collection()
	var album=app.collection
	check(album.grid.get_child_count()==21,"all album IDs")
	for card in album.grid.get_children():
		var art=card.get_node("Art")
		check(art.texture.resource_path.ends_with("/"+str(card.name)+".png"),"specific sticker art "+str(card.name))
		check((art.material==null)==(str(card.name) in app.album.earned(app.album.values)),"locked state "+str(card.name))
	await shot("album")
	album.grid.get_node("classic_10").pressed.emit()
	check(album.detail.visible and "10" in album.detail_text.text,"condition on card press")
	await shot("sticker-detail")
	app.request_back()
	check(album.visible and album.layout.visible,"Back dismisses detail")
	album.scroll.scroll_vertical=album.scroll.get_v_scroll_bar().max_value
	await shot("daily")
	app.close_collection()

