# pricingback — БЦ 2.0 «Ценообразование» (backend)

REST API ценообразования: периоды, загрузка XLSX (план / факт / затраты), сопоставление комплекта,
сводка KPI, ценовые пороги С1–С5 с серверным черновиком, выгрузка XLSX для дата-команды и
подтверждение установки цен в 1С.

## Стек и инструменты

- Python 3.13 (`.python-version`), зависимости и виртуальное окружение — **только `uv`** (`pyproject.toml` + `uv.lock`, не `pip`/`poetry`).
- FastAPI + Pydantic v2 (`pydantic-settings`, все переменные окружения с префиксом `PRICING_`).
- SQLAlchemy 2 (async): PostgreSQL (`asyncpg`) в бою/compose, SQLite (`aiosqlite`) в тестах. Миграции — Alembic.
- Аутентификация: JWT access (30 мин) + непрозрачный refresh-токен в `HttpOnly` cookie, пароли — Argon2 (`pwdlib`).
- XLSX — `openpyxl`. Линтер и форматтер — `ruff` (line-length 100, target `py313`).
- Подробности запуска, эндпоинтов и env-переменных — в `README.md`.

## Обязательные проверки после изменений

Это же гоняет CI (`.gitlab-ci.yml`, стадия `verify`):

```bash
uv run pytest -q
uv run ruff check .
uv run ruff format --check .
```

- Для `pytest` Postgres не нужен: `tests/conftest.py` поднимает чистую `sqlite+aiosqlite:///./test_pricing.db`,
  создаёт схему через `Base.metadata.create_all` и очищает `./test_uploads` перед каждым тестом.
- Миграции Alembic тесты через `create_all` не проверяют — при правке миграций прогоняйте `uv run alembic upgrade head` на чистой БД (см. также `tests/test_export_migrations.py`).

## Команды разработки

```bash
uv sync                                  # установка зависимостей
docker compose up -d --build             # API (:8000) + Postgres; Swagger /api/v1/docs, /health, /ready
uv run uvicorn app.main:app --reload     # локальный запуск без Docker (нужна БД из compose)
uv run alembic upgrade head              # применить миграции
uv run alembic revision --autogenerate -m "описание"
uv run python -m app.seed                # демо-учётки и справочник организаций
```

## Структура репозитория

| Путь | Что лежит |
|---|---|
| `app/main.py` | сборка FastAPI, подключение роутеров, обработчики ошибок |
| `app/config.py`, `app/db.py` | настройки (`PRICING_*`), async engine и сессии SQLAlchemy |
| `app/api/deps.py` | текущий пользователь, проверка ролей, изоляция по `cluster_id` |
| `app/api/v1/` | роутеры: `auth`, `periods`, `files` (загрузка, `/{period}/calculate`, `/{period}/summary`), `product_groups`, `coverage`, `price_thresholds`, `exports`, `health` |
| `app/services/` | бизнес-логика: `uploads`, `excel`, `exports`, `price_thresholds`, `summary`, `coverage`, `product_groups`, `periods`, `clusters` |
| `app/models/` | SQLAlchemy-модели; деньги и количества — `Decimal` / `Numeric(20, 2)` и `Numeric(20, 3)` |
| `app/schemas/` | Pydantic-схемы запросов и ответов |
| `app/core/` | `errors.py` (`application/problem+json` с машинным `code`), `security.py`, `rate_limit.py` |
| `app/data/` | `cluster_organizations.json`, `price_export_template.xlsx` — читаются кодом, не переименовывать |
| `migrations/versions/` | Alembic `0001`…`0017` (два файла `0007_*` — две ветки, слитые в `0010_merge_96_97.py`) |
| `tests/` | pytest + `httpx.AsyncClient` (`ASGITransport`), генераторы XLSX — `tests/fixtures_xlsx.py` |
| `ops/dev/Dockerfile.dev` | Dockerfile для CI |

## Ключевые инварианты и соглашения

- **Изоляция кластеров:** `cluster_id` берётся только из профиля пользователя (`app/api/deps.py`), никогда из query/body. Доступ к чужому кластеру исключён и на скачивании выгрузок.
- **Точность чисел:** в расчётах, моделях и схемах — только `Decimal`, никаких `float`. На фронтенд денежные суммы уходят десятичными строками.
- **Ошибки API:** единый формат `application/problem+json` (`app/core/errors.py`) с машинным `code` (`REVISION_CONFLICT`, `EXPORT_STALE`, `EXPORT_ALREADY_CONFIRMED`, `FORBIDDEN` и т.д.) — фронтенд ветвится по `code`.
- **Ревизии и конкурентность:** изменяющие операции (пороги, черновик, подтверждение выгрузки) принимают `expectedRevision` и перепроверяют состояние под блокировкой перед коммитом; при гонке возвращают `409`, а не затирают чужие изменения.
- **Файлы на диске (`PRICING_UPLOAD_DIR`):** запись атомарная — временный файл в той же папке + `os.replace` + удаление tmp при ошибке (образец — `store_export` в `app/services/exports.py`). Проверки «путь существует → пропустить запись» без сверки целостности недостаточно (см. DEVTEAM-193: обрезанный файл после `OSError` нельзя считать готовым). Тяжёлую генерацию XLSX выполнять вне `SELECT … FOR UPDATE`.
- **Контракт с фронтендом:** источник правды по REST API — `../pricingfront/docs/rest-api-contracts.md`. При изменении эндпоинтов сверяйтесь с контрактом и обновляйте `README.md`.
- **Роли:** `cluster_director`, `cluster_operator`, `admin`. Подтверждение установки цен (`POST /exports/{exportId}/confirm`) доступно только `cluster_director` и `admin`.
- **Git и CI:** целевые ветки — `dev` и `production` (защищённые), рабочие ветки — `feature/DEVTEAM-<N>` или `fix/DEVTEAM-<N>`. Не коммитить, не пушить и не создавать MR без явной просьбы пользователя.
- **Merge Request в GitLab (`gitlab.polyplastic.ru`, target — `dev`):** при создании MR **всегда** назначай:
  - **Assignee (исполнитель):** Рыжов Пётр Вадимович (`petr.ryzhov@polytsifra.ru`);
  - **Reviewer (ревьюер):** Сидоров Александр Михайлович (`aleksandr.sidorov@polytsifra.ru`).

  Если инструмент принимает только числовой ID или `@username`, сначала найди пользователя через поиск пользователей GitLab по email/ФИО. Не оставляй ревьюера пустым и не подменяй этих людей владельцем токена или ботом.
- **Секреты:** `.env` не коммитить. В проде `PRICING_JWT_SECRET` ≥ 32 байт и `PRICING_REFRESH_COOKIE_SECURE=true`.
