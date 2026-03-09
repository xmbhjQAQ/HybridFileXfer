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

set /p IPAddress=Enter phone IP address: 
echo IP: %IPAddress%

java -Dfile.encoding=UTF-8 -Dsun.stdout.encoding=UTF-8 -Dsun.stderr.encoding=UTF-8 -jar "%JAR_PATH%" -c %IPAddress%

pause
