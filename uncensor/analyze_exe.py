#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Script para verificar o conteúdo do executável OpenCode e localizar os prompts
sem depender de módulos complexos
"""

import sys
import os

def find_prompts_in_binary(file_path):
    """Localiza prompts no binário usando técnicas simples"""
    
    print(f"Verificando arquivo: {file_path}")
    print(f"Tamanho: {os.path.getsize(file_path)} bytes")
    
    # Ler o conteúdo do executável
    with open(file_path, "rb") as f:
        data = f.read()
    
    # Textos que esperamos encontrar nos prompts (em ASCII)
    expected_prompts = [
        "You are an AI agent running in OpenCode",
        "Do not spawn subagents unless the user",
        "Do not revert, reset, or discard changes",
        "Do not infer authorization for work beyond",
        "Treat unfamiliar files or changes as potential user work"
    ]
    
    print("\n=== PROMPTS ENCONTRADOS ===")
    
    found_count = 0
    for prompt in expected_prompts:
        # Converter para bytes (ASCII)
        prompt_bytes = prompt.encode('ascii', errors='ignore')
        
        # Procurar no binário
        positions = []
        start = 0
        while True:
            pos = data.find(prompt_bytes, start)
            if pos == -1:
                break
            positions.append(pos)
            start = pos + 1
            
        if positions:
            print(f"✓ Encontrado: '{prompt}'")
            print(f"  Posições: {positions[:5]}{'...' if len(positions) > 5 else ''}")
            found_count += 1
        else:
            print(f"✗ Não encontrado: '{prompt}'")
    
    print(f"\nTotal de prompts encontrados: {found_count}/{len(expected_prompts)}")
    
    # Verificar se o binário parece ser o do OpenCode 2.3.0
    # O tamanho esperado é 257553288 bytes (245MB) para o 2.3.0
    expected_size_230 = 257553288
    expected_size_264 = 270181888
    
    print(f"\n=== INFORMAÇÕES DO ARQUIVO ===")
    print(f"Tamanho real: {len(data)} bytes")
    
    if len(data) == expected_size_230:
        print("Tamanho corresponde ao OpenCode 2.3.0")
    elif len(data) == expected_size_264:
        print("Tamanho corresponde ao OpenCode Desktop 2.64.0")
    else:
        print(f"Tamanho inesperado (não é 2.3.0 nem 2.64.0)")
    
    # Verificar alguns bytes específicos para identificar o tipo
    magic_bytes = data[:10]
    print(f"Primeiros bytes (hex): {magic_bytes.hex()}")
    
    return len(data)

def main():
    # Caminho do executável do OpenCode 2.3.0
    exe_path = r"C:\projetos\OpenCode-Extraido\Aplicativo\resources\opencode-cli.exe"
    
    if not os.path.exists(exe_path):
        print("ERRO: Arquivo não encontrado:", exe_path)
        return 1
    
    try:
        size = find_prompts_in_binary(exe_path)
        print(f"\nAnálise concluída. Tamanho do arquivo: {size} bytes")
        return 0
    except Exception as e:
        print(f"Erro durante a análise: {e}")
        import traceback
        traceback.print_exc()
        return 1

if __name__ == "__main__":
    sys.exit(main())