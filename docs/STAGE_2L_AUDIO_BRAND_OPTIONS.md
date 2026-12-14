# ARROW FLOW · STAGE 2L · Выбор музыки и имени

**PENDING OWNER AUDIO & NAME DECISION** · 14 декабря 2026 · База `40aa492aa3dc9e780442f442f0a70bff5c5dc2dd`

**Мой выбор — Zigvia + M1 / C1 / R2.** Название объединяет зигзаг и путь. У меню и Rush общая протяжная мелодическая манера, в Classic остаются мягкие клавиши без ударных. Для более выраженного ритма попробуйте M2 / C2 / R1. Можно выбрать любую комбинацию и отдельно решить судьбу отбивок.

## Прослушивание

[Все восемь WAV в RomiQo Lab](https://drive.google.com/drive/folders/193Pz7WS53eXiwHCc1bwYmP-rsqTEfw9n) · стерео PCM 16 бит, 24 кГц · 20 946 564 байта. Для сравнения оставьте одну громкость плеера. В Rush обратите внимание на вторую половину фразы, в Classic — насколько легко удерживать внимание при повторе.

| Демо | BPM | Секунды | Байт | Характер |
|---|---:|---:|---:|---|
| [M1 · Меню · Afterglow](https://drive.google.com/file/d/1cRBptXY_9ZEYYK-LblMkWRVolxQa0FbY/view?usp=drivesdk) | 88 | 43,64 | 4 189 136 | Тёплый синтезатор, длинные аккорды, паузы в ритме |
| [M2 · Меню · Blue Orbit](https://drive.google.com/file/d/1EHKda_q1g53EGnmzQKmcNNcOrEu1nbnx/view?usp=drivesdk) | 96 | 40,00 | 3 840 044 | Мерцающее арпеджио, бас с синкопами |
| [C1 · Classic · Paper Lake](https://drive.google.com/file/d/1MXfqYSSafDD8Xg8vXeuNCOZxhtWssaWE/view?usp=drivesdk) | 72 | 26,67 | 2 560 044 | Мягкие клавиши без ударных, много воздуха |
| [C2 · Classic · Glass Garden](https://drive.google.com/file/d/1ux586rvxRQxy89-zlcQXbQqz7RKXmOAY/view?usp=drivesdk) | 90 | 42,67 | 4 096 044 | Короткие стеклянные ноты, ровное движение без барабанов |
| [R1 · Rush · Overdrive](https://drive.google.com/file/d/1_7TJ-CxUG3ReblMEpDh2Z00-b9v1JRF_/view?usp=drivesdk) | 120 | 32,00 | 3 072 044 | Прямой бит, пульсирующие октавы, пауза в конце фразы |
| [R2 · Rush · Slipstream](https://drive.google.com/file/d/1BLPTb1xCvGN4mFwr3qjgsRcgyuYn1XGu/view?usp=drivesdk) | 128 | 30,00 | 2 880 044 | Ломаный ритм и протяжная мелодия поверх баса |
| [W · Победа · Clear](https://drive.google.com/file/d/1meyHQUNdkZqHrVaUDMgHvelumnRRksga/view?usp=drivesdk) | — | 1,72 | 165 164 | Восходящие колокольчики с аккордом |
| [L · Проигрыш · Retry](https://drive.google.com/file/d/1Lrudq2bYNspybGAAgj2bQM3ZxgB-suOf/view?usp=drivesdk) | — | 1,50 | 144 044 | Спокойный нисходящий ответ без тревожного сигнала |

**Происхождение.** Партитуры и синтез созданы в этой сессии для проекта. Мелодии и аккорды заданы нотами, тембры собраны из генераторов волн с огибающими, ударные — из изменения высоты и шума. Без вокала, чужих записей, лупов, библиотек сэмплов и покупок. Исходник остался в `build/stage2l/score.py`. Лицензия старых игровых файлов на эти демо автоматически не переносится.

**Звук.** Шесть циклов занимают целое число тактов, затухания и эхо переходят через границу. Прочитаны все PCM-кадры, перепад на стыке каждого цикла ниже 99-го процентиля соседних перепадов в пределах ±100 мс. Громкость музыки −20 LUFS, W −20,5, L −22. Максимальный пик −7,54 dBFS. Паузу может добавить сам плеер. Бесшовность на слух и баланс на телефоне требуют оценки владельца. Текущая победа D–F♯–A гармонически подходит, W и L опциональны.

**После выбора.** Предлагаю плавно смешивать режимы за 0,8 с по равномощной кривой, перед отбивкой приглушать фон на 4 дБ. Отправная точка для этих WAV — музыка −16 дБ, эффекты на прежних −6 дБ. Для регуляторов использовать существующие шины Music и SFX. Оставить старые переключатели и вибрацию в settings v1, численные уровни хранить отдельно в двух слотах с проверкой ревизии. При отсутствии новых данных брать прежнее усиление, выключенную музыку не включать. Смешивание в игре пока не проверялось.

## Имена

В первых двух вариантах общий образ направления и линии подходит Classic, Rush, Time Attack, Reverse, Mosaic с контурами реальных фото без шаблонов и Infinite. Для каждого имени проверены точные латинские написания в открытой выдаче и по доменам трёх магазинов. В таблице отмечены найденные совпадения и сходство. Произношение предложено для чтения вслух.

| Имя | RU / EN | Запоминаемость и ограничения |
|---|---|---|
| **Zigvia** | Зи́гвиа / ZIG-vee-uh | Короткое, Z рисует ход. В английском возможен вариант «вайа». Точного названия игры не нашёл. Общая первая часть с [ZigZag](https://play.google.com/store/apps/details?hl=ru&id=com.ketchapp.zigzaggame). |
| **Veclune** | Ве́клун / VEK-loon | Вектор и лунный свет. Легко прочесть по слогам, но возможна запись Veklune. Точной игры не нашёл. |
| Bendlit | Бе́ндлит / BEND-lit | Поворот светящейся линии. Коротко, стык согласных сложнее для RU. Смысл близок к [LIT: Bend the Light](https://store.steampowered.com/app/1190160/LIT_Bend_the_Light/). |
| Arrowsilk | Э́роусилк / AIR-oh-silk | Хорошо передаёт плавные линии, слабее передаёт скорость. [ARROWSILK LIMITED](https://find-and-update.company-information.service.gov.uk/company/01959071) — прежнее имя компании. |
| Zigloft | Зи́глофт / ZIG-loft | Легко повторить, но окончание напоминает [Gameloft](https://play.google.com/store/apps/developer?hl=en&id=Gameloft+SE). |
| Ziglume | Зи́глюм / ZIG-loom | Яркий световой образ. Точное слово уже используется [для светильников](https://promotionalwears.com/ziglume-personalized-rechargeable-metal-table-lamp). |
| Vectwist | Ве́ктвист / VEK-twist | Вектор и поворот, труднее произнести. Есть [упоминание анонса игры](https://firstsited.com/launch/z01jgz3f/unwind-frontier-android-game-studio) у стороннего каталога. |
| Arrova | Арро́ва / uh-ROH-vuh | Звучное, но точное основное имя у [Arrova: Color Arrow Puzzle](https://play.google.com/store/apps/details?id=com.kouidev.arrova). Есть и [японский индекс знаков](https://patent-i.com/tm/mark/0037662/). |
| Arrowix | Э́роуикс / AIR-oh-iks | Хорошая ассоциация со стрелками. Точное совпадение в [Google Play](https://play.google.com/store/apps/details?id=com.hideseek.arrowix), такое же основное имя в [App Store](https://apps.apple.com/es/app/arrowix-arrow-escape-puzzle/id6837695797). |
| Neon Escape | Нео́н Эске́йп / NEE-on es-KAYP | Понятное, общее и привязано к неону. [Точное название в Google Play](https://play.google.com/store/apps/details?id=com.aone.neonescape) и [вариант с подзаголовком в App Store](https://apps.apple.com/ro/app/neon-escape-endless-run/id6794699039). |

**Пределы поиска на 14.12.2026.** В индексируемых страницах RuStore точных совпадений по десяти строкам не обнаружил. Есть жанрово близкие [«Стрелки: Найди Выход»](https://www.rustore.ru/catalog/app/ru.arrowescape.neon). Региональные и внутренние выдачи магазинов охвачены частично. Дополнительно проверены варианты Zig Via, Зигвиа, Зигвия, Veklune и Веклун. Поиск по индексируемым страницам ведомств не подтверждает правовую доступность. [Роспатент](https://rospatent.gov.ru/ru/faq/gde-samostoyatelno-provesti-poisk-tovarnyh-znakov-v-internete) и ФИПС не вернули прямую выдачу, [WIPO](https://branddb.wipo.int/) запросила проверку, [TMview](https://www.tmdn.org/tmview/) и [USPTO](https://tmsearch.uspto.gov/) не отдали результаты через доступный интерфейс. Полная проверка сходных знаков по целевым странам остаётся открытой.

**Знак после выбора.** Для Zigvia — один штрих Z со стрелкой на выходе, для Veclune — разомкнутая дуга с V. Оба направления допускают прозрачную векторную основу для Dark Neon и Pure White. Логотип не создавался.

## Хранение

Оригиналы в `build/stage2l/`, SHA-256 и измерения в `selection.json`. Все восемь облачных копий сверены по размеру и SHA-256. На C: было 3,45 ГиБ, тяжёлые операции исключены. Короткие WAV подготовлены по одному в памяти. Удалён только временный рендер `build/stage2l/draft_80bpm.wav` за пределами лимита длительности, 4 608 044 байта. При очистке свободное место выросло на 4 612 096 байт до 3,39 ГиБ.

Игра и её ресурсы остались на 0.1.2 (3). Сборок, запусков на устройствах и повторов прежних тестов не было. Отдельная проверка аварийного восстановления оплаченного параллельного Rush на Android остаётся PENDING. Внедрение ждёт решения владельца.
