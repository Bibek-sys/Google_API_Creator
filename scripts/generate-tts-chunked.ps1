param(
    [Parameter(Mandatory = $true)]
    [string]$ScriptPath,
    [ValidateSet("free","paid")]
    [string]$Key = "paid",
    [string]$Model = "gemini-2.5-flash-preview-tts",
    [string]$VoiceProfilesPath = "$PSScriptRoot\..\config\voice-profiles.json",
    [string]$ProfileName,
    [string]$VoiceName,
    [string]$StylePrefix,
    [int]$MaxWordsPerChunk = 0,
    [string]$OutFile
)

cd "$PSScriptRoot\.."

# Default output goes to production/output/<script-basename>.wav unless overridden.
if (-not $OutFile) {
    $baseName = [System.IO.Path]::GetFileNameWithoutExtension($ScriptPath)
    $OutFile = "$PSScriptRoot\..\production\output\$baseName.wav"
}
$envVar = if ($Key -eq "free") { "GOOGLE_API_KEY_FREE" } else { "GOOGLE_API_KEY_PAID" }
$apiKey = (Get-Content .env | Where-Object { $_ -match "^$envVar=" }) -replace "^$envVar=", ''

# Free tier is capped at RPD 10 for gemini-2.5-flash-preview-tts (confirmed via AI
# Studio dashboard, see docs/tts-model-and-cost-notes.md). TPM isn't the binding
# constraint since generation runs close to real-time, so on free tier bigger chunks
# are strictly better - they conserve the scarce daily request count. Paid tier has
# no such RPD scarcity, so it stays at the more conservative drift-safety default.
if ($MaxWordsPerChunk -eq 0) {
    $MaxWordsPerChunk = if ($Key -eq "free") { 420 } else { 350 }
}
"Max words per chunk: $MaxWordsPerChunk (key=$Key)"

# --- 0. Load voice profile (voice name + director's note built from style/pace/accent) ---
# Style, pace, and accent are not structured Gemini TTS parameters - they are set
# via natural-language "director's notes" prepended to the prompt text itself.
if (-not $VoiceName -or -not $StylePrefix) {
    $allProfiles = Get-Content $VoiceProfilesPath -Raw | ConvertFrom-Json
    if (-not $ProfileName) { $ProfileName = $allProfiles.default }
    $voiceProfile = $allProfiles.profiles.$ProfileName
    if (-not $voiceProfile) {
        "Unknown profile '$ProfileName'. Available: $($allProfiles.profiles.PSObject.Properties.Name -join ', ')"
        exit 1
    }
    if (-not $VoiceName) { $VoiceName = $voiceProfile.voiceName }
    if (-not $StylePrefix) {
        $StylePrefix = "Say with a $($voiceProfile.style.ToLower()) style, at a $($voiceProfile.pace.ToLower()) pace, in a $($voiceProfile.accent) accent:"
    }
}
"Voice profile: $ProfileName (voice=$VoiceName) | $StylePrefix"
""

# --- 1. Split script into paragraph-grouped chunks, never over MaxWordsPerChunk, never mid-sentence ---
$rawText = Get-Content $ScriptPath -Raw
$paragraphs = $rawText -split "`r?`n`r?`n" | Where-Object { $_.Trim() -ne "" }

$chunks = @()
$current = ""
$currentWords = 0
foreach ($p in $paragraphs) {
    $pWords = ($p -split '\s+' | Where-Object { $_ -ne '' }).Count
    if ($currentWords -gt 0 -and ($currentWords + $pWords) -gt $MaxWordsPerChunk) {
        $chunks += $current.Trim()
        $current = ""
        $currentWords = 0
    }
    $current += "`n`n" + $p
    $currentWords += $pWords
}
if ($current.Trim() -ne "") { $chunks += $current.Trim() }

"Split into $($chunks.Count) chunk(s):"
for ($i = 0; $i -lt $chunks.Count; $i++) {
    $w = ($chunks[$i] -split '\s+' | Where-Object { $_ -ne '' }).Count
    "  Chunk $($i+1): $w words (~$([math]::Round($w/2.5,1))s)"
}
""

# --- 2. Call TTS for each chunk with retry/backoff on 429, collect raw PCM bytes ---
$allPcmBytes = New-Object System.Collections.Generic.List[byte]

for ($i = 0; $i -lt $chunks.Count; $i++) {
    $chunkNum = $i + 1
    $text = "$StylePrefix $($chunks[$i])"
    "=== Generating chunk $chunkNum / $($chunks.Count) ==="

    $body = @{
        contents = @(@{ parts = @(@{ text = $text }) })
        generationConfig = @{
            responseModalities = @("AUDIO")
            speechConfig = @{
                voiceConfig = @{ prebuiltVoiceConfig = @{ voiceName = $VoiceName } }
            }
        }
    } | ConvertTo-Json -Depth 10

    $maxRetries = 3
    $attempt = 0
    $success = $false
    while (-not $success -and $attempt -lt $maxRetries) {
        $attempt++
        try {
            $resp = Invoke-RestMethod -Uri "https://generativelanguage.googleapis.com/v1beta/models/${Model}:generateContent?key=$apiKey" `
                -Method Post -ContentType "application/json" -Body $body -ErrorAction Stop
            $audioPart = $resp.candidates[0].content.parts | Where-Object { $_.inlineData }
            if (-not $audioPart) {
                "  No audio part in response, aborting."
                $resp | ConvertTo-Json -Depth 10
                exit 1
            }
            $bytes = [Convert]::FromBase64String($audioPart.inlineData.data)
            $allPcmBytes.AddRange($bytes)
            "  OK - $($bytes.Length) bytes PCM"
            $success = $true
        } catch {
            $msg = if ($_.ErrorDetails) { $_.ErrorDetails.Message } else { $_.Exception.Message }
            if ($msg -match "429|RESOURCE_EXHAUSTED") {
                $delay = 30
                if ($msg -match 'retryDelay"?\s*:\s*"?(\d+)') { $delay = [int]$Matches[1] }
                "  Rate limited (attempt $attempt/$maxRetries), waiting ${delay}s..."
                Start-Sleep -Seconds $delay
            } else {
                "  FAILED (non-retryable): $msg"
                exit 1
            }
        }
    }
    if (-not $success) {
        "  Gave up on chunk $chunkNum after $maxRetries attempts."
        exit 1
    }
}

# --- 3. Wrap combined PCM (16-bit, mono, 24000 Hz) in one WAV header and write ---
$sampleRate = 24000
$bitsPerSample = 16
$channels = 1
$byteRate = $sampleRate * $channels * ($bitsPerSample / 8)
$blockAlign = $channels * ($bitsPerSample / 8)
$dataSize = $allPcmBytes.Count
$chunkSize = 36 + $dataSize

$stream = [System.IO.File]::Create($OutFile)
$writer = New-Object System.IO.BinaryWriter($stream)
$writer.Write([char[]]"RIFF")
$writer.Write([int32]$chunkSize)
$writer.Write([char[]]"WAVE")
$writer.Write([char[]]"fmt ")
$writer.Write([int32]16)
$writer.Write([int16]1)          # PCM
$writer.Write([int16]$channels)
$writer.Write([int32]$sampleRate)
$writer.Write([int32]$byteRate)
$writer.Write([int16]$blockAlign)
$writer.Write([int16]$bitsPerSample)
$writer.Write([char[]]"data")
$writer.Write([int32]$dataSize)
$writer.Write($allPcmBytes.ToArray())
$writer.Close()
$stream.Close()

""
"Done. Wrote $OutFile ($([math]::Round($dataSize/$byteRate,2))s of audio, $dataSize bytes PCM)."
