param(
    [ValidateSet("free","paid")]
    [string]$Key = "free",
    [string[]]$Models = @("gemini-2.5-flash-image", "gemini-3-pro-image", "nano-banana-pro-preview")
)
cd "$PSScriptRoot\.."
$envVar = if ($Key -eq "free") { "GOOGLE_API_KEY_FREE" } else { "GOOGLE_API_KEY_PAID" }
$apiKey = (Get-Content .env | Where-Object { $_ -match "^$envVar=" }) -replace "^$envVar=", ''

$body = @{
    contents = @(@{
        parts = @(@{ text = "A simple red circle on a plain white background." })
    })
    generationConfig = @{
        responseModalities = @("TEXT", "IMAGE")
    }
} | ConvertTo-Json -Depth 10

foreach ($model in $Models) {
    "=== $model (using $Key key) ==="
    try {
        $resp = Invoke-RestMethod -Uri "https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=$apiKey" `
            -Method Post -ContentType "application/json" -Body $body -ErrorAction Stop
        $hasImage = $resp.candidates[0].content.parts | Where-Object { $_.inlineData }
        if ($hasImage) {
            "SUCCESS - image returned"
        } else {
            "RESPONDED - no image part found, raw response:"
            $resp | ConvertTo-Json -Depth 10
        }
    } catch {
        "FAILED"
        $_.Exception.Message
        if ($_.ErrorDetails) { $_.ErrorDetails.Message }
    }
    ""
}
