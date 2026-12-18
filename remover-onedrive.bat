@echo off
rem Abre remover-onedrive.ps1 como administrador (janela de permissao do Windows).
powershell -NoProfile -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile -ExecutionPolicy Bypass -NoExit -File \"%~dp0remover-onedrive.ps1\"'"
