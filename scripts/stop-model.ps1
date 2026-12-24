# stop-model.ps1 - unloads the model from memory (does not delete it).
. "$PSScriptRoot\common.ps1"
$r = Invoke-Magnitude models stop $ModelId
Write-Host $r.Output
exit $r.ExitCode
