# modcompile-scripts

Scripts para compilar mods Android (NDK) e enviar os arquivos para o celular por adb.

## Instalar

Clone dentro da pasta do mod (a que tem o `Android.mk`) e rode o `setup.bat`:

```
meu-mod/
  Android.mk
  mod-compile-scripts/  <- este repositorio (o nome da pasta precisa ser este)
```

O setup coloca na pasta do mod:

| Item | Se ja existir |
| --- | --- |
| `build and move.ps1` | atualizado, o antigo vira `.bak` |
| `generate commands.ps1` | atualizado, o antigo vira `.bak` |
| `files to move.txt` | mantido |
| `NDKPath.txt` | mantido |
| `GAME_FOLDER/mods/` | mantido |

## Usar

- `build and move.ps1`: compila e envia o que estiver em `files to move.txt`. Ele so chama o `build-and-move.ps1` deste repositorio, entao para atualizar os scripts basta um `git pull` aqui.
- `generate commands.ps1`: gera o `compile_commands.json`.
- `GAME_FOLDER/`: espelha a pasta do jogo. A linha `GAME_FOLDER/mods > mods` da lista envia esses arquivos.
- `.env` (opcional): variaveis para o build, uma `NOME=valor` por linha.

## files to move.txt

```
[move]
libs/arm64-v8a/libSEUMOD_64.so > mods/libSEUMOD_64.so
GAME_FOLDER/mods > mods

[dont_override]
SEUMOD/vehicles
```

- `[move]`: `origem (no projeto) > destino (na pasta do jogo)`. So envia o que mudou desde o ultimo envio. Linhas antes de qualquer secao tambem valem como `[move]`.
- `[dont_override]`: pastas ou arquivos do celular que nao podem ser sobrescritos. O arquivo so e enviado se ainda nao existir la. Pode ser um trecho do caminho (`SEUMOD/vehicles`) ou o caminho completo (`mods/data/SEUMOD/vehicles`).

O envio fica em `move-files.ps1`.

Requisitos: Android NDK e `adb` no PATH.

O build guarda o estado do ultimo envio em `.cache/`. Apague essa pasta para enviar tudo de novo.
Adicione `.cache/` e `.env` ao `.gitignore` do mod.
