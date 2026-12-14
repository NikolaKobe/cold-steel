$ErrorActionPreference='Stop'
Push-Location $PSScriptRoot
try {
    $sdk=$env:WASI_SDK_PATH
    if (!$sdk) { $sdk='build/wasi-sdk-25.0-x86_64-windows' }
    $sources=(Get-ChildItem src/game/*.cpp).FullName
    New-Item -ItemType Directory -Force build | Out-Null
    & "$sdk/bin/clang++.exe" -std=c++17 -O2 -fno-exceptions -Isrc -mexec-model=reactor '-Wl,--export=step,--export=sceneSize,--strip-all' @sources src/platform/Input.cpp src/view/Themes.cpp src/canvas/Scene.cpp src/canvas/Web.cpp -o build/game.wasm
    if($LASTEXITCODE){throw 'WASM compilation failed'}
    node src/canvas/package.mjs
    if($LASTEXITCODE){throw 'Web packaging failed'}
} finally { Pop-Location }
