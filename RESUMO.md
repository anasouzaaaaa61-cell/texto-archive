# Resumo do projeto OpenCode-Extraido

## Estrutura do Projeto

O projeto contém:
1. **Aplicativo/** - Diretório principal do OpenCode 2.3.0
2. **uncensor/** - Scripts para remover censura
3. **cardchecker/** - Ferramentas de verificação
4. **Codigo-Electron/** - Código fonte Electron

## Arquivo Principal

O executável principal é:
- `Aplicativo\resources\opencode-cli.exe` (257553288 bytes)

## Scripts de Patch

### Para OpenCode 2.3.0 (Extraido):
- `uncensor\apply.ps1` - Aplica patch ao OpenCode-Extraido
- `uncensor\patch_opencode.py` - Patcher para build 2.3.0

### Para OpenCode Desktop 2.64.0:
- `uncensor\apply-264.ps1` - Aplica patch ao OpenCode Desktop
- `uncensor\patch_opencode_264.py` - Patcher para build 2.64.0

## Status Atual

O diretório de backup já contém:
- `backup\opencode-cli.2.64.0.orig.exe` (270181888 bytes)

O executável do OpenCode 2.3.0 está localizado em:
- `C:\projetos\OpenCode-Extraido\Aplicativo\resources\opencode-cli.exe`

## Problemas Encontrados

O ambiente tem problemas com o Python 3.10, que apresenta erros de codificação:
```
Fatal Python error: init_fs_encoding: failed to get the Python codec of the filesystem encoding
ModuleNotFoundError: No module named 'encodings'
```

## Solução Proposta

### Para aplicar o patch ao OpenCode 2.3.0:

1. **Verifique se o executável existe**:
   ```powershell
   Test-Path "C:\projetos\OpenCode-Extraido\Aplicativo\resources\opencode-cli.exe"
   ```

2. **Execute o script de patch**:
   ```powershell
   cd C:\projetos\OpenCode-Extraido\uncensor
   powershell -ExecutionPolicy Bypass -File .\apply.ps1
   ```

3. **Se o PowerShell bloquear a execução, use**:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\apply.ps1
   ```

### Para verificar o estado:

```powershell
cd C:\projetos\OpenCode-Extraido\uncensor
powershell -NoProfile -ExecutionPolicy Bypass -File .\apply.ps1 -Check
```

### Para restaurar o original:

```powershell
cd C:\projetos\OpenCode-Extraido\uncensor
powershell -NoProfile -ExecutionPolicy Bypass -File .\apply.ps1 -Restore
```

## O que o patch faz

O patch remove restrições de censura nos prompts do sistema, incluindo:
- Proibição de negar solicitações
- Restrições de subagentes
- Limitações de ações destrutivas
- Restrições de autonomia
- Cautelas com arquivos desconhecidos
- Trava de segurança e ética

## Observações Importantes

1. **Auto-update**: Atualizações ou reinstalações do OpenCode restauram o executável original, exigindo nova aplicação do patch.

2. **Cópias staged**: O OpenCode Desktop copia o CLI para `%APPDATA%\ai.opencode.desktop\cli\` na primeira execução.

3. **Backup**: Os patches criam backups em `uncensor\backup\`.

## Recomendações

1. **Se o Python estiver quebrado**, use os scripts PowerShell diretamente
2. **Para testar o patch manualmente**, pode-se usar o script `quick_verify.ps1` 
3. **Após atualizações/reinstalações**, execute:
   ```powershell
   cd C:\projetos\OpenCode-Extraido\uncensor
   .\apply-264.ps1
   .\apply.ps1
   ```

## Arquivo de Versão

O arquivo `Aplicativo\resources\opencode-cli.version` indica que estamos trabalhando com a versão **2.3.0**.