#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Script para testar o patcher manualmente
"""

import sys
import os

# Adicionar o diretório atual ao path do Python
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

try:
    # Importar o patcher
    import patch_opencode_264
    
    print("Patcher 2.64.0 importado com sucesso!")
    
    # Verificar se o arquivo existe
    exe_path = r"C:\Users\range\AppData\Local\Programs\ai.opencode.desktop\resources\opencode-cli.exe"
    if os.path.exists(exe_path):
        print(f"Arquivo encontrado: {exe_path}")
        print(f"Tamanho: {os.path.getsize(exe_path)} bytes")
        
        # Testar o check
        import subprocess
        result = subprocess.run([sys.executable, 'patch_opencode_264.py', 'check', exe_path], 
                              capture_output=True, text=True, cwd=os.path.dirname(os.path.abspath(__file__)))
        print("Saída do check:")
        print(result.stdout)
        if result.stderr:
            print("Erros:")
            print(result.stderr)
        print(f"Código de saída: {result.returncode}")
    else:
        print(f"Arquivo não encontrado: {exe_path}")
        
except Exception as e:
    print(f"Erro ao importar o patcher: {e}")
    import traceback
    traceback.print_exc()