@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion

set "SCRIPT_DIR=%~dp0"
set "JAR_PATH="
if exist "%SCRIPT_DIR%HybridFileXfer.jar" set "JAR_PATH=%SCRIPT_DIR%HybridFileXfer.jar"
if not defined JAR_PATH if exist "%SCRIPT_DIR%HybridFileXfer-PC.jar" set "JAR_PATH=%SCRIPT_DIR%HybridFileXfer-PC.jar"
if not defined JAR_PATH if exist "%SCRIPT_DIR%out\artifacts\HybridFileXfer_PC_jar\HybridFileXfer-PC.jar" set "JAR_PATH=%SCRIPT_DIR%out\artifacts\HybridFileXfer_PC_jar\HybridFileXfer-PC.jar"
if not defined JAR_PATH if exist "%SCRIPT_DIR%..\HybridFileXfer-PC\out\artifacts\HybridFileXfer_PC_jar\HybridFileXfer-PC.jar" set "JAR_PATH=%SCRIPT_DIR%..\HybridFileXfer-PC\out\artifacts\HybridFileXfer_PC_jar\HybridFileXfer-PC.jar"

if not defined JAR_PATH (
  echo ERROR: jar not found.
  echo Tried:
  echo   %SCRIPT_DIR%HybridFileXfer.jar
  echo   %SCRIPT_DIR%HybridFileXfer-PC.jar
  echo   %SCRIPT_DIR%out\artifacts\HybridFileXfer_PC_jar\HybridFileXfer-PC.jar
  echo   %SCRIPT_DIR%..\HybridFileXfer-PC\out\artifacts\HybridFileXfer_PC_jar\HybridFileXfer-PC.jar
  pause
  exit /b 1
)

echo Checking adb devices...
adb version >nul 2>&1
if errorlevel 1 (
  echo ERROR: adb not found in PATH.
  pause
  exit /b 1
)

set devices_count=0
for /f "skip=1 tokens=1,2" %%a in ('adb devices') do (
  if "%%b"=="device" (
    set /a devices_count+=1
    set "dev_!devices_count!=%%a"
  )
)

if %devices_count%==0 (
  echo ERROR: no connected adb device.
  pause
  exit /b 1
)

echo Connected devices:
for /l %%i in (1,1,%devices_count%) do (
  set "devID=!dev_%%i!"
  for /f "usebackq delims=" %%n in (`adb -s !devID! shell settings get global device_name 2^>nul`) do (
    set "devName=%%n"
  )
  if "!devName!"=="" set "devName=Unknown"
  echo   [%%i] !devID! - !devName!
)

:choose_device
set /p choice=Select device index (1-%devices_count%): 
set /a num_choice=%choice% 2>nul
if "%num_choice%"=="" goto choose_device
if %num_choice% lss 1 goto choose_device
if %num_choice% gtr %devices_count% goto choose_device

set "selectedDevID=!dev_%num_choice%!"
echo Selected device: %selectedDevID%

echo Applying adb optimization (adb_burst_mode=1)...
set "ADB_BURST_LOG=%TEMP%\hfx_adb_burst_%RANDOM%.log"
adb -s %selectedDevID% shell settings put global adb_burst_mode 1 >"%ADB_BURST_LOG%" 2>&1
if errorlevel 1 (
  echo Normal mode failed, trying root mode via su -c...
  adb -s %selectedDevID% shell su -c "settings put global adb_burst_mode 1" >>"%ADB_BURST_LOG%" 2>&1
)

adb -s %selectedDevID% shell settings get global adb_burst_mode 2>nul | findstr /x "1" >nul
if not errorlevel 1 (
  echo adb_burst_mode enabled.
) else (
  echo WARNING: failed to set adb_burst_mode. Continue anyway.
  type "%ADB_BURST_LOG%"
)
del "%ADB_BURST_LOG%" >nul 2>&1

java -Dfile.encoding=UTF-8 -Dsun.stdout.encoding=UTF-8 -Dsun.stderr.encoding=UTF-8 -jar "%JAR_PATH%" -c adb -s %selectedDevID%

pause


