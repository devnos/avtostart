# «Учится сам» (Windows; подходит Windows PowerShell 5.1 и PowerShell 7). Хук второго мозга для Claude Code, Codex и Antigravity
# Вызов: powershell -NoProfile -ExecutionPolicy Bypass -File uroki.ps1 <prompt|stop> <claude|codex|antigravity>, на входе JSON от программы
#  prompt: человек поправил ИИ или сказал «запомни» -> отметка «жду урок» и напоминание в контекст
#  stop:   отметка стоит, а журнал uroki.md после неё не менялся -> ИИ продолжает ответ и записывает урок (один раз)
# Ничего не удаляет
param([string]$Sobytie, [string]$Prog)

[Console]::InputEncoding = [Text.Encoding]::UTF8
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$Mozg = Split-Path -Parent $PSScriptRoot
$Jurnal = Join-Path $Mozg 'uroki.md'
$Sluzh = Join-Path $Mozg '.avtostart'
$Otmetka = Join-Path $Sluzh 'zhdu-uroka'
$Poslednyaya = Join-Path $Sluzh 'poslednyaya-replika.txt'
$Utf8NoBom = New-Object Text.UTF8Encoding($false)
if (-not (Test-Path -LiteralPath $Sluzh)) { New-Item -ItemType Directory -Force -Path $Sluzh | Out-Null }

$vhod = [Console]::In.ReadToEnd()
$dannye = $null
try { $dannye = $vhod | ConvertFrom-Json } catch { $dannye = $null }

$Trigger = 'запомни|не делай так|больше так не|больше не делай|так не делай|не так([ ,.!?]|$)|неправильно|я же (говорил|просил|писал)|сколько раз|всегда делай|никогда не делай|запиши (это |себе )?(правило|урок)|ты ошибся|ошибка:|на будущее'
$Napominanie = "Человек поправил тебя или попросил запомнить. В этом ответе запиши урок во второй мозг по навыку zapomni: одной строкой с датой в журнал $Jurnal (факт о человеке в нужный файл memory/), и покажи записанную строку. Разовая ли это просьба, не ясно: спроси «Запомнить на будущее, да или нет?»"
$Prichina = "Перед тем как закончить: человек поправил тебя или сказал «запомни», а журнал уроков не обновлён. Допиши урок одной строкой с датой в $Jurnal по навыку zapomni и покажи эту строку. Если это была разовая просьба, коротко спроси, запомнить ли её на будущее"

function Json($obj) { Write-Output ($obj | ConvertTo-Json -Compress -Depth 10) }
function Pishi-Otmetku($znak) { [IO.File]::WriteAllText($Otmetka, "$znak`n", $Utf8NoBom) }

if ($Sobytie -eq 'prompt') {
  $tekst = $null
  if ($dannye) {
    if ($Prog -eq 'antigravity') {
      $tekst = $dannye.lastUserInput
      if ($tekst) {
        $pred = ''
        if (Test-Path -LiteralPath $Poslednyaya) { $pred = [IO.File]::ReadAllText($Poslednyaya, $Utf8NoBom) }
        if ($null -ne $dannye.invocationNum -and [int]$dannye.invocationNum -ne 0 -and $tekst -eq $pred) { Write-Output '{}'; exit 0 }
        [IO.File]::WriteAllText($Poslednyaya, [string]$tekst, $Utf8NoBom)
      } elseif ($null -ne $dannye.invocationNum -and [int]$dannye.invocationNum -ne 0) {
        Write-Output '{}'
        exit 0
      }
    } else { $tekst = $dannye.prompt }
  }
  if (-not $tekst) { $tekst = $vhod }
  if ($tekst -match $Trigger) {
    Pishi-Otmetku '1'
    if ($Prog -eq 'antigravity') { Json @{ injectSteps = @(@{ systemMessage = @{ systemMessage = $Napominanie } }) } }
    else { Write-Output $Napominanie }
  } elseif ($Prog -eq 'antigravity') { Write-Output '{}' }
  exit 0
}

if ($Sobytie -eq 'stop') {
  function Otpustit { if ($Prog -eq 'antigravity') { Write-Output '{"decision":"stop"}' }; exit 0 }
  if (-not (Test-Path -LiteralPath $Otmetka)) { Otpustit }
  if (([IO.File]::ReadAllText($Otmetka)).Trim() -ne '1') { Otpustit }
  if ((Test-Path -LiteralPath $Jurnal) -and ((Get-Item -LiteralPath $Jurnal).LastWriteTimeUtc -gt (Get-Item -LiteralPath $Otmetka).LastWriteTimeUtc)) { Pishi-Otmetku '0'; Otpustit }
  $uzhe = $false
  if ($dannye) { $uzhe = ($dannye.stop_hook_active -eq $true) -or ($dannye.continuationActive -eq $true) }
  if ($uzhe) { Pishi-Otmetku '0'; Otpustit }
  if ($Prog -eq 'antigravity') { Json ([ordered]@{ decision = 'continue'; reason = $Prichina }) }
  else { Json ([ordered]@{ decision = 'block'; reason = $Prichina }) }
  exit 0
}
exit 0
