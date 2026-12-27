# Run from the checkout root in PowerShell 7 on a clean Windows x64 Actions runner.
# Only the final self-contained executable leaves the temporary workspace.
#requires -Version 7.2
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
Set-StrictMode -Version Latest
if (-not $IsWindows -or -not $env:RUNNER_TEMP) { throw 'Expected a Windows Actions runner.' }

[scriptblock]::Create((Get-Content -Raw -LiteralPath 'tools/sign_android.ps1')) | Out-Null
$source = (Resolve-Path -LiteralPath 'Ad Astra game').Path
$out = Join-Path (Get-Location).Path 'build'
$temp = Join-Path $env:RUNNER_TEMP ('astra-' + [guid]::NewGuid().ToString('N').Substring(0,8))
$project = Join-Path $temp 'game'
$standalone = Join-Path $temp 'standalone'
$settings = Join-Path $env:APPDATA 'Godot'
$templates = Join-Path $settings 'export_templates/4.3.stable'
$name = 'Ad_Astra_1.12.exe'
$base = 'https://github.com/godotengine/godot-builds/releases/download/4.3-stable'
$archive = 'Godot_v4.3-stable_win64.exe.zip'
$bundle = 'Godot_v4.3-stable_export_templates.tpz'
$previousPath = $env:PATH

function Get-BuildDependency([string]$Url, [string]$Path) {
    & curl.exe -fsSL --retry 3 --connect-timeout 30 --max-time 480 -o $Path $Url
    if ($LASTEXITCODE -ne 0) { throw "Download failed: $Url" }
}

# Use a real process handle for the GUI executable. PowerShell otherwise need
# not wait for it. Drain both pipes while the process runs to prevent stalls.
function Invoke-GodotProcess {
    param([string]$Exe, [string]$Directory, [string]$Step, [string[]]$Arguments, [int]$Seconds)
    $log = Join-Path $temp "$Step.log"
    $info = [System.Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $Exe
    $info.WorkingDirectory = $Directory
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    if ($Step -eq 'game') { $Arguments += @('--log-file', $log) }
    foreach ($arg in (@('--headless') + $Arguments)) {
        $info.ArgumentList.Add($arg)
    }
    $process = [System.Diagnostics.Process]::Start($info)
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        $errors = $process.StandardError.ReadToEndAsync()
        $finished = $process.WaitForExit($Seconds * 1000)
        if (-not $finished) {
            $process.Kill($true)
            $process.WaitForExit()
        }
        $text = $output.GetAwaiter().GetResult() + "`n" + $errors.GetAwaiter().GetResult()
        if (Test-Path -LiteralPath $log) {
            $text += "`n" + [IO.File]::ReadAllText($log)
        }
        $failures = $text -split '\r?\n' | Where-Object { $_ -match '(SCRIPT ERROR:|SHADER ERROR:|Failed to load script|Failed to load scene)' }
        if (-not $finished -or $process.ExitCode -ne 0 -or $failures) {
            $text -split '\r?\n' | Select-Object -Last 60 | Write-Host
            $failures | Select-Object -First 12 | Write-Host
            if (-not $finished) { throw "Godot $Step timed out after $Seconds seconds" }
            throw "Godot $Step failed (exit $($process.ExitCode))"
        }
        Write-Host "Godot $Step completed"
    } finally {
        $process.Dispose()
    }
}

try {
    New-Item -ItemType Directory -Force -Path $project,$standalone,$templates,$out | Out-Null
    $checksums = Join-Path $temp 'SHA512-SUMS.txt'
    Get-BuildDependency "$base/SHA512-SUMS.txt" $checksums
    $manifest = Get-Content -LiteralPath $checksums -Raw
    foreach ($file in @($archive, $bundle)) {
        $target = Join-Path $temp $file
        $pattern = '(?im)^([0-9a-f]{128})[ \t]+\*?(?:\./)?' + [regex]::Escape($file) + '\s*$'
        $digest = [regex]::Match($manifest, $pattern)
        if (-not $digest.Success) { throw "No checksum for $file" }
        Get-BuildDependency "$base/$file" $target
        if ((Get-FileHash -LiteralPath $target -Algorithm SHA512).Hash -ne $digest.Groups[1].Value) {
            throw "SHA512 mismatch for $file"
        }
        Write-Host "SHA512 verified for $file"
    }
    & '7z.exe' x -y "-o$temp" (Join-Path $temp $archive)
    if ($LASTEXITCODE -ne 0) { throw 'Could not extract Godot for Windows' }
    & '7z.exe' x -tzip -y "-o$temp" (Join-Path $temp $bundle) 'templates/windows_release_x86_64.exe' 'templates/version.txt'
    if ($LASTEXITCODE -ne 0) { throw 'Could not extract Windows template' }
    foreach ($part in @('windows_release_x86_64.exe','version.txt')) {
        Copy-Item -LiteralPath (Join-Path $temp "templates/$part") -Destination $templates -Force
    }
    $editor = Join-Path $temp 'Godot_v4.3-stable_win64.exe'
    $rcedit = Join-Path $env:RUNNER_TEMP 'rcedit.exe'
    Get-BuildDependency 'https://github.com/electron/rcedit/releases/download/v2.0.0/rcedit-x64.exe' $rcedit
    $env:PATH = "$env:RUNNER_TEMP;$previousPath"
    $editorConfig = Join-Path $settings 'editor_settings-4.3.tres'
    if (-not (Test-Path -LiteralPath $editorConfig)) {
        $rcPath = $rcedit.Replace('\','/')
        @"
[gd_resource type="EditorSettings" format=3]

[resource]
export/windows/rcedit = "$rcPath"
"@ | Set-Content -LiteralPath $editorConfig -Encoding utf8NoBOM
    }

    & robocopy.exe $source $project /E /R:2 /W:1 /NFL /NDL /NJH /NJS /NP /XJ `
        /XD '.godot' 'addons' 'android' 'tests' 'asAstra web builds' `
        /XF 'index.*' '*.tmp' '*.exe' '*.pck' '*.wasm' '*.apk*' '*.aab' '*.zip' '*.keystore' '*.jks' '*.p12' 'export_credentials.cfg'
    # Robocopy's nonzero codes below 8 indicate successful copy operations.
    if ($LASTEXITCODE -ge 8) { throw "Project copy failed with code $LASTEXITCODE" }
    $config = Join-Path $project 'project.godot'
    $lines = Get-Content -LiteralPath $config -Encoding UTF8
    $lines | Where-Object { $_ -notmatch '^(YandexSDK=|enabled=.*godot-yandex-games-sdk)' } |
        Set-Content -LiteralPath $config -Encoding utf8NoBOM

    Invoke-GodotProcess -Exe $editor -Directory $project -Step 'import' -Seconds 240 -Arguments @('--path', $project, '--import')
    # A transient file lock can prevent Godot from renaming its temporary PCK.
    # Retry only the export, then run all binary checks on the finished output.
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        $export = Join-Path $temp "attempt-$attempt.exe"
        try {
            Invoke-GodotProcess -Exe $editor -Directory $project -Step 'export' -Seconds 240 -Arguments @('--path', $project, '--export-release', 'Windows Desktop', $export)
            break
        } catch {
            if ($attempt -eq 3) { throw }
            Write-Warning "Export attempt $attempt failed. Retrying in a new file."
            Start-Sleep -Seconds (3 * $attempt)
        }
    }

    # Smoke-test only the executable, without a project tree, external PCK or helper DLLs.
    $exe = Join-Path $standalone $name
    Copy-Item -LiteralPath $export -Destination $exe
    $binary = Get-Item -LiteralPath $exe
    $description = $binary.VersionInfo.FileDescription
    Write-Host "Windows export: $description ($($binary.Length) bytes)"
    $templateSize = (Get-Item -LiteralPath (Join-Path $templates 'windows_release_x86_64.exe')).Length
    if ($binary.Length -le ($templateSize + 5MB)) { throw 'The Windows export is missing the embedded game data' }
    if ($description -ne 'Ad Astra 1.12') { throw 'Windows resource metadata was not applied' }
    $reader = [IO.BinaryReader]::new([IO.File]::OpenRead($exe))
    try {
        $reader.BaseStream.Position = 0x3c
        $pe = $reader.ReadUInt32()
        $reader.BaseStream.Position = $pe
        if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) {
            throw 'The exported binary is not a Windows x64 executable'
        }
    } finally {
        $reader.Dispose()
    }
    Invoke-GodotProcess -Exe $exe -Directory $standalone -Step 'game' -Seconds 75 -Arguments @('--fixed-fps','60','--quit-after','150')
    $profileDir = Join-Path $settings 'app_userdata/Ad Astra'
    if (-not (Test-Path -Path "$profileDir/career11_?.json")) {
        throw 'The exported game failed to initialize its career profile'
    }
    Copy-Item -LiteralPath $exe -Destination (Join-Path $out $name) -Force
    Get-FileHash -LiteralPath (Join-Path $out $name) -Algorithm SHA256 | Format-List
} finally {
    $env:PATH = $previousPath
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
exit 0
