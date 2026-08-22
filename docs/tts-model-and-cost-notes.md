# Gemini TTS: Models, Pricing, Free vs Paid

Last verified: 2026-08-22, against https://ai.google.dev/gemini-api/docs/pricing and
https://ai.google.dev/gemini-api/terms. Re-check these pages before relying on numbers
below if this file is more than a few months old - preview model pricing changes.

## Models available on our keys

- `gemini-2.5-flash-preview-tts`
- `gemini-2.5-pro-preview-tts`
- `gemini-3.1-flash-tts-preview`

All three support single-speaker and multi-speaker generation. Google's docs do not
document any quality/latency/control difference between 2.5 Flash and 2.5 Pro TTS -
the only confirmed difference is price. Style, pace, and accent are not structured
parameters for any of them - they are set via natural-language "director's notes" in
the prompt text (see `config/voice-profiles.json` and `scripts/generate-tts-chunked.ps1`).

## Pricing (paid tier, per 1M tokens)

| Model | Input (text) | Output (audio) | Batch input | Batch output |
|---|---|---|---|---|
| gemini-2.5-flash-preview-tts | $0.50 | $10.00 | $0.25 | $5.00 |
| gemini-2.5-pro-preview-tts | $1.00 | $20.00 | $0.50 | $10.00 |
| gemini-3.1-flash-tts-preview | $1.00 | $20.00 | $0.50 | $10.00 |

Note: despite the "Flash" name, 3.1 Flash TTS is priced at the same rate as 2.5 Pro TTS,
not 2.5 Flash TTS.

Audio output tokenizes at **25 tokens/second** (confirmed on the pricing page). Text
input cost is negligible in comparison (a few hundred tokens per minute of script).

## Cost estimates (1 USD ~= 1.68 NZD, checked 2026-08-22)

Per-minute output cost: Flash 2.5 = $0.015 USD/min, Pro 2.5 / 3.1 Flash = $0.03 USD/min.

| Length | 2.5 Flash TTS | 2.5 Pro TTS | 3.1 Flash TTS |
|---|---|---|---|
| 5 min | ~NZ$0.12 | ~NZ$0.24 | ~NZ$0.25 |
| 15 min | ~NZ$0.38 | ~NZ$0.76 | ~NZ$0.76 |
| 20 min | ~NZ$0.50 | ~NZ$1.01 | ~NZ$1.01 |

Re-check the live USD/NZD rate before quoting a firm figure - it moves day to day.

## Free tier vs paid tier - what actually differs

**Data usage (the real reason to pay), from Google's own terms:**
- Free/unpaid tier: Google uses submitted content "to provide, improve, and develop
  Google products... machine learning technologies." Human reviewers may read/annotate
  inputs and outputs. Google's terms literally say: "Do not submit sensitive,
  confidential, or personal information to the Unpaid Services."
- Paid tier: Google states prompts/responses are **not** used to improve products.
  Data is retained only briefly for abuse/legal-compliance detection.

**Rate limits, confirmed empirically against our own two keys:**
- Free key + image generation: **every image model returned `limit: 0`, no exceptions.**
  Tested exhaustively: `gemini-2.5-flash-image`, `gemini-3-pro-image`,
  `gemini-3-pro-image-preview`, `nano-banana-pro-preview`, `gemini-3.1-flash-image`,
  `gemini-3.1-flash-image-preview`, `gemini-3.1-flash-lite-image`. Unlike TTS, this
  isn't "Pro is blocked, Flash works" - even the Lite/Flash image variants are
  blocked. Image generation on this key requires the paid key, full stop.
- Free key + TTS: `gemini-2.5-pro-preview-tts` returned `limit: 0`.
  `gemini-2.5-flash-preview-tts` worked fine for a ~5 minute / 3-chunk generation.
- Exact free-tier RPM/RPD numbers are not published in Google's docs - they only show
  in the account's own AI Studio dashboard (aistudio.google.com/rate-limit), which
  isn't fetchable programmatically. Confirmed from the dashboard on 2026-08-22 for
  `gemini-2.5-flash-preview-tts` on our free key: **RPM 3, TPM 10,000, RPD 10**.
  A 429 mid-run on the free key is the practical signal otherwise, not a bug.

**Free-tier daily ceiling for TTS:** RPD 10 is the binding constraint, not TPM - since
generation runs close to real-time (a 123.6s chunk took roughly that long to generate),
a single chunk's tokens spread over its own generation time stay well under the 10K/min
TPM cap regardless of chunk size. That means bigger chunks are strictly better on free
tier: they don't cost more RPD per second of audio, they just get you more audio per
request. Pushing chunk size to the top of the drift-safe range (~2.5-3 min, i.e. use
`-MaxWordsPerChunk` around 400-450 instead of the paid-tier-safe 350 default) yields
roughly **25-30 minutes of audio per day** on the free key. Small ~1 min chunks would
waste RPD and cap you at only ~10 min/day for the same 10 requests.

**Bottom line:** free tier is fine for testing/iterating (what we've been doing), and
can comfortably cover one ~20-25 minute video per day if chunked to conserve RPD.
Switch to the paid key for real production output, especially anything script-content
you'd rather not have reviewed/retained, or any day needing more than one long video.

## Recommendation

Default to `gemini-2.5-flash-preview-tts` on the paid key for real generations - cheapest
option, no documented quality gap vs Pro. Only A/B against Pro or 3.1 Flash if a specific
Flash take sounds off; at these prices testing all three on the same clip costs under NZ$1.
