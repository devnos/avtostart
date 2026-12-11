# Стоп-краны Автостарта для Antigravity (Windows). Хук PreToolUse: Antigravity передаёт на вход JSON с вызовом инструмента
# Команда удаления и chmod 777: запрет. Чтение файлов с секретами (.env, .pem, .key, credentials.json): запрет.
# Команда отправки наружу: спросить человека. Остальное: как решат настройки Antigravity
# Подходит Windows PowerShell 5.1 и PowerShell 7

[Console]::InputEncoding = [Text.Encoding]::UTF8
[Console]::OutputEncoding = [Text.Encoding]::UTF8

function Otvet($decision, $reason) {
  $o = [ordered]@{ decision = $decision }
  if ($reason) { $o.reason = $reason }
  Write-Output ($o | ConvertTo-Json -Compress)
}

$vhod = [Console]::In.ReadToEnd()
$cmd = $null
$imya = $null
$put = $null
try {
  $dannye = $vhod | ConvertFrom-Json
  $imya = $dannye.toolCall.name
  $cmd = $dannye.toolCall.args.CommandLine
  $put = $dannye.toolCall.args.Path
} catch {
  $cmd = $null
}

if ($imya -eq 'read_file' -or ((-not $imya) -and ($vhod -match '"name"\s*:\s*"read_file"'))) {
  if (-not $put) { $put = $vhod }
  if ($put -match '(^|[/\\])\.env\.(example|sample|template)$') { Otvet 'allow' $null; exit 0 }
  if ($put -match '(^|[/\\])\.env($|\.)|(\.pem|\.key)$|(^|[/\\])credentials\.json$') {
    Otvet 'deny' 'Стоп-кран Автостарта: в этом файле могут быть ключи или пароли (.env, .pem, .key, credentials.json). Не читай его сам, попроси человека проверить нужную строку'
    exit 0
  }
  Otvet 'allow' $null
  exit 0
}

if ($imya -and $imya -ne 'run_command') { Otvet 'allow' $null; exit 0 }
if (-not $cmd) {
  if ($vhod -notmatch 'run_command') { Otvet 'allow' $null; exit 0 }
  $cmd = $vhod
}

$udalenie = '(^|[^\w.-])(rm|rmdir|unlink|shred|trash|srm|del|erase|rd|ri)(\s|$)|Remove-Item|Clear-Content|find\s.*-delete|git\s+(clean|rm)(\s|$)|git\s+reset\s+--hard|git\s+branch\s+(-D|--delete)|git\s+push.*\s(-f|--force)|chmod\s+777(\s|$)'
$otpravka = 'git\s+push|(npm|pnpm|yarn)\s+publish|(^|[^\w.-])(curl|wget|iwr|irm|scp|sftp|rsync|ssh|gh|vercel|netlify)(\s|$)|Invoke-WebRequest|Invoke-RestMethod|firebase\s+deploy'

if ($cmd -match $udalenie) {
  Otvet 'deny' 'Стоп-кран Автостарта: удалять файлы и менять опасные права (chmod 777) можно только после «да» человека. Скажи ему, что хочешь сделать и зачем, обходить запрет другой командой нельзя'
  exit 0
}
if ($cmd -match $otpravka) {
  Otvet 'ask' 'Стоп-кран Автостарта: команда может отправить данные наружу. Нужно «да» человека'
  exit 0
}
Otvet 'allow' $null
