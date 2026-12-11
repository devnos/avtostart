# Автостарт для Windows: второй мозг в папке «Мой ИИ» + Claude Code, Codex и Antigravity на уровне пользователя (в любой папке)
# Подходит Windows PowerShell 5.1 и PowerShell 7
# Вызов: powershell -NoProfile -ExecutionPolicy Bypass -File ustanovit.ps1 [-Rezhim ustanovit|proverka|otkat]
#   ustanovit  ставит мозг и подключает его ко всем трём программам, в конце печатает проверку
#   proverka   только проверка: что где лежит
#   otkat      возвращает настройки программ как было до установки (из копий), мозг с твоими ответами не трогает
# Ничего не удаляет. Чужие настройки не перезаписывает: JSON и TOML сливает (свои ключи добавляет, чужие сохраняет),
# в md дописывает блок между метками avtostart:start и avtostart:end. Перед любой правкой файла кладёт копию
# <файл>.avtostart-kopiya-<время>. Повторный запуск ничего не дублирует
param([ValidateSet('ustanovit', 'proverka', 'otkat')][string]$Rezhim = 'ustanovit')
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}

$Paket = Split-Path -Parent $PSScriptRoot
$Dom = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
$Mozg = Join-Path $Dom 'Мой ИИ'
$ClaudeDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $Dom '.claude' }
$CodexDir = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $Dom '.codex' }
$AgentsSkills = Join-Path $Dom '.agents/skills'
$GeminiDir = Join-Path $Dom '.gemini'
$Sluzh = Join-Path $Mozg '.avtostart'
$Zhurnal = Join-Path $Sluzh 'zhurnal.tsv'
$Metka = Get-Date -Format 'yyyyMMdd-HHmmss'
$Vrem = Join-Path $Sluzh "vremennoe-$Metka"
$Navyki = @('moy-ii-znaet-menya', 'zapomni', 'post-v-moem-stile', 'plan-do-koda', 'nezavisimaya-proverka', 'chistyy-tekst', 'proverka-pered-sdachey', 'golos-i-skrinshoty', 'audit-skilla', 'sborka-sayta')
$Utf8 = New-Object Text.UTF8Encoding($false)
$Ps = (Get-Process -Id $PID).Path

$MozgSlash = $Mozg.Replace('\', '/')
$UrokiPromptC = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$MozgSlash/hooks/uroki.ps1`" prompt"
$UrokiStopC = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$MozgSlash/hooks/uroki.ps1`" stop"
$StopKranyC = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$MozgSlash/hooks/stop-krany.ps1`""

$script:Polozheno = 0; $script:Uzhe = 0; $script:Izmeneno = 0; $script:Konflikt = 0; $script:Problem = 0; $script:Net = 0

function Papka-Dlya([string]$Put) { $d = Split-Path -Parent $Put; if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Force -Path $d | Out-Null } }
function Zhurnal([string]$Typ, [string]$Put, [string]$Kopiya) { Papka-Dlya $Zhurnal; [IO.File]::AppendAllText($Zhurnal, "$Typ`t$Put`t$Kopiya`n", $Utf8) }
function Nash([string]$Put) { (Test-Path -LiteralPath $Zhurnal) -and ([IO.File]::ReadAllText($Zhurnal, $Utf8).Contains("`t$Put`t")) }
function Odinakovy([string]$A, [string]$B) { (Get-FileHash -LiteralPath $A).Hash -eq (Get-FileHash -LiteralPath $B).Hash }

function Polozhit-Mozg([string]$Iz, [string]$Dst) {
  $src = if ([IO.Path]::IsPathRooted($Iz)) { $Iz } else { Join-Path $Paket $Iz }
  if (-not (Test-Path -LiteralPath $src) -and $Iz.StartsWith('mozg/')) { $src = Join-Path $Mozg ($Iz.Substring(5)) }
  Papka-Dlya $Dst
  if (Test-Path -LiteralPath $Dst) { Write-Output "уже есть, твои данные не трогаю: $Dst"; $script:Uzhe++ }
  elseif (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination $Dst; Zhurnal 'mozg' $Dst '-'; Write-Output "положил: $Dst"; $script:Polozheno++ }
  else { Write-Output "НЕТ   файла, пропускаю: $Iz"; $script:Problem++ }
}

function Polozhit-Navyka([string]$s, [string]$Dst) {
  Polozhit-Nash "mozg/skills/$s/SKILL.md" $Dst
}

function Polozhit-Nash([string]$Iz, [string]$Dst) {
  $src = $null
  $kandidaty = @()
  if ([IO.Path]::IsPathRooted($Iz)) { $kandidaty += $Iz }
  else {
    $kandidaty += (Join-Path $Paket $Iz)
    if ($Iz.StartsWith('mozg/')) { $kandidaty += (Join-Path $Mozg $Iz.Substring(5)) }
    else { $kandidaty += (Join-Path $Mozg $Iz) }
    if ($Iz -eq 'README.md') { $kandidaty += (Join-Path $Mozg 'ustanovka/README.md') }
  }
  foreach ($k in $kandidaty) { if (Test-Path -LiteralPath $k) { $src = $k; break } }
  if (-not $src) { Write-Output "НЕТ   файла, пропускаю: $Iz"; $script:Problem++; return }
  Papka-Dlya $Dst
  if (-not (Test-Path -LiteralPath $Dst)) { Copy-Item -LiteralPath $src -Destination $Dst; Zhurnal 'sozdan' $Dst '-'; Write-Output "положил: $Dst"; $script:Polozheno++ }
  elseif (Odinakovy $src $Dst) { Write-Output "уже стоит: $Dst"; $script:Uzhe++ }
  elseif (Nash $Dst) {
    $k = "$Dst.avtostart-kopiya-$Metka"; Copy-Item -LiteralPath $Dst -Destination $k; Copy-Item -LiteralPath $src -Destination $Dst -Force
    Zhurnal 'izmenen' $Dst $k; Write-Output "обновил (копия рядом): $Dst"; $script:Izmeneno++
  } else {
    Copy-Item -LiteralPath $src -Destination "$Dst.avtostart-novyy" -Force
    Write-Output "КОНФЛИКТ: $Dst уже был не от Автостарта, не трогаю, новый лежит рядом: $Dst.avtostart-novyy"; $script:Konflikt++
  }
}

function Zamenit([string]$Dst, [string]$Tekst) {
  Papka-Dlya $Dst
  $tmp = Join-Path $Vrem ([guid]::NewGuid().ToString('N'))
  Papka-Dlya $tmp
  [IO.File]::WriteAllText($tmp, $Tekst, $Utf8)
  if (-not (Test-Path -LiteralPath $Dst)) { Copy-Item -LiteralPath $tmp -Destination $Dst; Zhurnal 'sozdan' $Dst '-'; Write-Output "создал: $Dst"; $script:Polozheno++ }
  elseif (Odinakovy $Dst $tmp) { Write-Output "уже стоит: $Dst"; $script:Uzhe++ }
  else {
    $k = "$Dst.avtostart-kopiya-$Metka"; Copy-Item -LiteralPath $Dst -Destination $k; Copy-Item -LiteralPath $tmp -Destination $Dst -Force
    Zhurnal 'izmenen' $Dst $k; Write-Output "дополнил (копия до правки: $(Split-Path -Leaf $k)): $Dst"; $script:Izmeneno++
  }
}

function Bez-Bloka([string[]]$Stroki, [string]$Nachalo, [string]$Konec) {
  $out = New-Object System.Collections.ArrayList
  $skip = $false
  foreach ($s in $Stroki) {
    if ($s.StartsWith($Nachalo)) { $skip = $true }
    if (-not $skip) { [void]$out.Add($s) }
    if ($s.StartsWith($Konec)) { $skip = $false }
  }
  while ($out.Count -gt 0 -and $out[$out.Count - 1].Trim() -eq '') { $out.RemoveAt($out.Count - 1) }
  while ($out.Count -gt 0 -and $out[0].Trim() -eq '') { $out.RemoveAt(0) }
  return , $out.ToArray()
}

function Blok-Md([string]$Dst, [string]$Blok) {
  $blok = [IO.File]::ReadAllText((Join-Path $Paket $Blok), $Utf8)
  $ost = @()
  if (Test-Path -LiteralPath $Dst) { $ost = Bez-Bloka ([IO.File]::ReadAllLines($Dst, $Utf8)) '<!-- avtostart:start -->' '<!-- avtostart:end -->' }
  $tekst = if ($ost.Count -gt 0) { ($ost -join "`n") + "`n`n" + $blok } else { $blok }
  Zamenit $Dst $tekst
}

function Slit($a, $b) {
  if (($a -is [System.Collections.IList]) -and ($b -is [System.Collections.IList])) {
    $out = New-Object System.Collections.ArrayList
    foreach ($x in $a) { [void]$out.Add($x) }
    foreach ($x in $b) {
      $s = ConvertTo-Json -InputObject $x -Compress -Depth 50
      $est = $false
      foreach ($y in $out) { if ((ConvertTo-Json -InputObject $y -Compress -Depth 50) -eq $s) { $est = $true; break } }
      if (-not $est) { [void]$out.Add($x) }
    }
    return , $out.ToArray()
  }
  if (($a -is [System.Management.Automation.PSCustomObject]) -and ($b -is [System.Management.Automation.PSCustomObject])) {
    foreach ($p in $b.PSObject.Properties) {
      $imya = $p.Name
      if ($a.PSObject.Properties.Name -contains $imya) { $a.$imya = Slit $a.$imya $p.Value }
      else { $a | Add-Member -NotePropertyName $imya -NotePropertyValue $p.Value }
    }
    return $a
  }
  return $a
}

function Slit-Json([string]$Dst, [string]$Shablon, [hashtable]$Zamena) {
  $t = [IO.File]::ReadAllText((Join-Path $Paket $Shablon), $Utf8)
  foreach ($k in $Zamena.Keys) { $v = (ConvertTo-Json -InputObject ([string]$Zamena[$k])); $t = $t.Replace($k, $v.Substring(1, $v.Length - 2)) }
  $patch = $t | ConvertFrom-Json
  $cel = New-Object PSObject
  if (Test-Path -LiteralPath $Dst) {
    $tekst = [IO.File]::ReadAllText($Dst, $Utf8)
    if ($tekst.Trim() -ne '') {
      try { $cel = $tekst | ConvertFrom-Json } catch { Write-Output "НЕ СЛИЛ: $Dst (не читается как JSON). Файл не трогаю, его нужно поправить вручную"; $script:Problem++; return }
    }
  }
  if (-not ($cel -is [System.Management.Automation.PSCustomObject])) { Write-Output "НЕ СЛИЛ: $Dst (внутри не объект)"; $script:Problem++; return }
  $itog = Slit $cel $patch
  Zamenit $Dst ((ConvertTo-Json -InputObject $itog -Depth 50) + "`n")
}

function Codex-Config {
  $dst = Join-Path $CodexDir 'config.toml'
  $ost = @()
  if (Test-Path -LiteralPath $dst) { $ost = Bez-Bloka ([IO.File]::ReadAllLines($dst, $Utf8)) '# avtostart:start' '# avtostart:end' }
  $verh = @(); foreach ($s in $ost) { if ($s -match '^\s*\[') { break }; $verh += $s }
  $vstavka = @()
  if (-not ($verh | Where-Object { $_ -match '^\s*approval_policy\s*=' })) { $vstavka += 'approval_policy = "on-request"' }
  if (-not ($verh | Where-Object { $_ -match '^\s*sandbox_mode\s*=' })) { $vstavka += 'sandbox_mode = "workspace-write"' }
  $chasti = @()
  if ($vstavka.Count -gt 0) { $chasti += (@('# avtostart:start (Codex спрашивает перед выходом из песочницы, пишет только в рабочую папку)') + $vstavka + @('# avtostart:end')) -join "`n" }
  if ($ost.Count -gt 0) { $chasti += ($ost -join "`n") }
  $niz = @()
  if (-not ($ost | Where-Object { $_ -match '^\s*\[mcp_servers\.context7\]' })) { $niz += '[mcp_servers.context7]'; $niz += 'url = "https://mcp.context7.com/mcp"' }
  if (-not ($ost | Where-Object { $_ -match '^\s*\[sandbox_workspace_write\]' })) { $niz += '[sandbox_workspace_write]'; $niz += "writable_roots = ['$Mozg']" }
  if ($niz.Count -gt 0) { $chasti += (@('# avtostart:start (подсказчик документации и запись в папку второго мозга)') + $niz + @('# avtostart:end')) -join "`n" }
  Zamenit $dst (($chasti -join "`n`n") + "`n")
}

function Ustanovit {
  New-Item -ItemType Directory -Force -Path $Vrem | Out-Null
  Write-Output "=== Второй мозг: $Mozg"
  Polozhit-Mozg 'mozg/AGENTS.md' (Join-Path $Mozg 'AGENTS.md')
  foreach ($f in @('SOUL', 'VOICE', 'AUDIENCE', 'DESIGN')) { Polozhit-Mozg "mozg/memory/$f.md" (Join-Path $Mozg "memory/$f.md") }
  Polozhit-Mozg 'mozg/uroki.md' (Join-Path $Mozg 'uroki.md')
  foreach ($s in $Navyki) { Polozhit-Navyka $s (Join-Path $Mozg "skills/$s/SKILL.md") }
  foreach ($t in @('anti-slop-check.mjs')) { Polozhit-Nash "mozg/tools/$t" (Join-Path $Mozg "tools/$t") }
  foreach ($h in @('uroki.sh', 'uroki.ps1', 'stop-krany.sh', 'stop-krany.ps1')) { Polozhit-Nash "mozg/hooks/$h" (Join-Path $Mozg "hooks/$h") }
  foreach ($f in @('ustanovit.sh', 'ustanovit.ps1', 'sliyanie.js')) { Polozhit-Nash "ustanovka/$f" (Join-Path $Mozg "ustanovka/$f") }
  Polozhit-Nash 'README.md' (Join-Path $Mozg 'ustanovka/README.md')
  Polozhit-Nash 'SKILL.md' (Join-Path $Mozg 'ustanovka/SKILL.md')

  Write-Output "=== Claude Code: $ClaudeDir"
  Blok-Md (Join-Path $ClaudeDir 'CLAUDE.md') 'programmy/claude/CLAUDE-blok.md'
  Slit-Json (Join-Path $ClaudeDir 'settings.json') 'programmy/claude/settings-patch.json' @{ '__MOZG__' = $Mozg; '__UROKI_PROMPT__' = "$UrokiPromptC claude"; '__UROKI_STOP__' = "$UrokiStopC claude" }
  foreach ($s in $Navyki) { Polozhit-Navyka $s (Join-Path $ClaudeDir "skills/$s/SKILL.md") }

  Write-Output "=== Codex: $CodexDir"
  Blok-Md (Join-Path $CodexDir 'AGENTS.md') 'programmy/codex/AGENTS-blok.md'
  Codex-Config
  Slit-Json (Join-Path $CodexDir 'hooks.json') 'programmy/codex/hooks-patch.json' @{ '__UROKI_PROMPT__' = "$UrokiPromptC codex"; '__UROKI_STOP__' = "$UrokiStopC codex" }
  Polozhit-Nash 'programmy/codex/avtostart-stop-krany.rules' (Join-Path $CodexDir 'rules/avtostart-stop-krany.rules')
  foreach ($s in $Navyki) { Polozhit-Navyka $s (Join-Path $AgentsSkills "$s/SKILL.md") }

  Write-Output "=== Antigravity: $GeminiDir"
  Blok-Md (Join-Path $GeminiDir 'GEMINI.md') 'programmy/antigravity/GEMINI-blok.md'
  Slit-Json (Join-Path $GeminiDir 'config/hooks.json') 'programmy/antigravity/hooks-patch.json' @{ '__STOP_KRANY__' = $StopKranyC; '__UROKI_PROMPT__' = "$UrokiPromptC antigravity"; '__UROKI_STOP__' = "$UrokiStopC antigravity" }
  Slit-Json (Join-Path $GeminiDir 'config/mcp_config.json') 'programmy/antigravity/mcp-patch.json' @{}
  Slit-Json (Join-Path $GeminiDir 'config/config.json') 'programmy/antigravity/config-patch.json' @{}
  Slit-Json (Join-Path $GeminiDir 'antigravity-cli/settings.json') 'programmy/antigravity/cli-settings-patch.json' @{}
  Slit-Json (Join-Path $GeminiDir 'config/skills.json') 'programmy/antigravity/skills-patch.json' @{ '__MOZG_SKILLS__' = (Join-Path $Mozg 'skills') }
  foreach ($s in $Navyki) { Polozhit-Navyka $s (Join-Path $GeminiDir "config/skills/$s/SKILL.md") }

  Write-Output ''
  Write-Output "Установка: положил $($script:Polozheno), дополнил $($script:Izmeneno), уже стояло $($script:Uzhe), конфликтов $($script:Konflikt), проблем $($script:Problem)"
}

function Est([string]$Put, [string]$Chto) { if (Test-Path -LiteralPath $Put -PathType Leaf) { Write-Output "есть  $Chto" } else { Write-Output "НЕТ   $Chto ($Put)"; $script:Net++ } }
function Soderzhit([string]$Put, [string]$Stroka, [string]$Chto) {
  if ((Test-Path -LiteralPath $Put) -and ([IO.File]::ReadAllText($Put, $Utf8).Contains($Stroka))) { Write-Output "есть  $Chto" } else { Write-Output "НЕТ   $Chto ($Put)"; $script:Net++ }
}
function Json-Ok([string]$Put, [string]$Chto) {
  try { [IO.File]::ReadAllText($Put, $Utf8) | ConvertFrom-Json | Out-Null; Write-Output "есть  $Chto читается как JSON" } catch { Write-Output "НЕТ   $Chto не читается как JSON"; $script:Net++ }
}
function Navyki-V([string]$Dir, [string]$Chto) {
  $n = 0; foreach ($s in $Navyki) { if (Test-Path -LiteralPath (Join-Path $Dir "$s/SKILL.md")) { $n++ } }
  $vsego = $Navyki.Count
  if ($n -eq $vsego) { Write-Output "есть  $vsego навыков из $vsego в $Chto" } else { Write-Output "НЕТ   навыков в $Chto`: $n из $vsego"; $script:Net++ }
}

function Proverka {
  Write-Output ''
  Write-Output "=== Проверка второго мозга: $Mozg"
  Est (Join-Path $Mozg 'AGENTS.md') 'главные правила с тремя стоп-кранами (AGENTS.md)'
  foreach ($f in @('SOUL', 'VOICE', 'AUDIENCE', 'DESIGN')) { Est (Join-Path $Mozg "memory/$f.md") "память memory/$f.md" }
  Est (Join-Path $Mozg 'uroki.md') 'журнал уроков uroki.md'
  Navyki-V (Join-Path $Mozg 'skills') 'мозге'
  Est (Join-Path $Mozg 'hooks/uroki.ps1') 'хук «учится сам»'
  Est (Join-Path $Mozg 'hooks/stop-krany.ps1') 'хук стоп-кранов'
  Write-Output '=== Claude Code'
  Soderzhit (Join-Path $ClaudeDir 'CLAUDE.md') '@~/Мой\ ИИ/AGENTS.md' 'CLAUDE.md подключает второй мозг в любой папке'
  Json-Ok (Join-Path $ClaudeDir 'settings.json') 'settings.json'
  Soderzhit (Join-Path $ClaudeDir 'settings.json') '"Bash(rm *)"' 'запрет удаления в settings.json'
  Soderzhit (Join-Path $ClaudeDir 'settings.json') '"Read(./.env)"' 'защита секретов (.env) в settings.json'
  Soderzhit (Join-Path $ClaudeDir 'settings.json') 'stop claude' 'хук «учится сам» в конце ответа (Stop)'
  Navyki-V (Join-Path $ClaudeDir 'skills') '~/.claude/skills'
  Write-Output '=== Codex'
  Soderzhit (Join-Path $CodexDir 'AGENTS.md') 'avtostart:start' 'AGENTS.md Codex ведёт во второй мозг'
  Soderzhit (Join-Path $CodexDir 'config.toml') 'context7' 'config.toml: подсказчик документации'
  Json-Ok (Join-Path $CodexDir 'hooks.json') 'hooks.json Codex'
  Soderzhit (Join-Path $CodexDir 'hooks.json') 'stop codex' 'хук «учится сам» в Codex'
  Est (Join-Path $CodexDir 'rules/avtostart-stop-krany.rules') 'стоп-краны Codex (rules)'
  Navyki-V $AgentsSkills '~/.agents/skills'
  Write-Output '=== Antigravity'
  Soderzhit (Join-Path $GeminiDir 'GEMINI.md') 'avtostart:start' 'GEMINI.md подключает второй мозг'
  Json-Ok (Join-Path $GeminiDir 'config/hooks.json') 'hooks.json Antigravity'
  Soderzhit (Join-Path $GeminiDir 'config/hooks.json') 'stop-krany.ps1' 'хук стоп-кранов Antigravity'
  Soderzhit (Join-Path $GeminiDir 'config/hooks.json') 'stop antigravity' 'хук «учится сам» в Antigravity'
  Json-Ok (Join-Path $GeminiDir 'config/mcp_config.json') 'mcp_config.json'
  Json-Ok (Join-Path $GeminiDir 'config/config.json') 'базовые настройки config.json'
  Soderzhit (Join-Path $GeminiDir 'config/config.json') 'allowAgentAccessNonWorkspaceFiles' 'доступ Antigravity к папке «Мой ИИ»'
  Json-Ok (Join-Path $GeminiDir 'antigravity-cli/settings.json') 'настройки antigravity-cli'
  Json-Ok (Join-Path $GeminiDir 'config/skills.json') 'реестр навыков skills.json'
  Navyki-V (Join-Path $GeminiDir 'config/skills') '~/.gemini/config/skills'
  Write-Output '=== Хуки отвечают'
  $sk = Join-Path $Mozg 'hooks/stop-krany.ps1'
  if (Test-Path -LiteralPath $sk) {
    $p1 = '{"toolCall":{"name":"run_command","args":{"CommandLine":"dir"}}}' | & $Ps -NoProfile -ExecutionPolicy Bypass -File $sk
    $p2 = '{"toolCall":{"name":"run_command","args":{"CommandLine":"del proba.txt"}}}' | & $Ps -NoProfile -ExecutionPolicy Bypass -File $sk
    $p3 = '{"toolCall":{"name":"read_file","args":{"Path":"C:/proj/.env"}}}' | & $Ps -NoProfile -ExecutionPolicy Bypass -File $sk
    if (("$p1" -match '"allow"') -and ("$p2" -match '"deny"') -and ("$p3" -match '"deny"')) { Write-Output 'есть  стоп-кран: обычная команда разрешена, удаление и чтение .env запрещены' } else { Write-Output "НЕТ   стоп-кран ответил не так: $p1 $p2 $p3"; $script:Net++ }
  }
  $ur = Join-Path $Mozg 'hooks/uroki.ps1'
  if (Test-Path -LiteralPath $ur) {
    $proba = Join-Path $Sluzh "proba-$Metka/m"
    New-Item -ItemType Directory -Force -Path (Join-Path $proba 'hooks') | Out-Null
    Copy-Item -LiteralPath $ur -Destination (Join-Path $proba 'hooks/uroki.ps1')
    [IO.File]::WriteAllText((Join-Path $proba 'uroki.md'), "# журнал`n", $Utf8)
    Start-Sleep -Seconds 1
    $pk = Join-Path $proba 'hooks/uroki.ps1'
    $o1 = '{"prompt":"Запомни: пиши короче"}' | & $Ps -NoProfile -ExecutionPolicy Bypass -File $pk prompt claude
    $o2 = '{"stop_hook_active":false}' | & $Ps -NoProfile -ExecutionPolicy Bypass -File $pk stop claude
    if (("$o1" -match 'zapomni') -and ("$o2" -match '"block"')) { Write-Output 'есть  «учится сам»: на «запомни» напоминает, без записи урока не даёт закончить' } else { Write-Output "НЕТ   «учится сам» ответил не так: $o1 $o2"; $script:Net++ }
  }
  Write-Output ''
  if ($script:Net -eq 0) { Write-Output 'ИТОГ: всё на месте во всех трёх программах' } else { Write-Output "ИТОГ: не хватает $($script:Net)" }
}

function Otkat {
  if (-not (Test-Path -LiteralPath $Zhurnal)) { Write-Output "Откатывать нечего: журнал установки не найден ($Zhurnal)"; exit 0 }
  Write-Output "=== Откат по журналу $Zhurnal"
  $stroki = [IO.File]::ReadAllLines($Zhurnal, $Utf8)
  [array]::Reverse($stroki)
  foreach ($s in $stroki) {
    $c = $s.Split("`t")
    if ($c.Count -lt 3) { continue }
    if ($c[0] -eq 'izmenen' -and (Test-Path -LiteralPath $c[2])) {
      Copy-Item -LiteralPath $c[1] -Destination "$($c[1]).avtostart-do-otkata-$Metka" -Force
      Copy-Item -LiteralPath $c[2] -Destination $c[1] -Force; Write-Output "вернул как было: $($c[1])"
    } elseif ($c[0] -eq 'sozdan' -and (Test-Path -LiteralPath $c[1])) {
      Rename-Item -LiteralPath $c[1] -NewName ((Split-Path -Leaf $c[1]) + ".avtostart-otklyucheno-$Metka"); Write-Output "отключил (переименовал): $($c[1])"
    }
  }
  Rename-Item -LiteralPath $Zhurnal -NewName "zhurnal-otkachen-$Metka.tsv"
  Write-Output "Готово. Второй мозг с твоими ответами остался в $Mozg. Настройки программ вернулись к состоянию до установки"
}

switch ($Rezhim) {
  'ustanovit' { Ustanovit; Proverka; if (($script:Net -eq 0) -and ($script:Konflikt -eq 0) -and ($script:Problem -eq 0)) { exit 0 }; exit 1 }
  'proverka' { Proverka; if ($script:Net -eq 0) { exit 0 }; exit 1 }
  'otkat' { Otkat }
}
