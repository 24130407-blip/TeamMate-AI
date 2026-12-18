@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
where node.exe >nul 2>&1
if errorlevel 1 (
 echo Can cai Node.js 22 x64 cung npm. Doc CONTEXT.md.
 pause
 exit /b 1
)
title TeamMate AI - Qwen3
set "TEAMMATE_QWEN_DIR=%~dp0Android\.qwen3"
node "Android\tools\cai-qwen3.cjs" %*
if errorlevel 1 goto :end
node "Android\tools\chay-qwen3.cjs"
:end
pause
