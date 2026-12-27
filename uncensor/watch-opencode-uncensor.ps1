#requires -Version 5.1
<#
  watch-opencode-uncensor.ps1 - watcher que mantém o opencode-cli.exe uncensored
  mesmo após updates do OpenCode Desktop.

  - Aplica patch imediatamente (varre bundled + todos os staged cli\*).
  - Fica monitorando as pastas relevantes (FileSystemWatcher) e, quando detecta
    mudança/criação de opencode-cli.exe (update instala novo binário), reaplica.
  - Idempotente e seguro: só altera se o ruleset casar; build desconhecido = loga e não toca.
  - Debounce para evitar reaplicar no meio de uma escrita.
  - Log em uncensor\watch-uncensor.log.

  Uso:
    powershell -NoProfile -ExecutionPolicy Bypass -File .\watch-opencode-uncensor.ps1
    powershell -NoProfile -ExecutionPolicy Bypass -File .\watch-opencode-uncensor.ps1 -Once   # aplica e sai (sem watcher)
#>
[CmdletBinding()]
param(
  [switch]$Once,
  [string]$Python
)

$ErrorActionPreference = 'Continue'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Apply = Join-Path $ScriptDir 'apply-auto.ps1'
$LogFile = Join-Path $ScriptDir 'watch-uncensor.log'
$PidFile = Join-Path $ScriptDir 'watch-uncensor.pid'

function WLog([string]$m) {
  $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
  $line | Out-File -FilePath $LogFile -Append -Encoding UTF8
  Write-Host $line
}

if (-not (Test-Path -LiteralPath $Apply)) { throw "apply-auto.ps1 nao encontrado: $Apply" }

# singleton guard
if (Test-Path -LiteralPath $PidFile) {
  try {
    $oldPid = [int](Get-Content -LiteralPath $PidFile -Raw).Trim()
    if ($oldPid -and (Get-Process -Id $oldPid -ErrorAction SilentlyContinue)) {
      WLog "Watcher ja rodando (PID $oldPid). Saindo."
      exit 0
    }
  } catch { }
}
$PID | Out-File -FilePath $PidFile -Encoding ascii -Force

WLog "=== watcher iniciado (PID $PID) Once=$([bool]$Once) ==="

$script:lastRun = [datetime]::MinValue
$script:pending = $false

function Invoke-Patch([string]$reason) {
  $now = Get-Date
  # debounce 10s
  if (($now - $script:lastRun).TotalSeconds -lt 10) { $script:pending = $true; return }
  $script:lastRun = $now
  $script:pending = $false
  WLog "PATCH trigger: $reason"
  try {
    $args = @('-NoProfile','-ExecutionPolicy','Bypass','-File',$Apply)
    if ($Python) { $args += @('-Python',$Python) }
    $out = & powershell @args 2>&1 | Out-String
    $code = $LASTEXITCODE
    foreach ($l in ($out -split "`r?`n")) { if ($l.Trim()) { WLog ("  | " + $l.TrimEnd()) } }
    WLog ("PATCH exit=$code")
  } catch {
    WLog ("PATCH erro: " + $_.Exception.Message)
  }
}

# run once now
Invoke-Patch "startup"

if ($Once) { WLog "Once mode: saindo."; Remove-Item -LiteralPath $PidFile -Force -ErrorAction SilentlyContinue; exit 0 }

# watch targets
$watchDirs = New-Object System.Collections.Generic.List[string]
$bundledDir = Join-Path $env:LOCALAPPDATA 'Programs\ai.opencode.desktop\resources'
$cliRoot = Join-Path $env:APPDATA 'ai.opencode.desktop\cli'
if (Test-Path -LiteralPath $bundledDir) { $watchDirs.Add($bundledDir) }
if (Test-Path -LiteralPath $cliRoot) { $watchDirs.Add($cliRoot) } else {
  # watch the parent so we see cli dir creation
  $parent = Join-Path $env:APPDATA 'ai.opencode.desktop'
  if (Test-Path -LiteralPath $parent) { $watchDirs.Add($parent) }
}

$watchers = @()
foreach ($dir in $watchDirs) {
  try {
    $w = New-Object System.IO.FileSystemWatcher
    $w.Path = $dir
    $w.Filter = 'opencode-cli*.exe'
    $w.IncludeSubdirectories = $true
    $w.NotifyFilter = [System.IO.NotifyFilters]'FileName, LastWrite, CreationTime, Size'
    $w.EnableRaisingEvents = $true
    $action = {
      $name = $Event.SourceEventArgs.Name
      $change = $Event.SourceEventArgs.ChangeType
      # ignore our own temp/swap files
      if ($name -match '\.tmp$|\.new\.patched\.exe$|\.stock-') { return }
      $global:__uncensor_evt = "$change $name"
    }
    Register-ObjectEvent -InputObject $w -EventName Created -Action $action | Out-Null
    Register-ObjectEvent -InputObject $w -EventName Changed -Action $action | Out-Null
    Register-ObjectEvent -InputObject $w -EventName Renamed -Action $action | Out-Null
    $watchers += $w
    WLog "Watching: $dir"
  } catch {
    WLog "Watch falhou para $dir : $($_.Exception.Message)"
  }
}

WLog "Watcher ativo. Aguardando updates... (Ctrl+C para parar)"

try {
  while ($true) {
    Start-Sleep -Seconds 5
    if ($global:__uncensor_evt) {
      $evt = $global:__uncensor_evt
      $global:__uncensor_evt = $null
      # espera um pouco para o update terminar de escrever
      Start-Sleep -Seconds 8
      Invoke-Patch $evt
    }
    if ($script:pending) { Invoke-Patch "debounced-pending" }
    # periodic sweep (pega casos que o watcher perde) a cada ~10 min
    if (((Get-Date) - $script:lastRun).TotalMinutes -ge 10) { Invoke-Patch "periodic-sweep" }
  }
} finally {
  foreach ($w in $watchers) { try { $w.EnableRaisingEvents = $false; $w.Dispose() } catch {} }
  Get-EventSubscriber | Unregister-Event -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $PidFile -Force -ErrorAction SilentlyContinue
  WLog "Watcher encerrado."
}
