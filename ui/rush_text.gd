extends RefCounted

const STRINGS := {
	"video_coins_pending":["100 Coins за видео · скоро","100 Coins for a video · coming soon","观看视频获得 100 Coins · 即将推出"],
	"video_item_pending":["1 за видео · скоро","1 for a video · coming soon","观看视频获得 1 个 · 即将推出"],
	"shop":["Магазин","Shop","商店"],
	"shop_common":["Общие бустеры","Shared boosters","通用道具"],
	"shop_rush":["Бустеры Rush","Rush boosters","Rush 道具"],
	"shop_count":["В запасе · %d","Owned · %d","持有 · %d"],
	"shop_limit":["Максимум 99","Maximum 99","上限 99"],
	"shop_short":["Мало монет","Not enough Coins","金币不足"],
	"shop_back":["Назад","Back","返回"],
	"shop_cancel":["Отмена","Cancel","取消"],
	"shop_question":["%s · 1 шт. за %d Coins\nСейчас в запасе · %d","%s · 1 for %d Coins\nCurrently owned · %d","%s · 1 件，价格 %d Coins\n当前持有 · %d"],
	"shop_confirm":["Купить за %d Coins","Buy for %d Coins","花 %d Coins 购买"],
	"shop_bought":["%s · добавлено в запас","%s · added to inventory","%s · 已加入库存"],
	"shop_failed":["Покупка недоступна. Проверьте сохранение.","Purchase unavailable. Check the save.","无法购买，请检查存档。"],
	"freeze":["Заморозка","Freeze","冻结"],
	"slow":["Замедление","Slow","减速"],
	"shield":["Щит","Shield","护盾"],
	"freeze_help":["Остановить патрули на 5 секунд","Freeze patrols for 5 seconds","冻结巡逻箭头 5 秒"],
	"slow_help":["Замедлить патрули вдвое на 15 секунд","Halve patrol speed for 15 seconds","巡逻箭头减速一半，持续 15 秒"],
	"shield_help":["Защитить от одного столкновения","Protect against one collision","抵挡一次碰撞"],
	"hint":["Лампочка","Hint","提示"],
	"portal":["Портал","Portal","传送门"],
	"eraser":["Ластик","Eraser","橡皮擦"],
	"hint_help":["Подсветить свободную стрелку на 5 секунд","Highlight an open arrow for 5 seconds","高亮可移出的箭头五秒"],
	"portal_help":["Запустить стрелку с безопасным полным выходом","Launch an arrow with a verified safe exit","发射能够安全离场的箭头"],
	"eraser_help":["Выберите стрелку, чтобы стереть её на месте","Choose an arrow to erase in place","选择要原地擦除的箭头"],
	"no_window":["Безопасный выход пока не найден. Подождите.","No safe exit found yet. Wait a moment.","暂未找到安全出口，请稍候。"],
	"hint_no_window":["Лампочка: подождите безопасного окна.","Hint: wait for a safe window.","提示：请等待安全时段。"],
	"portal_shield":["Портал недоступен с активным щитом","Portal unavailable while Shield is armed","护盾启用时不可使用传送门"],
	"finish_selection":["Выберите цель или отмените выбор, чтобы открыть бустеры","Choose a target or cancel to open boosters","请选择目标或取消后再打开道具"],
	"safe_now":["Можно запускать","Safe to launch","现在可以发射"],
	"hint_wait":["Безопасный момент через %.1f с","Safe window in %.1f s","%.1f 秒后可安全发射"],
	"hint_late":["Окно прошло. Следите за патрулём.","Window passed. Watch the patrol.","安全时段已过，请留意巡逻箭头。"],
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
