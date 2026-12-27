# Script para aplicar o patch do OpenCode sem depender de Python quebrado
# Este script tenta encontrar e usar o Python correto

param(
    [string]$Action = "apply",  # "apply" ou "check"
    [string]$Version = "2.3.0"  # "2.3.0" ou "2.64.0"
)

# Caminhos importantes
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Split-Path -Parent $ScriptDir

# Verificar se o Python 3.12 está disponível (usando uv)
function Find-Python312 {
    # Primeiro tentamos encontrar o python do uv
    $uvRoot = Join-Path $env:APPDATA 'uv\python'
    if (Test-Path -LiteralPath $uvRoot) {
        Get-ChildItem -LiteralPath $uvRoot -Directory -Filter 'cpython-3.12*' -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending | ForEach-Object { 
                $python = Join-Path $_.FullName 'python.exe'
                if (Test-Path -LiteralPath $python) {
                    # Testar se o Python funciona
                    try {
                        & $python -c "import sys; print('Python 3.12 OK')" 2>$null | Out-Null
                        Write-Host "Encontrado Python 3.12: $python"
                        return $python
                    } catch {
                        Write-Host "Python 3.12 falhou, tentando outro: $python"
                    }
                }
            }
    }
    
    # Tentar o Python padrão do sistema
    $python = Get-Command python -ErrorAction SilentlyContinue
    if ($python) {
        try {
            & $python.Source -c "import sys; print('Python OK')" 2>$null | Out-Null
            Write-Host "Usando Python padrão: $($python.Source)"
            return $python.Source
        } catch {
            Write-Warning "Python padrão falhou"
        }
    }
    
    # Tentar diretamente o executável
    $candidates = @(
        "C:\Users\range\AppData\Local\Programs\Python\Python314\python.exe",
        "C:\Users\range\AppData\Local\Programs\Python\Python310\python.exe"
    )
    
    foreach ($py in $candidates) {
        if (Test-Path -LiteralPath $py) {
            try {
                & $py -c "import sys; print('Python OK')" 2>$null | Out-Null
                Write-Host "Usando Python: $py"
                return $py
            } catch {
                Write-Warning "Python $py falhou"
            }
        }
    }
    
    throw "Nenhum Python funcional encontrado"
}

# Verificar o arquivo alvo
function Get-TargetExe {
    if ($Version -eq "2.64.0") {
        $bundled = Join-Path $env:LOCALAPPDATA 'Programs\ai.opencode.desktop\resources\opencode-cli.exe'
        $staged = Join-Path $env:APPDATA 'ai.opencode.desktop\cli\2.66.1-x64\opencode-cli.exe'
        
        if (Test-Path -LiteralPath $bundled) {
            Write-Host "Encontrado OpenCode Desktop 2.64.0 bundled: $bundled"
            return @($bundled)
        }
        if (Test-Path -LiteralPath $staged) {
            Write-Host "Encontrado OpenCode Desktop 2.64.0 staged: $staged"
            return @($staged)
        }
        throw "Nenhum executável do OpenCode Desktop encontrado"
    } else {
        # OpenCode-Extraido 2.3.0
        $exe = Join-Path $ProjectRoot 'Aplicativo\resources\opencode-cli.exe'
        if (Test-Path -LiteralPath $exe) {
            Write-Host "Encontrado OpenCode-Extraido 2.3.0: $exe"
            return @($exe)
        }
        throw "Executável do OpenCode-Extraido não encontrado"
    }
}

# Executar o patcher
try {
    $python = Find-Python312
    $targets = Get-TargetExe
    
    Write-Host "Ação: $Action, Versão: $Version"
    
    foreach ($target in $targets) {
        Write-Host "`nProcessando: $target"
        
        if ($Action -eq "check") {
            # Executar check
            $result = & $python "$ScriptDir\patch_opencode_264.py" check $target 2>&1
            Write-Host $result
        } else {
            # Executar apply
            $backup = Join-Path $ScriptDir 'backup\opencode-cli.2.64.0.orig.exe'
            if ($Version -eq "2.3.0") {
                $backup = Join-Path $ScriptDir 'backup\opencode-cli.exe.orig'
            }
            
            Write-Host "Criando backup em: $backup"
            $result = & $python "$ScriptDir\patch_opencode_264.py" apply $target --backup $backup 2>&1
            Write-Host $result
        }
    }
    
    Write-Host "`nOperação concluída com sucesso!"
} catch {
    Write-Error "Erro: $($_.Exception.Message)"
    Write-Error "Detalhes: $($_.Exception.StackTrace)"
}