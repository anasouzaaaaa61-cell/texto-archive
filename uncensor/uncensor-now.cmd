@echo off
setlocal
set SCRIPT=%~dp0apply-auto.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
