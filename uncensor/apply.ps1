#requires -Version 5.1
<#
  apply.ps1 - aplica o patch uncensored aos system prompts embutidos no
  opencode-cli.exe do projeto OpenCode-Extraido (build 2.3.0).

  Uso:
    .\apply.ps1                 aplica patch no Aplicativo\resources\opencode-cli.exe
    .\apply.ps1 -Check          apenas verifica o estado (nao altera nada)
    .\apply.ps1 -Restore        restaura o executavel original a partir do backup
    .\apply.ps1 -Python C:\...\python.exe
    .\apply.ps1 -Exe D:\...\opencode-cli.exe

  O patch mantem o tamanho exato do binario (substituicao in-place com
  padding de espacos). Backup em .\backup\opencode-cli.exe.orig.
#>
[CmdletBinding()]
param(
  [string]$Exe,
  [switch]$Restore,
  [switch]$Check,
  [string]$Python
)

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Split-Path -Parent $ScriptDir
$Patcher = Join-Path $ScriptDir 'patch_opencode.py'
$BackupDir = Join-Path $ScriptDir 'backup'
$Backup = Join-Path $BackupDir 'opencode-cli.exe.orig'
$Report = Join-Path $ScriptDir 'patch-report.json'

if (-not $Exe) { $Exe = Join-Path $ProjectRoot 'Aplicativo\resources\opencode-cli.exe' }
$Exe = [System.IO.Path]::GetFullPath($Exe)
if (-not (Test-Path -LiteralPath $Exe)) { throw "Executavel nao encontrado: $Exe" }
if (-not (Test-Path -LiteralPath $Patcher)) { throw "Patcher nao encontrado: $Patcher" }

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
  $uvCmd = Get-Command uv -ErrorAction SilentlyContinue
  if ($uvCmd) {
    try {
      $found = (& $uvCmd.Source python find 3.12 2>$null | Out-String).Trim()
      if ($found) { $cands += $found }
    } catch { }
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

$py = Find-WorkingPython -Hint $Python
Write-Host ("Python: " + $py)

# copia staged do desktop (mesma versao no userData), se existir
function Get-StagedExePath {
  $verFile = Join-Path (Split-Path -Parent $Exe) 'opencode-cli.version'
  if (-not (Test-Path -LiteralPath $verFile)) { return $null }
  $verBundled = (Get-Content -LiteralPath $verFile -Raw).Trim()
  if (-not $verBundled) { return $null }
  $arch = 'x64'
  if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { $arch = 'arm64' }
  $stagedDir = Join-Path $env:APPDATA ("ai.opencode.desktop\cli\" + $verBundled + "-" + $arch)
  $stagedExe = Join-Path $stagedDir 'opencode-cli.exe'
  if (Test-Path -LiteralPath $stagedExe) { return $stagedExe }
  return $null
}

if ($Restore) {
  if (-not (Test-Path -LiteralPath $Backup)) { throw "Backup nao encontrado: $Backup" }
  Copy-Item -LiteralPath $Backup -Destination $Exe -Force
  Write-Host ("Restaurado: " + $Exe)
  $stagedExe = Get-StagedExePath
  if ($stagedExe) {
    $verFile = Join-Path (Split-Path -Parent $Exe) 'opencode-cli.version'
    $verBundled = (Get-Content -LiteralPath $verFile -Raw).Trim()
    $arch = 'x64'
    if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { $arch = 'arm64' }
    $stagedBak = Join-Path $BackupDir ("opencode-cli.staged-" + $verBundled + "-" + $arch + ".orig.exe")
    if (Test-Path -LiteralPath $stagedBak) {
      Copy-Item -LiteralPath $stagedBak -Destination $stagedExe -Force
      Write-Host ("Copia staged restaurada: " + $stagedExe)
    }
  }
  exit 0
}

$chk = & $py $Patcher check $Exe 2>&1
$chkCode = $LASTEXITCODE
$chkText = ($chk | Out-String)
if ($Check) {
  Write-Host $chkText
  exit $chkCode
}
if ($chkCode -ne 0) {
  Write-Host $chkText
  throw 'Check falhou: binario diferente do esperado (build/versao diferente ou ja modificado de outro jeito). Nada foi alterado.'
}
if (($chkText -match 'JA PATCHED') -and -not ($chkText -match 'virgem')) {
  Write-Host 'Binario ja esta patcheado. Nada a fazer.'
  exit 0
}

$procs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'opencode*' })
if ($procs.Count -gt 0) {
  Write-Warning 'Existem processos opencode* em execucao. Feche-os se o patch falhar por arquivo em uso.'
}

if (-not (Test-Path -LiteralPath $BackupDir)) { New-Item -ItemType Directory -Path $BackupDir | Out-Null }
& $py $Patcher apply $Exe --backup $Backup --report $Report
if ($LASTEXITCODE -ne 0) { throw 'Patch falhou.' }

$chk2 = (& $py $Patcher check $Exe 2>&1 | Out-String)
if ($LASTEXITCODE -ne 0 -or -not ($chk2 -match 'JA PATCHED') -or ($chk2 -match 'ERRO')) {
  Write-Host $chk2
  throw 'Verificacao pos-patch falhou.'
}
$ver = (& $Exe --version 2>&1 | Out-String).Trim()
Write-Host ("Versao reportada pelo CLI: " + $ver)

$stagedExe = Get-StagedExePath
if ($stagedExe) {
  $sChk = (& $py $Patcher check $stagedExe 2>&1 | Out-String)
  $sCode = $LASTEXITCODE
  if ($sCode -eq 0 -and ($sChk -match 'JA PATCHED')) {
    Write-Host ("Copia staged ja patcheada: " + $stagedExe)
  } elseif ($sCode -eq 0) {
    $verFile = Join-Path (Split-Path -Parent $Exe) 'opencode-cli.version'
    $verBundled = (Get-Content -LiteralPath $verFile -Raw).Trim()
    $arch = 'x64'
    if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { $arch = 'arm64' }
    $stagedBak = Join-Path $BackupDir ("opencode-cli.staged-" + $verBundled + "-" + $arch + ".orig.exe")
    & $py $Patcher apply $stagedExe --backup $stagedBak
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao patchear a copia staged do desktop.' }
    Write-Host ("Copia staged patcheada: " + $stagedExe)
  } else {
    Write-Warning ("Copia staged nao corresponde a este build, ignorada: " + $stagedExe)
  }
} else {
  Write-Host 'Sem copia staged desta versao no userData (o desktop fara stage do exe ja patcheado ao iniciar).'
}

Write-Host ''
Write-Host 'PATCH OK.'
Write-Host ("  Backup original : " + $Backup)
Write-Host ("  Relatorio JSON  : " + $Report)
Write-Host '  Restaurar       : .\apply.ps1 -Restore'
exit 0
