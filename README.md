# Google TTS (Free API)

PowerShell scripts for generating speech audio from text using the Gemini API's
text-to-speech models, using a free-tier key for testing and a paid key for real
generations. See [docs/tts-model-and-cost-notes.md](docs/tts-model-and-cost-notes.md)
for model choice, pricing, and free-tier rate limits.

## Setup

1. Get a Gemini API key from [Google AI Studio](https://aistudio.google.com/apikey).
   You can create two separate keys - one to keep on the free tier for testing, one
   upgraded to a paid/billed project for production runs (see the cost notes doc for
   why the split matters).
2. Copy `.env.example` to `.env` and fill in your key(s):

   ```
   GOOGLE_API_KEY_FREE=your-free-tier-key
   GOOGLE_API_KEY_PAID=your-paid-tier-key
   ```

   Both variables are optional individually, but any script you run needs the one
   it targets (`-Key free` or `-Key paid`) to be present.
3. `.env` is git-ignored and must never be committed - see [.gitignore](.gitignore).

## Scripts

All scripts live in [scripts/](scripts/) and read the key straight out of `.env`.

- `test-free-key.ps1` / `test-paid-key.ps1` - sanity-check a key by listing available
  models.
- `check-tts-models.ps1`, `check-image-models.ps1`, `check-video-models.ps1` - check
  which models/quota are available on a key.
- `test-tts-generation.ps1`, `test-image-generation.ps1` - one-off generation smoke
  tests.
- `generate-tts-chunked.ps1` - main script. Splits a script file into chunks, calls
  the TTS API per chunk with retry/backoff on 429s, and stitches the result into a
  single WAV file. Example:

  ```powershell
  .\scripts\generate-tts-chunked.ps1 -ScriptPath .\test-data\mock-script-5min.txt -Key free -OutFile .\out.wav
  ```

  Voice/style presets are defined in [config/voice-profiles.json](config/voice-profiles.json).

## Notes

- Never commit `.env` or paste real API keys into scripts, issues, or commit messages.
- Free-tier keys have low daily request caps (see the cost notes doc) - expect 429s
  under normal testing.
