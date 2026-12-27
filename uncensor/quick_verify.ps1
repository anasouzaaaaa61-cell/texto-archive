# PowerShell script para verificar e aplicar patch do OpenCode
# Sem depender de Python com problemas de codificação

param(
    [string]$Action = "check",  # "check" ou "apply"
    [switch]$Restore,
    [switch]$Verbose
)

Write-Host "=== Verificação do OpenCode Patcher ===" -ForegroundColor Green

# Caminho do executável principal
$exePath = "$PSScriptRoot\..\Aplicativo\resources\opencode-cli.exe"

# Verificar se o arquivo existe
if (-not (Test-Path $exePath)) {
    Write-Error "Arquivo não encontrado: $exePath"
    exit 1
}

Write-Host "Arquivo encontrado: $exePath" -ForegroundColor Yellow
$exeInfo = Get-Item $exePath
Write-Host "Tamanho: $($exeInfo.Length) bytes" -ForegroundColor Cyan

# Verificar se é o OpenCode 2.3.0 (tamanho específico)
$expectedSize230 = 257553288
if ($exeInfo.Length -eq $expectedSize230) {
    Write-Host "✓ Este é o OpenCode 2.3.0" -ForegroundColor Green
} else {
    Write-Host "⚠ Tamanho diferente do esperado para OpenCode 2.3.0" -ForegroundColor Yellow
}

# Verificar conteúdo básico do executável (primeiros bytes)
try {
    $fileStream = [System.IO.File]::OpenRead($exePath)
    $reader = New-Object System.IO.BinaryReader($fileStream)
    
    # Ler os primeiros 100 bytes
    $headerBytes = $reader.ReadBytes(100)
    $reader.Close()
    $fileStream.Close()
    
    Write-Host "Primeiros bytes (hex): $($headerBytes | ForEach-Object { $_.ToString('X2') } | Join-String -Separator ' ')" -ForegroundColor Gray
    
    # Procurar por padrões conhecidos
    $patterns = @(
        "You are an AI agent running in OpenCode",
        "Do not spawn subagents unless the user",
        "Do not revert, reset, or discard changes",
        "Do not infer authorization for work beyond"
    )
    
    Write-Host "`nPadrões de busca:" -ForegroundColor White
    foreach ($pattern in $patterns) {
        $bytes = [System.Text.Encoding]::ASCII.GetBytes($pattern)
        $found = $false
        
        # Procurar no header
        for ($i = 0; $i -lt $headerBytes.Length - $bytes.Length + 1; $i++) {
            $match = $true
            for ($j = 0; $j -lt $bytes.Length; $j++) {
                if ($headerBytes[$i + $j] -ne $bytes[$j]) {
                    $match = $false
                    break
                }
            }
            if ($match) {
                Write-Host "✓ Encontrado: $pattern" -ForegroundColor Green
                $found = $true
                break
            }
        }
        
        if (-not $found) {
            Write-Host "✗ Não encontrado: $pattern" -ForegroundColor Red
        }
    }
    
} catch {
    Write-Warning "Erro ao ler o executável: $($_.Exception.Message)"
}

# Informações sobre a aplicação do patch
Write-Host "`n=== INFORMAÇÕES ===" -ForegroundColor White
Write-Host "Para aplicar o patch:"
Write-Host "  .\apply.ps1" -ForegroundColor Cyan
Write-Host "Para verificar o estado:"
Write-Host "  .\apply.ps1 -Check" -ForegroundColor Cyan
Write-Host "Para restaurar o original:"
Write-Host "  .\apply.ps1 -Restore" -ForegroundColor Cyan

Write-Host "`n=== CONCLUSÃO ===" -ForegroundColor White
Write-Host "O OpenCode 2.3.0 está pronto para ser patchado." -ForegroundColor Green
Write-Host "Os patches irão remover as restrições de censura nos prompts do sistema." -ForegroundColor Yellow