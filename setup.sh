#!/usr/bin/env bash
# Настройка OpenCode V2: Jira + GitLab MCP + агенты lead/reviewer + русская орфография в Desktop.
# Скрипт идемпотентен: повторный запуск безопасен, существующие конфиги бэкапятся.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
OPENCODE_JSON="$CONFIG_DIR/opencode.json"
DESKTOP_PREFS="${XDG_CONFIG_HOME:-$HOME/.config}/ai.opencode.desktop/Preferences"

export PATH="$HOME/.local/bin:$PATH"

echo "==> 1. Проверка зависимостей"
for cmd in python3 uvx; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "ОШИБКА: не найдена команда '$cmd'."
    if [ "$cmd" = "uvx" ]; then
      echo "Установите uv: curl -LsSf https://astral.sh/uv/install.sh | sh"
      echo "Затем перезапустите терминал и запустите скрипт снова."
    fi
    exit 1
  fi
done
if ! command -v opencode >/dev/null 2>&1; then
  echo "ВНИМАНИЕ: OpenCode не найден в PATH. Установка V2: curl -fsSL https://opencode.ai/v2/install | bash"
fi

echo "==> 2. Настройка Jira и GitLab MCP в $OPENCODE_JSON"
mkdir -p "$CONFIG_DIR/agents"
python3 - "$OPENCODE_JSON" "$SCRIPT_DIR/opencode.json" <<'PY'
import json, pathlib, shutil, sys, time

target = pathlib.Path(sys.argv[1])
template = json.loads(pathlib.Path(sys.argv[2]).read_text(encoding="utf-8"))

config = {}
if target.exists():
    raw = target.read_text(encoding="utf-8")
    try:
        config = json.loads(raw)
        if not isinstance(config, dict):
            raise ValueError("Корень конфига не является объектом")
    except Exception as exc:
        backup = target.with_suffix(f".json.bak.{time.strftime('%Y%m%d-%H%M%S')}")
        shutil.copy2(target, backup)
        print(f"  Невалидный JSON в {target} ({exc}). Создан бэкап: {backup}")
        config = {}

config.setdefault("$schema", "https://opencode.ai/config.json")
mcp = config.setdefault("mcp", {})
if "servers" not in mcp or not isinstance(mcp["servers"], dict):
    mcp["servers"] = {}
for name, server in template["mcp"]["servers"].items():
    mcp["servers"][name] = server

target.write_text(json.dumps(config, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(f"  Серверы ({', '.join(template['mcp']['servers'])}) записаны в {target}")
PY

echo "==> 3. Токен Jira (JIRA_PERSONAL_TOKEN)"
if [ -n "${JIRA_PERSONAL_TOKEN:-}" ]; then
  echo "  Используется JIRA_PERSONAL_TOKEN из текущего окружения."
else
  if [ -f "$HOME/.config/environment.d/90-jira.conf" ]; then
    JIRA_PERSONAL_TOKEN="$(sed -n 's/^JIRA_PERSONAL_TOKEN=//p' "$HOME/.config/environment.d/90-jira.conf" | head -n1)"
    echo "  Токен уже сохранён в ~/.config/environment.d/90-jira.conf — оставляем его."
  else
    read -rsp "  Введите Jira Personal Access Token (ввод скрыт): " JIRA_PERSONAL_TOKEN
    echo
  fi
fi

if [ -z "${JIRA_PERSONAL_TOKEN:-}" ]; then
  echo "ОШИБКА: токен пустой."
  exit 1
fi

# 3a. Для графической сессии GNOME Wayland (systemd user environment; без 'export')
mkdir -p "$HOME/.config/environment.d"
(
  umask 077
  printf 'JIRA_PERSONAL_TOKEN=%s\n' "$JIRA_PERSONAL_TOKEN" > "$HOME/.config/environment.d/90-jira.conf"
)
chmod 600 "$HOME/.config/environment.d/90-jira.conf"
echo "  Записан ~/.config/environment.d/90-jira.conf (права 600)."

# 3b. Для терминальных/login-сессий (~/.profile)
touch "$HOME/.profile"
if ! grep -q "JIRA_PERSONAL_TOKEN" "$HOME/.profile"; then
  {
    echo ""
    echo "# Jira Personal Access Token для OpenCode MCP"
    printf 'export JIRA_PERSONAL_TOKEN=%q\n' "$JIRA_PERSONAL_TOKEN"
  } >> "$HOME/.profile"
  echo "  Добавлен export JIRA_PERSONAL_TOKEN в ~/.profile."
else
  echo "  Переменная JIRA_PERSONAL_TOKEN уже есть в ~/.profile — не дублируем."
fi
unset JIRA_PERSONAL_TOKEN

echo "==> 4. Установка агентов lead и reviewer"
cp "$SCRIPT_DIR/agents/lead.md" "$SCRIPT_DIR/agents/reviewer.md" "$CONFIG_DIR/agents/"
echo "  Скопированы в $CONFIG_DIR/agents/"

echo "==> 5. Предзагрузка mcp-atlassian (чтобы не словить таймаут 30с при первом старте)"
if uvx mcp-atlassian --help >/dev/null 2>&1; then
  echo "  mcp-atlassian успешно установлен и закэширован."
else
  echo "  ВНИМАНИЕ: не удалось запустить 'uvx mcp-atlassian --help'. Проверьте сеть/доступ к PyPI."
fi

echo "==> 6. Проектные AGENTS.md (если репозитории уже склонированы в ~/Projects)"
for proj in pricingback pricingfront; do
  src="$SCRIPT_DIR/project-agents/$proj/AGENTS.md"
  dst_dir="$HOME/Projects/$proj"
  if [ -f "$src" ] && [ -d "$dst_dir/.git" ]; then
    if [ ! -e "$dst_dir/AGENTS.md" ]; then
      cp "$src" "$dst_dir/AGENTS.md"
      echo "  Скопирован $dst_dir/AGENTS.md (не закоммичен)."
    elif cmp -s "$src" "$dst_dir/AGENTS.md"; then
      echo "  $dst_dir/AGENTS.md уже актуален."
    else
      echo "  ВНИМАНИЕ: $dst_dir/AGENTS.md отличается — оставлен существующий."
      echo "  Эталон из комплекта: $src"
    fi
  fi
done

echo "==> 7. Русская орфография в OpenCode Desktop"
if [ -f "$DESKTOP_PREFS" ]; then
  if [ -e "${XDG_CONFIG_HOME:-$HOME/.config}/ai.opencode.desktop/SingletonLock" ]; then
    echo "  OpenCode Desktop сейчас запущен. Закройте его полностью и запустите скрипт повторно,"
    echo "  чтобы включить русский словарь (иначе приложение перезапишет Preferences при выходе)."
  else
    cp "$DESKTOP_PREFS" "$DESKTOP_PREFS.bak"
    python3 - "$DESKTOP_PREFS" <<'PY'
import json, pathlib, sys

path = pathlib.Path(sys.argv[1])
prefs = json.loads(path.read_text(encoding="utf-8"))
spell = prefs.setdefault("spellcheck", {})
spell["dictionaries"] = ["ru", "en"]
path.write_text(json.dumps(prefs, ensure_ascii=False), encoding="utf-8")
print("  В Preferences включены словари ['ru', 'en'] (бэкап: Preferences.bak).")
PY
  fi
else
  echo "  OpenCode Desktop ещё не запускался — пропускаем (настройка орфографии описана в README.md)."
fi

cat <<'EOF'

Готово! Что сделать дальше:
1. Выйдите из учётной записи GNOME и войдите снова (без перезагрузки ПК), чтобы
   графическая сессия подхватила JIRA_PERSONAL_TOKEN из environment.d.
2. Откройте OpenCode в папке проекта (pricingback или pricingfront):
   - выполните /mcps -> выберите gitlab -> Sign in и подтвердите доступ в браузере
     (официальный GitLab MCP использует OAuth, токен вручную не нужен);
   - проверьте, что jira и gitlab в статусе connected;
   - агенты: Shift+Tab или Ctrl+X, затем A -> должны быть lead и reviewer.
3. Проверка подключения Jira из логов (если что-то пошло не так):
   grep -a -i "mcp connected" ~/.local/share/opencode/log/opencode.log | tail -5

Проектные AGENTS.md лежат в project-agents/ и копируются в ~/Projects/<проект>,
если репозиторий уже склонирован. После коммита и пуша они будут приходить через git pull.
EOF
