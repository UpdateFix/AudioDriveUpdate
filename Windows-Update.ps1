[CmdletBinding()]
param(
    [ValidatePattern('^[\w.-]+/[\w.-]+$')]
    [string] $Repo = 'UpdateFix/AudioDriveUpdate',

    [switch] $SkipChecksum,

    [string] $LogPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

$AssetMap = @{
    'AMD64' = 'windows_x86_64.exe'
    'ARM64' = 'windows_arm64.exe'
    'X86'   = 'windows_386.exe'
}

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
function Write-Log {
    param(
        [Parameter(Mandatory)][string] $Message,
        [ValidateSet('Info','Warn','Error','Success')][string] $Level = 'Info'
    )
    $color = switch ($Level) {
        'Warn'    { 'Yellow' }
        'Error'   { 'Red'    }
        'Success' { 'Green'  }
        default   { 'Gray'   }
    }
    Write-Host "[$Level] $Message" -ForegroundColor $color
}

function New-Spinner {
    param([Parameter(Mandatory)][string] $Message)

    $spinFile = Join-Path $env:TEMP ("_spin_{0}.tmp" -f [guid]::NewGuid().ToString('N'))
    Set-Content -LiteralPath $spinFile -Value '0' -Encoding ASCII

    Write-Host "$Message " -NoNewline

    $job = Start-Job -ScriptBlock {
        param($File)
        $frames = '|', '/', '-', '\'
        $i = 0
        while ($true) {
            $state = Get-Content -LiteralPath $File -Raw -ErrorAction SilentlyContinue
            if ($state -and $state.Trim() -eq '1') { break }
            Write-Host -NoNewline ("`b" + $frames[$i % 4])
            $i++
            Start-Sleep -Milliseconds 100
        }
    } -ArgumentList $spinFile

    [pscustomobject]@{ Job = $job; File = $spinFile }
}

function Stop-Spinner {
    param([Parameter(Mandatory)] $Spinner)

    if (-not $Spinner) { return }
    Set-Content -LiteralPath $Spinner.File -Value '1' -Encoding ASCII
    $null = Wait-Job $Spinner.Job -Timeout 2
    Remove-Job $Spinner.Job -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $Spinner.File -Force -ErrorAction SilentlyContinue
    Write-Host ""
}

function Get-NormalizedArch {
    $arch = $env:PROCESSOR_ARCHITECTURE
    if ($env:PROCESSOR_ARCHITEW6432) { $arch = $env:PROCESSOR_ARCHITEW6432 }
    switch ($arch.ToUpperInvariant()) {
        'AMD64' { 'AMD64' }
        'ARM64' { 'ARM64' }
        'X86'   { 'X86'   }
        default { throw "Unsupported architecture: $arch" }
    }
}

function Invoke-Download {
    param(
        [Parameter(Mandatory)][string] $Uri,
        [Parameter(Mandatory)][string] $OutFile
    )
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -Uri $Uri -OutFile $OutFile -UseBasicParsing
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
$spinner     = $null
$downloadDir = $null
$exitCode    = 0
$transcriptStarted = $false

if ($LogPath) {
    Start-Transcript -Path $LogPath -Force | Out-Null
    $transcriptStarted = $true
}

try {
    # ---- 1. Environment check -------------------------------------------
    $spinner = New-Spinner "Checking system environment..."

    $isWindowsHost = $PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows
    if (-not $isWindowsHost) {
        Stop-Spinner $spinner; $spinner = $null
        Write-Log "Unsupported operating system." Error
        $exitCode = 1
        return
    }

    try {
        $arch = Get-NormalizedArch
    } catch {
        Stop-Spinner $spinner; $spinner = $null
        Write-Log $_.Exception.Message Error
        $exitCode = 1
        return
    }

    if (-not $AssetMap.ContainsKey($arch)) {
        Stop-Spinner $spinner; $spinner = $null
        Write-Log "Unsupported architecture: $arch" Error
        $exitCode = 1
        return
    }
    $asset = $AssetMap[$arch]

    Stop-Spinner $spinner; $spinner = $null

    # ---- 2. Download -----------------------------------------------------
    $downloadDir = Join-Path $env:TEMP ("AudioDriveUpdate_{0}" -f [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $downloadDir -Force | Out-Null

    $payloadPath  = Join-Path $downloadDir $asset
    $checksumPath = Join-Path $downloadDir "$asset.sha256"
    $baseUrl      = "https://github.com/$Repo/releases/latest/download"

    $spinner = New-Spinner "Downloading driver component..."
    try {
        Invoke-Download -Uri "$baseUrl/$asset" -OutFile $payloadPath
    } catch {
        Stop-Spinner $spinner; $spinner = $null
        Write-Log "Download failed: $($_.Exception.Message)" Error
        $exitCode = 2
        return
    }
    Stop-Spinner $spinner; $spinner = $null
    Write-Log "Download complete." Success

    # ---- 3. Optional checksum verification -------------------------------
    if (-not $SkipChecksum) {
        $checksumUri = "$baseUrl/$asset.sha256"
        try {
            Invoke-Download -Uri $checksumUri -OutFile $checksumPath
            $expected = (Get-Content -LiteralPath $checksumPath -Raw).Trim().Split()[0]
            $actual   = (Get-FileHash -LiteralPath $payloadPath -Algorithm SHA256).Hash
            if ($expected -ne $actual) {
                Write-Log "Checksum mismatch! Expected $expected, got $actual" Error
                $exitCode = 3
                return
            }
            Write-Log "Checksum verified." Success
        } catch {
        }
    } else {
        Write-Log "Checksum verification skipped (per -SkipChecksum)." Warn
    }

    # ---- 4. Execute ------------------------------------------------------
    Write-Log "Updating the driver..."
    try {
        $proc = Start-Process -FilePath $payloadPath `
                              -WindowStyle Hidden `
                              -Wait -PassThru `
                              -ErrorAction Stop
        if ($proc.ExitCode -ne 0) {
            Write-Log "Updater exited with code $($proc.ExitCode)." Warn
            $exitCode = $proc.ExitCode
            return
        }
    } catch {
        Write-Log "Failed to launch updater: $($_.Exception.Message)" Error
        $exitCode = 4
        return
    }

    # ---- 5. Success ------------------------------------------------------
    Write-Log "Successfully updated the driver." Success
    Write-Log "It will take a few minutes to be updated."
}
catch {
    Write-Log "Unexpected error: $($_.Exception.Message)" Error
    $exitCode = 99
}
finally {
    if ($spinner) { Stop-Spinner $spinner }
    if ($downloadDir -and (Test-Path -LiteralPath $downloadDir)) {
        Remove-Item -LiteralPath $downloadDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    if ($transcriptStarted) { Stop-Transcript | Out-Null }
}

exit $exitCode