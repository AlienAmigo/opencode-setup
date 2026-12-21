# pricingfront — БЦ 2.0 «Ценообразование» (frontend)

SPA рабочего места директора кластера: вход, периоды, загрузка комплекта XLSX, расчёт и сводка KPI,
покрытие затрат, таблица ценовых групп, серверный черновик ценовых порогов, выгрузка XLSX,
история версий A/B и подтверждение установки цен в 1С.

## Стек и инструменты

- Node.js 26 (`.nvmrc`), npm 10+ (`package-lock.json`, установка — `npm ci`).
- React 19 + TypeScript (strict, `noUnusedLocals`/`noUnusedParameters`), Vite 7.
- MUI 7 + Emotion + SCSS-модули (BEM), React Router 7, axios.
- TanStack Query и Redux **не используются** — серверное состояние живёт в хуках `src/services/`.
- Тесты: Vitest 5 + Testing Library + MSW (`jsdom`, setup `src/test/setup.ts`).
- ESLint 9, Prettier 3, Stylelint 16 (`recess-order`), husky + lint-staged.
- Подробности экранов, Docker и темы — в `README.md`.

## Обязательные проверки после изменений

Полный набор стадии `verify` в CI (`.gitlab-ci.yml`):

```bash
npm run typecheck
npm run lint
npm run stylelint
npm run format:check
npm run test
```

## Команды разработки

```bash
npm ci && npm run dev      # http://localhost:5173; /api проксируется на VITE_DEV_API_URL (по умолчанию http://localhost:8000)
npm run test:watch         # Vitest в watch-режиме
npm run test:coverage      # отчёт v8 в coverage/
npm run lint:fix           # ESLint --fix
npm run stylelint:fix      # Stylelint --fix
npm run format             # Prettier --write
docker compose up -d --build  # http://localhost:8080, nginx проксирует /api/* на BACKEND_URL
```

- Локальный `docker compose` собирает `pricingfront:local` из рабочего дерева; `docker compose up` без `--build` может поднять старый образ.
- `docs/` копируется в образ при сборке — после правок документации образ тоже нужно пересобрать.

## Структура `src/`

| Путь | Назначение и правила |
|---|---|
| `api/` | HTTP-клиенты и DTO (`http.ts` — Bearer-токен, очередь refresh на `401`; `errors.ts` — разбор `problem+json`) |
| `app/` | роутер (`router.tsx`), провайдеры, редирект на текущий рабочий период |
| `auth/` | `AuthProvider`, сессия, guard защищённых маршрутов, коды ролей (`roles.ts`) |
| `pages/` | экраны (`LoginPage`, `PeriodPage`, `NotFoundPage`): собирают секции, данные берут из хуков `services/` |
| `components/` | презентационные компоненты, **папка на компонент**: `Name/Name.tsx`, `name.module.scss`, `index.ts`, `types.ts`; без fetch и бизнес-логики |
| `services/` | хуки загрузки/мутаций и маппинг данных API для страниц |
| `mocks/` | фикстуры **только** для демо-периода `/periods/demo` и автоподстановки демо-учётки на входе; на рабочих периодах моки запрещены |
| `theme/` | `palette.ts` (сырые цвета), `tokens.ts` (семантика → `theme.palette.custom` и `--mui-palette-custom-*`), `lightTheme.ts` |
| `styles/` | CSS-переменные и `variables.scss` |
| `utils/` | `decimal.ts` (десятичная арифметика на `BigInt`), `format.ts` (`Intl.NumberFormat('ru-RU')`), `period.ts` |
| `types/` | доменные типы |

Алиас `@/` → `src/` настроен в `tsconfig.json`, `vite.config.ts` и `vitest.config.ts`.
Папку `widgets/` не создавать, пока блок не используется повторно.

## Ключевые инварианты и соглашения

- **Деньги и точность:** суммы приходят и уходят десятичными строками (`"268400000.00"`). Любые суммы, разницы и сравнения — только через `src/utils/decimal.ts` (`BigInt`), `Number`/`parseFloat` для денег запрещены. Вывод — `Money`/`Percent` и `format.ts`, пустое значение — `—`, отрицательное — красным.
- **Стили:** HEX-коды вне `src/theme/` запрещены (проверяет Stylelint `color-no-hex`). Для своих компонентов — SCSS-модули и `styleOverrides` в теме; `sx` — только для точечного перекрытия сторонних MUI-компонентов.
- **Контракт API:** источник правды — `docs/rest-api-contracts.md` (краткая версия — `docs/rest-api-contracts-compact.md`). Ошибки — `application/problem+json` с машинным `code`. На `409 REVISION_CONFLICT` / `EXPORT_STALE` не перезаписывать данные молча — показывать конфликт пользователю.
- **Роли:** `cluster_director`, `cluster_operator`, `admin`. Подтверждение выгрузки и правка номера документа (`ExportHistorySection`) доступны только `cluster_director` и `admin` (бэкенд отвечает `403`). В MVP остальная RBAC не ограничивает маршруты.
- **Демо-режим:** `/periods/demo` — read-only, выход через `POST /demo/dismiss`.
- **Документация и постановки:** `docs/status.md` (согласованные решения), `docs/qa-mvp-scope.md` (границы MVP), `docs/BC_2.0_MVP_Formulas.md` (методика), `docs/business-questions.md` (открытые вопросы). Новую проектную документацию класть в `docs/`. Nginx отдаёт `docs/` по `/docs/`, кроме `*.xlsx` и `*.html`.
- **UX и тесты:** анимации учитывают `prefers-reduced-motion: reduce`. Тесты лежат рядом с кодом (`*.test.ts(x)`), HTTP в тестах мокается через MSW.
- **Git и CI:** целевые ветки — `dev` и `production` (MR запускает `verify`), рабочие ветки — `feature/DEVTEAM-<N>` или `fix/DEVTEAM-<N>`. Не коммитить, не пушить и не создавать MR без явной просьбы пользователя.
- **Merge Request в GitLab (`gitlab.polyplastic.ru`, target — `dev`):** при создании MR **всегда** назначай:
  - **Assignee (исполнитель):** Рыжов Пётр Вадимович (`petr.ryzhov@polytsifra.ru`);
  - **Reviewer (ревьюер):** Сидоров Александр Михайлович (`aleksandr.sidorov@polytsifra.ru`).

  Если инструмент принимает только числовой ID или `@username`, сначала найди пользователя через поиск пользователей GitLab по email/ФИО. Не оставляй ревьюера пустым и не подменяй этих людей владельцем токена или ботом.
