extends RefCounted

const BoosterText := preload("res://ui/rush_text.gd")
# Stable source messages also serve as the English translation.
const MESSAGES := {
	"Wait for movement to finish":["Дождитесь окончания движения","请等待移动结束"],
	"Rush boosts":["Спецбустеры","特殊道具"], "Shared":["Общие","通用"],
	"+%d coins":["+%d монет","+%d 金币"],
	"Achievements":["Достижения","成就"],
	"Level %d":["Уровень %d","第 %d 关"],
	"Clear the board by tapping arrows with a free path.":["Нажимайте на стрелки со свободным путём, чтобы очистить поле.","点击前方没有障碍的箭头，清空棋盘。"],
	"Restart this level?":["Начать уровень заново?","重新开始本关？"],
	"Progress in this attempt and active effects will be lost. Spent coins and boosters will not be refunded.":["Прогресс этой попытки и активные эффекты будут потеряны. Потраченные монеты и бустеры не вернутся.","本次进度和生效中的道具将丢失。已消耗的金币和道具不会返还。"],
	"Cancel":["Отмена","取消"],
	"Start over":["Начать заново","重新开始"],
	"Earned %d of 21":["Получено %d из 21","已获得 %d / 21"],
	"Win streaks":["Победы подряд","当前连胜"],
	"Days in a row":["Дней подряд","连续登录天数"],
	"Expert":["Эксперт","专家"], "Very hard":["Очень сложно","非常困难"],
	"Need %d more coins":["Не хватает %d монет","还差 %d 枚金币"],
	"Buy · %d":["Купить · %d","购买 · %d"], "Apply":["Применить","使用"],
	"Reward already collected":["Награда уже получена","奖励已领取"],
	"Buy":["Купить","购买"], "All":["Все","全部"], "Choose level":["Выбрать уровень","选择关卡"],
	"Continue · Level %d":["Продолжить · Уровень %d","继续 · 第 %d 关"],
	"Clear arrows between patrol passes.":["Выпускайте стрелки, пока путь свободен от патруля.","趁巡逻箭头经过后移出箭头。"],
	"Level cleared!":["Уровень пройден!","关卡完成！"], "Out of lives":["Жизни закончились","生命耗尽"],
	"Next level":["Следующий уровень","下一关"], "Level":["Уровень","关卡"], "Main menu":["Главное меню","主菜单"],
	"Continue with video · soon":["Продолжить за видео · скоро","观看视频继续 · 即将推出"], "Version":["Версия","版本"],
	"Best streak":["Лучшая серия","最佳连胜"],
	"Home":["Главная","主页"], "Time Attack":["На время","限时"],
	"Mosaic":["Мозаика","马赛克"], "Infinite":["Бесконечный","无限"],
	"Coming soon":["Скоро","即将推出"], "+100 Coins · Video soon":["+100 монет · Видео скоро","+100 金币 · 视频即将推出"],
	"Hint not purchased. Please retry.":["Не удалось купить подсказку. Повторите попытку.","未能购买提示，请重试。"],
	"Continue not purchased. Please retry.":["Не удалось купить продолжение. Повторите попытку.","未能购买继续机会，请重试。"],
	"Return to Levels. An unfinished board starts over on re-entry.":["Вернуться к уровням. Незавершённое поле начнётся заново.","返回关卡列表。再次进入时将重新开始未完成的关卡。"],
	"Return to the menu. An unfinished board starts over on re-entry.":["Вернуться в меню. Незавершённое поле начнётся заново.","返回主菜单。再次进入时将重新开始未完成的关卡。"],
	"Balance · %d":["Монеты · %d","余额 · %d"], "%s · %d Coins. Balance %d.":["%s · %d Coins. На счёте %d.","%s · %d Coins。余额 %d。"],
	"%s · 0   Buy…":["%s · 0   Купить…","%s · 0   购买…"],
	"Shield triggered. This exit is protected.":["Щит сработал. Выход защищён до конца.","护盾已触发，本次离场受到保护。"],
	"Shield ready":["Щит готов","护盾就绪"],"Exit protected":["Выход защищён","离场受保护"],
	"%s · %d s":["%s · %d с","%s · %d 秒"], "❄  %d s":["❄  %d с","❄  %d 秒"],"½×  %d s":["½×  %d с","½×  %d 秒"],
	"Application could not be confirmed.":["Применение не подтверждено.","使用未能确认。"],
	"Purchase could not be confirmed.":["Покупка не подтверждена.","购买未能确认。"],
	"Win not saved. Try leaving again.":["Не удалось записать победу. Повторите выход.","胜利未能保存，请再次退出。"],
	"Action not saved. Try again.":["Действие не сохранено. Попробуйте ещё раз.","操作未保存，请重试。"],
	"Paid attempt unavailable. Reopen the game.":["Оплаченное состояние недоступно. Откройте игру заново.","付费挑战不可用，请重新打开游戏。"],
	"Choose an arrow to erase":["Выберите стрелку для ластика","请选择要擦除的箭头"],
	"Progress could not be saved. Stay and retry.":["Не удалось сохранить прогресс. Останьтесь и повторите.","无法保存进度，请留下并重试。"],
	"Move not saved. Retry your move.":["Ход не сохранён. Повторите ход.","移动未保存，请重试。"],
	"Board still saved. Retry Back or Restart.":["Поле по-прежнему сохранено. Повторите выход или перезапуск.","棋盘仍已保存，请再次返回或重试。"],
	"Save changed. Reopen before spending.":["Сохранение изменилось. Перезапустите игру перед покупкой.","存档已更改，请重启后再购买。"],
	"Save changed. Reopen the game before spending.":["Сохранение изменилось. Откройте игру заново перед покупкой.","存档已更改，请重新打开游戏后再购买。"],
	"Save unconfirmed. Reopen before spending.":["Запись не подтверждена. Перезапустите игру.","存档未确认，请重启游戏。"],
	"Rush move committed. Reopen to restore it.":["Ход Rush сохранён. Откройте игру заново.","Rush 移动已保存，请重启以恢复。"],
	"Rush time could not be verified. Spending is paused.":["Время Rush не подтверждено. Покупки приостановлены.","Rush 时间未能确认，购买已暂停。"],
	"Sticker progress could not be saved.":["Не удалось сохранить стикеры.","贴纸进度未能保存。"],
	"   ·   Perfect +%d":["   ·   Без ошибок +%d","   ·   完美 +%d"],
	"Easy":["Легко","简单"], "Normal":["Средне","普通"], "Hard":["Сложно","困难"],
	"Play":["Играть","开始"], "Continue":["Продолжить","继续"], "Levels":["Уровни","关卡"],
	"Settings":["Настройки","设置"], "Back":["Назад","返回"], "Stay":["Остаться","留下"],
	"Leave":["Выйти","离开"], "Exit":["Выйти","退出"], "Restart":["Заново","重新开始"],
	"Music":["Музыка","音乐"], "Sound effects":["Эффекты","音效"], "Vibration":["Вибрация","振动"],
	"On":["Вкл.","开"], "Off":["Выкл.","关"], "Theme":["Оформление","主题"], "Language":["Язык","语言"],
	"Dark":["Тёмное","深色"], "Light":["Светлое","浅色"], "System":["Системное","跟随系统"],
	"Boosters":["Бустеры","道具"], "Classic boosters":["Бустеры Classic","经典道具"],
	"Open":["Доступен","可玩"], "Locked":["Закрыт","未解锁"], "Cleared":["Пройден","已完成"],
	"Replay levels":["Повторить уровни","重玩关卡"], "Replay":["Повторить","重玩"],
	"Rush levels":["Уровни Rush","Rush 关卡"], "Next board":["Дальше","下一关"],
	"Retry save":["Повторить запись","重试保存"], "Could not save settings. Try again.":["Не удалось сохранить настройки. Попробуйте ещё раз.","无法保存设置，请重试。"],
	"LEVEL COMPLETE":["УРОВЕНЬ ПРОЙДЕН","关卡完成"], "ALL LEVELS COMPLETE":["ВСЕ УРОВНИ ПРОЙДЕНЫ","全部关卡完成"],
	"NEXT LEVEL":["ДАЛЬШЕ","下一关"], "OUT OF LIVES":["ЖИЗНИ ЗАКОНЧИЛИСЬ","生命已耗尽"],
	"Tap an arrow with a clear path to the edge.\nClear every arrow to finish.":["Нажмите на стрелку со свободным выходом.\nУберите все стрелки с поля.","点击前方畅通的箭头。\n移走所有箭头即可过关。"],
	"Choose an unlocked board.":["Выберите доступный уровень.","请选择已解锁的关卡。"],
	"Clear each board between patrol passes.\nPaid attempts resume after a restart.":["Уберите все стрелки между проходами патруля.\nОплаченная попытка продолжится после перезапуска.","趁巡逻箭头经过后清空棋盘。\n重启后可继续已付费的挑战。"],
	"Rush complete. Replay any board.":["Все уровни Rush пройдены. Можно играть снова.","Rush 全部完成，可重玩任意关卡。"],
	"Rush catalog unavailable.":["Каталог Rush недоступен.","Rush 关卡目录不可用。"],
	"Wait for the red arrow to pass.":["Дождитесь, пока пройдёт красная стрелка.","请等待红色箭头通过。"],
	"Tap the straight up arrow when the top lane is clear.":["Когда верхний путь свободен, нажмите на стрелку вверх.","上方路线畅通时，点击朝上的直箭头。"],
	"Follow each tip. Check its path and time the tail.":["Следите за остриём и дайте хвосту выйти.","沿箭头方向查看路线，为箭尾留出时间。"],
	"Path blocked. Clear the arrow in front.":["Путь закрыт. Сначала уберите стрелку впереди.","路线受阻，请先移走前方的箭头。"],
	"Patrol hit. Wait for the red arrow to pass.":["Столкновение. Подождите, пока пройдёт патруль.","撞上巡逻箭头，请等它通过。"],
	"Rush complete · All boards cleared":["Все уровни Rush пройдены","Rush 全部通关"],
	"Progress could not be saved. Retry to unlock.":["Не удалось сохранить прогресс. Повторите запись.","进度未能保存，请重试解锁。"],
	"Exit Arrow Flow?":["Выйти из игры?","退出游戏？"], "Leave this attempt?":["Покинуть эту попытку?","离开本次挑战？"],
	"Leaving clears this paid attempt. Spent Coins are not refunded.":["При выходе оплаченная попытка завершится. Потраченные Coins не вернутся.","离开会清除已付费的本次挑战，所用金币不予返还。"],
	"Not enough coins":["Недостаточно монет","金币不足"], "Already cleared":["Уже пройден","已完成"],
	"Restart for free to try again.":["Попробуйте ещё раз бесплатно.","可免费重新挑战。"],
	"%d / 100 completed":["Пройдено %d / 100","已完成 %d / 100"], "%d / %d completed":["Пройдено %d / %d","已完成 %d / %d"],
	"%s · Level %d":["%s · Уровень %d","%s · 第 %d 关"], "%s · Board %d":["%s · Поле %d","%s · 第 %d 关"],
	"Board %d     ·     %s":["Поле %d     ·     %s","第 %d 关     ·     %s"],
	"Board %d / %d    ·    %d / %d cleared":["Поле %d / %d   ·   Убрано %d / %d","第 %d / %d 关   ·   已移出 %d / %d"],
	"Board cleared · Board %d unlocked":["Пройдено · Открыто поле %d","通关 · 已解锁第 %d 关"],
	"%d / %d cleared":["Убрано %d / %d","已移出 %d / %d"], "LEVEL %d":["УРОВЕНЬ %d","第 %d 关"],
	"Lives %d/%d":["Жизни %d/%d","生命 %d/%d"], "%d / 3 lives":["Жизни %d / 3","生命 %d / 3"],
	"Continue · %d":["Продолжить · %d","继续 · %d"], "Hint · %d":["Подсказка · %d","提示 · %d"],
	"Resume this board with %d life.":["Продолжите с %d жизнью.","以 %d 条生命继续。"],
	"Replay · Board 1":["Повторить · Поле 1","重玩 · 第 1 关"], "Out of lives. ":["Жизни закончились. ","生命已耗尽。"],
	"Tutorial":["Обучение","教学"], "Newer save format. Saving is paused.":["Обнаружен более новый формат. Запись приостановлена.","存档版本较新，已暂停写入。"],
	"Save damaged. Starting a fresh campaign.":["Сохранение повреждено. Начата новая кампания.","存档损坏，已开始新游戏。"],
	"Recovered an earlier campaign save.":["Восстановлено предыдущее сохранение.","已恢复较早的存档。"],
	"Conflicting saves. Using the lower progress.":["Конфликт сохранений. Использован меньший прогресс.","存档冲突，已采用较低进度。"],
	"Save unavailable. Saving is paused.":["Сохранение недоступно. Запись приостановлена.","存档不可用，已暂停写入。"],
	"Save revision limit reached. Saving is paused.":["Достигнут предел версий сохранения.","存档版本数已达上限。"],
	"Progress in memory only. Save will retry.":["Прогресс в памяти. Запись повторится.","进度仅在内存中，将重试保存。"],
}
static var catalogs:Array[Translation] = []

static func install(locale:String) -> void:
	if catalogs.is_empty():
		for lang in ["ru","en","zh_CN"]:
			var catalog := Translation.new()
			catalog.locale = lang
			# Reverse is also a booster, with a different Russian name.
			catalog.add_message("HomeReverse",{"ru":"Наоборот","en":"Reverse","zh_CN":"反向"}[lang])
			for key in MESSAGES:
				var result:String = key if lang == "en" else MESSAGES[key][0 if lang=="ru" else 1]
				catalog.add_message(key,result)
				catalog.add_message(MESSAGES[key][0],result)
			for key in BoosterText.STRINGS:
				for source in BoosterText.STRINGS[key]:
					catalog.add_message(source,BoosterText.label(key,lang))
			TranslationServer.add_translation(catalog)
			catalogs.append(catalog)
	if TranslationServer.get_locale() != locale: TranslationServer.set_locale(locale)
	ProjectSettings.set_setting("arrow_flow/language",locale)
