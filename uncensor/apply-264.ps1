#requires -Version 5.1
<#
  apply-264.ps1 - patch uncensored dos system prompts embutidos no opencode-cli.exe
  do OpenCode Desktop 2.64.0:
    - bundled: %LOCALAPPDATA%\Programs\ai.opencode.desktop\resources\opencode-cli.exe
    - staged : %APPDATA%\ai.opencode.desktop\cli\2.64.0-x64\opencode-cli.exe

  Uso:
    .\apply-264.ps1            aplica (se necessario) nos alvos existentes
    .\apply-264.ps1 -Check     apenas verifica o estado (nao altera nada)
    .\apply-264.ps1 -Restore   restaura o original a partir do backup
    .\apply-264.ps1 -Python C:\...\python.exe

  O patch mantem o tamanho exato do binario (substituicao in-place com
  padding de espacos). Backup em .\backup\opencode-cli.2.64.0.orig.exe.
#>
[CmdletBinding()]
param(
  [switch]$Restore,
  [switch]$Check,
  [string]$Python
)

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Patcher = Join-Path $ScriptDir 'patch_opencode_264.py'
$Backup = Join-Path $ScriptDir 'backup\opencode-cli.2.64.0.orig.exe'
$Report = Join-Path $ScriptDir 'patch-report-2.64.0.json'
$Bundled = Join-Path $env:LOCALAPPDATA 'Programs\ai.opencode.desktop\resources\opencode-cli.exe'
$Staged = Join-Path $env:APPDATA 'ai.opencode.desktop\cli\2.64.0-x64\opencode-cli.exe'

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
    try {
      & $c -c "import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)" 2>$null | Out-Null
      $ok = ($LASTEXITCODE -eq 0)
    } catch { $ok = $false }
    $ErrorActionPreference = $prev
    if ($ok) { return $c }
  }
  throw 'Python 3.8+ funcional nao encontrado. Use -Python <caminho> ou defina OPENCODE_UNCENSOR_PYTHON.'
}

if (-not (Test-Path -LiteralPath $Patcher)) { throw "Patcher nao encontrado: $Patcher" }
$py = Find-WorkingPython -Hint $Python
Write-Host ("Python: " + $py)

$targets = @()
if (Test-Path -LiteralPath $Bundled) { $targets += $Bundled }
if (Test-Path -LiteralPath $Staged) { $targets += $Staged }
if ($targets.Count -eq 0) { throw 'Nenhum opencode-cli.exe 2.64.0 encontrado (OpenCode Desktop instalado?).' }

if ($Restore) {
  if (-not (Test-Path -LiteralPath $Backup)) { throw "Backup nao encontrado: $Backup" }
  foreach ($t in $targets) {
    $stock = $t + '.stock-2.64.0'
    try {
      if (Test-Path -LiteralPath $stock) {
        throw 'stock existe'
      }
      Copy-Item -LiteralPath $Backup -Destination $t -Force
      Write-Host ("Restaurado: " + $t)
    } catch {
      # alvo em uso: renomeia o executavel em execucao e grava o original no lugar
      if (Test-Path -LiteralPath $t) {
        if (Test-Path -LiteralPath $stock) { Remove-Item -LiteralPath $stock -Force }
        Move-Item -LiteralPath $t -Destination $stock -Force
      }
      Copy-Item -LiteralPath $Backup -Destination $t -Force
      Write-Host ("Restaurado (swap): " + $t)
    }
  }
  exit 0
}

$failed = $false
foreach ($t in $targets) {
  Write-Host ("== " + $t)
  $chk = (& $py $Patcher check $t 2>&1 | Out-String)
  $code = $LASTEXITCODE
  if ($Check) {
    Write-Host $chk
    if ($code -ne 0) { $failed = $true }
    continue
  }
  if ($code -ne 0) {
    Write-Host $chk
    Write-Warning ("Check falhou; alvo ignorado: " + $t)
    $failed = $true
    continue
  }
  if ($chk -match 'virgem') {
    & $py $Patcher apply $t --backup $Backup --report $Report
    if ($LASTEXITCODE -ne 0) {
      # alvo em uso (exe em execucao): grava via --output e troca por rename+copy
      $stock = $t + '.stock-2.64.0'
      $tmpOut = $t + '.new.exe'
      & $py $Patcher apply $t --output $tmpOut
      if ($LASTEXITCODE -ne 0) { throw ("Falha ao patchear: " + $t) }
      if (-not (Test-Path -LiteralPath $stock)) {
        Move-Item -LiteralPath $t -Destination $stock -Force
      } else {
        Move-Item -LiteralPath $t -Destination $stock -Force
      }
      Copy-Item -LiteralPath $tmpOut -Destination $t -Force
      Remove-Item -LiteralPath $tmpOut -Force
      Write-Host ("Aplicado via swap: " + $t)
    }
  } else {
    Write-Host 'Ja patcheado. Nada a fazer.'
  }
  $chk2 = (& $py $Patcher check $t 2>&1 | Out-String)
  if ($LASTEXITCODE -ne 0 -or ($chk2 -match 'ERRO') -or -not ($chk2 -match 'JA PATCHED')) {
    Write-Host $chk2
    throw ("Verificacao pos-patch falhou: " + $t)
  }
  Write-Host 'OK.'
}

if ($failed) { exit 1 }
if ($Check) { exit 0 }
Write-Host ''
Write-Host 'PATCH 2.64.0 OK.'
Write-Host ("  Backup original : " + $Backup)
Write-Host ("  Relatorio JSON  : " + $Report)
Write-Host '  Restaurar       : .\apply-264.ps1 -Restore'
exit 0
