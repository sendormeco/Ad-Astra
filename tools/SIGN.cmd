@echo off
setlocal EnableExtensions DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
title Ad Astra 1.12 - Android release
echo Ad Astra 1.12 - local APK signing
echo This step uses Android SDK on your PC. No files are uploaded.
if not exist "Ad_Astra_1.12_unsigned.apk" goto incomplete
if not exist "sign_android.ps1" goto incomplete
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -File "%CD%\sign_android.ps1" -UnsignedApk "%CD%\Ad_Astra_1.12_unsigned.apk"
if errorlevel 1 goto failed
if not exist "Ad_Astra_1.12_RuStore.apk" goto failed
echo.
echo Verified file: Ad_Astra_1.12_RuStore.apk
echo You can close this window.
pause
popd
exit /b 0
:incomplete
echo Please extract the entire ZIP into one folder first.
:failed
echo Signing did not finish. See the message above.
pause
popd
exit /b 1
