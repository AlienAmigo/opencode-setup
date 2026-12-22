# Настройка OpenCode V2: Jira + GitLab MCP + авто-ревью (K2.8 → K3.1 Pro)

Инструкция для развёртывания того же окружения на других компьютерах (Ubuntu / Linux).
Воспроизводит всё, что настроено в исходной сессии:

1. **Jira MCP** (`mcp-atlassian` через `uvx`) для `https://jira.polyplastic.ru` (61 инструмент).
2. **GitLab MCP** (официальный remote MCP `https://gitlab.polyplastic.ru/api/v4/mcp`) — OAuth-вход через браузер без ручного создания токенов (+ запасной вариант по токену).
3. **Передача токена `JIRA_PERSONAL_TOKEN`** в терминал и в графическую сессию GNOME Wayland.
4. **Агент `lead`** (Kimi K2.8 Preview) — пишет код, гоняет проверки из `AGENTS.md`, автоматически вызывает ревьюера, исправляет Critical/Major (до 3 раундов).
5. **Субагент `reviewer`** (Kimi K3.1 Pro `#high`) — независимое ревью `git diff` в чистом контексте, read-only.
6. **Проектные `AGENTS.md`** в `pricingback` и `pricingfront` — автоматически подгружаются OpenCode в каждый запрос.
7. **Русская проверка орфографии** в поле ввода OpenCode Desktop (словари `ru` + `en`).

## Состав комплекта

```text
opencode-setup/
├── README.md                       # эта инструкция
├── AGENTS.md                       # правила работы с репозиторием (для агентов и людей)
├── setup.sh                        # автоматическая настройка (идемпотентная, с бэкапами)
├── opencode.json                   # шаблон глобального конфига (Jira + GitLab MCP)
├── agents/
│   ├── lead.md                     # основной агент: Kimi K2.8 Preview + цикл авто-ревью
│   └── reviewer.md                 # субагент: Kimi K3.1 Pro #high, read-only
├── project-agents/
│   ├── pricingback/AGENTS.md       # инструкции для бэкенда
│   └── pricingfront/AGENTS.md      # инструкции для фронтенда
└── docs/
    └── roadmap.md                  # реестр задач на будущую разработку (R1–R6 + идеи)
```

Секретов (токенов Jira, паролей, OAuth-сессий) в комплекте нет — Jira-токен вводится при запуске `setup.sh`, а GitLab подключается через OAuth в браузере.

## Правила коммитов и веток

Коммиты — в стиле **Conventional Commits** (`feat:`, `fix(scope):`, `refactor:`, `docs:`, `test:`, `chore:`, `ci:`), subject на английском, описания — на русском. Ветки — `feat/<кратко>`, `fix/<кратко>`, `docs/<кратко>`. Подробности: [AGENTS.md](AGENTS.md).

---

## Вариант А: автоматическая настройка (рекомендуется)

1. Скопируйте папку `opencode-setup` на целевой компьютер (через `scp`, флешку или приватный репозиторий).
2. Убедитесь, что установлены OpenCode V2 и `uv` (если нет — см. шаг 0 ниже).
3. **Полностью закройте OpenCode Desktop** (если он открыт) и выполните в терминале:
   ```bash
   cd opencode-setup
   chmod +x setup.sh
   ./setup.sh
   ```
   Скрипт попросит Jira Personal Access Token (если его нет в окружении), сделает бэкапы существующих конфигов и всё пропишет.
4. **Выйдите из учётной записи GNOME и войдите снова** (перезагрузка компьютера не нужна), чтобы графическая сессия получила переменную `JIRA_PERSONAL_TOKEN`.
5. Перейдите к разделу «Проверка».

> **Чтобы применить настройки (включая русскую орфографию) на ТЕКУЩЕМ компьютере, где OpenCode Desktop уже запущен:**
> полностью закройте OpenCode Desktop и запустите `~/opencode-setup/setup.sh` повторно. Пока приложение открыто, существует `~/.config/ai.opencode.desktop/SingletonLock`, и скрипт пропускает правку `Preferences`, чтобы приложение не затёрло её при выходе. Повторный запуск безопасен: токен берётся из уже сохранённого `90-jira.conf`, дубли в `~/.profile` не добавляются.

---

## Вариант Б: ручная настройка по шагам

### Шаг 0. Зависимости и аккаунт моделей

- **OpenCode V2** (если ещё не установлен):
  ```bash
  curl -fsSL https://opencode.ai/v2/install | bash
  ```
  Десктопное приложение: https://opencode.ai/docs/ (раздел Desktop, `.deb` / `.AppImage`).
- **uv / uvx** (нужен для запуска `mcp-atlassian`):
  ```bash
  curl -LsSf https://astral.sh/uv/install.sh | sh
  ```
  Перезапустите терминал — `uvx` должен быть в `~/.local/bin`.
- **Провайдер Kimi For Coding (kimi.ai):** в OpenCode подключите аккаунт Kimi For Coding (команда `/connect` или выбор модели в интерфейсе). Агенты `lead` и `reviewer` ссылаются на модели провайдера `kimi-code-plan-global`:
  - `kimi-code-plan-global/kimi-for-coding` — Kimi K2.8 Preview (основная разработка);
  - `kimi-code-plan-global/k3.1-pro` — Kimi K3.1 Pro (ревью, вариант `#high`).
- **Словарь для орфографии:** `sudo apt install hunspell-ru` (если ещё не установлен).
- Для проектов: Python 3.13 (`pricingback`) и Node.js 26 через `nvm` (`pricingfront`).

### Шаг 1. Конфигурация Jira и GitLab MCP

Создайте или отредактируйте **`~/.config/opencode/opencode.json`** (или `opencode.jsonc`).

> **Важно (грабли из чата):**
> - В OpenCode **V2** глобальный файл называется `opencode.json`, а **не** `config.json` (это имя из V1, V2 его игнорирует).
> - Проверяйте валидность JSON: даже лишняя буква после закрывающей скобки (`}s`) делает весь конфиг нечитаемым, и OpenCode молча игнорирует MCP.
> - В V2 серверы задаются внутри `mcp.servers`, а не прямо в `mcp`.
> - Для GitLab в конфиге указывается **API-эндпоинт** `https://gitlab.polyplastic.ru/api/v4/mcp`, а **не** адрес веб-страницы проекта (`.../merge_requests`). Один MCP-эндпоинт работает со всеми проектами на сервере.

Содержимое (если файла ещё нет — скопируйте `opencode.json` из этой папки):
```json
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "servers": {
      "jira": {
        "type": "local",
        "command": ["uvx", "mcp-atlassian"],
        "environment": {
          "JIRA_URL": "https://jira.polyplastic.ru",
          "JIRA_PERSONAL_TOKEN": "{env:JIRA_PERSONAL_TOKEN}"
        }
      },
      "gitlab": {
        "type": "remote",
        "url": "https://gitlab.polyplastic.ru/api/v4/mcp"
      }
    }
  }
}
```
Проверка синтаксиса: `python3 -m json.tool ~/.config/opencode/opencode.json`.

#### Авторизация в GitLab

**Основной способ — OAuth (без ручных токенов):**
1. Откройте OpenCode и выполните команду **`/mcps`** в поле ввода.
2. Выберите **`gitlab`** → **Sign in**.
3. В браузере на `gitlab.polyplastic.ru` нажмите **Authorize** (запрашивается скоуп `mcp`). OpenCode сам зарегистрирует OAuth-клиента (DCR + PKCE) и сохранит токены вне конфигурации.
4. Если после авторизации браузер открыл `http://127.0.0.1:.../callback?...` и показал «не удаётся открыть страницу» — скопируйте **полный URL из адресной строки** и вставьте его в диалог входа OpenCode (он ждёт этот callback).
5. Сбросить сохранённый вход: `opencode mcp logout gitlab`.

**Запасной способ — Personal Access Token:**
1. Создайте токен: `https://gitlab.polyplastic.ru/-/user_settings/personal_access_tokens` (скоуп `mcp` или `api`).
2. Замените блок `gitlab` в `opencode.json` на:
   ```json
   "gitlab": {
     "type": "remote",
     "url": "https://gitlab.polyplastic.ru/api/v4/mcp",
     "oauth": false,
     "headers": {
       "Authorization": "Bearer {env:GITLAB_PERSONAL_TOKEN}"
     }
   }
   ```
3. Сохраните токен в `~/.config/environment.d/91-gitlab.conf` (`GITLAB_PERSONAL_TOKEN=...`, права `600`, без `export`) и в `~/.profile` (`export GITLAB_PERSONAL_TOKEN=...`), затем перезайдите в сеанс GNOME.

> ⚠️ Проверено на GitLab 19.2: MCP-эндпоинт `/api/v4/mcp` **не принимает Personal Access Token**
> (ответ `404 Not Found` на `initialize` с валидным токеном скоупа `api`) — для MCP работает
> только OAuth-токен со скоупом `mcp`. PAT пригоден для прямых вызовов GitLab REST API
> (`/api/v4/*`) из скриптов, но не заменяет OAuth для MCP.

### Шаг 2. Токен `JIRA_PERSONAL_TOKEN`

OpenCode подставляет токен из переменной окружения `{env:JIRA_PERSONAL_TOKEN}`. Чтобы он был доступен и терминалу, и приложению из меню GNOME (Wayland **не читает `~/.profile`** для графической сессии):

1. **Для графической сессии GNOME Wayland** (`systemd --user`, синтаксис `КЛЮЧ=ЗНАЧЕНИЕ` **без `export`**):
   ```bash
   mkdir -p ~/.config/environment.d
   umask 077
   printf 'JIRA_PERSONAL_TOKEN=%s\n' "ВАШ_РЕАЛЬНЫЙ_ТОКЕН" > ~/.config/environment.d/90-jira.conf
   ```
   Проверка без вывода секрета: `awk -F= '/^JIRA_PERSONAL_TOKEN=/ { print (length($2) > 0 ? "OK: токен записан" : "ОШИБКА: пусто") }' ~/.config/environment.d/90-jira.conf`.
2. **Для терминала / SSH** — добавьте в `~/.profile`:
   ```bash
   export JIRA_PERSONAL_TOKEN="ВАШ_РЕАЛЬНЫЙ_ТОКЕН"
   ```
3. **Выйдите из сеанса GNOME и войдите снова** (или перезагрузите ПК). Уже запущенные процессы OpenCode не получат новую переменную сами. Если запускаете OpenCode из терминала — можно без перезахода выполнить `source ~/.profile` и запустить OpenCode из этого же терминала.

> На macOS вместо `environment.d` используйте запуск OpenCode из терминала с `export JIRA_PERSONAL_TOKEN=...` или настройку окружения через `launchctl setenv`.

### Шаг 3. Предзагрузка `mcp-atlassian`

Первый запуск `uvx mcp-atlassian` скачивает ~100 Python-пакетов, что может превысить 30-секундный таймаут старта MCP в OpenCode. Прогрейте кэш заранее:
```bash
uvx mcp-atlassian --help
```

### Шаг 4. Агенты `lead` и `reviewer`

Скопируйте файлы из папки `agents/` этой инструкции в `~/.config/opencode/agents/`:
```bash
mkdir -p ~/.config/opencode/agents
cp agents/lead.md agents/reviewer.md ~/.config/opencode/agents/
```

- **`lead.md`** — основной агент (`mode: primary`, `model: kimi-code-plan-global/kimi-for-coding#high` — K2.8 Preview, reasoning High по умолчанию). Цикл: задача (в т.ч. из Jira) → код + тесты → проверки из `AGENTS.md` → обязательный вызов `reviewer` → исправление Critical/Major → повторное ревью (максимум 3 раунда). Перед `git commit` / `git push` спрашивает подтверждение.
- **`reviewer.md`** — субагент (`mode: subagent`, `model: kimi-code-plan-global/k3.1-pro#high`). Работает в дочерней сессии с чистым контекстом, не видит рассуждений автора. Права: `edit` запрещён, в `shell` разрешены только `git status/diff/log/show` и проверочные команды (`pytest`, `ruff`, `typecheck`, `eslint` и т.д.). Возвращает `Вердикт: APPROVED` или `CHANGES_REQUESTED` со списком замечаний `файл:строка`.

**Как использовать:**
- Переключение агента: **`Shift+Tab`** или **`Ctrl+X`**, затем **`A`** → выбрать `lead`.
- В уже открытой сессии OpenCode V2 запоминает выбранную вручную модель — убедитесь, что у `lead` выбрана **Kimi K2.8 Preview**. Ручной переключатель модели (`F2`) и уровня рассуждений (`Ctrl+T`) в рамках сессии по-прежнему важнее значения по умолчанию из `lead.md`.
- Полезные клавиши: **`F2`** — переключение между недавними моделями, **`Ctrl+T`** — переключение уровня рассуждений (`None`/`Low`/`High`/`Max`).
- Вернуться в обычный режим без авто-ревью: `Shift+Tab` → `build`.
- Пример запроса: *«Возьми DEVTEAM-193 из Jira, исправь в pricingback и прогони ревью»*.

### Шаг 5. Проектные `AGENTS.md`

Файлы `AGENTS.md` созданы в корнях репозиториев `pricingback` и `pricingfront`. Они содержат стек, актуальную структуру папок, команды проверок из CI и инварианты проекта (деньги `Decimal`/`BigInt`, изоляция по `cluster_id`, атомарная запись файлов, правила стилей, порядок назначения исполнителя и ревьюера в MR).

В комплект переноса они также включены в `project-agents/pricingback/AGENTS.md` и `project-agents/pricingfront/AGENTS.md`: `setup.sh` скопирует их в `~/Projects/pricingback` и `~/Projects/pricingfront`, если репозитории уже склонированы и файла там ещё нет (существующий файл не перезаписывается). Если файла в репозитории нет — скопируйте вручную из `project-agents/<проект>/AGENTS.md`.

После коммита и пуша в git на других компьютерах они будут приходить через `git pull`. OpenCode автоматически подгружает `AGENTS.md` из корня проекта и подпапок в каждый запрос, поэтому писать «Ознакомься с проектом» в промпте не нужно.

> Пока `AGENTS.md` не закоммичен, он имеет статус untracked (`?? AGENTS.md` в `git status`), поэтому обычный `git diff` его не показывает — открывайте сам файл или смотрите `git status`.

### Шаг 6. Русская орфография в OpenCode Desktop

Если русский текст в поле ввода подчёркивается красным как с ошибками (Electron проверяет только английский):
1. **Полностью закройте OpenCode Desktop** (иначе приложение перезапишет `Preferences` при выходе).
2. Запустите `~/opencode-setup/setup.sh` — он сам включит `["ru", "en"]` (с бэкапом `Preferences.bak`) **или** отредактируйте вручную `~/.config/ai.opencode.desktop/Preferences`: в блоке `"spellcheck"` замените `"dictionaries":["en"]` на `"dictionaries":["ru","en"]`, остальные ключи не трогайте.
3. Убедитесь, что установлен системный словарь: `sudo apt install hunspell-ru` (файлы `/usr/share/hunspell/ru_RU.dic` и `ru_RU.aff`).
4. Запустите OpenCode Desktop — русский и английский будут проверяться одновременно.

---

## Проверка и диагностика

1. **Подключение Jira и GitLab:**
   ```bash
   grep -a -i "mcp connected" ~/.local/share/opencode/log/opencode.log | tail -5
   ```
   Ожидаемые строки: `message="mcp connected" server=jira tools=61` и `server=gitlab`.
   В интерфейсе: `/mcps` → `jira` и `gitlab` в статусе connected (если `gitlab` просит вход — `/mcps` → `gitlab` → Sign in). Тестовые запросы агенту: *«Покажи мой профиль Jira»*, *«Прочитай DEVTEAM-193»* или *«Список открытых MR в pricingback»*.
2. **Агенты:** `Ctrl+X`, затем `A` — в списке должны быть `lead` и `reviewer`.
3. **Логи в реальном времени** (файл может содержать бинарные вставки, поэтому нужен флаг `-a` у `grep`):
   ```bash
   tail -f ~/.local/share/opencode/log/opencode.log | grep -a -i -E "mcp|jira|gitlab|agent|error"
   ```
   > В сборке `opencode-rune` (десктопный клиент) команда `opencode mcp list` в терминале может возвращать пустой вывод — ориентируйтесь на `/mcps` в интерфейсе и строки `mcp connected` в логе.
4. **Проверки проектов вручную:**
   - `pricingback`: `uv run pytest -q && uv run ruff check . && uv run ruff format --check .`
   - `pricingfront`: `npm run typecheck && npm run lint && npm run stylelint && npm run format:check && npm run test`
