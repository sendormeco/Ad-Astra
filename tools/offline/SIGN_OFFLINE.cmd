@echo off
setlocal EnableExtensions DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
title Ad Astra 1.12 - Offline APK signing
echo Ad Astra 1.12 - OFFLINE. Java only. No Android SDK required.
if not exist "Ad_Astra_1.12_unsigned.apk" goto incomplete
if not exist "apksigner.jar" goto incomplete
if not exist "sign_offline.ps1" goto incomplete
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -File "%CD%\sign_offline.ps1"
if errorlevel 1 goto failed
if not exist "Ad_Astra_1.12_RuStore.apk" goto failed
echo Verified: Ad_Astra_1.12_RuStore.apk
pause
popd
exit /b 0
:incomplete
echo Put the contents of the offline ZIP next to Ad_Astra_1.12_unsigned.apk.
:failed
echo Signing did not finish. See the message above.
pause
popd
exit /b 1
