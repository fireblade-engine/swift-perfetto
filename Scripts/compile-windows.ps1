# Windows family: see Scripts/compile.sh (runs in Git Bash with the Swift toolchain's clang and llvm-lib) and Scripts/package-tools.sh.
$ErrorActionPreference = 'Stop'

# A static library links only with a Microsoft toolset at least as new as the one that compiled it. The runner's newest one is
# newer than Visual Studio 2022's, which the engine supports, so compile and link with that one (14.44, its last).
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$oldest = foreach ($installation in (& $vswhere -all -products * -property installationPath)) {
    Get-ChildItem "$installation\VC\Tools\MSVC" -Directory -Filter '14.44.*' -ErrorAction SilentlyContinue
}
$oldest = $oldest | Sort-Object Name | Select-Object -Last 1
if (-not $oldest) { throw "no Microsoft toolset 14.44 is installed" }
$env:VCToolsInstallDir = "$($oldest.FullName)\"
Write-Host "Microsoft toolset $($oldest.Name)"

bash Scripts/compile.sh windows
if ($LASTEXITCODE -ne 0) { throw "compile.sh failed" }

# The check: every object of the library links with that toolset's own libraries. The library path is given because LIB,
# where it is set, wins over VCToolsInstallDir. Clang adds the static C runtime's default library, which clashes with /MD.
$library = (Get-ChildItem build\CPerfetto_Windows -Recurse -Filter CPerfetto.lib).FullName
Set-Content build\link-check.c 'int main(void) { return 0; }'
clang -target x86_64-unknown-windows-msvc -fms-runtime-lib=dll build\link-check.c -o build\link-check.exe "-Wl,/WHOLEARCHIVE:$library" "-Wl,/LIBPATH:$($oldest.FullName)\lib\x64" "-Wl,/NODEFAULTLIB:libcmt" -lws2_32
if ($LASTEXITCODE -ne 0) { throw "CPerfetto.lib does not link with Microsoft toolset $($oldest.Name)" }
Remove-Item build\link-check.*

bash Scripts/package-tools.sh windows
if ($LASTEXITCODE -ne 0) { throw "package-tools.sh failed" }
