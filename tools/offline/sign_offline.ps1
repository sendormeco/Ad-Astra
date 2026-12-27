#Requires -Version 5.1
[CmdletBinding()]
param(
    [string]$PreviousApk,
    [string]$Keystore,
    [string]$KeyAlias
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetDirectoryName($PSCommandPath)
$inputFile = Join-Path $root 'Ad_Astra_1.12_unsigned.apk'
$destination = Join-Path $root 'Ad_Astra_1.12_RuStore.apk'
$signer = Join-Path $root 'apksigner.jar'
if (Test-Path -LiteralPath $destination) { throw "Файл уже существует. Сначала переместите его в другую папку — $destination" }
if (-not (Test-Path -LiteralPath $inputFile -PathType Leaf)) { throw "Распакуйте комплект рядом с файлом $inputFile" }
if ((Get-FileHash -LiteralPath $signer -Algorithm SHA256).Hash -ne '@JAR_SHA256@') {
    throw 'Не совпадает контрольная сумма apksigner.jar. Распакуйте комплект заново.'
}
$inputHash = (Get-FileHash -LiteralPath $inputFile -Algorithm SHA256).Hash
# Private bundles pin the verified, aligned release hash here.
if (-not $PreviousApk -and (Test-Path -LiteralPath (Join-Path $root 'previous_release.apk') -PathType Leaf)) {
    $PreviousApk = Join-Path $root 'previous_release.apk'
}
if ($PreviousApk) {
    $PreviousApk = (Get-Item -LiteralPath $PreviousApk).FullName
} else {
    Write-Warning 'Нет previous_release.apk. Совпадение с опубликованной версией нужно проверить отдельно.'
}
function Find-JavaRuntime {
    foreach ($candidate in @("$env:JAVA_HOME\bin\java.exe", "$env:ProgramFiles\Android\Android Studio\jbr\bin\java.exe")) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    $program = Get-Command java.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($program) { return $program.Source }
    throw 'Не найдена Java. Нужна Java 11 или новее. Проверьте JAVA_HOME.'
}
$java = Find-JavaRuntime
& $java -cp $signer ReleaseCheck $inputFile
if ($LASTEXITCODE -ne 0) { throw 'Проверка исходного APK не прошла. Нужен релиз Ad Astra 1.12 и Java 11 или новее.' }
if (-not $Keystore) { $Keystore = Read-Host 'Укажите полный путь к файлу ключа (.jks, .keystore, .p12)' }
$keyFile = (Get-Item -LiteralPath $Keystore.Trim().Trim('"')).FullName
Write-Host "Хранилище — $keyFile"
if (-not $PSBoundParameters.ContainsKey('KeyAlias')) { $KeyAlias = Read-Host 'Имя ключа (alias) или Enter, если ключ один' }
$dir = Join-Path $root ('.offline-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($dir) | Out-Null
try {
    $signed = Join-Path $dir 'signed.apk'
    $options = @('sign','--v4-signing-enabled','false','--ks',$keyFile)
    if ($KeyAlias) { $options += @('--ks-key-alias',$KeyAlias) }
    Write-Host 'Введите пароль по запросу apksigner. При вводе символы могут не отображаться.'
    & $java -jar $signer @options --out $signed $inputFile
    if ($LASTEXITCODE -ne 0) { throw 'Не удалось подписать APK. Проверьте пароль и имя ключа.' }
    if ($inputHash -ne (Get-FileHash -LiteralPath $inputFile -Algorithm SHA256).Hash) { throw 'Исходный APK был изменён.' }
    $check = @($inputFile,$signed)
    if ($PreviousApk) { $check += $PreviousApk }
    & $java -cp $signer ReleaseCheck @check
    if ($LASTEXITCODE -ne 0) { throw 'Проверка подписи, сертификата или версии не прошла. Итоговый файл не создан.' }
    [IO.File]::Move($signed,$destination)
    Write-Host "Готово — $destination" -ForegroundColor Green
    Write-Host "SHA-256 файла — $((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash)"
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force
}
