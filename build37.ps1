# Build RRF 3.7 for one TeamGloomy STM32H7 board with a project-local toolchain.
# Example: .\build37.ps1 -Variant STM32H723 -Vendor btt -Board skr3_h723
# Sources: every repo on v3.7-dev, except WiFiSocketServerRTOS on v3.1-dev
# (its default branch lacks the TLS definitions that RRF 3.7 needs).
param(
    [ValidateSet('STM32H743', 'STM32H723')] [string]$Variant = 'STM32H743',
    [string]$Vendor = 'fly',
    [string]$Board = 'super8pro_h743',
    [ValidateSet('COMBINED', 'WIFI', 'SBC', 'ETHERNET', 'ETHERCAT')] [string]$Network = 'COMBINED',
    [switch]$Clean
)
$ErrorActionPreference = 'Stop'

$gcc = Join-Path (Split-Path $PSScriptRoot) 'arm-toolchain\bin'
$msys = 'C:\msys64\usr\bin'
if (-not (Test-Path "$gcc\arm-none-eabi-gcc.exe")) { throw "Arm GCC 15.2 not found in $gcc" }
if (-not (Test-Path "$msys\make.exe")) { throw "make not found in $msys" }
if (-not (Test-Path "$PSScriptRoot\boards\$Vendor\$Board")) { throw "No board folder boards\$Vendor\$Board" }

# Boards that differ from a normal mainboard. The makefile reads these from the environment.
$options = @{}
if ($Board -eq 'nucleo_h743zi2') {
    # 8MHz clock from the ST-LINK, and no bootloader
    $options = @{ HSE_VALUE = '8000000'; HSE_BYPASS = 'true'; BOOTLOADER = 'false' }
    if (-not $PSBoundParameters.ContainsKey('Network')) { $Network = 'ETHERNET' }
}
$stamp = "$Variant $Network " + (($options.Keys | Sort-Object | ForEach-Object { "$_=$($options[$_])" }) -join ' ')

# PATH and option changes apply to this process only.
$oldPath = $env:PATH
Push-Location $PSScriptRoot
try {
    $env:PATH = "$gcc;$msys;$oldPath"
    foreach ($name in $options.Keys) { Set-Item "env:$name" $options[$name] }
    # make does not notice changed compiler flags, so rebuild everything when they differ.
    $stampFile = 'build\options.txt'
    if ((Test-Path build) -and ($Clean -or -not (Test-Path $stampFile) -or (Get-Content $stampFile) -ne $stamp)) {
        Remove-Item -Recurse -Force build
    }
    New-Item -ItemType Directory -Force build | Out-Null
    Set-Content $stampFile $stamp
    # testbuild.sh exits 0 even when make fails, so success means a fresh .bin exists.
    $bin = "build\firmware_$Board.bin"
    if (Test-Path $bin) { Remove-Item $bin }
    # Windows PowerShell treats compiler warnings on stderr as errors under 'Stop'.
    $ErrorActionPreference = 'Continue'
    & "$msys\bash.exe" ./testbuild.sh Debug STM32 STM32H7 $Variant $Network $Vendor $Board
    $ErrorActionPreference = 'Stop'
    if (-not (Test-Path $bin)) { throw "Build failed: $bin was not produced" }
    Get-Item $bin
}
finally {
    $env:PATH = $oldPath
    foreach ($name in $options.Keys) { Remove-Item "env:$name" -ErrorAction SilentlyContinue }
    Pop-Location
}
