$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'
$repo = 'MaksimDenisov31/pensioner-simulator'
$root = (Get-Location).Path.Replace('\','/')
try {
    $credentialText = "protocol=https`nhost=github.com`n`n" | git credential fill 2>$null
    $credential = @{}
    foreach ($line in $credentialText) {
        $pair = $line -split '=', 2
        if ($pair.Count -eq 2) { $credential[$pair[0]] = $pair[1] }
    }
    if (-not $credential['password']) { throw 'Git Credential Manager did not return authorization.' }
    $headers = @{ Authorization = 'Bearer ' + $credential['password']; Accept = 'application/vnd.github+json'; 'User-Agent' = 'PensionerSimulator-Release'; 'X-GitHub-Api-Version' = '2022-11-28' }
    function Invoke-Api($path, $method = 'GET', $body = $null) {
        $parameters = @{ Uri = 'https://api.github.com' + $path; Headers = $headers; Method = $method; TimeoutSec = 30 }
        if ($null -ne $body) { $parameters.Body = [Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Depth 10)); $parameters.ContentType = 'application/json; charset=utf-8' }
        Invoke-RestMethod @parameters
    }
    $account = Invoke-Api '/user'
    Write-Output "Authenticated account: $($account.login)"
    if ($account.login -ne 'MaksimDenisov31') { throw 'GitHub account mismatch.' }
    if ($args -contains '--check') { exit 0 }
    try { $repository = Invoke-Api "/repos/$repo" }
    catch {
        if ([int]$_.Exception.Response.StatusCode -ne 404) { throw }
        $repository = Invoke-Api '/user/repos' 'POST' @{ name='pensioner-simulator'; private=$false; description='Pensioner Simulator: a cozy Windows game with gardening and four seasons.' }
    }
    if (-not $repository.permissions.push) { throw 'Repository does not grant push permission.' }
    $remotes = git -c "safe.directory=$root" remote
    if ($remotes -notcontains 'origin') { git -c "safe.directory=$root" remote add origin "https://github.com/$repo.git" }
    git -c "safe.directory=$root" push -u origin main
    if ($LASTEXITCODE -ne 0) { throw 'Git source push failed.' }
    git -c "safe.directory=$root" push origin v0.2.0
    if ($LASTEXITCODE -ne 0) { throw 'Git tag push failed.' }
    try { $release = Invoke-Api "/repos/$repo/releases/tags/v0.2.0" }
    catch {
        if ([int]$_.Exception.Response.StatusCode -ne 404) { throw }
        $release = Invoke-Api "/repos/$repo/releases" 'POST' @{ tag_name='v0.2.0'; name='Pensioner Simulator 0.2.0 - Third-Person 3D'; prerelease=$true; body='Rebuilt as a real third-person 3D game for Windows 10/11 x64. Animated 67-year-old grandfather, mouse-controlled orbit camera, physical collisions, lighting and shadows, cottage, greenhouse, bathhouse, vegetables, orchard, flowers, four seasons, trade and autosave. Old 2D progress is imported without changing the original save. Controls: WASD/arrows, mouse, E, R, 1-3, Esc/Tab, F1. Setup and portable ZIP include the engine and resources; no separate Godot or .NET install required. Verified with 35 model and 3D runtime checks and screenshots of every season in both UI themes. Stylized prototype, no audio or house interiors yet. Previous 0.1.0 release remains available.' }
    }
    $upload = ($release.upload_url -split '\{')[0]
    foreach ($name in @('PensionerSimulator-Setup-0.2.0.exe','PensionerSimulator-0.2.0-win-x64.zip')) {
        if ($release.assets.name -notcontains $name) {
            # Pipe authorization to curl's in-memory configuration, never to its command line.
            $curlConfig = 'header = "Authorization: Bearer ' + $credential['password'] + '"' + "`n" + 'header = "Accept: application/vnd.github+json"' + "`n" + 'header = "Content-Type: application/octet-stream"' + "`n" + 'header = "User-Agent: PensionerSimulator-Release"'
            $ErrorActionPreference = 'Continue'
            $uploadResponse = $curlConfig | curl.exe --config - --show-error --fail --header 'Expect:' --connect-timeout 15 --max-time 120 --request POST --data-binary "@dist/0.2.0/$name" "$($upload)?name=$name" 2> artifacts/upload-progress.txt
            $uploadExit = $LASTEXITCODE
            $ErrorActionPreference = 'Stop'
            $curlConfig = $null
            if ($uploadExit -ne 0) { throw "Upload failed for $name; curl exit $uploadExit" }
            $uploadedAsset = ($uploadResponse -join "`n") | ConvertFrom-Json
            if ($uploadedAsset.size -ne (Get-Item (Join-Path 'dist/0.2.0' $name)).Length) { throw 'Uploaded asset size differs.' }
        }
        Write-Output "Published asset: $name"
    }
    $downloadPath = Join-Path (Get-Location).Path 'artifacts/published-setup.exe'
    curl.exe --fail --silent --show-error --location --connect-timeout 15 --max-time 90 --output $downloadPath "https://github.com/$repo/releases/download/v0.2.0/PensionerSimulator-Setup-0.2.0.exe"
    if ($LASTEXITCODE -ne 0) { throw 'Public installer download failed.' }
    $remoteHash = (Get-FileHash $downloadPath -Algorithm SHA256).Hash
    $localHash = (Get-FileHash 'dist/0.2.0/PensionerSimulator-Setup-0.2.0.exe' -Algorithm SHA256).Hash
    if ($remoteHash -ne $localHash) { throw 'Published installer checksum differs.' }
    Write-Output "Public installer download verified; SHA256: $remoteHash"
    Write-Output "Release: $($release.html_url)"
} catch {
    Write-Output ('Publication failed: ' + $_.Exception.Message)
    exit 1
} finally {
    $headers = $null; $credential = $null; $credentialText = $null
}
