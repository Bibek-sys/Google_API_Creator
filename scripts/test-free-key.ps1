cd "$PSScriptRoot\.."
$key = (Get-Content .env | Where-Object { $_ -match '^GOOGLE_API_KEY_FREE=' }) -replace '^GOOGLE_API_KEY_FREE=', ''
try {
    $resp = Invoke-RestMethod -Uri "https://generativelanguage.googleapis.com/v1beta/models?key=$key" -Method Get -ErrorAction Stop
    "SUCCESS - model count:"
    $resp.models.Count
    $resp.models | Select-Object -ExpandProperty name
} catch {
    "FAILED"
    $_.Exception.Message
    if ($_.ErrorDetails) { $_.ErrorDetails.Message }
}
