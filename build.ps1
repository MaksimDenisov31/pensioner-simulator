$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
python tools/create_icon.py
if ($LASTEXITCODE -ne 0) { throw 'Icon generation failed' }
dotnet publish -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -o dist/portable
if ($LASTEXITCODE -ne 0) { throw 'Publish failed' }
$checks = Start-Process -FilePath '.\dist\portable\PensionerSimulator.exe' -ArgumentList '--self-test artifacts/tests.json' -WindowStyle Hidden -PassThru -Wait
if ($checks.ExitCode -ne 0) { throw 'Game tests failed' }
$render = Start-Process -FilePath '.\dist\portable\PensionerSimulator.exe' -ArgumentList '--smoke artifacts' -WindowStyle Hidden -PassThru -Wait
if ($render.ExitCode -ne 0 -or -not (Test-Path artifacts/smoke-ok.txt)) { throw 'UI checks failed' }
$compiler = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $compiler) { throw 'Install Inno Setup 6 to build the installer' }
& $compiler installer/setup.iss
if ($LASTEXITCODE -ne 0) { throw 'Installer build failed' }
Copy-Item README.md dist/portable/README.md -Force
Compress-Archive -Path dist/portable/PensionerSimulator.exe,dist/portable/README.md -DestinationPath dist/PensionerSimulator-0.1.0-win-x64.zip -Force
Get-FileHash dist/PensionerSimulator-Setup-0.1.0.exe,dist/PensionerSimulator-0.1.0-win-x64.zip -Algorithm SHA256
