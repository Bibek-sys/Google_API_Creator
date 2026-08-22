param(
    [ValidateSet("free","paid")]
    [string]$Key = "paid"
)
cd "$PSScriptRoot\.."
$envVar = if ($Key -eq "free") { "GOOGLE_API_KEY_FREE" } else { "GOOGLE_API_KEY_PAID" }
$apiKey = (Get-Content .env | Where-Object { $_ -match "^$envVar=" }) -replace "^$envVar=", ''
$resp = Invoke-RestMethod -Uri "https://generativelanguage.googleapis.com/v1beta/models?key=$apiKey" -Method Get
"Models matching veo/video on the $Key key:"
$resp.models | Select-Object -ExpandProperty name | Select-String -Pattern "veo","video"
