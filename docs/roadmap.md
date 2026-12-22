# Roadmap

Задачи на будущую разработку. Формат: **R#** — фича, статус, принятые решения.
Статусы: `idea` → `planned` → `in-progress` → `done`.

## Ближайшие (решения приняты)

### R1. Команда `/quota` — PlanUsage для Kimi — `planned`

- Источник данных: `GET https://api.kimi.ai/coding/v1/usages` (Bearer), поля
  `usages.limit_5h`, `limit_month_total`, `limit_month_code` (`used_ratio`, `reset_time`).
  Этим endpoint пользуется официальный Kimi CLI.
- Ключ `KIMI_CODE_API_KEY` создаётся в [Kimi Code Console](https://www.kimi.ai/code/console),
  хранится по паттерну Jira: `~/.config/environment.d/92-kimi.conf` + `~/.profile`, права 600.
  OAuth-токен провайдера `kimi-code-plan-global` OpenCode V2 хранит в SQLite и плагинам
  не отдаёт — отдельный API Key обязателен.
- Формат: глобальная команда `~/.config/opencode/commands/quota.md` +
  `scripts/kimi-quota.sh` (curl + jq, цветовая подсветка при >80%).
- Работает в Desktop и TUI сразу, без плагинов. Одновременно служит фолбэком для R3.

### R2. Интеграция Пачки: `/review` → MR → личка ревьюверу — `planned`

- Адаптация артефактов из диалога <https://www.kimi.ai/share/1a29cc13-9d82-8541-8000-000023f2b90d>:
  `scripts/send_review_pachca.sh` (поиск пользователя по email → отправка через Bot API,
  токен `PACHCA_TOKEN`) + `.opencode/commands/review.md` с frontmatter `agent: lead`.
- Отличия от исходника:
  - каталог команд V2 — `.opencode/commands/` (множественное число);
  - MR создаётся через **GitLab MCP** — `glab` не нужен, используется уже
    подключённый сервер `https://gitlab.polyplastic.ru/api/v4/mcp`;
  - установка **только локальная** (setup.sh кладёт файлы, в git проектов не коммитится).
- Проекты: переменная `PACHCA_PROJECTS` в начале `setup.sh` (список пока не определён).
- Токен: `~/.config/environment.d/93-pachca.conf` + `~/.profile`, права 600.
- Бот создаётся один раз: Пачка → Интеграции → Боты, публичный, выданный `access_token`.

### R3. GUI-плагин kimi-quota для Desktop — `planned` (после R1)

- `plugins/kimi-quota/`: `plugin.toml` (`capabilities = ["network"]`, contract 1.22),
  индикатор 5h-квоты в titlebar (`ui.canvas`, дуга по `used_ratio`) или слот `window.bottom`;
  клик → детализация; автообновление раз в 5 минут.
- API GUI-плагинов помечен **experimental** — может сломаться при обновлении Desktop;
  команда `/quota` (R1) остаётся фолбэком.

## Среднесрочные (организация проекта)

### R4. Модульная структура — `idea`

- Переход от «памятки» к библиотеке: каждая фича = самодостаточный модуль,
  `setup.sh` ставит выбранные: `./setup.sh --modules base,kimi-quota,pachca`.
- Описание модульной структуры — в `docs/structure.md`.

### R5. Каталог библиотеки — `idea`

- `docs/library.md`: что есть в комплекте, что даёт каждый модуль, как поставить/убрать.
- README превращается в краткий quick start со ссылками на каталог.

### R6. Качество setup.sh — `idea`

- `shellcheck`, `bash -n`, режим `--dry-run`, проверка на чистой Ubuntu (VM/контейнер).
- Бэкапы всех перезаписываемых файлов: сейчас бэкап делается только для Desktop
  Preferences и при невалидном JSON `opencode.json`; валидный `opencode.json`,
  `90-jira.conf` и файлы агентов перезаписываются без бэкапа.
- Неинтерактивный режим: при отсутствии токена setup.sh запрашивает его через
  `read` и падает без ввода — нужен режим пропуска/отложенной настройки секретов.

## Долгий ящик

- Уведомления в Пачку о вердикте reviewer (APPROVED / CHANGES_REQUESTED) —
  потребуется server plugin и события сессии.
- Генератор AGENTS.md для новых проектов команды.
- Поддержка usage-индикаторов других провайдеров (zai, opencode-go — готовый код
  есть в форке `sakateka/opencode-usage-limits`).
- Опция отправки в групповой чат Пачки (`PACHCA_CHAT_ID`).
- Версионирование релизов + CHANGELOG для команды.
- Переименование репозитория (`opencode-setup` → `opencode-kit`?) — дёшево сейчас,
  дорого позже.
