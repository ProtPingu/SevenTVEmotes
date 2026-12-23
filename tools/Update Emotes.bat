@echo off
cd /d "%~dp0"
if not exist ".venv\Scripts\python.exe" (
    echo First run: setting up the image converter...
    py -3 -m venv .venv || goto failed
)
".venv\Scripts\python.exe" -c "import PIL" 2>nul || ".venv\Scripts\python.exe" -m pip install --disable-pip-version-check --only-binary :all: pillow || goto failed
".venv\Scripts\python.exe" update_emotes.py || goto failed
echo.
echo Now copy the SevenTVEmotes folder into Interface\AddOns and fully restart WoW.
pause
exit /b 0
:failed
echo.
echo Something went wrong - see the message above. Python 3 is needed: https://python.org
pause
exit /b 1
