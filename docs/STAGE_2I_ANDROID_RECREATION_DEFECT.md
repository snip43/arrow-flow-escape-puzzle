# Gate 2I · повторный перезапуск процесса при замене Activity

Отдельно повторены случаи 27–30 на том же APK. Во всех четырёх новый процесс сохранился. При повторе 27-го случая PID сменился с 26226 на 26552. Обязательная непрерывная серия при первом проявлении дефекта прервалась. Сводный аудит сохранил отказ. [Отдельный диагностический прогон](diagnostics/stage2/completion/release/lifecycle-diagnostic/matrix.jsonl) · [Результат строгой проверки](diagnostics/stage2/completion/release/double-restart/full-audit.log).

**Статус — воспроизведён на Android 14 x86_64, ArrowFlow1F1.** При одной принудительной замене Activity из режима Rush Android запустил основной процесс дважды. Произошло это в 27-й проверке серии, при включённой записи экрана. Предыдущие 26 замен прошли. Установленный APK имеет SHA-256 `894fc34bb2a717b17904b4a18abf193013c1e39be8b339fbd14353069821dc28`. [Исход проверки](diagnostics/stage2/completion/release/double-restart/result.json) · [Полный журнал матрицы](diagnostics/stage2/completion/release/double-restart/matrix.jsonl).

| Время гостевой системы | Наблюдение |
|---|---|
| 10:31:00.760–00.980 | После подтверждённого onStop тест послал один MAIN/LAUNCHER с флагами 0x10008000. В основном PID 18574 уничтожена исходная Activity 229799958. |
| 10:31:01.076–01.460 | Проектный хост запросил ProcessPhoenix. Запущен вспомогательный PID 18921. Первый новый основной процесс получил PID 18943. |
| 10:31:02.448–02.545 | В PID 18943 зарегистрированы два onCreate с разными токенами, 35543717 и 177462524. Хост снова запросил ProcessPhoenix. |
| 10:31:03.294–04.534 | PID 18943 завершился с SIGKILL. Android запустил второй основной PID 19071 и создал Activity 141751844. |

Приложение вернулось в меню. Журналы непрерывного наблюдения за авариями и ANR пакета пусты. Критерий требует ровно одного нового основного процесса после уничтожения исходной Activity. Фактическая последовательность нарушила этот критерий. [События ActivityManager](diagnostics/stage2/completion/release/double-restart/events-window.txt) · [Журнал Godot и ProcessPhoenix](diagnostics/stage2/completion/release/double-restart/lifecycle-logcat-window.txt) · [Причины завершения PID](diagnostics/stage2/completion/release/double-restart/exit-info.txt) · [Кадр после восстановления](diagnostics/stage2/completion/release/double-restart/frame.png).

Проверка вызывается на выделенном госте из `tests/android_activity_gate.py`. Для указанного случая она открывает поле Rush, включает Android screenrecord, отправляет Home, ждёт onStop по исходным PID и токену и запрашивает замену задачи. Затем проверяет onDestroy, onCreate, единственность нового основного процесса, реакцию на касание и Back и сохранность профиля. Появление нового PID после первого подтверждённого onCreate остановило приёмку. Полные журналы двух системных буферов сохранены с исходными SHA-256. [Исходные данные](diagnostics/stage2/completion/release/double-restart/).

Проектный хост GodotApp.java имеет тот же Git blob `2f2a1ca35126f017714cbe49b0c069d6413d4525`, что и принятый Night 04. Этот файл входит в реестр защищённых исходников Gate 2I. В локальной библиотеке Godot 4.3 метод ProcessPhoenix.triggerRebirth добавляет к переданному intent флаги 0x10008000, а помощник вызывает startActivities перед завершением исходного PID. В наблюдаемом случае Android успел возобновить промежуточную Activity до обработки этого нового запроса. Воспроизведение на физическом телефоне владелец в этот прогон не включал. [Реестр защищённых файлов](diagnostics/stage2/protected-blobs.json) · [Хост проекта](../tools/android/GodotApp.java).
