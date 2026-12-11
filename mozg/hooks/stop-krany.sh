#!/bin/sh
# Стоп-краны Автостарта для Antigravity (Mac). Хук PreToolUse: Antigravity передаёт на вход JSON с вызовом инструмента
# Команда удаления и chmod 777: запрет. Чтение файлов с секретами (.env, .pem, .key, credentials.json): запрет.
# Команда отправки наружу: спросить человека. Остальное: как решат настройки Antigravity
# Проверка вручную: printf '%s' '{"toolCall":{"name":"run_command","args":{"CommandLine":"ls"}}}' | sh stop-krany.sh

vhod=$(cat)

# Защита файлов с ключами и паролями при чтении через read_file
case "$vhod" in
  *'"name":"read_file"'*|*'"name": "read_file"'*)
    put=$(printf '%s' "$vhod" | tr '\n' ' ' | sed -nE 's/.*"Path"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p')
    [ -n "$put" ] || put="$vhod"
    # Шаблоны .env.example и .env.sample безопасны, их читать можно
    if printf '%s' "$put" | grep -Eiq '(^|[/\\])\.env\.(example|sample|template)$'; then
      echo '{"decision":"allow"}'
      exit 0
    fi
    if printf '%s' "$put" | grep -Eiq '(^|[/\\])\.env($|\.)|(\.pem|\.key)$|(^|[/\\])credentials\.json$'; then
      echo '{"decision":"deny","reason":"Стоп-кран Автостарта: в этом файле могут быть ключи или пароли (.env, .pem, .key, credentials.json). Не читай его сам, попроси человека проверить нужную строку"}'
      exit 0
    fi
    echo '{"decision":"allow"}'
    exit 0
    ;;
  *run_command*) ;;
  *) echo '{"decision":"allow"}'; exit 0 ;;
esac

# Достаём строку команды из поля CommandLine. Не вышло: проверяем весь вход целиком
cmd=$(printf '%s' "$vhod" | tr '\n' ' ' | sed -nE 's/.*"CommandLine"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p')
[ -n "$cmd" ] || cmd="$vhod"

UDALENIE='(^|[^[:alnum:]_.-])(rm|rmdir|unlink|shred|trash|srm)([[:space:]]|$)|find[[:space:]].*-delete|git[[:space:]]+(clean|rm)([[:space:]]|$)|git[[:space:]]+reset[[:space:]]+--hard|git[[:space:]]+branch[[:space:]]+(-D|--delete)|git[[:space:]]+push.*[[:space:]](-f|--force)|chmod[[:space:]]+777([[:space:]]|$)|Remove-Item|Clear-Content|(^|[[:space:];&|])(del|erase|rd)[[:space:]]'
OTPRAVKA='git[[:space:]]+push|(npm|pnpm|yarn)[[:space:]]+publish|(^|[^[:alnum:]_.-])(curl|wget|scp|sftp|rsync|ssh|gh|vercel|netlify)([[:space:]]|$)|Invoke-WebRequest|Invoke-RestMethod|firebase[[:space:]]+deploy'

if printf '%s' "$cmd" | grep -Eiq "$UDALENIE"; then
  echo '{"decision":"deny","reason":"Стоп-кран Автостарта: удалять файлы и менять опасные права (chmod 777) можно только после «да» человека. Скажи ему, что хочешь сделать и зачем, обходить запрет другой командой нельзя"}'
  exit 0
fi

if printf '%s' "$cmd" | grep -Eiq "$OTPRAVKA"; then
  echo '{"decision":"ask","reason":"Стоп-кран Автостарта: команда может отправить данные наружу. Нужно «да» человека"}'
  exit 0
fi

echo '{"decision":"allow"}'
