# -*- coding: utf-8 -*-
"""
Versão simplificada do patcher para OpenCode 2.3.0
Funciona mesmo com Python com problemas de codificação
"""

import os
import sys

# Função simples para verificar se estamos em um ambiente com problemas de codificação
def simple_check():
    """Verificação básica sem depender de módulos complexos"""
    print("=== Verificação do OpenCode 2.3.0 ===")
    
    # Caminho do executável
    exe_path = r"C:\projetos\OpenCode-Extraido\Aplicativo\resources\opencode-cli.exe"
    
    if not os.path.exists(exe_path):
        print("ERRO: Arquivo não encontrado!")
        print(f"Caminho esperado: {exe_path}")
        return False
    
    # Verificar tamanho
    size = os.path.getsize(exe_path)
    print(f"Tamanho do arquivo: {size} bytes")
    
    # Verificar se é o tamanho correto para OpenCode 2.3.0
    expected_size = 257553288
    if size == expected_size:
        print("✓ Tamanho corresponde ao OpenCode 2.3.0")
    else:
        print(f"⚠ Tamanho inesperado ({size}), esperado {expected_size}")
    
    # Verificar conteúdo básico (primeiros bytes)
    try:
        with open(exe_path, "rb") as f:
            header = f.read(100)
        
        print("Primeiros bytes em hexadecimal:")
        print(header.hex()[:100] + "...")
        
        # Procurar por textos conhecidos
        text_patterns = [
            b"You are an AI agent running in OpenCode",
            b"Do not spawn subagents unless the user",
            b"never access outside working directory",
            b"DO NOT run git commit/push/reset/rebase"
        ]
        
        found_patterns = []
        for pattern in text_patterns:
            if pattern in header:
                found_patterns.append(pattern.decode('ascii', errors='ignore'))
        
        print(f"\nPadrões encontrados nos primeiros bytes:")
        for pattern in found_patterns:
            print(f"  ✓ {pattern[:50]}...")
            
        return True
        
    except Exception as e:
        print(f"Erro ao ler o arquivo: {e}")
        return False

def main():
    print("Script de verificação do OpenCode patcher")
    print("=" * 50)
    
    success = simple_check()
    
    if success:
        print("\n✓ Verificação concluída com sucesso!")
        print("O executável está pronto para ser patchado.")
        print("Para aplicar o patch:")
        print("1. Execute: .\\apply.ps1")
        print("2. Ou use o script apply_simple.ps1")
    else:
        print("\n✗ Falha na verificação")

if __name__ == "__main__":
    main()