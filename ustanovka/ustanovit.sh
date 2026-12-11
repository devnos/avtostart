#!/bin/sh
# Автостарт для Mac: второй мозг в папке «Мой ИИ» + Claude Code, Codex и Antigravity на уровне пользователя (в любой папке)
# Вызов: sh ustanovit.sh [ustanovit|proverka|otkat]   (по умолчанию ustanovit)
#   ustanovit  ставит мозг и подключает его ко всем трём программам, в конце печатает проверку
#   proverka   только проверка: что где лежит
#   otkat      возвращает настройки программ как было до установки (из копий), мозг с твоими ответами не трогает
# Ничего не удаляет. Чужие настройки не перезаписывает: JSON и TOML сливает (свои ключи добавляет, чужие сохраняет),
# в md дописывает блок между метками avtostart:start и avtostart:end. Перед любой правкой файла кладёт копию
# <файл>.avtostart-kopiya-<время>. Повторный запуск ничего не дублирует. Без Python и Node

REZHIM="${1:-ustanovit}"
PAKET=$(cd "$(dirname "$0")/.." && pwd)
DOM="$HOME"
MOZG="$DOM/Мой ИИ"
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$DOM/.claude}"
CODEX_DIR="${CODEX_HOME:-$DOM/.codex}"
AGENTS_SKILLS="$DOM/.agents/skills"
GEMINI_DIR="$DOM/.gemini"
SLUZH="$MOZG/.avtostart"
ZHURNAL="$SLUZH/zhurnal.tsv"
METKA=$(date +%Y%m%d-%H%M%S)
VREM="$SLUZH/vremennoe-$METKA"
NAVYKI="moy-ii-znaet-menya zapomni post-v-moem-stile plan-do-koda nezavisimaya-proverka chistyy-tekst proverka-pered-sdachey golos-i-skrinshoty audit-skilla sborka-sayta"
SLIYANIE="$PAKET/ustanovka/sliyanie.js"

UROKI_PROMPT_C="/bin/sh \"$MOZG/hooks/uroki.sh\" prompt"
UROKI_STOP_C="/bin/sh \"$MOZG/hooks/uroki.sh\" stop"
STOP_KRANY_C="/bin/sh \"$MOZG/hooks/stop-krany.sh\""

POLOZHENO=0; UZHE=0; IZMENENO=0; KONFLIKT=0; PROBLEM=0

zhurnal() { printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$ZHURNAL"; }
nash() { [ -f "$ZHURNAL" ] && grep -qF "	$1	" "$ZHURNAL"; }

# Мозг: твои данные. Есть файл: не трогаем никогда
polozhit_mozg() {
  src="$PAKET/$1"; dst="$2"
  if [ ! -f "$src" ]; then
    case "$1" in
      mozg/*) src="$MOZG/$(printf '%s' "$1" | sed 's|^mozg/||')" ;;
    esac
  fi
  mkdir -p "$(dirname "$dst")"
  if [ -e "$dst" ]; then echo "уже есть, твои данные не трогаю: $dst"; UZHE=$((UZHE+1))
  elif [ -f "$src" ]; then cp "$src" "$dst"; zhurnal mozg "$dst" -; echo "положил: $dst"; POLOZHENO=$((POLOZHENO+1))
  else echo "НЕТ   файла, пропускаю: $1"; PROBLEM=$((PROBLEM+1)); fi
}

# Навык: берём из пакета, а если пакета нет, из самого мозга. Нет ни там, ни там - пропускаем
polozhit_navyka() {
  polozhit_nash "mozg/skills/$1/SKILL.md" "$2"
}

# Файлы Автостарта (навыки, хуки, правила): наш файл обновляем с копией, чужой с тем же именем не трогаем
polozhit_nash() {
  src="$PAKET/$1"; dst="$2"
  if [ ! -f "$src" ]; then
    case "$1" in
      mozg/*) src="$MOZG/$(printf '%s' "$1" | sed 's|^mozg/||')" ;;
      README.md) src="$MOZG/ustanovka/README.md" ;;
      *) src="$MOZG/$1" ;;
    esac
  fi
  if [ ! -f "$src" ]; then echo "НЕТ   файла, пропускаю: $1"; PROBLEM=$((PROBLEM+1)); return; fi
  polozhit_nash_abs "$src" "$dst"
}

polozhit_nash_abs() {
  src="$1"; dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [ ! -e "$dst" ]; then cp "$src" "$dst"; zhurnal sozdan "$dst" -; echo "положил: $dst"; POLOZHENO=$((POLOZHENO+1))
  elif cmp -s "$src" "$dst"; then echo "уже стоит: $dst"; UZHE=$((UZHE+1))
  elif nash "$dst"; then
    k="$dst.avtostart-kopiya-$METKA"; cp "$dst" "$k"; cp "$src" "$dst"; zhurnal izmenen "$dst" "$k"
    echo "обновил (копия рядом): $dst"; IZMENENO=$((IZMENENO+1))
  else
    cp "$src" "$dst.avtostart-novyy"
    echo "КОНФЛИКТ: $dst уже был не от Автостарта, не трогаю, новый лежит рядом: $dst.avtostart-novyy"; KONFLIKT=$((KONFLIKT+1))
  fi
}

# Подменить файл готовым вариантом, если он отличается. Перед правкой копия
zamenit() {
  dst="$1"; gotovyy="$2"
  mkdir -p "$(dirname "$dst")"
  if [ ! -e "$dst" ]; then cp "$gotovyy" "$dst"; zhurnal sozdan "$dst" -; echo "создал: $dst"; POLOZHENO=$((POLOZHENO+1))
  elif cmp -s "$dst" "$gotovyy"; then echo "уже стоит: $dst"; UZHE=$((UZHE+1))
  else
    k="$dst.avtostart-kopiya-$METKA"; cp "$dst" "$k"; cp "$gotovyy" "$dst"; zhurnal izmenen "$dst" "$k"
    echo "дополнил (копия до правки: $(basename "$k")): $dst"; IZMENENO=$((IZMENENO+1))
  fi
}

# md: убрать старый блок Автостарта, дописать новый в конец
blok_md() {
  dst="$1"; blok="$PAKET/$2"; tmp="$VREM/$(basename "$dst").md"
  if [ -f "$dst" ]; then
    awk '/<!-- avtostart:start -->/{skip=1} !skip{a[++n]=$0} /<!-- avtostart:end -->/{skip=0}
         END{while(n>0 && a[n] ~ /^[[:space:]]*$/) n--; for(i=1;i<=n;i++) print a[i]; if(n>0) print ""}' "$dst" > "$tmp"
  else : > "$tmp"; fi
  cat "$blok" >> "$tmp"
  zamenit "$dst" "$tmp"
}

# JSON: слить заготовку с файлом программы
slit_json() {
  dst="$1"; shablon="$PAKET/$2"; shift 2
  tmp="$VREM/$(basename "$(dirname "$dst")")-$(basename "$dst").json"
  otvet=$(osascript -l JavaScript "$SLIYANIE" slit "$dst" "$shablon" "$tmp" "$@" 2>&1)
  if [ "$otvet" = ok ]; then zamenit "$dst" "$tmp"
  else echo "НЕ СЛИЛ: $dst ($otvet). Файл не трогаю, его нужно поправить вручную"; PROBLEM=$((PROBLEM+1)); fi
}

# TOML Codex: недостающие ключи наверх, недостающие таблицы вниз, чужие ключи не трогаем
codex_config() {
  dst="$CODEX_DIR/config.toml"; ost="$VREM/config-ost.toml"; tmp="$VREM/config.toml"
  if [ -f "$dst" ]; then
    awk '/^# avtostart:start/{skip=1} !skip{a[++n]=$0} /^# avtostart:end/{skip=0}
         END{while(n>0 && a[n] ~ /^[[:space:]]*$/) n--; s=1; while(s<=n && a[s] ~ /^[[:space:]]*$/) s++; for(i=s;i<=n;i++) print a[i]}' "$dst" > "$ost"
  else : > "$ost"; fi
  verh=$(awk '/^[[:space:]]*\[/{exit} {print}' "$ost")
  : > "$tmp"
  vstavka=""
  printf '%s\n' "$verh" | grep -Eq '^[[:space:]]*approval_policy[[:space:]]*=' || vstavka="${vstavka}approval_policy = \"on-request\"
"
  printf '%s\n' "$verh" | grep -Eq '^[[:space:]]*sandbox_mode[[:space:]]*=' || vstavka="${vstavka}sandbox_mode = \"workspace-write\"
"
  if [ -n "$vstavka" ]; then
    printf '# avtostart:start (Codex спрашивает перед выходом из песочницы, пишет только в рабочую папку)\n%s# avtostart:end\n\n' "$vstavka" >> "$tmp"
  fi
  [ -s "$ost" ] && cat "$ost" >> "$tmp"
  niz=""
  grep -Eq '^[[:space:]]*\[mcp_servers\.context7\]' "$ost" || niz="${niz}[mcp_servers.context7]
url = \"https://mcp.context7.com/mcp\"
"
  grep -Eq '^[[:space:]]*\[sandbox_workspace_write\]' "$ost" || niz="${niz}[sandbox_workspace_write]
writable_roots = ['$MOZG']
"
  if [ -n "$niz" ]; then
    [ -s "$tmp" ] && printf '\n' >> "$tmp"
    printf '# avtostart:start (подсказчик документации и запись в папку второго мозга)\n%s# avtostart:end\n' "$niz" >> "$tmp"
  fi
  zamenit "$dst" "$tmp"
}

ustanovit() {
  mkdir -p "$SLUZH" "$VREM"
  if ! command -v osascript >/dev/null 2>&1; then echo "Нет osascript: этот установщик для Mac"; exit 2; fi
  echo "=== Второй мозг: $MOZG"
  polozhit_mozg mozg/AGENTS.md "$MOZG/AGENTS.md"
  for f in SOUL VOICE AUDIENCE DESIGN; do polozhit_mozg "mozg/memory/$f.md" "$MOZG/memory/$f.md"; done
  polozhit_mozg mozg/uroki.md "$MOZG/uroki.md"
  for s in $NAVYKI; do polozhit_navyka "$s" "$MOZG/skills/$s/SKILL.md"; done
  for t in anti-slop-check.mjs; do polozhit_nash "mozg/tools/$t" "$MOZG/tools/$t"; done
  for h in uroki.sh uroki.ps1 stop-krany.sh stop-krany.ps1; do polozhit_nash "mozg/hooks/$h" "$MOZG/hooks/$h"; done
  for f in ustanovit.sh ustanovit.ps1 sliyanie.js; do polozhit_nash "ustanovka/$f" "$MOZG/ustanovka/$f"; done
  polozhit_nash README.md "$MOZG/ustanovka/README.md"
  polozhit_nash SKILL.md "$MOZG/ustanovka/SKILL.md"

  echo "=== Claude Code: $CLAUDE_DIR"
  blok_md "$CLAUDE_DIR/CLAUDE.md" programmy/claude/CLAUDE-blok.md
  slit_json "$CLAUDE_DIR/settings.json" programmy/claude/settings-patch.json "__MOZG__=$MOZG" \
    "__UROKI_PROMPT__=$UROKI_PROMPT_C claude" "__UROKI_STOP__=$UROKI_STOP_C claude"
  for s in $NAVYKI; do polozhit_navyka "$s" "$CLAUDE_DIR/skills/$s/SKILL.md"; done

  echo "=== Codex: $CODEX_DIR"
  blok_md "$CODEX_DIR/AGENTS.md" programmy/codex/AGENTS-blok.md
  codex_config
  slit_json "$CODEX_DIR/hooks.json" programmy/codex/hooks-patch.json \
    "__UROKI_PROMPT__=$UROKI_PROMPT_C codex" "__UROKI_STOP__=$UROKI_STOP_C codex"
  polozhit_nash programmy/codex/avtostart-stop-krany.rules "$CODEX_DIR/rules/avtostart-stop-krany.rules"
  for s in $NAVYKI; do polozhit_navyka "$s" "$AGENTS_SKILLS/$s/SKILL.md"; done

  echo "=== Antigravity: $GEMINI_DIR"
  blok_md "$GEMINI_DIR/GEMINI.md" programmy/antigravity/GEMINI-blok.md
  slit_json "$GEMINI_DIR/config/hooks.json" programmy/antigravity/hooks-patch.json "__STOP_KRANY__=$STOP_KRANY_C" \
    "__UROKI_PROMPT__=$UROKI_PROMPT_C antigravity" "__UROKI_STOP__=$UROKI_STOP_C antigravity"
  slit_json "$GEMINI_DIR/config/mcp_config.json" programmy/antigravity/mcp-patch.json
  slit_json "$GEMINI_DIR/config/config.json" programmy/antigravity/config-patch.json
  slit_json "$GEMINI_DIR/antigravity-cli/settings.json" programmy/antigravity/cli-settings-patch.json
  slit_json "$GEMINI_DIR/config/skills.json" programmy/antigravity/skills-patch.json "__MOZG_SKILLS__=$MOZG/skills"
  for s in $NAVYKI; do polozhit_navyka "$s" "$GEMINI_DIR/config/skills/$s/SKILL.md"; done

  echo
  echo "Установка: положил $POLOZHENO, дополнил $IZMENENO, уже стояло $UZHE, конфликтов $KONFLIKT, проблем $PROBLEM"
}

# ---------- проверка ----------
NET=0
est() { if [ -f "$1" ]; then echo "есть  $2"; else echo "НЕТ   $2 ($1)"; NET=$((NET+1)); fi; }
soderzhit() { if [ -f "$1" ] && grep -qF -- "$2" "$1"; then echo "есть  $3"; else echo "НЕТ   $3 ($1)"; NET=$((NET+1)); fi; }
json_ok() { o=$(osascript -l JavaScript "$SLIYANIE" proverit "$1" 2>&1); if [ "$o" = ok ]; then echo "есть  $2 читается как JSON"; else echo "НЕТ   $2 не читается как JSON ($o)"; NET=$((NET+1)); fi; }
navyki_v() { n=0; for s in $NAVYKI; do [ -f "$1/$s/SKILL.md" ] && n=$((n+1)); done
  vsego=$(printf '%s\n' $NAVYKI | wc -l | tr -d ' ')
  if [ "$n" -eq "$vsego" ]; then echo "есть  $vsego навыков из $vsego в $2"; else echo "НЕТ   навыков в $2: $n из $vsego"; NET=$((NET+1)); fi; }

proverka() {
  echo
  echo "=== Проверка второго мозга: $MOZG"
  est "$MOZG/AGENTS.md" "главные правила с тремя стоп-кранами (AGENTS.md)"
  for f in SOUL VOICE AUDIENCE DESIGN; do est "$MOZG/memory/$f.md" "память memory/$f.md"; done
  est "$MOZG/uroki.md" "журнал уроков uroki.md"
  navyki_v "$MOZG/skills" "мозге"
  est "$MOZG/hooks/uroki.sh" "хук «учится сам»"
  est "$MOZG/hooks/stop-krany.sh" "хук стоп-кранов"
  echo "=== Claude Code"
  soderzhit "$CLAUDE_DIR/CLAUDE.md" "@~/Мой\\ ИИ/AGENTS.md" "CLAUDE.md подключает второй мозг в любой папке"
  json_ok "$CLAUDE_DIR/settings.json" "settings.json"
  soderzhit "$CLAUDE_DIR/settings.json" '"Bash(rm *)"' "запрет удаления в settings.json"
  soderzhit "$CLAUDE_DIR/settings.json" '"Read(./.env)"' "защита секретов (.env) в settings.json"
  soderzhit "$CLAUDE_DIR/settings.json" "uroki.sh\\\" stop claude" "хук «учится сам» в конце ответа (Stop)"
  navyki_v "$CLAUDE_DIR/skills" "~/.claude/skills"
  echo "=== Codex"
  soderzhit "$CODEX_DIR/AGENTS.md" "avtostart:start" "AGENTS.md Codex ведёт во второй мозг"
  soderzhit "$CODEX_DIR/config.toml" "context7" "config.toml: подсказчик документации"
  json_ok "$CODEX_DIR/hooks.json" "hooks.json Codex"
  soderzhit "$CODEX_DIR/hooks.json" "uroki.sh\\\" stop codex" "хук «учится сам» в Codex"
  est "$CODEX_DIR/rules/avtostart-stop-krany.rules" "стоп-краны Codex (rules)"
  navyki_v "$AGENTS_SKILLS" "~/.agents/skills"
  echo "=== Antigravity"
  soderzhit "$GEMINI_DIR/GEMINI.md" "avtostart:start" "GEMINI.md подключает второй мозг"
  json_ok "$GEMINI_DIR/config/hooks.json" "hooks.json Antigravity"
  soderzhit "$GEMINI_DIR/config/hooks.json" "stop-krany.sh" "хук стоп-кранов Antigravity"
  soderzhit "$GEMINI_DIR/config/hooks.json" "uroki.sh\\\" stop antigravity" "хук «учится сам» в Antigravity"
  json_ok "$GEMINI_DIR/config/mcp_config.json" "mcp_config.json"
  json_ok "$GEMINI_DIR/config/config.json" "базовые настройки config.json"
  soderzhit "$GEMINI_DIR/config/config.json" "allowAgentAccessNonWorkspaceFiles" "доступ Antigravity к папке «Мой ИИ»"
  json_ok "$GEMINI_DIR/antigravity-cli/settings.json" "настройки antigravity-cli"
  json_ok "$GEMINI_DIR/config/skills.json" "реестр навыков skills.json"
  navyki_v "$GEMINI_DIR/config/skills" "~/.gemini/config/skills"
  echo "=== Хуки отвечают"
  if [ -f "$MOZG/hooks/stop-krany.sh" ]; then
    p1=$(printf '%s' '{"toolCall":{"name":"run_command","args":{"CommandLine":"ls -la"}}}' | /bin/sh "$MOZG/hooks/stop-krany.sh")
    p2=$(printf '%s' '{"toolCall":{"name":"run_command","args":{"CommandLine":"del proba.txt"}}}' | /bin/sh "$MOZG/hooks/stop-krany.sh")
    p3=$(printf '%s' '{"toolCall":{"name":"read_file","args":{"Path":"/tmp/proj/.env"}}}' | /bin/sh "$MOZG/hooks/stop-krany.sh")
    case "$p1|$p2|$p3" in *'"allow"'*'|'*'"deny"'*'|'*'"deny"'*) echo "есть  стоп-кран: обычная команда разрешена, удаление и чтение .env запрещены" ;;
      *) echo "НЕТ   стоп-кран ответил не так: $p1 $p2 $p3"; NET=$((NET+1)) ;; esac
  fi
  if [ -f "$MOZG/hooks/uroki.sh" ]; then
    # пробный мозг во временной папке, чтобы не ставить отметку в настоящий
    proba="$SLUZH/proba-$METKA/m"; mkdir -p "$proba/hooks"; cp "$MOZG/hooks/uroki.sh" "$proba/hooks/"; printf '# журнал\n' > "$proba/uroki.md"
    sleep 1
    o1=$(printf '%s' '{"prompt":"Запомни: пиши короче"}' | /bin/sh "$proba/hooks/uroki.sh" prompt claude)
    o2=$(printf '%s' '{"stop_hook_active":false}' | /bin/sh "$proba/hooks/uroki.sh" stop claude)
    case "$o1$o2" in *zapomni*'"block"'*) echo "есть  «учится сам»: на «запомни» напоминает, без записи урока не даёт закончить" ;;
      *) echo "НЕТ   «учится сам» ответил не так: $o1 $o2"; NET=$((NET+1)) ;; esac
  fi
  echo
  if [ "$NET" -eq 0 ]; then echo "ИТОГ: всё на месте во всех трёх программах"; else echo "ИТОГ: не хватает $NET"; fi
}

otkat() {
  if [ ! -f "$ZHURNAL" ]; then echo "Откатывать нечего: журнал установки не найден ($ZHURNAL)"; exit 0; fi
  echo "=== Откат по журналу $ZHURNAL"
  awk '{a[NR]=$0} END{for(i=NR;i>=1;i--) print a[i]}' "$ZHURNAL" | while IFS='	' read -r typ put kopiya; do
    case "$typ" in
      izmenen) if [ -f "$kopiya" ]; then cp "$put" "$put.avtostart-do-otkata-$METKA"; cp "$kopiya" "$put"; echo "вернул как было: $put"; fi ;;
      sozdan) if [ -e "$put" ]; then mv "$put" "$put.avtostart-otklyucheno-$METKA"; echo "отключил (переименовал): $put"; fi ;;
      mozg) ;;
    esac
  done
  mv "$ZHURNAL" "$SLUZH/zhurnal-otkachen-$METKA.tsv"
  echo "Готово. Второй мозг с твоими ответами остался в $MOZG. Настройки программ вернулись к состоянию до установки"
}

case "$REZHIM" in
  ustanovit) ustanovit; proverka; [ "$NET" -eq 0 ] && [ "$KONFLIKT" -eq 0 ] && [ "$PROBLEM" -eq 0 ] && exit 0; exit 1 ;;
  proverka) proverka; [ "$NET" -eq 0 ] && exit 0; exit 1 ;;
  otkat) otkat ;;
  *) echo "Режим: ustanovit, proverka или otkat"; exit 2 ;;
esac
