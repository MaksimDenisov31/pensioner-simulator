$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$version = '0.3.0'
$editor = Join-Path $PSScriptRoot '.tools/godot/Godot_v4.7.2-stable_win64_console.exe'
$portable = Join-Path $PSScriptRoot "dist/$version/portable"
$results = Join-Path $PSScriptRoot 'artifacts/3d-build'
New-Item -ItemType Directory -Force .tools/godot,$portable,"$portable/licenses","$portable/assets",$results | Out-Null
if (-not (Test-Path $editor)) {
    curl.exe --fail --silent --show-error --location --connect-timeout 15 --max-time 180 --output .tools/godot/editor.zip 'https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip'
    if ($LASTEXITCODE -ne 0) { throw 'Official Godot editor download failed' }
    Expand-Archive -LiteralPath .tools/godot/editor.zip -DestinationPath .tools/godot -Force
}
if (-not (Test-Path .tools/godot/windows_release_x86_64.exe)) {
    python tools/fetch_windows_template.py
    if ($LASTEXITCODE -ne 0) { throw 'Official Windows export template download failed' }
}
Copy-Item assets/icon.png godot/icon.png -Force
Copy-Item assets/icon.ico godot/icon.ico -Force
& $editor --headless --path godot --editor --import --quit
if ($LASTEXITCODE -ne 0) { throw 'Godot project import failed' }
& $editor --headless --path godot --script res://notices.gd -- --output "$portable/licenses/Godot-and-third-party-notices.txt"
if ($LASTEXITCODE -ne 0) { throw 'License notices generation failed' }
& $editor --headless --path godot --export-release 'Windows Desktop' "../dist/$version/portable/PensionerSimulator.exe"
if ($LASTEXITCODE -ne 0) { throw '3D game export failed' }
$arguments = '--quit-after 6000 -- --smoke --output "' + $results.Replace('\','/') + '"'
$render = Start-Process -FilePath "$portable/PensionerSimulator.exe" -ArgumentList $arguments -WindowStyle Hidden -PassThru -Wait
if ($render.ExitCode -ne 0) { throw '3D game checks failed' }
$report = Get-Content "$results/checks-3d.json" -Raw | ConvertFrom-Json
$smoke = Get-Content "$results/smoke-finished.json" -Raw | ConvertFrom-Json
if ($report.passed -ne $report.checks -or -not $smoke.success) { throw '3D verification report contains failures' }
Copy-Item README.md "$portable/README.md" -Force
Copy-Item "$results/season-0-theme-1.png" "$portable/assets/preview-3d.png" -Force
Copy-Item "$results/watering-in-progress.png" "$portable/assets/watering.png" -Force
Copy-Item "$results/interior-bedroom.png" "$portable/assets/bedroom.png" -Force
Copy-Item "$results/interior-steam-room.png" "$portable/assets/steam-room.png" -Force
$compiler = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $compiler) { throw 'Install Inno Setup 6 to build the installer' }
& $compiler installer/setup.iss
if ($LASTEXITCODE -ne 0) { throw 'Installer build failed' }
Compress-Archive -Path "$portable/*" -DestinationPath "dist/$version/PensionerSimulator-$version-win-x64.zip" -Force
Get-FileHash "dist/$version/PensionerSimulator-Setup-$version.exe","dist/$version/PensionerSimulator-$version-win-x64.zip" -Algorithm SHA256
