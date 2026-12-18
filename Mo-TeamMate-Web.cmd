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
echo Chay lenh khoi dong Firebase trong README.md truoc. Cho den khi may chu bao san sang.
echo Truy cap http://127.0.0.1:18781/ va lay ma tai http://127.0.0.1:18782/
node "Web\gateway\share.cjs" --local
if errorlevel 1 pause
