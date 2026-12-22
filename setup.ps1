# Instala os scripts na pasta de cima (../), que deve ser a raiz do projeto do mod.
$ErrorActionPreference = "Stop"

$templates = Join-Path $PSScriptRoot "templates"
$project = Split-Path $PSScriptRoot -Parent

if (-not (Test-Path (Join-Path $project "Android.mk"))) {
    Write-Output "[SETUP] Android.mk nao encontrado em $project"
    Write-Output "[SETUP] Clone este repositorio dentro da pasta do mod."
    Exit 1
}

# Scripts: sempre atualizados. Se houver uma versao diferente, ela vira .bak
foreach ($name in "build and move.ps1", "generate commands.ps1") {
    $source = Join-Path $templates $name
    $target = Join-Path $project $name

    if (Test-Path $target) {
        if ((Get-FileHash $source).Hash -eq (Get-FileHash $target).Hash) {
            Write-Output "[SETUP] Ja atualizado: $name"
            continue
        }

        $backup = "$target.bak"
        if (Test-Path $backup) { $backup = "$target.$(Get-Date -Format yyyyMMdd-HHmmss).bak" }

        Copy-Item $target $backup
        Write-Output "[SETUP] Backup: $(Split-Path $backup -Leaf)"
    }

    Copy-Item $source $target
    Write-Output "[SETUP] Instalado: $name"
}

# Lista de arquivos: e de cada projeto, entao so e criada se nao existir
$list = Join-Path $project "files to move.txt"

if (Test-Path $list) {
    Write-Output "[SETUP] Mantido: files to move.txt"
}
else {
    Copy-Item (Join-Path $templates "files to move.txt") $list
    Write-Output "[SETUP] Criado: files to move.txt (troque SEUMOD pelo nome do seu mod)"
}

$ndkFile = Join-Path $project "NDKPath.txt"

if (-not (Test-Path $ndkFile)) {
    Set-Content $ndkFile "C:\android-ndk-r27d" -Encoding ascii
    Write-Output "[SETUP] Criado: NDKPath.txt (confira o caminho do NDK)"
}

New-Item -ItemType Directory -Force (Join-Path $project "GAME_FOLDER\mods") | Out-Null

Write-Output "[SETUP] Pronto!"
