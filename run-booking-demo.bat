@echo off
title Stadium Arena - Booking demo (Member 5)
cd /d "%~dp0"
set "PATH=%PATH%;C:\Program Files\nodejs;%APPDATA%\npm"

where firebase >nul 2>nul
if errorlevel 1 (
  echo firebase-tools is missing. Run run-vendor-emulator.bat once first.
  pause
  exit /b 1
)

netstat -ano | findstr ":8085" | findstr "LISTENING" >nul
if errorlevel 1 (
  echo === Starting Firestore Emulator ^(8085^) ===
  start "Firestore Emulator" cmd /k "set PATH=%PATH%&& firebase emulators:start --only firestore --project stadium-arena-2026"
  set WAIT=1
) else (
  echo === Firestore Emulator already running on 8085 ===
)

netstat -ano | findstr ":9099" | findstr "LISTENING" >nul
if errorlevel 1 (
  echo === Starting Auth Emulator ^(9099^) ===
  start "Auth Emulator" cmd /k "set PATH=%PATH%&& firebase emulators:start --only auth --project stadium-arena-2026"
  set WAIT=1
) else (
  echo === Auth Emulator already running on 9099 ===
)

if defined WAIT (
  echo Waiting 40 seconds for the emulators to start...
  timeout /t 40 /nobreak
)

echo === Removing the old demo app and its cached data from the phone ===
"%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" -s emulator-5554 uninstall com.stadiumarena.customer >nul 2>nul

echo === Running the booking demo of customer_app ===
cd customer_app
call flutter pub get
call flutter run -d emulator-5554 -t lib/dev/booking_demo_main.dart
pause
