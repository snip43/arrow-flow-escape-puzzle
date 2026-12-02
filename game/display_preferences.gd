extends "res://game/settings_store.gd"

const CHOICES := {"appearance":["dark","light","system"],"language":["ru","en","zh_CN"]}

func slot(i:int) -> String:
	return folder.path_join("display_%d.json" % i)

func defaults() -> Dictionary:
	return {"appearance":"dark","language":"ru"}

func valid(key:String,value:Variant) -> bool:
	return CHOICES.has(key) and value is String and value in CHOICES[key]
