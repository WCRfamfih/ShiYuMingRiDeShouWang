@echo off
setlocal
where node.exe >nul 2>&1
if errorlevel 1 (
    echo Node.js is required and must be on PATH.
    pause
    exit /b 1
)
node "%~dp0server.js" --open
if errorlevel 1 pause
