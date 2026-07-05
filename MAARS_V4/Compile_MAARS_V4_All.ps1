$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$expertsDir = Split-Path -Parent $scriptDir
$mql5Dir = Split-Path -Parent $expertsDir
$indicatorsDir = Join-Path $mql5Dir "Indicators\MAARS_V4"
$logsDir = Join-Path $expertsDir "MAARS_Logs"
$eaSource = Join-Path $scriptDir "MAARS_V4.mq5"

$metaEditorCandidates = @(
   ((Get-Process -Name "MetaEditor64" -ErrorAction SilentlyContinue | Select-Object -First 1).Path),
   ((Get-Process -Name "terminal64" -ErrorAction SilentlyContinue | Select-Object -First 1).Path -replace "terminal64\.exe$", "MetaEditor64.exe"),
   "C:\Program Files\MetaTrader 5 IC Markets Global\MetaEditor64.exe",
   "C:\Program Files\OANDA Global MetaTrader 5 Terminal\MetaEditor64.exe",
   "C:\Program Files\MetaTrader 5\MetaEditor64.exe",
   "C:\Program Files (x86)\MetaTrader 5\MetaEditor64.exe"
) | Where-Object { $_ }

$metaEditor = $metaEditorCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if(-not $metaEditor) {
   throw "MetaEditor64.exe was not found. Update `$metaEditorCandidates in this script."
}

$terminalCandidates = @(
   ((Get-Process -Name "terminal64" -ErrorAction SilentlyContinue | Select-Object -First 1).Path),
   (Join-Path (Split-Path -Parent $metaEditor) "terminal64.exe"),
   "C:\Program Files\MetaTrader 5 IC Markets Global\terminal64.exe",
   "C:\Program Files\OANDA Global MetaTrader 5 Terminal\terminal64.exe",
   "C:\Program Files\MetaTrader 5\terminal64.exe",
   "C:\Program Files (x86)\MetaTrader 5\terminal64.exe"
) | Where-Object { $_ }
$terminal = $terminalCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1

if(-not (Test-Path -LiteralPath $indicatorsDir)) {
   throw "Indicator folder not found: $indicatorsDir"
}
if(-not (Test-Path -LiteralPath $eaSource)) {
   throw "EA source not found: $eaSource"
}

New-Item -ItemType Directory -Force -Path $logsDir | Out-Null

function Invoke-MaarsCompile {
   param(
      [Parameter(Mandatory=$true)][string]$SourcePath,
      [Parameter(Mandatory=$true)][string]$LogPath
   )

   if(Test-Path -LiteralPath $LogPath) {
      Remove-Item -LiteralPath $LogPath -Force
   }

   $args = "/compile:`"$SourcePath`" /log:`"$LogPath`""
   $p = Start-Process -FilePath $metaEditor -ArgumentList $args -Wait -PassThru -WindowStyle Hidden

   if(-not (Test-Path -LiteralPath $LogPath)) {
      return [pscustomobject]@{
         Source = $SourcePath
         Log = $LogPath
         Errors = 999
         Warnings = 0
         Result = "missing compile log; MetaEditor exit=$($p.ExitCode)"
      }
   }

   $logText = Get-Content -LiteralPath $LogPath -Raw
   $match = [regex]::Match($logText, "Result:\s+(\d+)\s+errors,\s+(\d+)\s+warnings")
   if(-not $match.Success) {
      return [pscustomobject]@{
         Source = $SourcePath
         Log = $LogPath
         Errors = 999
         Warnings = 0
         Result = "compile result line not found; MetaEditor exit=$($p.ExitCode)"
      }
   }

   $errors = [int]$match.Groups[1].Value
   $warnings = [int]$match.Groups[2].Value
   return [pscustomobject]@{
      Source = $SourcePath
      Log = $LogPath
      Errors = $errors
      Warnings = $warnings
      Result = "$errors errors, $warnings warnings"
   }
}

function Invoke-MT5Refresh {
   if(-not $terminal) {
      Write-Host "MT5 refresh skipped: terminal64.exe was not found." -ForegroundColor Yellow
      return
   }

   Write-Host ""
   Write-Host "Refreshing MT5..." -ForegroundColor Cyan
   Start-Process -FilePath $terminal -WindowStyle Normal | Out-Null
   Start-Sleep -Seconds 1
   Write-Host "MT5 opened/brought forward: $terminal" -ForegroundColor Green
}

$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$sources = @()
$sources += Get-ChildItem -LiteralPath $indicatorsDir -Filter "*.mq5" | Sort-Object Name
$sources += Get-Item -LiteralPath $eaSource

Write-Host "MAARS V4 full build"
Write-Host "MetaEditor: $metaEditor"
Write-Host "Sources:    $($sources.Count) files"
Write-Host ""

$results = @()
foreach($src in $sources) {
   $kind = if($src.FullName -ieq $eaSource) { "EA" } else { "IND" }
   $logName = "{0}.{1}.{2}.compile.log" -f $src.BaseName, $stamp, $kind.ToLower()
   $logPath = Join-Path $logsDir $logName

   Write-Host ("[{0}] {1}" -f $kind, $src.Name)
   $result = Invoke-MaarsCompile -SourcePath $src.FullName -LogPath $logPath
   $results += $result

   if($result.Errors -gt 0) {
      Write-Host ("  FAILED: {0}" -f $result.Result) -ForegroundColor Red
      Write-Host ("  Log: {0}" -f $result.Log)
      break
   }

   $color = if($result.Warnings -gt 0) { "Yellow" } else { "Green" }
   Write-Host ("  OK: {0}" -f $result.Result) -ForegroundColor $color
}

Write-Host ""
$failed = $results | Where-Object { $_.Errors -gt 0 }
if($failed) {
   Write-Host "MAARS V4 build FAILED." -ForegroundColor Red
   Write-Host "First failure log: $($failed[0].Log)"
   exit 1
}

$warnings = ($results | Measure-Object -Property Warnings -Sum).Sum
Write-Host ("MAARS V4 build complete: {0} files, 0 errors, {1} warnings." -f $results.Count, $warnings) -ForegroundColor Green
Write-Host "Logs: $logsDir"
Invoke-MT5Refresh
exit 0
