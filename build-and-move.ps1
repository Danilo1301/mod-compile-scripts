# Compila o mod com o ndk-build e envia os arquivos para o celular.
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectPath
)

$NDKPath = Get-Content "$ProjectPath/NDKPath.txt"

Write-Output "NDK located at: $NDKPath"

$buildScript = "$NDKPath/build/ndk-build"

if (-not ($PSVersionTable.PSEdition -eq "Core")) {
    $buildScript += ".cmd"
}

$envFile = "$ProjectPath/.env"

# .env e opcional
$envContent = if (Test-Path $envFile) { Get-Content $envFile } else { @() }

foreach ($line in $envContent) {
    $line = $line.Trim()

    if ($line -eq "" -or $line.StartsWith("#")) {
        continue
    }

    $parts = $line -split "=", 2

    if ($parts.Count -ne 2) {
        continue
    }

    $name = $parts[0].Trim()
    $value = $parts[1].Trim()

    if ($value.StartsWith('"') -and $value.EndsWith('"')) {
        $value = $value.Substring(1, $value.Length - 2)
    }

    Set-Item "Env:$name" $value
}

Write-Output "[BUILD] Starting NDK..."

& $buildScript NDK_PROJECT_PATH=$ProjectPath APP_BUILD_SCRIPT=$ProjectPath/Android.mk NDK_APPLICATION_MK=$ProjectPath/Application.mk NDK_DEBUG=0 -j4

if ($LASTEXITCODE -ne 0) {
    Write-Output "[BUILD] Failed!"
    Exit $LASTEXITCODE
}

Write-Output "[BUILD] Done!"

& "$PSScriptRoot/move-files.ps1" -ProjectPath $ProjectPath

Exit $LASTEXITCODE
