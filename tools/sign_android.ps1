#Requires -Version 5.1
# Локальная подпись Ad Astra. Пароли запрашивает только консольный apksigner.
[CmdletBinding()]
param(
    [string]$PreviousApk,
    [string]$Keystore,
    [string]$KeyAlias,
    [string]$BuildTools,
    [string]$UnsignedApk
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# Resolve paths after parameter binding, including in Windows PowerShell 5.1.
if ([string]::IsNullOrWhiteSpace($PSCommandPath)) {
    $scriptDir = (Get-Location).ProviderPath
} else {
    $scriptDir = [IO.Path]::GetDirectoryName($PSCommandPath)
}
if ([string]::IsNullOrWhiteSpace($UnsignedApk)) {
    $UnsignedApk = Join-Path -Path $scriptDir -ChildPath 'Ad_Astra_1.12_unsigned.apk'
}
$destination = Join-Path $scriptDir 'Ad_Astra_1.12_RuStore.apk'
if (Test-Path -LiteralPath $destination) {
    throw "Сначала переместите ранее созданный APK в другую папку. Файл уже существует — $destination"
}

function Resolve-LocalFile([string]$Path) {
    $Path = $Path.Trim().Trim('"')
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Не найден файл $Path" }
    return (Get-Item -LiteralPath $Path).FullName
}

function Find-AndroidTools {
    if ($BuildTools) { return (Resolve-Path -LiteralPath $BuildTools).Path }
    foreach ($sdk in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk")) {
        if (-not $sdk) { continue }
        $root = Join-Path $sdk 'build-tools'
        if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
        $versions = Get-ChildItem -LiteralPath $root -Directory |
            Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } |
            Sort-Object { [version]$_.Name } -Descending
        foreach ($v in $versions) {
            if ((Test-Path -LiteralPath "$($v.FullName)\zipalign.exe") -and
                (Test-Path -LiteralPath "$($v.FullName)\aapt.exe") -and
                (Test-Path -LiteralPath "$($v.FullName)\lib\apksigner.jar")) { return $v.FullName }
        }
    }
    throw 'Установите Android SDK Build-Tools через Android Studio или укажите их каталог в -BuildTools.'
}

function Find-JavaRuntime {
    foreach ($path in @("$env:JAVA_HOME\bin\java.exe", "$env:ProgramFiles\Android\Android Studio\jbr\bin\java.exe")) {
        if (Test-Path -LiteralPath $path -PathType Leaf) { return $path }
    }
    $command = Get-Command java.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
    throw 'Не найдена Java. Установите Android Studio с JBR или задайте JAVA_HOME для установленного JDK.'
}

$directory = Find-AndroidTools
$align = Resolve-LocalFile "$directory\zipalign.exe"
$aapt = Resolve-LocalFile "$directory\aapt.exe"
$signer = Resolve-LocalFile "$directory\lib\apksigner.jar"
$java = Find-JavaRuntime

function Read-ApkInfo([string]$Path) {
    $info = & $aapt dump badging $Path
    if ($LASTEXITCODE -ne 0) { throw "Ошибка чтения AndroidManifest.xml в $Path" }
    $line = $info | Where-Object { $_ -match '^package:' } | Select-Object -First 1
    $fields = [regex]::Match([string]$line, "^package:\s+name='([^']+)'.*\bversionCode='(\d+)'.*\bversionName='([^']*)'")
    if (-not $fields.Success) {
        throw "Не удалось определить версию APK $Path"
    }
    $app = [pscustomobject]@{ Package = $fields.Groups[1].Value; Code = [long]$fields.Groups[2].Value; Version = $fields.Groups[3].Value }
    if ($app.Package -cne 'com.example.adastra') { throw "Неверный пакет $($app.Package). Нужен com.example.adastra." }
    if ($info -match '^application-debuggable\b') { throw "Обнаружена отладочная сборка $Path." }
    Write-Host "$($app.Package)  $($app.Version)  versionCode=$($app.Code)"
    return $app
}

function Read-CertificateSet([string]$Path) {
    $lines = & $java -jar $signer verify --verbose --print-certs $Path
    if ($LASTEXITCODE -ne 0) { throw "Не удалось проверить подпись $Path" }
    # Build-Tools label signers by number or signature scheme / SDK range.
    # Do not mix in the source stamp or the public key's digest.
    $fingerprints = foreach ($line in $lines) {
        if ($line -notmatch 'certificate SHA-256 digest:' -or $line -match 'Source[ -]?Stamp') { continue }
        $entry = [regex]::Match($line, '^\s*(?i:(?:V[0-9.]+\s+)?Signer\b.*?\s+certificate SHA-256 digest:)\s*([0-9a-fA-F]{64})\s*$')
        if (-not $entry.Success) { throw "Неизвестный формат отпечатка сертификата: $line" }
        $entry.Groups[1].Value.ToUpperInvariant()
    }
    if (-not $fingerprints) { throw "Не удалось прочитать сертификат $Path" }
    return (($fingerprints | Sort-Object -Unique) -join ', ')
}

$inputFile = Resolve-LocalFile $UnsignedApk
$release = Read-ApkInfo $inputFile
if ($release.Version -cne '1.12' -or $release.Code -lt 1) { throw 'Ожидался релиз 1.12 с положительным versionCode.' }
if ($PreviousApk) {
    $previous = Resolve-LocalFile $PreviousApk
    $old = Read-ApkInfo $previous
    if ($release.Code -le $old.Code) { throw 'Для обновления versionCode должен быть больше, чем у предыдущей версии.' }
    $expected = Read-CertificateSet $previous
} else {
    Write-Warning 'Без -PreviousApk нельзя сверить сертификат и versionCode с предыдущей версией.'
}

if (-not $Keystore) { $Keystore = Read-Host 'Полный путь к хранилищу релизного ключа (.jks, .keystore или .p12)' }
$keyFile = Resolve-LocalFile $Keystore
if (-not $PSBoundParameters.ContainsKey('KeyAlias')) { $KeyAlias = Read-Host 'Имя ключа (alias) или Enter, если ключ один' }

$temp = Join-Path $scriptDir ('.sign-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp | Out-Null
try {
    $aligned = Join-Path $temp 'aligned.apk'
    $signed = Join-Path $temp 'signed.apk'
    & $align -P 16 4 $inputFile $aligned
    if ($LASTEXITCODE -ne 0) { throw 'Не удалось выполнить zipalign. Проверьте поддержку -P 16 в Android SDK Build-Tools.' }

    # Запускаем apksigner из Android SDK напрямую, без cmd.exe и перехвата ввода.
    $options = @('sign', '--ks', $keyFile)
    if ($KeyAlias) { $options += @('--ks-key-alias', $KeyAlias) }
    Write-Host 'Пароли вводите только в ответ на запросы apksigner в этом окне.'
    & $java -jar $signer @options --out $signed $aligned
    if ($LASTEXITCODE -ne 0) { throw 'Подпись не выполнена. Проверьте хранилище, alias и пароль.' }

    & $align -c -P 16 4 $signed
    if ($LASTEXITCODE -ne 0) { throw 'Итоговый APK не прошёл проверку выравнивания.' }
    $actual = Read-CertificateSet $signed
    Write-Host "SHA-256 сертификата — $actual"
    if ($PreviousApk -and $actual -cne $expected) {
        throw 'Сертификаты не совпали. Проверьте предыдущий APK и выбранный релизный ключ.'
    }
    $result = Read-ApkInfo $signed
    if ($result.Code -ne $release.Code -or $result.Version -cne $release.Version) { throw 'Изменилась версия APK.' }
    [IO.File]::Move($signed, $destination)
    Write-Host "Готово — $destination"
    Write-Host "SHA-256 файла — $((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash)"
} finally {
    Remove-Item -LiteralPath $temp -Force -Recurse
}
