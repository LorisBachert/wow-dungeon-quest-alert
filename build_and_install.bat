@echo off
rem ---------------------------------------------------------------------------
rem  DungeonQuestAlert - build and install
rem    1. runs the offline tests (if Python + lupa are available)
rem    2. builds dist\DungeonQuestAlert-<version>.zip
rem    3. installs (mirrors) the addon into the WoW Forever AddOns folder
rem  Usage: build_and_install.bat [AddOns folder]
rem ---------------------------------------------------------------------------
setlocal EnableExtensions

set "ROOT=%~dp0"
set "SRC=%ROOT%DungeonQuestAlert"
set "DIST=%ROOT%dist"
set "ADDONS=E:\Games\BattleNet\World of Warcraft\_forever_\Interface\AddOns"
if not "%~1"=="" set "ADDONS=%~1"

if not exist "%SRC%\DungeonQuestAlert.toc" (
  echo [ERROR] Addon source not found: "%SRC%"
  goto :fail
)

rem --- Version from the TOC -------------------------------------------------
set "VERSION=dev"
for /f "tokens=3" %%v in ('findstr /b /c:"## Version:" "%SRC%\DungeonQuestAlert.toc"') do set "VERSION=%%v"
echo === DungeonQuestAlert %VERSION% ===

rem --- 1. Tests ---------------------------------------------------------------
where python >nul 2>nul
if errorlevel 1 (
  echo [ERROR] Python not found - it runs the tests and builds the ZIP.
  goto :fail
)
if defined DQA_LUPA_PATH (
  set "LUPA_ARG=%DQA_LUPA_PATH%"
) else (
  set "LUPA_ARG="
)
python -c "import sys; sys.path.insert(0, r'%LUPA_ARG%') if r'%LUPA_ARG%' else None; import lupa" >nul 2>nul
if errorlevel 1 (
  echo [SKIP] Python package 'lupa' not installed - tests skipped. Install with: pip install lupa
  goto :build
)
echo [TEST] Running tests...
if defined LUPA_ARG (
  python -I "%ROOT%tests\run_tests.py" "%LUPA_ARG%" > "%ROOT%tests\last_run.txt" 2>&1
) else (
  python -I "%ROOT%tests\run_tests.py" > "%ROOT%tests\last_run.txt" 2>&1
)
if errorlevel 1 (
  echo [ERROR] Tests failed - see tests\last_run.txt
  findstr /c:"FAIL" /c:"ERROR" "%ROOT%tests\last_run.txt"
  goto :fail
)
findstr /c:"passed," "%ROOT%tests\last_run.txt"

:build
rem --- 2. ZIP -------------------------------------------------------------------
if not exist "%DIST%" mkdir "%DIST%"
set "ZIP=%DIST%\DungeonQuestAlert-%VERSION%.zip"
if exist "%ZIP%" del /q "%ZIP%"
rem tools\make_zip.py writes forward-slash paths (Compress-Archive writes backslashes)
python -I "%ROOT%tools\make_zip.py" "%SRC%" "%ZIP%"
if errorlevel 1 (
  echo [ERROR] Could not create the ZIP file.
  goto :fail
)
echo [BUILD] %ZIP%

rem --- 3. Install ---------------------------------------------------------------
if not exist "%ADDONS%" (
  echo [ERROR] AddOns folder not found: "%ADDONS%"
  echo         Pass the folder as argument: build_and_install.bat "X:\...\Interface\AddOns"
  goto :fail
)
rem /MIR mirrors only inside AddOns\DungeonQuestAlert (removes files deleted from the source).
robocopy "%SRC%" "%ADDONS%\DungeonQuestAlert" /MIR /NFL /NDL /NJH /NJS /NP >nul
if errorlevel 8 (
  echo [ERROR] Copying to "%ADDONS%\DungeonQuestAlert" failed.
  goto :fail
)
echo [INSTALL] "%ADDONS%\DungeonQuestAlert"
echo.
echo Done. In game, type /reload (or restart WoW Forever) to load the new version.
endlocal
exit /b 0

:fail
echo.
echo Build/install FAILED.
endlocal
exit /b 1
