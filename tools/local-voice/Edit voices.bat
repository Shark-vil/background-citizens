@echo off
setlocal
cd /d "%~dp0"
if not exist "qwen-venv\Scripts\python.exe" (
    echo Missing qwen-venv\Scripts\python.exe
    pause
    exit /b 1
)
"qwen-venv\Scripts\python.exe" -X utf8 dialogue_editor.py --open
if errorlevel 1 pause
