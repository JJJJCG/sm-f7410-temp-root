@echo off
rem One-click temporary root for SM-F741N (b6q / F741NKSU4EZIH).
rem ASCII only. Double-click or run from cmd.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0root-retry.ps1" -Boots 3
echo.
pause
