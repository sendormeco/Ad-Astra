# Exercise the packaged scripts without using or publishing a release key.
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -ne 5) { throw 'Expected Windows PowerShell 5.1.' }
$dir = Join-Path $env:RUNNER_TEMP 'ad astra'
$script = Join-Path $dir 'sign_android.ps1'
$key = Join-Path $dir 'test key.jks'
$inputPath = Join-Path $dir 'Ad_Astra_1.12_unsigned.apk'
$outputPath = Join-Path $dir 'Ad_Astra_1.12_RuStore.apk'
$originalHash = (Get-FileHash -LiteralPath $inputPath).Hash
$stdin = Join-Path $dir 'test-input.txt'
$env:JAVA_HOME = $env:JAVA_HOME_17_X64
try {
    $password = [guid]::NewGuid().ToString('N')
    & "$env:JAVA_HOME\bin\keytool.exe" -genkeypair -noprompt -storetype JKS -keystore $key -alias fixture -keyalg RSA -keysize 2048 -validity 10 -storepass $password -keypass $password -dname 'CN=Temporary test'
    if ($LASTEXITCODE -ne 0) { throw 'Test key creation failed.' }
    Set-Content -LiteralPath $stdin -Encoding Ascii -Value $password
    # Intentionally omit -UnsignedApk and run from outside the release folder.
    $arguments = '-NoLogo -NoProfile -File "{0}" -Keystore "{1}" -KeyAlias fixture' -f $script, $key
    $signLog = Join-Path $dir 'sign-log.txt'
    $sign = Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList $arguments -NoNewWindow -RedirectStandardInput $stdin -RedirectStandardOutput $signLog -Wait -PassThru
    if ($sign.ExitCode -ne 0) { throw 'Signing failed.' }
    $cert = Join-Path $dir 'fixture.cer'
    & "$env:JAVA_HOME\bin\keytool.exe" -exportcert -alias fixture -keystore $key -storepass $password -file $cert
    if ($LASTEXITCODE -ne 0) { throw 'Test certificate export failed.' }
    $expectedHash = (Get-FileHash -LiteralPath $cert).Hash
    if (-not (Select-String -LiteralPath $signLog -Pattern $expectedHash -SimpleMatch -Quiet)) { throw 'Signer certificate fingerprint mismatch.' }
    Write-Host 'The APK certificate matches the temporary JKS certificate.'
    $signedHash = (Get-FileHash -LiteralPath $outputPath).Hash
    if ($signedHash -eq $originalHash) { throw 'Signed bytes expected.' }
    # The double-click launcher must refuse to overwrite a signed APK.
    $expectedError = Join-Path $dir 'overwrite.txt'
    $launch = Start-Process -FilePath $env:ComSpec -WorkingDirectory $dir -ArgumentList '/d /c SIGN.cmd <nul' -RedirectStandardError $expectedError -NoNewWindow -Wait -PassThru
    if (([IO.File]::ReadAllText($expectedError) -replace '\s','') -notlike '*Ad_Astra_1.12_RuStore.apk*') { throw "Launcher did not reach overwrite guard." }
    if ($launch.ExitCode -ne 1 -or $signedHash -ne (Get-FileHash -LiteralPath $outputPath).Hash) { throw 'Overwrite protection failed.' }
    if ($originalHash -ne (Get-FileHash -LiteralPath $inputPath).Hash) { throw 'Source APK was modified.' }
    Write-Host 'Windows signing and overwrite checks passed.'
} finally {
    Remove-Item -LiteralPath $key,$stdin,$outputPath -Force -ErrorAction SilentlyContinue
}
