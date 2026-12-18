@echo off
chcp 65001 >nul
setlocal
title TeamMate AI - OpenAI
node "%~dp0tools\cau-hinh-openai.cjs"
pause
