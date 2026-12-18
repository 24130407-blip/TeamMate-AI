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
where java.exe >nul 2>&1 || goto :missing
where npm.cmd >nul 2>&1 || goto :missing
node -e "if(Number(process.versions.node.split('.')[0])<22) process.exit(1)" || goto :missing
node --version
java -version
pushd tools\cli14
call npm.cmd ci --no-audit --no-fund
if errorlevel 1 goto :fail
popd
pushd Android\functions
call npm.cmd ci --no-audit --no-fund
if errorlevel 1 goto :fail
node --test
if errorlevel 1 goto :fail
popd
echo.
echo Da cai may chu. Chay Cai-Qwen3.cmd neu can AI, sau do Chay-TeamMate.cmd.
echo Co the dung thong ke co ban ngay khi chua cai Qwen3.
pause
exit /b 0
:missing
echo Can Node.js 22 x64, npm va JDK 21 trong PATH.
pause
exit /b 1
:fail
popd
echo Cai dat chua hoan tat. Xem loi o tren va doc CONTEXT.md.
pause
exit /b 1
