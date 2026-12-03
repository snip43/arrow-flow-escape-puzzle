extends "res://game/settings_store.gd"

func slot(i:int) -> String:
	return folder.path_join("last_campaign_%d.json" % i)

func defaults() -> Dictionary:
	return {"mode":"classic"}

func valid(key:String,value:Variant) -> bool:
	return key=="mode" and value in ["classic","rush"]

