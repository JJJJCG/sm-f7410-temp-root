@echo off
rem Temporary root for SM-F7410 / F7410ZCU4EZL7 (kernel 6.1.162-3610365). ASCII only.
rem Double-click after connecting the phone by USB and unlocking the screen.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0root-ezl7.ps1" -IdleSeconds 150
echo.
pause
