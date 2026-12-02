extends RefCounted

const STRINGS := {
	"reverse":["Реверс","Reverse","反转"],
	"ghost":["Призрак","Ghost","幽灵"],
	"pulse":["Импульс","Pulse","脉冲"],
	"reverse_help":["Развернуть все патрули до следующего реверса","Reverse all patrols until reversed again","反转所有巡逻箭头的方向"],
	"ghost_help":["Выберите свободную стрелку для защищённого выхода","Choose a free arrow for a protected exit","选择一支可移出的箭头安全离场"],
	"pulse_help":["Убрать патрули на 10 секунд игры","Make patrols intangible for 10 seconds","让巡逻箭头消失 10 秒"],
	"returning":["Патрули возвращаются","Patrols returning","巡逻箭头即将返回"],
	"reversed":["Обратное направление","Patrols reversed","巡逻方向已反转"],
	"cancelled":["Выбор отменён","Selection cancelled","已取消选择"],
	"blocked":["Эта стрелка заблокирована","This arrow is blocked","该箭头被阻挡"],
	"shield_conflict":["Призрак недоступен при активном щите","Ghost is unavailable while Shield is armed","护盾启用时无法使用幽灵"],
	"timing_conflict":["Эффекты движения не совмещаются","Movement effects cannot be combined","移动效果无法叠加"],
}

static func label(key: String, locale := "") -> String:
	if locale.is_empty():
		locale=str(ProjectSettings.get_setting("arrow_flow/language","ru"))
	var language := locale.get_slice("_",0).get_slice("-",0)
	var index := 1 if language=="en" else (2 if language=="zh" else 0)
	return STRINGS[key][index]
