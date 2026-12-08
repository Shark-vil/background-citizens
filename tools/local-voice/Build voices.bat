@echo off
setlocal
cd /d "%~dp0"
set "PYTHONUTF8=1"
set "voice_force="
where ffmpeg >nul 2>nul || goto missing
where ffprobe >nul 2>nul || goto missing

choice /c QX /m "Q = Qwen, X = XTTS"
if errorlevel 3 exit /b 1
if not errorlevel 1 exit /b 1
if errorlevel 2 (
    set "voice_python=D:\mlp-g5-work\tools\tts_venv\Scripts\python.exe"
    set "voice_script=xtts_voices.py"
    set "voice_bank=xtts"
) else (
    set "voice_python=%~dp0qwen-venv\Scripts\python.exe"
    set "voice_script=qwen_voices.py"
    set "voice_bank=qwen"
)
if not exist "%voice_python%" goto missing

choice /c CA /m "C = changed or missing, A = rebuild all"
if errorlevel 3 exit /b 1
if not errorlevel 1 exit /b 1
if errorlevel 2 set "voice_force=--force"
"%voice_python%" "%voice_script%" %voice_force%
if errorlevel 1 goto result
if "%voice_bank%"=="qwen" (
    "%voice_python%" verify_qwen.py
    if errorlevel 1 goto result
)
"%voice_python%" install_bank.py %voice_bank%
:result
set "voice_result=%errorlevel%"
if not "%voice_result%"=="0" echo Build stopped with error %voice_result%. See the output above.
pause
exit /b %voice_result%

:missing
echo Missing ffmpeg, ffprobe or the selected Python environment.
pause
exit /b 1
