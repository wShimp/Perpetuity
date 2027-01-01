param([string]$ViseZip)
$ErrorActionPreference='Stop'
if($ViseZip){$ViseZip=(Resolve-Path -LiteralPath $ViseZip).Path}
Push-Location $PSScriptRoot
try {
    node source/build.cjs --release
    if ($LASTEXITCODE) { throw 'Luau packaging failed' }
    & .\native\build.cmd
    if ($LASTEXITCODE) { throw 'Native build or tests failed' }
    & .\native\storage-build.cmd
    if ($LASTEXITCODE) { throw 'Campaign storage build or tests failed' }
    $out='build\Files\Perpetuity'
    New-Item -ItemType Directory -Force "$out\scripts","$out\plugins" | Out-Null
    if(Test-Path -LiteralPath "$out\plugins\InPerpetuity.asi"){throw "Stage in a clean folder. An older native companion is still in the build output."}
    Copy-Item -LiteralPath release\plugins\PerpetuityStorage.asi -Destination "$out\plugins\PerpetuityStorage.asi" -Force
    Copy-Item source\release\Perpetuity\scripts\* "$out\scripts" -Recurse -Force
    Copy-Item source\art\InPerpetuityFonts "$out\scripts" -Recurse -Force
    # Refresh only our files. The VISE entries stay pinned to official bytes.
    $manifest = Get-Content -Raw installer\Payload.cs
    if($ViseZip){
        if((Get-FileHash -LiteralPath $ViseZip).Hash -ne 'c375ef5c80e5476807806f024a486e712086d36af450512ffc001b3a68d5ca62'){
            throw 'Expected the official VISE 1.2.6 Windows runner bundle.'
        }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip=[IO.Compression.ZipFile]::OpenRead($ViseZip)
        try{
            $files=[regex]::Matches($manifest,'@"Files\\VISE\\([^"]+)", "([a-f0-9]{64})"')
            if($files.Count -ne 12){throw 'Unexpected VISE manifest.'}
            # CNF v2 input comes from this same verified archive.
            # Keep it outside Files so it never becomes a required VISE file.
            $inputPlugin=$zip.GetEntry('VISE-Runner-Bundle-1.2.6-windows-x64/plugins/vise-mnk.asi')
            if(!$inputPlugin){throw 'Missing VISE keyboard and mouse plugin.'}
            [IO.Compression.ZipFileExtensions]::ExtractToFile($inputPlugin,"$PSScriptRoot\build\vise-mnk.asi",$true)
            foreach($file in $files){
                $rel=$file.Groups[1].Value
                $entry=$zip.GetEntry('VISE-Runner-Bundle-1.2.6-windows-x64/'+$rel.Replace('\','/'))
                if(!$entry){throw "Missing VISE component $rel"}
                $dest=Join-Path "$PSScriptRoot\build\Files\VISE" $rel
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$dest,$true)
                if((Get-FileHash -LiteralPath $dest).Hash -ne $file.Groups[2].Value){throw "VISE mismatch at $rel"}
            }
        }finally{$zip.Dispose()}
    }
    $modFiles=[regex]::Matches($manifest,'@"(Files\\Perpetuity\\[^"]+)", "([a-f0-9]{64})"')
    $expected=@($modFiles | ForEach-Object { $_.Groups[1].Value })
    if($ViseZip){
        $expected+=@($files | ForEach-Object { 'Files\VISE\'+$_.Groups[1].Value })
        $out='build\Files'
    }
    $staged=@(Get-ChildItem -LiteralPath $out -File -Recurse -Force | ForEach-Object { $_.FullName.Substring("$PSScriptRoot\build\".Length) })
    if($expected -cnotcontains 'Files\Perpetuity\plugins\PerpetuityStorage.asi' -or (Compare-Object $expected $staged -CaseSensitive)){
        throw "Unexpected package files. Use a clean staging folder and check installer\Payload.cs."
    }
    foreach ($match in $modFiles) {
        $hash=(Get-FileHash -LiteralPath (Join-Path build $match.Groups[1].Value)).Hash.ToLowerInvariant()
        $manifest=$manifest.Replace($match.Value,$match.Value.Replace($match.Groups[2].Value,$hash))
    }
    Set-Content build\Payload.cs $manifest -Encoding UTF8
    $csc="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
    $setupArgs=@('/nologo','/optimize+','/platform:x64','/r:System.IO.Compression.dll',
        '/r:System.Web.Extensions.dll','/r:System.Drawing.dll','/r:System.Windows.Forms.dll',
        '/resource:installer\VISE-compatible.txt,VISE-compatible.txt',
        'installer\Alpha.cs','installer\Uninstall.cs','installer\Update.cs','build\Payload.cs',
        'installer\SupportReport.cs','installer\SupportSystem.cs')
    if($ViseZip){$setupArgs+='/resource:build\vise-mnk.asi,vise-mnk.asi'}
    Copy-Item installer\VISE-compatible.txt build\VISE-compatible.txt -Force
    & $csc /target:exe /main:Perpetuity.UpdateTests /out:build\UpdateTests.exe @setupArgs installer\UpdateTests.cs
    if ($LASTEXITCODE) { throw 'Updater test build failed' }
    & .\build\UpdateTests.exe
    if ($LASTEXITCODE) { throw 'Updater tests failed' }
    foreach ($suite in @('SupportSystemTests','SupportReportTests','SupportUiTests')) {
        & $csc /target:exe "/main:Perpetuity.$suite" "/out:build\$suite.exe" /resource:assets\perpetuity.png,Title.png @setupArgs "installer\$suite.cs"
        if ($LASTEXITCODE) { throw "$suite build failed" }
        & ".\build\$suite.exe"
        if ($LASTEXITCODE) { throw "$suite failed" }
    }
    & $csc /target:winexe /win32icon:installer\P.ico /resource:assets\perpetuity.png,Title.png "/out:build\Install Perpetuity.exe" @setupArgs
    if ($LASTEXITCODE) { throw 'Installer build failed' }
} finally { Pop-Location }

