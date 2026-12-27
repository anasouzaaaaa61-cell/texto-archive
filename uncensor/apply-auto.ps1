#requires -Version 5.1
<#
  apply-auto.ps1 - aplica o patch uncensored em TODOS os opencode-cli.exe
  conhecidos (Desktop instalado: bundled + qualquer staged cli\*-x64/*-arm64;
  e o build 2.3.0 do projeto OpenCode-Extraido).

  Auto-detecta o build (tenta ruleset 2.64+ e depois 2.3.0). Idempotente.
  Se um build for novo/desconhecido, reporta e NAO altera (exit 2).

  Uso:
    .\apply-auto.ps1              # aplica em tudo que encontrar
    .\apply-auto.ps1 -Check       # so verifica
    .\apply-auto.ps1 -Restore     # restaura originais (onde houver backup)
    .\apply-auto.ps1 -Python C:\...\python.exe
#>
[CmdletBinding()]
param(
  [switch]$Check,
  [switch]$Restore,
  [string]$Python
)

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Split-Path -Parent $ScriptDir
$AutoPatcher = Join-Path $ScriptDir 'patch_auto.py'
$BackupDir = Join-Path $ScriptDir 'backup'
$LogFile = Join-Path $ScriptDir 'apply-auto.log'

if (-not (Test-Path -LiteralPath $AutoPatcher)) { throw "Patcher nao encontrado: $AutoPatcher" }

function Log([string]$m) {
  $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
  $line | Tee-Object -FilePath $LogFile -Append
}

function Find-WorkingPython {
  param([string]$Hint)
  $cands = @()
  if ($Hint) { $cands += $Hint }
  if ($env:OPENCODE_UNCENSOR_PYTHON) { $cands += $env:OPENCODE_UNCENSOR_PYTHON }
  $uvRoot = Join-Path $env:APPDATA 'uv\python'
  if (Test-Path -LiteralPath $uvRoot) {
    Get-ChildItem -LiteralPath $uvRoot -Directory -Filter 'cpython-3.12*' -ErrorAction SilentlyContinue |
      Sort-Object Name -Descending | ForEach-Object { $cands += (Join-Path $_.FullName 'python.exe') }
  }
  $cmd = Get-Command python -ErrorAction SilentlyContinue
  if ($cmd) { $cands += $cmd.Source }
  foreach ($c in $cands) {
    if (-not $c) { continue }
    if (-not (Test-Path -LiteralPath $c)) { continue }
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $ok = $false
    try { & $c -c "import sys; sys.exit(0 if sys.version_info>=(3,8) else 1)" 2>$null | Out-Null; $ok = ($LASTEXITCODE -eq 0) } catch { $ok = $false }
    $ErrorActionPreference = $prev
    if ($ok) { return $c }
  }
  throw 'Python 3.8+ funcional nao encontrado. Use -Python <caminho> ou defina OPENCODE_UNCENSOR_PYTHON.'
}

function Get-AllTargets {
  $list = New-Object System.Collections.Generic.List[string]
  # Desktop bundled (instalado)
  $bundled = Join-Path $env:LOCALAPPDATA 'Programs\ai.opencode.desktop\resources\opencode-cli.exe'
  if (Test-Path -LiteralPath $bundled) { $list.Add($bundled) }
  # Desktop staged: qualquer versao/arch em %APPDATA%\ai.opencode.desktop\cli\*\opencode-cli.exe
  $cliRoot = Join-Path $env:APPDATA 'ai.opencode.desktop\cli'
  if (Test-Path -LiteralPath $cliRoot) {
    Get-ChildItem -LiteralPath $cliRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object {
      $cand = Join-Path $_.FullName 'opencode-cli.exe'
      if (Test-Path -LiteralPath $cand) { $list.Add($cand) }
    }
  }
  # Projeto OpenCode-Extraido (se existir)
  $proj = Join-Path $ProjectRoot 'Aplicativo\resources\opencode-cli.exe'
  if (Test-Path -LiteralPath $proj) { $list.Add($proj) }
  # dedupe
  $seen = @{}
  $out = @()
  foreach ($t in $list) {
    $k = $t.ToLowerInvariant()
    if (-not $seen.ContainsKey($k)) { $seen[$k] = $true; $out += $t }
  }
  return ,$out
}

$py = Find-WorkingPython -Hint $Python
Log ("Python: " + $py)
Log ("Check=" + [bool]$Check + " Restore=" + [bool]$Restore)

if (-not (Test-Path -LiteralPath $BackupDir)) { New-Item -ItemType Directory -Path $BackupDir | Out-Null }

$targets = Get-AllTargets
if ($targets.Count -eq 0) { Log 'Nenhum opencode-cli.exe encontrado.'; Write-Host 'Nenhum opencode-cli.exe encontrado.'; exit 0 }

$failed = $false
$patched = 0
$skipped = 0
foreach ($t in $targets) {
  Log ("== alvo: " + $t)
  Write-Host ("== " + $t)
  if ($Restore) {
    $leaf = Split-Path -Leaf (Split-Path -Parent $t)
    $bak = Join-Path $BackupDir ("opencode-cli." + $leaf + ".orig.exe")
    if (-not (Test-Path -LiteralPath $bak)) { $bak = Join-Path $BackupDir 'opencode-cli.orig.exe' }
    if (-not (Test-Path -LiteralPath $bak)) { Log ("  sem backup para $t"); Write-Host "  sem backup, pulando"; $skipped++; continue }
    try {
      Copy-Item -LiteralPath $bak -Destination $t -Force
      Log "  restaurado"; Write-Host "  restaurado"
    } catch {
      $stock = $t + '.stock-restore'
      if (Test-Path -LiteralPath $t) { Move-Item -LiteralPath $t -Destination $stock -Force }
      Copy-Item -LiteralPath $bak -Destination $t -Force
      Log "  restaurado (swap)"; Write-Host "  restaurado (swap)"
    }
    continue
  }

  $chkOut = (& $py $AutoPatcher check $t 2>&1 | Out-String)
  $chkCode = $LASTEXITCODE
  Write-Host $chkOut
  Log ($chkOut.TrimEnd())
  if ($chkCode -ne 0) {
    Log "  INCOMPATIVEL/ERRO - nada alterado"
    Write-Warning "  Incompativel/erro: build novo? nada alterado."
    $failed = $true
    continue
  }
  if ($chkOut -match 'JA PATCHED') { $skipped++; continue }
  if (-not $Check) {
    $leaf = Split-Path -Leaf (Split-Path -Parent $t)
    $bak = Join-Path $BackupDir ("opencode-cli." + $leaf + ".orig.exe")
    $rep = Join-Path $BackupDir ("patch-report." + $leaf + ".json")
    $applyOut = (& $py $AutoPatcher apply $t --backup $bak --report $rep 2>&1 | Out-String)
    $applyCode = $LASTEXITCODE
    Write-Host $applyOut
    Log ($applyOut.TrimEnd())
    if ($applyCode -ne 0) {
      # retry via swap (arquivo em uso)
      $stock = $t + '.stock-uncensor'
      $tmpOut = $t + '.new.patched.exe'
      $applyOut2 = (& $py $AutoPatcher apply $t --output $tmpOut --report $rep 2>&1 | Out-String)
      if ($LASTEXITCODE -ne 0) { Log "  FALHA apply"; Write-Warning "  Falha ao aplicar: $t"; $failed = $true; continue }
      if (Test-Path -LiteralPath $stock) { Remove-Item -LiteralPath $stock -Force -ErrorAction SilentlyContinue }
      Move-Item -LiteralPath $t -Destination $stock -Force
      Copy-Item -LiteralPath $tmpOut -Destination $t -Force
      Remove-Item -LiteralPath $tmpOut -Force -ErrorAction SilentlyContinue
      Log "  aplicado via swap (exe em uso)"; Write-Host "  aplicado via swap"
    }
    # verifica pos
    $chk2 = (& $py $AutoPatcher check $t 2>&1 | Out-String)
    if ($LASTEXITCODE -ne 0 -or $chk2 -notmatch 'JA PATCHED') { Log "  VERIFICACAO POS FALHOU"; Write-Warning "  verificacao pos falhou: $t"; $failed = $true; continue }
    $patched++
    Log "  PATCH OK"
  }
}

Log ("Resumo: patched=$patched skipped/already=$skipped failed=$failed targets=$($targets.Count)")
Write-Host ""
Write-Host ("Resumo: patched=$patched skipped/ja=$skipped failed=$failed targets=$($targets.Count)")
if ($failed) { exit 2 } else { exit 0 }
