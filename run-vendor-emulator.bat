@echo off
title Stadium Arena - Vendor on Firestore Emulator
cd /d "%~dp0"

rem Make tools installed during this run visible right away.
set "PATH=%PATH%;C:\Program Files\nodejs;%APPDATA%\npm"

echo === Checking Java (needed by the Firestore Emulator) ===
where java >nul 2>nul
if errorlevel 1 (
  echo Installing Java 21...
  winget install -e --id EclipseAdoptium.Temurin.21.JDK --accept-package-agreements --accept-source-agreements
  echo Java installed. Close this window and double-click this file again.
  pause
  exit /b 0
)

echo === Checking Node.js ===
where npm >nul 2>nul
if errorlevel 1 (
  echo Installing Node.js LTS...
  winget install -e --id OpenJS.NodeJS.LTS --accept-package-agreements --accept-source-agreements
  where npm >nul 2>nul
  if errorlevel 1 (
    echo Node.js could not be installed automatically.
    echo Install it from https://nodejs.org ^(LTS^) and run this file again.
    pause
    exit /b 1
  )
)

echo === Checking firebase-tools ===
where firebase >nul 2>nul
if errorlevel 1 (
  echo Installing firebase-tools...
  call npm install -g firebase-tools
  where firebase >nul 2>nul
  if errorlevel 1 (
    echo Could not install firebase-tools.
    pause
    exit /b 1
  )
)

netstat -ano | findstr ":8085" | findstr "LISTENING" >nul
if not errorlevel 1 (
  echo === Firestore Emulator is already running on port 8085 - using it ===
  goto run_app
)

echo === Starting Firestore Emulator on port 8085 in a new window ===
start "Firestore Emulator" cmd /k "set PATH=%PATH%&& firebase emulators:start --only firestore --project stadium-arena-2026"

echo Waiting 40 seconds for the emulator to start...
timeout /t 40 /nobreak

:run_app

echo === Running vendor_app on the Android emulator ===
cd vendor_app
call flutter pub get
call flutter run -d emulator-5554 --dart-define=USE_FIRESTORE_EMULATOR=true
pause
