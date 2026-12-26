param(
    [string]$BundleDirectory = '',
    [string]$OutputDirectory = ''
)
$ErrorActionPreference = 'Stop'
$projectDirectory = Split-Path -Parent $PSScriptRoot
if (!$BundleDirectory) {
    $BundleDirectory = Join-Path $projectDirectory 'build/windows/x64/runner/Release'
}
if (!$OutputDirectory) {
    $OutputDirectory = Join-Path $projectDirectory 'build/dist'
}
if (!(Test-Path (Join-Path $BundleDirectory 'anishka.exe'))) {
    throw 'Build the Windows release before packaging it.'
}
if (!(Test-Path (Join-Path $BundleDirectory 'anishka_source_worker.exe'))) {
    throw 'The QuickJS source worker is missing from the Windows bundle.'
}

# Ship the Visual C++ runtime alongside Flutter, including on machines without
# Visual Studio or a separately installed redistributable.
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$visualStudio = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or !$visualStudio) { throw 'Visual C++ tools were not found.' }
$redistRoot = Join-Path $visualStudio 'VC/Redist/MSVC'
$redistVersion = Get-ChildItem $redistRoot -Directory |
    Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } |
    Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (!$redistVersion) { throw 'Visual C++ redistributable was not found.' }
$runtimeDirectories = Get-ChildItem (Join-Path $redistVersion.FullName 'x64') -Directory |
    Where-Object { $_.Name -like 'Microsoft.VC*.CRT' }
if (!$runtimeDirectories) { throw 'The x64 Visual C++ CRT was not found.' }
foreach ($runtime in $runtimeDirectories) {
    Copy-Item (Join-Path $runtime.FullName '*.dll') $BundleDirectory -Force
}

$compiler = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6/ISCC.exe'
if (!(Test-Path $compiler)) { throw 'Install Inno Setup 6 to create the installer.' }
$versionLine = Get-Content (Join-Path $projectDirectory 'pubspec.yaml') |
    Where-Object { $_ -match '^version:' } | Select-Object -First 1
$appVersion = ($versionLine -replace '^version:\s*', '') -replace '\+.*$', ''
New-Item -ItemType Directory -Force $OutputDirectory | Out-Null
$compilerArguments = @(
    "/DAppVersion=$appVersion"
    "/DBundleDirectory=$BundleDirectory"
    "/O$OutputDirectory"
    (Join-Path $projectDirectory 'windows/packaging/anishka.iss')
)
& $compiler @compilerArguments
if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed with exit code $LASTEXITCODE." }
$installer = Join-Path $OutputDirectory 'anishka-windows-x64-setup.exe'
if (!(Test-Path $installer)) { throw 'The installer was not created.' }
Write-Output "Built $installer"
