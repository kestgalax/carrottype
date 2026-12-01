# Опциональный Hy-MT3 для перевода выделения

Проект от 25 ноября 2026 года. Изолированная ветка `kestgalax/hy-mt3-translation`, база и удалённый main на момент сверки — `5605671c95b881a71a4173573a600b1c59b915cc`. Предлагается отдельная локальная Debug-сборка. [Продуктовая цель](../../product-intent.md) · [Дорожная карта](../../roadmap.md) · [Преобразование выделения](../features/selection-transform.md).

## Решение для пользователя

В «Моделях» добавить строку Hy-MT3-1.8B с размером, лицензией, загрузкой и удалением. Пояснение на RU/EN говорит, что модель доступна только для действия «Перевести выделенное», без рекомендации и оценки качества; отдельного бейджа нет ни в «Моделях», ни в выборе модели действия. После установки пользователь сам назначает модель конкретному сочетанию. Установка сама по себе ничего не переключает. Результат открывается в существующей капсуле с направлением, копированием и закрытием. Исходное выделение сохраняется.

| Контекст | Выбор и поведение |
|---|---|
| Новый Translate | Существующая пара RU↔EN, выбор Smart (Qwen3 0.6B), затем готовая Gemma, иначе сохранённый запрос Smart. Готовый Hy доступен для явного выбора. |
| Сохранённый Translate | Действующий выбор сохраняется, включая готовый legacy Smart+. Отсутствующая модель получает прежний fallback среди подходящих общих моделей. Hy никогда не выбирается автоматически, в том числе если установлен только он. В этом случае показать, как явно выбрать Hy. |
| Custom | Тот же picker фильтруется по виду действия. Smart/Gemma и прежняя совместимая legacy-привязка. Текст инструкции, включая слово «переведи», не открывает доступ к Hy. |
| Диктовка, Smart, проба форматирования | Off/Light/Qwen/Gemma и прежний legacy-режим по действующей политике. У Hy отсутствуют «Сделать активной», глобальный выбор и путь в форматирование. STT и первоначальная загрузка Ultra сохраняются. |

[ADR-012](../../decisions/ADR-012-selection-transform.md) явно откладывает Hy-MT и запрещает Translate-only models. [ADR-018](../../decisions/ADR-018-dictation-rules-and-cleanup-catalog.md) ограничивает новый каталог Qwen/Gemma. Перед реализацией принять узкое дополнение к этим решениям о Translate-only пакете и его выборе. Действуют ADR-003/009/015/016 о каталоге, процессе, проверке путей и STT. Расширения Custom и нового движка для предложенного сценария не требуется.

## Проверенные исходники и кандидат

* В `macos/project.yml` нижняя граница mlx-swift-lm 3.31.3, в зафиксированном `Package.resolved` — 3.31.4 и mlx-swift 0.31.6. Предлагаемый точный тег 3.32.3, коммит `3b339ad6e3b3f44c8121ecff5131c7fd55e075e6`. Реестр содержит `hunyuan_v1_dense`. Манифест требует Swift tools 6.2, объявляет macOS 14, mlx-swift 0.32.3..<0.33 и swift-syntax 602..<604. У минимального mlx-swift 0.32.3 единственный Package.swift требует Swift tools 6.3 с experimentalCGen и объявляет macOS 14.0. Для этой комбинации нужен полный Xcode с поддержкой такого манифеста и Metal toolchain. Из mlx-swift-lm проект подключает MLXLLM/MLXLMCommon/MLXHuggingFace. Отдельно проверить транзитивный граф, макрос загрузчика и metallib. Локально arm64, macOS 27.2.1, Xcode 27.2 (27B52) доступен через DEVELOPER_DIR, xcrun swift 6.4.2. Указание Xcode 15+ в ops/environments.md недостаточно для этого манифеста. Сборка с deployment target 14 и запуск на реальной 14-й системе — две разные проверки. [Релиз](https://github.com/ml-explore/mlx-swift-lm/releases/tag/3.32.3) · [Манифест](https://github.com/ml-explore/mlx-swift-lm/blob/3.32.3/Package.swift) · [Манифест mlx-swift](https://github.com/ml-explore/mlx-swift/blob/0.32.3/Package.swift) · [Реестр](https://github.com/ml-explore/mlx-swift-lm/blob/3.32.3/Libraries/MLXLLM/LLMModelFactory.swift)
* Источник Tencent BF16 — ревизия `57bf8ed7fc31768b33da091fdfe0bd018d94567e`, лицензия Apache-2.0. Кандидат — сторонняя конверсия netprojects, полный pin `b8458d180fbf10ecc0af2152e037709fb46ada06`. Карточка связывает её с указанной базой, содержит рецепт MLX affine 4-bit / group 64, LICENSE.txt и NOTICE. Веса 1 007 776 125 байт, размер снапшота около 1,02 ГБ; LFS SHA-256 `f97304e9768fff5052717965f787af81f3336beaabd01d731f20761f4cf6968b`. У PageEcho тот же digest весов, размер tokenizer.json отличается (5 171 623 против 9 527 287 байт). Использовать комплект одного репозитория. [Tencent](https://huggingface.co/tencent/Hy-MT3-1.8B/tree/57bf8ed7fc31768b33da091fdfe0bd018d94567e) · [Закреплённый снапшот](https://huggingface.co/netprojects/Hy-MT3-1.8B-MLX-4bit/tree/b8458d180fbf10ecc0af2152e037709fb46ada06)
* У кандидата отдельный chat_template.jinja. Шаблон для RU↔EN принимает одно user-сообщение с английской инструкцией Tencent, явным названием целевого языка и выделенным текстом после пустой строки. Для пар с китайским применить вариант из карточки Tencent. BOS 120000, завершающий prompt маркер Hy Assistant, EOS 120020 (placeholder no.2), pad 120002. Сравнить ID токенов начала/конца в Swift с эталонной токенизацией закреплённого снапшота. Для воспроизводимого smoke использовать greedy; параметры релизного перевода оценить отдельно. Не переносить Qwen thinking, «Текст:», dictation rules и очистку кавычек/Markdown в новую ветку. [Шаблон](https://huggingface.co/netprojects/Hy-MT3-1.8B-MLX-4bit/blob/b8458d180fbf10ecc0af2152e037709fb46ada06/chat_template.jinja)

## Порядок реализации и приёмка

1. **Проверить Swift до UI.** В изолированной ветке закрепить 3.32.3 в `macos/project.yml`, перегенерировать `macos/CarrotType.xcodeproj/project.pbxproj`, разрешить SPM и проверить diff `project.xcworkspace/xcshareddata/swiftpm/Package.resolved`. Собрать helper и host со свежим DerivedData и повторить сборку с lock-файлом. Локальным адаптером в существующем helper загрузить pinned directory, проверить токенизацию и два направления до EOS. При несовместимости шаблона сначала сравнить отрендеренный prompt и IDs, при несовпадении весов/слоёв зафиксировать ошибку loader. Ограничить эксперимент этим тегом/артефактом до выяснения причины. Доступность модели в UI зависит от успешного Swift smoke.
2. **Установить через существующий каталог.** В `macos/CarrotType/Resources/ModelCatalog.json` и `Models/BundledModelCatalog.swift` добавить идентичный пакет, например `cleanup.hy-mt3-1.8b-4bit`, role cleanup, runtimeHint mlx-lm, recommended false, точную ревизию, метаданные размера/лицензии. В `Services/ModelManager.swift`, `Services/Engines/QwenCleanupPackage.swift` оставить snapshot, прогресс и storage; добавить проверку Hy до записи маркеров и публикации Ready. Сегодня index сам по себе считается весами, а успешный download сразу выдаёт Ready. Проверить реальный шард по индексу, размер и SHA-256 при установке, tokenizer/config/template, тип и квантизацию. При перезапуске проверять revision и наличие/размер обязательных файлов без повторного гигабайтного хеширования на UI-потоке. Проверить отмену, повтор, неполный снапшот, смену revision, удаление и повторную установку. Запуск с установленным пакетом работает локально.
3. **Сохранить привязки и исключить глобальную подмену.** Оставить `Models/ModelTypes.swift: CleanupMode` перечнем режимов диктовки. В `Models/TransformBinding.swift` сохранить поле cleanupMode с прежним общим выбором и добавить опциональный override (строковый ID специализированной модели) для Translate. Так прежний декодер игнорирует новое поле, а неизвестный rawValue в старом enum не обрушит загрузку всего массива. На выборе общей модели очистить override, на смене Translate → Custom очистить его и вернуть предыдущую общую модель этой привязки. То же правило при load/save/update и remap после удаления. Сохранять id/chord/пару/инструкцию и порядок остальных привязок. Отсутствующий ключ означает прежнее поведение. Явное удаление снимает только ссылку на удалённый пакет, storage Active / delete-unused учитывает фактически выбранный пакет, после обслуживания AppState перечитывает bindings.
4. **Единая политика для UI и выполнения.** В `Models/TransformModelSelection.swift` и `AppState.swift` передавать kind, запрошенную модель и Ready-пакеты. Отделить доступность для явного выбора от порядка fallback. Сейчас `resolve` берёт первый доступный, а `runSelectionTransform` записывает fallback. Новый picker может предлагать Hy, даже когда автоматический fallback пуст. `Views/Settings/TextActionsSettingsPane.swift` использует один picker для обоих видов — менять список, подпись свернутой строки и объяснение fallback на уровне конкретного binding. `Views/Settings/ModelsSettingsPane.swift` сейчас строит строки из CleanupMode.allCases: отдельная строка перевода использует существующие download/delete controls. Локализовать строки в `Resources/Localizable.xcstrings`. Проверить обычные и устаревшие настройки, неизвестный override, специальный ID в Custom, восстановление с предыдущей версией, смену kind и перезапуск. Новые и восстановленные сочетания при установке Hy сохраняют свои предпочтения.
5. **Передать структурированную цель до самого helper.** `AppState.runSelectionTransform` уже знает kind и `LanguagePairDetector.flip(...).targetCode`, но в `Services/Engines/DictationPipeline.swift` уходит лишь строка instructions. Через `QwenCleanupEngine.swift` передать вид операции и targetCode, переиспользовать `CleanupHelperTransport.swift`, versioned JSON и один процесс. В `macos/Shared/CleanupHelperProtocol.swift` согласованно поднять v3 до v4, в `macos/CarrotTypeCleanupHelper/main.swift` валидировать mode × operation. Для Hy разрешить только translate с целью из каталога, без instructions/rules, с каталогом именно Hy внутри path jail и соответствующим pin. Отклонять несовместимую версию, прямой dictation/custom, произвольную цель, подмену каталога и выход через symlink до загрузки. На старых моделях сохранить прежнее формирование instructions и семантику dictation/custom/translate. В `QwenCleanupCore.swift` использовать тот же локальный контейнер, отдельную сборку prompt и stream с лимитом по токенам и проверкой EOS. Длина, отмена, timeout 120 секунд, tool-call, пустой результат — без частичного перевода в капсуле. Операция освобождает helper и installation gate.

## Локальный прогон кандидата

На этой машине скачан закреплённый снапшот в отдельный временный каталог, вычисленный SHA-256 файла весов совпал с LFS digest выше. Python 3.12.12, mlx-lm 0.32.2, mlx/Metal 0.32.5, transformers 5.24.1. Локальная загрузка с HF_HUB_OFFLINE=1, одно user-сообщение, chat template из снапшота, add_generation_prompt, greedy, максимум 128 новых токенов. В обеих пробах finish_reason=stop и последний token=120020. Transformers сообщил о нераспознанных дополнительных ключах динамического RoPE. Время от начала генерации с уже загруженным контейнером составило 3,15 и 0,38 с соответственно.

| Вход | Фактический вывод |
|---|---|
| Встреча начнётся в пятницу в 14:30. Возьмите два пропуска. | The meeting will start on Friday at 2:30 p.m. Get two tickets. |
| The blue folder contains three invoices. Please keep it until Monday. | Синий папка содержит три счета. Пожалуйста, держите его до понедельника. |

Направление и остановка сработали. «Пропуска» стали билетами, в русском ответе нарушено согласование рода. Двух примеров недостаточно, чтобы принять качество подсказки «Рекомендуется для перевода». До передачи пользователю сравнить обе стороны на небольшом заранее зафиксированном наборе с Gemma/Qwen, включая эти ошибки, и подобрать режим по карточке Tencent. Результаты Python служат эталоном для диагностики Swift, Python в приложение не входит.

## Отдельная тестовая сборка и независимая проверка

* После реализации собрать подписанный Debug arm64 в своей рабочей области. Пример команд из корня после обновления lock-файла:

  ```sh
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
  xcodebuild -project macos/CarrotType.xcodeproj -scheme CarrotType -configuration Debug \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath macos/.derivedData-hymt \
    -onlyUsePackageVersionsFromResolvedFile -skipPackagePluginValidation -skipMacroValidation \
    COMPILER_INDEX_STORE_ENABLE=NO build
  mkdir -p dist/.builds.noindex/Hy-MT3-Debug
  ditto macos/.derivedData-hymt/Build/Products/Debug/CarrotType.app dist/.builds.noindex/Hy-MT3-Debug/CarrotType.app
  bash macos/scripts/sign-app.sh dist/.builds.noindex/Hy-MT3-Debug/CarrotType.app
  codesign --verify --deep --strict dist/.builds.noindex/Hy-MT3-Debug/CarrotType.app
  ```

  Проверить подпись CarrotType Development, вложенные helper, Sparkle и MLX shader bundle. Запускать по полному пути к этой копии в отдельной тестовой учётной записи macOS. У обычной сборки тот же bundle ID, UserDefaults, горячие клавиши и фиксированный корень Application Support/carrottype/models. Отдельный DerivedData или новое имя app не изолируют пользовательские данные. Тестовый профиль позволяет безопасно проверить загрузку/удаление, TCC, миграцию копии синтетических настроек и запуск стабильной версии после эксперимента. Использовать текущую схему, подпись и локальную поставку приложения по образцу предыдущего Debug в dist/.builds.noindex; DMG, теги, appcast и обновление установленного приложения вне этапа.
* **Матрица поведения.** Для чистой установки, только Hy, только Qwen, только Gemma, всех готовых и уже использовавшегося Smart+ проверить picker, фактический mode helper и persisted binding. Проверить переключение RU/EN UI, Translate → Custom → Translate, сохранение двух разных сочетаний, отмену, недоступный каталог, delete-unused, удаление активной модели и следующий запуск. Недоступность модели объясняется в настройках; Hy не используется через fallback Custom, диктовки или прямой JSON. Диктовка с преднамеренно повреждённой настройкой безопасно восстанавливает прежний допустимый режим.
* **Проверка модели.** Через реально вложенный Swift-helper и затем горячей клавишей на выделении в TextEdit проверить RU→EN и EN→RU, короткую неоднозначную фразу (существующая логика выбора цели), числа/отрицание, имена, многострочность, кавычки, список и почти предельный ввод. Сохранять только синтетические примеры в отчёте. Записать ревизии, реальные ответы, причину остановки, холодную задержку с загрузкой, максимальную память, отсутствие helper после завершения. Принимать результат с сохранёнными фактами, верным направлением, без комментариев/служебных токенов; по исчерпанию лимита либо отмене показать понятное состояние. В отдельной проверке загрузить, отключить сеть, перезапустить приложение и повторить. Проверить запуск на macOS 14 arm64 либо явно оставить открытым.
* **Регрессия общей зависимости.** На тех же входах сравнить базовый Debug и кандидат с текущими pinned Gemma 4 E2B, Smart Qwen3 0.6B и установленным legacy Smart+ (при наличии). Для Gemma и Qwen обязательно выполнить реальную загрузку, один Translate, один произвольный Custom и диктовку со своими правилами. Проверить literal cleanup, Qwen thinking off, legacy-пути, ошибку/Light fallback, капсулу, Copy и завершение helper. Прогнать штатные verify-setup-formatting.sh, verify-formatting-rules.sh, verify-session-lifecycle.sh, verify-dictation-reliability.sh, verify-ultra-models.sh, verify-model-catalog-streaming.py и verify-formatting-app.py как в .github/workflows/macos.yml. Обновить утверждения о составе каталога и добавить проверку реального приложения, которая различает UI-фильтр и решение runtime.
* **Ревью и решение о тестировании.** Независимый reviewer по .ai/reviewer.md проверяет diff от названной базы, pins и LICENSE/NOTICE, симметрию каталога/fallback, выбор при одном Hy, старые binding fixtures, негативные JSON-входы, path jail и блокировку смены модели во время операции. Воспроизводит на локальной копии по одному переводу в каждом направлении и регрессию с общей моделью. Фиксирует результаты, замечания и непроверенное оборудование в docs/specs/reviews/. После реализации обновить docs/architecture.md, спецификацию selection-transform, docs/roadmap.md и supply-chain запись. Отдельная пользовательская оценка Debug завершает эксперимент.

На этапе плана проверены исходники приложения, тег и манифест библиотеки, конфигурация и лицензия снапшота, digest загруженных весов и двусторонняя генерация через Python MLX на локальном Metal. Разрешение SPM в проекте, компиляция, работа Swift-токенизатора и EOS, подписанный app, запуск на Sonoma, UI/TCC, регрессия Gemma/Qwen и независимое ревью остаются критериями реализации.

## Результаты реализации (2026-11-25)

Ветка `kestgalax/hy-mt3-translation`, база `5605671`. Узкое дополнение к ADR-012/018, архитектура и supply-chain обновлены до функциональных изменений (коммит документации предшествует коду). Отдельная локальная Debug-сборка; публикации, тега, merge, push и замены стабильного приложения нет.

### Техническая проверка

* `mlx-swift-lm` закреплён `exactVersion: 3.32.3`; SPM разрешил mlx-swift 0.32.3, swift-transformers 1.3.3, swift-jinja 2.4.2 (транзитивно через MLXHuggingFace), swift-syntax 603.0.2. Deployment target остаётся macOS 14.0.
* Единственная поломка API при обновлении: `Generation` получил case `.rejectedToolCall`; switch в `QwenCleanupCore` дополнен, поведение — ошибка `rejected`.
* Helper и host собираются arm64 Debug без ошибок; регрессии Gemma/Qwen, перечисленные ниже, проходят.
* Закреплённый снапшот скачан в изолированный каталог, SHA-256 файла весов совпал с LFS digest. Реальные запросы идут через Swift-helper (embedded), не через Python.

### Реальный Swift smoke и сравнение

Один и тот же заранее зафиксированный синтетический набор, greedy, максимум по бюджету источника, temperature 0. Hy-MT3 — через новый translate-путь v4; Gemma 4 E2B и Qwen3 0.6B — через прежний transform-путь с прежней инструкцией «Переведи на …».

| Вход | Hy-MT3 1.8B | Gemma 4 E2B | Qwen3 0.6B |
|---|---|---|---|
| RU→EN: «Встреча начнётся в пятницу в 14:30. Возьмите два пропуска.» | The meeting will start on Friday at 2:30 PM. Please get two tickets. | The meeting will start on Friday at 2:30 PM. Take two passes. | 14:30. Take two breaks. |
| EN→RU: «The blue folder contains three invoices. Please keep it until Monday.» | Синий папка содержит три счета. Пожалуйста, держите его до понедельника. | Синяя папка содержит три счета. Пожалуйста, держите ее до понедельника. | В содержании этой папки три счета. Пожалуйста, сохраните их до понедельника. |
| EN→RU: «Ship it on Monday.» | Отправьте в понедельник. | Отправь это в понедельник | Ship it on Monday. |
| RU→EN: «Не отправляйте отчёт до 15:00 — в нём три ошибки.» | Do not submit the report before 15:00 — there are three errors in it. | Do not send the report before 3 PM - it has three mistakes. | Not send the report until 15:00 — in it there are three errors. |
| EN→RU: «Anna Petrova will call at 9.» + две строки | Анна Петрова позвонит в 9. / Пожалуйста, не отвечайте. / Заранее спасибо, Марк | Анна Петрова позвонит в 9. / Пожалуйста, не отвечайте. / Спасибо, Марк | Anna Petrova will call at 9. |
| RU→EN: «Проверьте: 1) счёт, 2) договор, 3) акт.» | Check: 1) invoice, 2) contract, 3) report. | Check: 1) invoice, 2) contract, 3) act. | 1. Count / 2. Agreement / 3. Document |

Факты: направление, многострочность, числа/отрицание и остановка по EOS работают во всех шести пробах Hy; служебных маркеров и пояснений нет. Реальные дефекты Hy воспроизводят Python-эталон и добавляют свои: «пропуска» → «tickets» (смысл), «Синий папка» (согласование), «акт» → «report» (смысл), короткое «it» опущено. Gemma лучше на 4 из 6 (род, «passes», «act»), но переводит 15:00 в «3 PM» и на некоторых входах добавляет точку/теряет её. Qwen3 0.6B для перевода заметно хуже: теряет предложения, оставляет английский без перевода, выдаёт список вместо текста. Вывод сравнения: Hy быстрее (~2,1–2,6 с против ~5,9–11,8 с у Gemma на этом наборе, включая запуск helper и загрузку) и вдвое меньше, но не превосходит Gemma по качеству; поэтому рекомендательная подсказка не используется.

Параметры: карточка Tencent рекомендует temperature 0.7 / top_p 0.6 / top_k 20 / repetition 1.05. Локальное сравнение на том же наборе с этими параметрами (seed 42) не исправило согласование и «tickets», дало больше вариантов («bill/contract/invoice») и иногда большее время; в сборке оставлен greedy как воспроизводимый режим, это зафиксировано в коде. `max_tokens` ограничен бюджетом `FormattingBudget` (контекст 8192, источник ≤ 16 384 токенов) и дополнительно 4096.

### Продуктовый путь

* Каталог: `cleanup.hy-mt3-1.8b-4bit`, role cleanup, `translateOnly: true`, `recommended: false`, Apache-2.0, 1,02 ГБ, точная ревизия и digest; catalog `version` 13, идентичная запись в JSON и fallback. Отдельная секция «Перевод» в Models: размер, лицензия, загрузка/удаление, пояснение «только для перевода выделенного», без бейджа рекомендации; «Сделать активной» отсутствует.
* Установка: `HubClient.downloadSnapshot(revision:)`, затем до записи `.ready`/`.hub-revision` проверяются `model_type = hunyuan_v1_dense`, 4-bit affine/group 64, список шардов из индекса, точный размер весов и SHA-256. При перезапуске проверяются ревизия, наличие файлов и размеры шардов без повторного хеширования гигабайта.
* Привязки: `TransformBinding.specializedModelID` (опционально, отсутствующий ключ = прежнее поведение), привязка сохраняет общий `cleanupMode`; выбор общей модели или Translate → Custom очищает override, Custom сохраняет прежнюю общую модель. `referencedCleanupPackageIDs` учитывает override (Storage Active / delete-unused), удаление пакета снимает только ссылку.
* Политика: `TransformModelSelection` разделяет явную доступность и fallback; специализированный пакет предлагается только для Translate и только Ready; fallback рассматривает только Ready общие Smart/Gemma. Если установлен только Hy, общая привязка не запускается и объясняет выбор, Hy не подставляется. Сохранённый, но отсутствующий Hy получает прежний общий fallback и объяснение в picker.
* Helper v4: `operation` (`dictation`/`custom`/`translate`) вместо свободного `purpose`, optional `targetCode`/`specializedModelID`. Hy допускается только для translate, без instructions/rules, с целью из курируемого списка, ровно в каталоге `…/models/cleanup.hy-mt3-1.8b-4bit`, с pinned `.hub-revision` и полным размером весов; dictation/custom/произвольная цель/чужой каталог/выход через symlink отклоняются до загрузки модели.
* Инференс: шаблон Tencent (английская инструкция с полным названием языка, для `zh-Hans` — китайская), текст после пустой строки, без Qwen thinking, «Текст:», правил диктовки и очистки кавычек/Markdown. Только завершённый stop с непустым результатом попадает в существующую капсулу; длина, отмена, timeout 120 с, tool-call и пустой результат — видимая ошибка без частичного перевода. Исходное выделение не меняется.
* Совместимость: `CleanupMode` не расширялся; диктовка, Smart, Custom, глобальный выбор и авто-загрузка не изменены; старые binding fixtures декодируются и ведут себя как раньше.

### Проверки

Выполнено: Debug arm64 build (helper + host), `verify-session-lifecycle.sh`, `verify-dictation-reliability.sh`, `verify-setup-formatting.sh`, `verify-typing-speed-test.sh`, `verify-formatting-rules.sh`, `verify-launch-at-login.sh`, `verify-smart-mic-priority.sh`, `verify-ultra-models.sh`, `verify-app-updates.sh`, `verify-release-notes.sh`, `verify-model-catalog-streaming.py`, `verify-brand.py`, `verify-formatting-app.py`, новый `verify-hy-translation-app.py` (каталог, старые fixtures, store/remap, политика выбора, readiness/размер/digest, негативные v4-запросы, реальные RU→EN/EN→RU через вложенный helper). Реальные Gemma/Qwen: шесть Translate-проб выше; диктовка/Custom на реальных весах в этой сессии не перепроверялись (см. остатки).

### Ревью R2 (2026-11-25)

Независимое ревью `5605671..33e2eb6` вернуло Request Changes. Исправлено в R2:

* **M1.** `TransformModelSelection.resolve` принимает сохранённый companion. При недоступной явно выбранной Hy эффективной моделью становится companion (например, Gemma), если он Ready, иначе прежний порядок Smart/Gemma. `shouldAdoptGeneralFallback` разрешает перезапись `cleanupMode` только когда запрошенный выбор был общей моделью; при сохранённом `specializedModelID` временный fallback не меняет ни override, ни companion. Покрыто случаями ready Gemma + ready Smart, companion не Ready и восстановление Hy.
* **L1.** `LICENSE.txt` и `NOTICE` входят в обязательные файлы установки и перезапуска.
* **L2.** Проверяется `quantization.mode == "affine"` вместе с 4-bit/group 64.
* **L3.** Отмена теперь пробрасывается в задачу загрузчика и нормализуется в `CancellationError`: Cancel даёт статус «не загружено», не публикует Ready и не оставляет ложную ошибку; неполный снапшот возобновляется явным Retry, Delete удаляет только каталог пакета. Реальная проверка (`--download-e2e`, изолированный пустой Hub-кэш): отмена после 3 с → `not-downloaded`, 9,6 МБ частичных файлов, без Ready; повторная загрузка → Ready; удаление → каталога нет.
* **L4.** Офлайн-проверка пина: `bos_token_id 120000`, `eos_token_id 120020`, `pad_token_id 120002`, содержимое спецтокенов в `tokenizer.json` и маркеры `<｜hy_User｜>`/`<｜hy_Assistant｜>` в шаблоне.
* **Symlink.** Обязательные файлы и шарды должны быть обычными файлами, резолвящимися внутри каталога пакета; файловая symlink-подмена отклоняется установкой и readiness (тест с symlink весов вне каталога). Каталог-уровневый path jail сохранён.
* **M2.** Подсказка «Рекомендуется для перевода» была оставлена в R2 по явному запросу владельца (ролевая подсказка, не заявление о превосходстве). После ручного сравнения качества в R6 (2026-11-25) она удалена: Hy остаётся опциональной моделью только для Translate, без оценки качества. Известные дефекты RU↔EN остаются в отчёте и не скрываются.

Остаётся: реальный запуск на macOS 14 arm64, интерактивные UI/TCC/горячая клавиша/капсула, реальная скачанная модель в UI-профиле, холодная задержка/пиковая память, VoiceOver, независимое ревью R2.

### R3 — единая точка Ready и отмена во время SHA (2026-11-25)

Повторная проверка R2 одобрила Debug и оставила узкую гонку Low: Cancel после скачивания, во время SHA-256 ~1 ГБ, мог записать `.ready`/`.hub-revision`, хотя UI показывал «не загружено». Исправлено:

* Загрузчик больше не пишет маркеры. `ModelManager` выполняет один синхронный commit (`.ready`, затем pinned `.hub-revision`) на main actor, сериализованный с `cancelDownload`; commit привязан к generation пакета, поэтому отменённая или заменённая задача не публикует Ready и не сбрасывает состояние новой операции.
* SHA-256 и валидация проверяют отмену кооперативно на каждом чанке/перед валидацией; при отмене маркеры не появляются.
* Cancel действует только на активную загрузку; отмена уже завершённого/установленного пакета — no-op, маркеры и файлы не трогаются. Частичные файлы остаются на диске, но Retry запускает новую попытку; повторное использование незавершённых весов не обещается без подтверждённого Range/206 и переданных байтов. Cancel не удаляет уже записанные веса.
* Ready перевода требует оба маркера: `.ready` и `.hub-revision`; одного недостаточно.
* Новое точечное испытание: `--download-e2e` устанавливает DEBUG-only задержку валидации, отменяет загрузку ровно после появления полного файла весов (во время валидации/у границы Ready) и проверяет `not-downloaded`, отсутствие обоих маркеров, успешный Retry, no-op отмены после commit и удаление.

Проверено в этой сессии: `--download-e2e` → `cancel status=not-downloaded bytes=9602400 ready=false`, `retry=ok validation-race=ok ready-cancel=ok delete=ok`; `--real` и полный набор регрессий/`verify-formatting-app.py` проходят. Стилевой перенос строки у `CleanupHelperRequest` восстановлен.

Остаётся: macOS 14 arm64, интерактивные UI/TCC/горячая клавиша/капсула/VoiceOver, холодная задержка/пиковая память, независимое ревью R3.

### R4 — прогресс по реальным байтам URLSession (2026-11-25)

Воспроизведение #8: на свежем кэше 1 ГБ Hy показывал 0 % около 508 с. Причина — единственными источниками были aggregate `Progress` Hub и оценка по каталогу/кэшу, а `URLSessionDownloadTask` пишет тело во временный файл до EOF, поэтому диск оставался пустым.

* `QwenCleanupPackage` создаёт на попытку отдельную foreground `URLSession`, клиент через фабрику (граница сохранена для #9) и сэмплер задач этой сессии. Сэмплер учитывает только download-задачи с 200/206, исходным repo path до CDN-redirect и текущей ревизией; Range-offset применяется только при подтверждённом `Content-Range` в 206, при 200 счёт с нуля. Хранится максимум по каждому файлу, сумма максимумов — нижняя оценка, переживающая исчезновение task из `allTasks`. Проверенные файлы той же ревизии объединяются по ключу через max; незавершённые веса после Cancel не считаются подтверждёнными.
* `ModelManager` сливает три оценки (байты сессии, aggregate Hub fraction, disk fallback только из destination) через max, не суммирует. Видимый процент монотонен, публикуется при смене целого процента, ограничен 99 % до Ready; при отсутствии знаменателя показываются переданные байты без выдуманного процента. Снят фильтр >1 %.
* Передача закрывается отдельной фазой `.verifying` до SHA/валидации; запоздалые transfer-callbacks игнорируются. Cancel активен и в проверке, инвалидирует generation; Retry получает новый accumulator и ждёт остановки старого writer. Ошибка → failed, отмена → notDownloaded, Cancel после Ready — no-op.
* Комментарии/спека про resume приведены к факту: Retry — новая попытка, повторное использование незавершённых весов не обещается.

Матрица проверок R4:

| Проверка | Фактический вывод |
|---|---|
| Детерминированный loopback fixture (`--fixture-download`) | до EOF 12 % → 30 % при пустом destination, пауза стабильна, байты не растут; Cancel во время тела закрывает соединение; `.verifying` после EOF без маркеров; Cancel во время проверки; Retry → Ready; Cancel после Ready no-op; Delete |
| Чистые случаи сэмплера | 200/206 + `Content-Range`, 206 без заголовка, ошибка/HEAD, ограничение длиной файла, repo path до CDN |
| Реальный Hy HTTPS (`--real-download-progress`) | 1 % при 11 350 807 B и 2 % при 20 817 861 B до появления полного файла; Cancel → notDownloaded, маркеров нет |
| Существующий R3 e2e (`--download-e2e`) | `cancel status=not-downloaded bytes=9602400 ready=false`, `retry=ok validation-race=ok ready-cancel=ok delete=ok`; фаза проверки учитывает `.verifying` |
| Qwen/Gemma общий путь | тот же `mlx-lm` → `downloadMLXSnapshot`; fixture использует этот путь; каталог/формат регрессии — `verify-setup-formatting.sh` |
| Ultra | отдельный FluidAudio-путь не менялся; `verify-ultra-models.sh` проходит |

Остаётся: после объединения с `debug-profile-isolation` (#9) передать профильную сессию/клиент через фабрику, использовать профильный destination/cache и повторить fixture/e2e в изолированном профиле; macOS 14 arm64 и интерактивный UI/TCC — вручную. Публикации, push и production-ID артефакта нет.

Состояние проверок на финальном дереве: результаты fixture, реального Hy и e2e относятся к сборке, непосредственно предшествовавшей последней правке `ModelManager`; на финальном коде завершены только arm64 Debug `build` и базовые проверки (`HY_MT3_CHECKS_OK` без сетевых фаз). Повторный `--download-e2e` на финальном дереве был прерван на этапе подготовки и подписи временного .app, вывода проверок не дал и должен быть повторён в отдельной сессии.

Не проверено и остаётся для отдельных тестового и ревью-воркеров: реальный запуск на macOS 14 arm64; UI/TCC и горячая клавиша на выделении в TextEdit; загрузка/отмена/удаление через настоящий UI с реальным TCC; холодная задержка с холодным page cache и пиковая память; поведение при исчерпании лимита/отмене в капсуле; реальные Custom и диктовка на Gemma/Qwen после обновления MLX; VoiceOver/локализация; независимое ревью diff, pins, LICENSE/NOTICE и path jail.

### Debug-сборка

Путь и способ безопасного запуска указываются в отчёте воркера и в `dist/.builds.noindex/Hy-MT3-Debug/`. У обычной сборки тот же bundle ID, UserDefaults, горячие клавиши и корень Application Support: запускать только в отдельной тестовой учётной записи macOS или после согласованного бэкапа. Debug не заменяет установленное приложение и не меняет его настройки при простом копировании; загрузка модели в тестовом профиле создаёт отдельный каталог только в этом профиле.
