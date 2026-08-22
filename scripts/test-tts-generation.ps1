param(
    [ValidateSet("free","paid")]
    [string]$Key = "free",
    [string[]]$Models = @("gemini-2.5-flash-preview-tts", "gemini-2.5-pro-preview-tts")
)
cd "$PSScriptRoot\.."
$envVar = if ($Key -eq "free") { "GOOGLE_API_KEY_FREE" } else { "GOOGLE_API_KEY_PAID" }
$apiKey = (Get-Content .env | Where-Object { $_ -match "^$envVar=" }) -replace "^$envVar=", ''

$body = @{
    contents = @(@{
        parts = @(@{ text = "Say cheerfully: this is a test of the text to speech API." })
    })
    generationConfig = @{
        responseModalities = @("AUDIO")
        speechConfig = @{
            voiceConfig = @{
                prebuiltVoiceConfig = @{ voiceName = "Kore" }
            }
        }
    }
} | ConvertTo-Json -Depth 10

foreach ($model in $Models) {
    "=== $model (using $Key key) ==="
    try {
        $resp = Invoke-RestMethod -Uri "https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=$apiKey" `
            -Method Post -ContentType "application/json" -Body $body -ErrorAction Stop
        $audioPart = $resp.candidates[0].content.parts | Where-Object { $_.inlineData }
        if ($audioPart) {
            "SUCCESS - audio returned, mimeType: $($audioPart.inlineData.mimeType)"
        } else {
            "RESPONDED - no audio part found, raw response:"
            $resp | ConvertTo-Json -Depth 10
        }
    } catch {
        "FAILED"
        $_.Exception.Message
        if ($_.ErrorDetails) { $_.ErrorDetails.Message }
    }
    ""
}
