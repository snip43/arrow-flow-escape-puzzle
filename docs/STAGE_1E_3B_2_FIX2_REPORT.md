# STAGE 1E.3B.2 FIX2

**Gate B пройден.** Итоговый APK установился поверх Gate A. После обновления сохранены байты Classic, Rush и настроек, оплаченная подсказка, ревизия 3 и 25 Coins. После отмены выхода попытка сохранилась. После подтверждения удалён только её checkpoint, остаток Coins сохранился. [Исходники eecbc0cb0](https://github.com/snip43/arrow-flow-escape-puzzle/commit/eecbc0cb07a241f965ce1ee254cb71467acbab84) · [Сводка Gate B](diagnostics/stage_1e_3b_2_fix2/acceptance.json) · [Сравнение обновления](diagnostics/stage_1e_3b_2_fix2/update.json)

### Проверки одной финальной сборки

| Проверка | Результат и доказательства |
|---|---|
| Android, API 34, x86_64 | На одном APK прошли все семь частей матрицы. 30/30 пересозданий Activity, 15 из них во время screenrecord, 20/20 холодных запусков, 30/30 Home/Return. Отдельно прошли оплаченные Hint и Continue, смена темы и смерть процесса в фоне. За время матрицы зарегистрировано 0 нативных сбоев и 0 ANR приложения. [Матрица](diagnostics/stage_1e_3b_2_fix2/matrix.jsonl) · [PID, Activity и причины завершения](diagnostics/stage_1e_3b_2_fix2/lifecycle.json) |
| Реальный Android-ввод | На AVD пройдены 18 контрольных состояний, включая отменённый и завершённый системные жесты, быстрый двойной Back, выход на Launcher, прокрутку с центра карточки и последующий одиночный tap. Встроенный класс Android не перезапустил процесс после штатного выхода. [Действия и PID](diagnostics/stage_1e_3b_2_fix2/navigation.json) · [Прокрутка](screenshots/stage_1e_3b_2_fix2/05-classic-list-scrolled.png) · [Отмена жеста](screenshots/stage_1e_3b_2_fix2/09-edge-canceled.png) |
| Настольная регрессия | 6 375 проверок в исходных 13 наборах, 0 провалов. Набор обратной связи вырос с 42 до 55 проверок. Ещё 64 проверок FIX2 в headless, 82 в графическом запуске со съёмкой. [Логи FIX2](diagnostics/stage_1e_3b_2_fix2/fix2.log) · [Графический запуск](diagnostics/stage_1e_3b_2_fix2/fix2-visual.log) |
| Сохранения и оплата | 26 реальных принудительных завершений Godot. Для каждой границы проведены два независимых чтения состояния. Прошли тесты публикации Rush, процессов Classic и настроек. [Hint](diagnostics/stage_1e_3b_2_fix2/paid-hint.json) · [Continue](diagnostics/stage_1e_3b_2_fix2/paid-continue.json) · [Межпроцессные проверки](diagnostics/stage_1e_3b_2_fix2/relaunch.txt) |
| Звук | 15 проверок WASAPI. Записаны последовательности событий первого и повторного прохождений, значения кошелька и вызовы вибрации при разных параметрах. [Микшер](diagnostics/stage_1e_3b_2_fix2/mix.log) · [События обратной связи](diagnostics/stage_1e_3b_2_fix2/1e_3a.log) |
| Доказательства | 39 оригинальных PNG. Две экранные записи пересоздания Activity и отдельный ролик коллизии. [Кадры и записи](screenshots/stage_1e_3b_2_fix2/) · [Размеры и SHA-256 PNG](diagnostics/stage_1e_3b_2_fix2/screenshots.json) · [Все 12 окон и измерения опасных фаз](diagnostics/stage_1e_3b_2_fix2/patrol.json) |

В заключительном тесте два отпускания Back пришли с интервалом 49 мс. Обработчик AndroidX зарегистрировал один переход и подавил второе событие через 47 мс. Оба прямых жеста с края были разрешены SystemUI при скрытых панелях. При штатном выходе процесс с PID 18978 завершился, Launcher получил фокус, число новых запусков игры составило 0. [Журнал ввода](diagnostics/stage_1e_3b_2_fix2/navigation.json) · [Системный callback в APK](diagnostics/stage_1e_3b_2_fix2/back-manifest.txt)

Минимальное измеренное свободное место на C во время финального прогона — 47 830 925 312 байт (44,5 ГиБ), порог остановки — 15 ГиБ.

### APK и аппаратная приёмка

`build/android/arrow-flow-debug.apk`, 54 480 776 байт, SHA-256 `95ec04ceb834cc9d5e41b0d914b31419bb38c00bedb5540645846db5b72ce419`. Пакет `com.romiqolab.arrowflow`, versionName 0.1.0, versionCode 1, min/target/compile SDK 21/34/34. Обе архитектуры arm64-v8a и x86_64. Подписи v1/v2/v3, SHA-256 сертификата `5e7e6b4bc0f4afa01b0260f2e0323f7a6aa2073e366e162b834dc7fa427e3c45`. Единственное разрешение — VIBRATE. Каталог 100 Classic-уровней, экономика, solver, хранилища и модель профиля совпали с принятой базой по Git blob. [Манифест](diagnostics/stage_1e_3b_2_fix2/package.txt) · [Подпись](diagnostics/stage_1e_3b_2_fix2/signature.txt) · [Входные файлы сборки](diagnostics/stage_1e_3b_2_fix2/build-inputs.json)

Авторизованный физический телефон не был подключён. На ARM64 остаётся проверить системные Back и жест, свайп по карточке, три патруля, звук и тактильный отклик, Classic/Rush, Coins, сохранения и Home/Return.

Для локального возврата сохранён APK Gate A `build/resume472/B-integrated-gate-a.apk` с SHA-256 `4a71fe2ec33641c38cc078f76a62a59497b1d02be62b61c4a295d9a83bc71dc8`. Более ранний контрольный APK находится в `build/fix1/recovery-final.apk`. Испытанный путь обновления на AVD — от Gate A к FIX2. Для обратной установки на телефоне сначала сохраните резервную копию профиля и проверьте её с APK Gate A на отдельном тестовом устройстве.

Основа FIX2 — [опубликованный Gate A](https://github.com/snip43/arrow-flow-escape-puzzle/commit/75613417b8fb28276a1d90bca2b9693675247527). Игра использует Godot 4.3 Standard, GL Compatibility и проектный Android-класс. Выбор движка после испытаний Godot 4.7.2 с API 24 описан в [отчёте Gate M](STAGE_ENGINE_MIGRATION_REPORT.md).

## Системный Back

AndroidX Activity 1.8.1 из шаблона Godot передаёт завершённый жест и кнопку в один обработчик GodotFragment. В манифесте включён системный callback Android 13+. На Android игровой экран получает уведомление движка о возврате. На настольной системе ту же команду даёт Escape. Android-класс объединяет близкие события до передачи в очередь рендеринга. Интервал составляет два системных интервала двойного нажатия, на тестовом Android 14 это 600 мс. [Android-класс](../tools/android/GodotApp.java) · [Маршрутизация](../ui/app.gd)

При исходной конфигурации Godot тестовый Android 14 подавлял боковой жест, пока системная панель была скрыта. После показа панели тот же жест сработал. На Android 12+ проект теперь задаёт стандартное поведение системных жестов. Если Android показал панели, приложение возвращает исходный размер поля после короткой паузы. Проверка считывает решение SystemUI для каждого жеста, состояние экрана, пиксели у верхнего и нижнего краёв и PID. [Параметры WindowInsetsController](https://developer.android.com/reference/android/view/WindowInsetsController#BEHAVIOR_DEFAULT) · [Политика жестов Android 14](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-14.0.0_r1/packages/SystemUI/shared/src/com/android/systemui/shared/system/QuickStepContract.java) · [Сравнение прогонов](diagnostics/stage_1e_3b_2_fix2/system-gestures.json)

| Исходный экран | Результат |
|---|---|
| Корневое меню | Подтверждение выхода. Stay или системный Back возвращают в игру. Exit завершает игру после проверки сохранения |
| Settings | Открывается исходный экран Classic или Rush, продолжается приостановленное движение |
| Classic Levels, Rush Levels, хаб Rush | Переход на главный экран Classic, в хаб Rush или на главный экран соответственно |
| Активная доска | Возврат к месту входа. Для оплаченного Classic видны предупреждение об утрате попытки и две кнопки. До подтверждения кошелёк и checkpoint сохраняются |
| Победа или поражение | Выбор уровней соответствующего режима. Для оплаченной попытки действует тот же порядок подтверждения |
| Покупка в процессе | Back оставляет игрока на доске. Устаревший ввод покупки отбрасывается |

## Списки уровней

Оба списка используют одну сцену ScrollContainer. Карточки пропускают событие к контейнеру. После смещения в 18 единиц игровой разметки Godot начинает прокрутку, отменяет нажатие дочерней кнопки и обрабатывает инерцию. Подписи не перехватывают указатель. Три обычные карточки Rush помещаются на экране. Отдельная тестовая фикстура уменьшает высоту того же списка до 230 единиц и проверяет обе границы. В тесте передаются реальные события ввода через Viewport и Input. [Общая сцена](../scenes/level_scroll.tscn) · [Тесты ввода](../tests/stage_1e_3b_2_fix2.gd) · [Обработка ScrollContainer в Godot 4.3](https://github.com/godotengine/godot/blob/4.3-stable/scene/gui/scroll_container.cpp)

## Патруль

Изменена длина тела в клетках. Скорость постоянна на прямых и скруглениях. Рендер и столкновения используют прежнюю геометрию сегментов и наконечников. Доля опасных фаз ниже рассчитана запуском каждой допустимой стрелки в 96 равноотстоящих фазах одного круга. Измеряется контакт до полного выхода хвоста. Это воспроизводимая оценка геометрии. Субъективная сложность на игроках не измерялась.

| Доска | Длина до → после, клеток | Круг, с | Скорость, клеток/с | Опасные фазы до → после |
|---|---:|---:|---:|---:|
| 1 | 1,25 → 2,0 | 12 | 1,9213 | 29/288 → 39/288 |
| 2 | 1,50 → 2,5 | 8 | 3,3820 | 44/384 → 58/384 |
| 3 | 1,65 → 3,0 | 5 | 6,2112 | 72/480 → 94/480 |

Подтверждённые окна ниже указаны в тиках от начала попытки, 120 тиков на секунду. Ширина каждого интервала составляет 0,5 с. Проверка покрывает промежутки между выборками консервативным запасом на движение полного тела и поворот наконечника. Решение на 30, 60 и 120 FPS даёт один и тот же набор времён запуска и сохраняет три жизни.

| Доска | Интервалы безопасного запуска по порядку ходов |
|---|---|
| 1 | A 210–270, B 517–577, C 684–744 |
| 2 | A 120–180, B 322–382, C 489–549, D 836–896 |
| 3 | A 0–60, B 130–190, C 290–350, D 439–499, E 673–733 |

При столкновении с патрулём запись показывает возврат всей стрелки A на доску и переход с трёх жизней на две. MP4 получен из 107 кадров Godot в 540×960 при 30 FPS. [Доска 1](screenshots/stage_1e_3b_2_fix2/rush-board-1.png) · [Доска 2](screenshots/stage_1e_3b_2_fix2/rush-board-2.png) · [Доска 3](screenshots/stage_1e_3b_2_fix2/rush-board-3.png) · [Запись столкновения](screenshots/stage_1e_3b_2_fix2/rush-collision.mp4)

## Повторное прохождение Classic

Для подтверждённых действий на повторе игра воспроизводит click, exit, blocked и victory. Звук reward привязан к фактическому начислению. Номер поколения и объект текущей доски защищают от повторного callback. Replay, отключение каждого параметра, холодное восстановление оплаченной попытки, откат незафиксированного действия, первый clear и повторные события проверены отдельно. Проверка драйвера WASAPI дополняет журнал обратной связи. [Тест звука, вибрации и экономики](../tests/stage_1e_3a.gd) · [Проверка микшера](../tests/mix_stage_1e_3a.gd)

## Воспроизведение

Команды выполняются из корня проекта с Godot 4.3 и Android SDK 34. Для проверки обновления на выделенном ArrowFlow1F1 установлен APK Gate A и подготовлен синтетический профиль с оплаченной Hint, открытой второй доской Rush и настройками. Сценарий архивирования перемещает тестовые слоты внутри хранилища AVD и сверяет их хеши. Для каждого запуска используется новый каталог результатов.

Для подготовки такого профиля в игре пройти первую доску Rush, изменить настройку, завершить обучение Classic и на уровне 2 после первого успешного хода купить Hint. На новой рабочей копии переменная `$editor` указывает на установленный Godot 4.3 Standard, `JAVA_HOME` — на JDK 17. Параметры `-GradleHome` и `-GradleDistribution` в примере используют локальный кэш и официальный ZIP. Оба параметра необязательны.

```powershell
$editor = (Resolve-Path build/fix1/editor/Godot_v4.3-stable_win64_console.exe).Path
$adb = Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe'
$apk = 'build/android/arrow-flow-debug.apk'
.\tools\export_android_debug.ps1 -Godot $editor -GradleHome (Resolve-Path build/fix1/factory-gradle) -GradleDistribution (Resolve-Path build/fix1/gradle-8.2-bin.zip)
python -B tests/android_stage_1e_3b_2_fix2.py upgrade --adb $adb --serial 127.0.0.1:5595 --server-port 5047 --previous 4a71fe2ec33641c38cc078f76a62a59497b1d02be62b61c4a295d9a83bc71dc8 --apk $apk --output build/verify-fix2-upgrade
python -B tests/archive_android_qa_profile.py --adb $adb --serial 127.0.0.1:5595 --server-port 5047 --manifest-dir build/verify-fix2-backups
python -B tests/android_activity_gate.py --adb $adb --serial 127.0.0.1:5595 --server-port 5047 --apk $apk --paid-back-confirmation --output build/verify-fix2-matrix
python -B tests/audit_android_activity_gate.py build/verify-fix2-matrix $apk
python -B tests/archive_android_qa_profile.py --adb $adb --serial 127.0.0.1:5595 --server-port 5047 --manifest-dir build/verify-fix2-backups
python -B tests/android_stage_1e_3b_2_fix2.py navigation --adb $adb --serial 127.0.0.1:5595 --server-port 5047 --apk $apk --output build/verify-fix2-navigation
.\tests\run_stage_1e_3b_2_desktop.ps1 -GodotConsole $editor -RunName verify-fix2
& $editor --headless --path . --script res://tests/stage_1e_3b_2_fix2.gd
& $editor --path . --resolution 540x960 --fixed-fps 60 --script res://tests/stage_1e_3b_2_fix2.gd -- --capture
& $editor --path . --resolution 540x960 --fixed-fps 30 --write-movie build/rush-collision.avi --script res://tests/stage_1e_3b_2_fix2.gd -- --collision-clip
```
