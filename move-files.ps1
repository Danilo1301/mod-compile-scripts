# Envia para o celular, por adb, o que estiver em "files to move.txt".
#
# [move]           linhas "origem > destino". So envia o que mudou desde o ultimo envio.
#                  Linhas antes de qualquer secao tambem valem como [move].
# [dont_override]  pastas ou arquivos do celular que nao podem ser sobrescritos:
#                  o arquivo so e enviado se ainda nao existir la.
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectPath
)

$androidRoot = "/storage/emulated/0/Android_unprotected/data/com.rockstargames.gtasa"

$filesList = Join-Path $ProjectPath "files to move.txt"
$stateFile = Join-Path $ProjectPath ".cache/.files-state.json"

function ConvertTo-RemotePath([string]$path) {
    return $path.Trim().Replace("\", "/").Trim("/")
}

# Coloca o caminho entre aspas para o shell do Android
function ConvertTo-ShellArgument([string]$value) {
    return "'" + $value.Replace("'", "'\''") + "'"
}

if (-not (Test-Path -LiteralPath $filesList)) {
    Write-Output "[ADB] Not found: files to move.txt"
    Exit 1
}

if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
    Write-Output "[ADB] adb not found in PATH"
    Exit 1
}

# Le a lista inteira antes de enviar, para as regras valerem em qualquer ordem
$moves = @()
$rules = @()
$section = "move"

foreach ($line in Get-Content -LiteralPath $filesList) {
    $line = $line.Trim()

    if ($line -eq "" -or $line.StartsWith("#")) {
        continue
    }

    if ($line -match "^\[(.*)\]$") {
        $section = $Matches[1].Trim().ToLower()

        # Secao errada pararia de proteger arquivos, entao nao continua
        if ($section -ne "move" -and $section -ne "dont_override") {
            Write-Output "[ADB] Unknown section: $line"
            Exit 1
        }

        continue
    }

    if ($section -eq "move") {
        $parts = $line -split "\s*>\s*", 2

        if ($parts.Count -ne 2) {
            Write-Output "[ADB] Invalid entry: $line"
            continue
        }

        $moves += [PSCustomObject]@{
            Source      = $parts[0].Trim().Replace("\", "/").TrimEnd("/")
            Destination = ConvertTo-RemotePath $parts[1]
        }
    }
    else {
        $rule = ConvertTo-RemotePath $line

        # Aceita tambem o caminho completo do celular
        $root = $androidRoot.Trim("/") + "/"

        if ($rule.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
            $rule = $rule.Substring($root.Length)
        }

        $rules += [PSCustomObject]@{ Path = $rule; Used = $false }
    }
}

# A regra pode ser um trecho do caminho: "giroflexVSL/vehicles" protege
# "mods/data/giroflexVSL/vehicles/407.json". So casa com nomes inteiros.
function Test-Protected([string]$remotePath) {
    $found = $false

    foreach ($rule in $rules) {
        if ("/$remotePath/".IndexOf("/$($rule.Path)/", [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $rule.Used = $true
            $found = $true
        }
    }

    return $found
}

$state = @{}

if (Test-Path -LiteralPath $stateFile) {
    try {
        $loadedState = Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json

        foreach ($property in $loadedState.PSObject.Properties) {
            $state[$property.Name] = $property.Value
        }
    }
    catch {
        Write-Output "[ADB] Failed to read state file. Rebuilding all files."
    }
}

$newState = @{}

# Junta todos os arquivos (pastas sao expandidas)
$files = @()

foreach ($move in $moves) {
    $localPath = Join-Path $ProjectPath $move.Source

    if (-not (Test-Path -LiteralPath $localPath)) {
        Write-Output "[ADB] Not found: $($move.Source)"
        continue
    }

    $item = Get-Item -LiteralPath $localPath

    if ($item -is [System.IO.DirectoryInfo]) {
        foreach ($file in Get-ChildItem -LiteralPath $item.FullName -File -Recurse) {
            $relativePath = $file.FullName.Substring($item.FullName.Length).TrimStart("\", "/").Replace("\", "/")

            $files += [PSCustomObject]@{
                File   = $file
                Key    = "$($move.Source)/$relativePath"
                Remote = "$($move.Destination)/$relativePath"
            }
        }
    }
    else {
        $files += [PSCustomObject]@{
            File   = $item
            Key    = $move.Source
            Remote = $move.Destination
        }
    }
}

$kept = 0

foreach ($entry in $files) {
    $file = $entry.File
    $remoteFile = "$androidRoot/$($entry.Remote)"

    if (Test-Protected $entry.Remote) {
        # Ignora o estado salvo: quem decide e o que existe no celular agora.
        # Tambem nao grava no estado, para ser enviado se a regra for removida.
        $target = ConvertTo-ShellArgument $remoteFile
        $answer = "$(& adb shell "if [ -e $target ]; then echo EXISTS; else echo MISSING; fi")".Trim()

        if ($answer -eq "EXISTS") {
            $kept++
            continue
        }

        # Sem resposta clara, para em vez de arriscar sobrescrever
        if ($answer -ne "MISSING") {
            Write-Output "[ADB] Failed checking: $($entry.Remote)"
            Exit 1
        }
    }
    else {
        $lastWriteTime = $file.LastWriteTimeUtc.Ticks
        $length = $file.Length

        $newState[$entry.Key] = @{
            Length        = $length
            LastWriteTime = $lastWriteTime
        }

        if ($state.ContainsKey($entry.Key)) {
            $old = $state[$entry.Key]

            if (
                [int64]$old.Length -eq $length -and
                [int64]$old.LastWriteTime -eq $lastWriteTime
            ) {
                continue
            }
        }
    }

    $remoteDirectory = $remoteFile.Substring(0, $remoteFile.LastIndexOf("/"))

    Write-Output "[ADB] Updating: $($entry.Key) -> $($entry.Remote)"

    & adb shell "mkdir -p $(ConvertTo-ShellArgument $remoteDirectory)"

    if ($LASTEXITCODE -ne 0) {
        Write-Output "[ADB] Failed creating directory!"
        Exit $LASTEXITCODE
    }

    & adb push $file.FullName $remoteFile

    if ($LASTEXITCODE -ne 0) {
        Write-Output "[ADB] Failed: $($entry.Key)"
        Exit $LASTEXITCODE
    }
}

if ($kept -gt 0) {
    Write-Output "[ADB] Kept on phone (dont_override): $kept file(s)"
}

foreach ($rule in $rules) {
    if (-not $rule.Used) {
        Write-Output "[ADB] Warning: dont_override matched no file: $($rule.Path)"
    }
}

New-Item -ItemType Directory -Force (Split-Path $stateFile -Parent) | Out-Null
$newState | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $stateFile

Write-Output "[ADB] Done!"

Exit 0
