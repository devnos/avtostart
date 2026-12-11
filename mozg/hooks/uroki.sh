#!/bin/sh
# «Учится сам» (Mac и Linux). Хук второго мозга для Claude Code, Codex и Antigravity
# Вызов: sh uroki.sh <prompt|stop> <claude|codex|antigravity>, на входе JSON от программы
#  prompt: человек поправил ИИ или сказал «запомни» -> отметка «жду урок» и напоминание в контекст
#  stop:   отметка стоит, а журнал uroki.md после неё не менялся -> ИИ продолжает ответ и записывает урок (один раз)
# Ничего не удаляет. Без Python и Node

SOBYTIE="$1"
PROG="$2"
MOZG=$(cd "$(dirname "$0")/.." && pwd)
JURNAL="$MOZG/uroki.md"
SLUZH="$MOZG/.avtostart"
OTMETKA="$SLUZH/zhdu-uroka"
POSLEDNYAYA="$SLUZH/poslednyaya-replika.txt"
mkdir -p "$SLUZH" 2>/dev/null

vhod=$(cat)

# Слова, по которым понятно: человек поправляет или просит запомнить (без [] для кириллицы: работает в любой локали)
TRIGGER='(З|з)апомни|(Н|н)е делай так|(Б|б)ольше так не|(Б|б)ольше не делай|(Т|т)ак не делай|(Н|н)е так([ ,.!?]|$)|(Н|н)еправильно|(Я|я) же (говорил|просил|писал)|(С|с)колько раз|(В|в)сегда делай|(Н|н)икогда не делай|(З|з)апиши (это |себе )?(правило|урок)|(Т|т)ы ошибся|(О|о)шибка:|(Н|н)а будущее'

pole() { # pole <имя поля> : значение строкового поля JSON (грубо, без разбора экранирования)
  printf '%s' "$vhod" | tr '\n' ' ' | sed -nE "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"(([^\"\\\\]|\\\\.)*)\".*/\\1/p"
}

NAPOMINANIE="Человек поправил тебя или попросил запомнить. В этом ответе запиши урок во второй мозг по навыку zapomni: одной строкой с датой в журнал $JURNAL (факт о человеке в нужный файл memory/), и покажи записанную строку. Разовая ли это просьба, не ясно: спроси «Запомнить на будущее, да или нет?»"
PRICHINA="Перед тем как закончить: человек поправил тебя или сказал «запомни», а журнал уроков не обновлён. Допиши урок одной строкой с датой в $JURNAL по навыку zapomni и покажи эту строку. Если это была разовая просьба, коротко спроси, запомнить ли её на будущее"

json_str() { # строку в JSON-строку
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | tr '\n' ' '
}

if [ "$SOBYTIE" = prompt ]; then
  if [ "$PROG" = antigravity ]; then
    nomer=$(printf '%s' "$vhod" | tr '\n' ' ' | sed -nE 's/.*"invocationNum"[[:space:]]*:[[:space:]]*([0-9]+).*/\1/p')
    tekst=$(pole lastUserInput)
    # В Antigravity invocationNum растёт на каждом шаге диалога (0 бывает только в первом сообщении чата).
    # Новую реплику человека определяем по смене lastUserInput; повторный вызов внутри того же хода пропускаем
    if [ -n "$tekst" ]; then
      pred=""
      [ -f "$POSLEDNYAYA" ] && pred=$(cat "$POSLEDNYAYA" 2>/dev/null)
      if [ -n "$nomer" ] && [ "$nomer" != 0 ] && [ "$tekst" = "$pred" ]; then
        echo '{}'
        exit 0
      fi
      printf '%s' "$tekst" > "$POSLEDNYAYA"
    elif [ -n "$nomer" ] && [ "$nomer" != 0 ]; then
      echo '{}'
      exit 0
    fi
  else
    tekst=$(pole prompt)
  fi
  [ -n "$tekst" ] || tekst="$vhod"
  if printf '%s' "$tekst" | grep -Eq "$TRIGGER"; then
    printf '1\n' > "$OTMETKA"
    if [ "$PROG" = antigravity ]; then
      printf '{"injectSteps":[{"systemMessage":{"systemMessage":"%s"}}]}\n' "$(json_str "$NAPOMINANIE")"
    else
      printf '%s\n' "$NAPOMINANIE"
    fi
  elif [ "$PROG" = antigravity ]; then
    echo '{}'
  fi
  exit 0
fi

if [ "$SOBYTIE" = stop ]; then
  otpustit() {
    if [ "$PROG" = antigravity ]; then echo '{"decision":"stop"}'; fi
    exit 0
  }
  [ -f "$OTMETKA" ] || otpustit
  [ "$(cat "$OTMETKA" 2>/dev/null)" = 1 ] || otpustit
  # урок уже записан после отметки: снимаем отметку
  if [ -f "$JURNAL" ] && [ "$JURNAL" -nt "$OTMETKA" ]; then printf '0\n' > "$OTMETKA"; otpustit; fi
  # уже продолжали один раз: больше не держим, чтобы не было петли
  if printf '%s' "$vhod" | tr -d ' \n' | grep -Eq '"(stop_hook_active|continuationActive)":true'; then
    printf '0\n' > "$OTMETKA"; otpustit
  fi
  if [ "$PROG" = antigravity ]; then
    printf '{"decision":"continue","reason":"%s"}\n' "$(json_str "$PRICHINA")"
  else
    printf '{"decision":"block","reason":"%s"}\n' "$(json_str "$PRICHINA")"
  fi
  exit 0
fi

exit 0
