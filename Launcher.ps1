$ErrorActionPreference = "Stop" #ka¿dy b³¹d traktuje jako krytyczny dzia³a jak throw exception

$apps = @(
    ".\Unity\Skeletor_Unity.exe",
    ".\Szkielet\SkeletonApp.exe",
    ".\Gesty\GestureDetector.exe"
)

# Co ile sprawdzaæ procesy (sekundy)
$pollSeconds = 1

# Delay przed restartem
$restartDelaySeconds = 5

function Start-App([string]$exePath) {
    if (-not (Test-Path -LiteralPath $exePath)) {
        throw "Nie znaleziono pliku: $exePath"
    }
    $exeFolder = Split-Path -Path $exePath -Parent

    return Start-Process -FilePath $exePath -WorkingDirectory $exeFolder -PassThru
}

function Is-Alive([int]$processId) {
    try {
        Get-Process -Id $processId -ErrorAction Stop | Out-Null
        return $true
    } catch {
        return $false
    }
}

function Kill-ProcessSafe([int]$processId) {
    try {
        Stop-Process -Id $processId -Force -ErrorAction Stop
    } catch {
    }
}

# Uruchomione procesy
$started = @()

function Cleanup-All() {
    # Ubija wszystko co watchdog uruchomi³ i co jeszcze ¿yje
    foreach ($p in $script:started) {
        if ($null -ne $p.ProcessId -and (Is-Alive $p.ProcessId)) {
            Kill-ProcessSafe $p.ProcessId
        }
    }
}

# Przechwytuje zakoñczenie PowerShella
Register-EngineEvent -SourceIdentifier PowerShell.Exiting -Action {
    try { Cleanup-All } catch {}
} | Out-Null


# --- Start procesów ---
for ($i = 0; $i -lt $apps.Count; $i++) {
    $exe = $apps[$i]
    $proc = Start-App $exe

    $started += [pscustomobject]@{
        Index     = $i
        Path      = $exe
        Name      = $proc.ProcessName
        ProcessId = $proc.Id
        LastStart = Get-Date
        Restarts  = 0
    }
}

Write-Host "Uruchomiono:"
$started | ForEach-Object { Write-Host ("- [{0}] {1} | PID={2} | {3}" -f $_.Index, $_.Name, $_.ProcessId, $_.Path) }

try {
    while ($true) {
        foreach ($item in $started) {

            if (-not (Is-Alive $item.ProcessId)) {
                Write-Host ("[{0}] Proces zakoñczony: {1} (PID={2}). Restartujê..." -f $item.Index, $item.Name, $item.ProcessId)

                Start-Sleep -Seconds $restartDelaySeconds

                try {
                    $newProc = Start-App $item.Path

                    # Aktualizacja obiektu
                    $idx = $item.Index
                    $started[$idx] = [pscustomobject]@{
                        Index     = $idx
                        Path      = $item.Path
                        Name      = $newProc.ProcessName
                        ProcessId = $newProc.Id
                        LastStart = Get-Date
                        Restarts  = ($item.Restarts + 1)
                    }

                    Write-Host ("[{0}] Uruchomiono ponownie: {1} | PID={2} | Restarts={3}" -f $idx, $started[$idx].Name, $started[$idx].ProcessId, $started[$idx].Restarts)
                }
                catch {
                    Write-Host ("[{0}] NIE uda³o siê uruchomiæ ponownie: {1}. B³¹d: {2}" -f $item.Index, $item.Path, $_.Exception.Message)
                }
            }
        }

        Start-Sleep -Seconds $pollSeconds
    }
}
finally {
    # Kill procesów
    Cleanup-All
}