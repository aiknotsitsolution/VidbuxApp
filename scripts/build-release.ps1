$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot

Write-Host "========================================="
Write-Host " VidBuxApp Android Release Build"
Write-Host "========================================="
Write-Host "Project Root : $projectRoot"
Write-Host ""

$androidRoot = Join-Path $projectRoot 'android'

if (-not (Test-Path -LiteralPath $androidRoot)) {
    throw "Android directory not found: $androidRoot"
}

$appConfigPath = Join-Path $projectRoot 'app.config.js'
$versionConfigJson = & node -e "const config = require(process.argv[1]); process.stdout.write(JSON.stringify({ version: config.expo.version, versionCode: config.expo.android.versionCode }));" $appConfigPath

if ($LASTEXITCODE -ne 0) {
    throw "Unable to read app version from $appConfigPath"
}

$versionConfig = $versionConfigJson | ConvertFrom-Json
if ($versionConfig.version -notmatch '^\d+\.\d+\.\d+$' -or $versionConfig.versionCode -lt 1) {
    throw "Invalid app version configuration in $appConfigPath"
}

$androidAppGradle = Join-Path $androidRoot 'app\build.gradle'
if (-not (Test-Path -LiteralPath $androidAppGradle)) {
    throw "Android app Gradle file not found: $androidAppGradle"
}

$gradleContent = [System.IO.File]::ReadAllText($androidAppGradle)
$versionCodePattern = '(?m)^([ \t]*versionCode[ \t]+)\d+([ \t]*)$'
$versionNamePattern = '(?m)^([ \t]*versionName[ \t]+")[^"]+("[ \t]*)$'

if ([regex]::Matches($gradleContent, $versionCodePattern).Count -ne 1 -or
    [regex]::Matches($gradleContent, $versionNamePattern).Count -ne 1) {
    throw "Could not uniquely locate Android version fields in $androidAppGradle"
}

$gradleContent = [regex]::Replace(
    $gradleContent,
    $versionCodePattern,
    ('${1}' + $versionConfig.versionCode + '${2}'),
    1
)
$gradleContent = [regex]::Replace(
    $gradleContent,
    $versionNamePattern,
    ('${1}' + $versionConfig.version + '${2}'),
    1
)
[System.IO.File]::WriteAllText(
    $androidAppGradle,
    $gradleContent,
    [System.Text.UTF8Encoding]::new($false)
)
Write-Host "Android version: $($versionConfig.version) (code $($versionConfig.versionCode))"

$iconSource = Join-Path $projectRoot 'assets\vidbux.png'

if (-not (Test-Path -LiteralPath $iconSource)) {
    throw "Android launcher icon source not found: $iconSource"
}

Add-Type -AssemblyName System.Drawing
$launcherIcons = @(
    @{ Directory = 'mipmap-mdpi'; Size = 48 },
    @{ Directory = 'mipmap-hdpi'; Size = 72 },
    @{ Directory = 'mipmap-xhdpi'; Size = 96 },
    @{ Directory = 'mipmap-xxhdpi'; Size = 144 },
    @{ Directory = 'mipmap-xxxhdpi'; Size = 192 }
)
$iconSourceImage = [System.Drawing.Image]::FromFile($iconSource)

try {
    foreach ($launcherIcon in $launcherIcons) {
        $iconDirectory = Join-Path $androidRoot (Join-Path 'app\src\main\res' $launcherIcon.Directory)

        if (-not (Test-Path -LiteralPath $iconDirectory)) {
            throw "Android launcher icon directory not found: $iconDirectory"
        }

        foreach ($iconName in @('ic_launcher.png', 'ic_launcher_round.png')) {
            $bitmap = [System.Drawing.Bitmap]::new(
                $launcherIcon.Size,
                $launcherIcon.Size,
                [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
            )
            $graphics = [System.Drawing.Graphics]::FromImage($bitmap)

            try {
                $graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
                $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                $graphics.DrawImage($iconSourceImage, 0, 0, $launcherIcon.Size, $launcherIcon.Size)
                $bitmap.Save(
                    (Join-Path $iconDirectory $iconName),
                    [System.Drawing.Imaging.ImageFormat]::Png
                )
            }
            finally {
                $graphics.Dispose()
                $bitmap.Dispose()
            }
        }
    }

    foreach ($launcherIcon in $launcherIcons) {
        $iconDirectory = Join-Path $androidRoot (Join-Path 'app\src\main\res' $launcherIcon.Directory)

        foreach ($iconName in @('ic_launcher.webp', 'ic_launcher_round.webp')) {
            $oldIcon = Join-Path $iconDirectory $iconName
            if (Test-Path -LiteralPath $oldIcon) {
                Remove-Item -LiteralPath $oldIcon
            }
        }
    }
}
finally {
    $iconSourceImage.Dispose()
}

Set-Location $androidRoot

Write-Host "Android directory:"
Write-Host $androidRoot
Write-Host ""

# Run Gradle release build
$gradlew = Join-Path $androidRoot 'gradlew.bat'

if (-not (Test-Path -LiteralPath $gradlew)) {
    throw "gradlew.bat not found at $gradlew"
}

Write-Host "Starting Gradle release build..."
Write-Host ""

& $gradlew bundleRelease `
    -Pandroid.enableMinifyInReleaseBuilds=false `
    -Pandroid.enableShrinkResourcesInReleaseBuilds=false

$exitCode = $LASTEXITCODE

Write-Host ""

if ($exitCode -eq 0) {
    $bundlePath = Join-Path $androidRoot 'app\build\outputs\bundle\release\app-release.aab'
    if (-not (Test-Path -LiteralPath $bundlePath)) {
        throw "Android App Bundle not found: $bundlePath"
    }

    $keytool = Get-Command keytool -ErrorAction Stop
    $certificateOutput = & $keytool.Source -printcert -jarfile $bundlePath 2>&1
    $keytoolExitCode = $LASTEXITCODE
    if ($keytoolExitCode -ne 0) {
        throw "Could not verify the Android App Bundle signing certificate: $certificateOutput"
    }

    $sha1Line = $certificateOutput | Where-Object { $_ -match '^\s*SHA1:' } | Select-Object -First 1
    if (-not $sha1Line -or $sha1Line -notmatch 'SHA1:\s*([0-9A-Fa-f:]+)') {
        throw "Could not read the signing certificate SHA-1 from $bundlePath"
    }

    $actualSha1 = $Matches[1] -replace ':', ''
    $expectedSha1 = '4BEB8F42D9F876956F679043566DB2FBA7124C8A'
    if ($actualSha1 -ne $expectedSha1) {
        throw "Android App Bundle has the wrong signing certificate (SHA-1: $($Matches[1])). Expected the Play Console upload key. Check MYAPP_UPLOAD_* in android\gradle.properties."
    }

    Write-Host "Verified Play Console upload-key certificate: SHA1 $sha1Line"
    Write-Host "========================================="
    Write-Host " Android App Bundle Build Successful"
    Write-Host "========================================="
}
else {
    Write-Error "Android Release Build failed with exit code: $exitCode"
}

exit $exitCode