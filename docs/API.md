# API for player developers

Both servers speak the **OpenAI-compatible** API, so an app that already calls OpenAI's
transcription and chat endpoints can use them by changing the address. The speech server
expects **WAV** audio (16 kHz, mono, 16-bit is what this project tests); other formats
are not supported. No key is needed on your own network.

The ports below are the defaults. They follow `SpeechPort` and `TranslationPort` in
`config.psd1`.

The flow the CASCO Player uses for live subtitles:

```
TV audio ──► 5–6 s WAV chunk ──► Speech server ──► text ──► (Arabic only) Translation server ──► subtitle
```

## 1. Speech to text

`POST http://<server>:8178/v1/audio/transcriptions` — `multipart/form-data`

| Field | Value | Notes |
|---|---|---|
| `file` | WAV, 16 kHz, mono, 16-bit PCM | one chunk, 5–6 seconds works well |
| `response_format` | `json` | |
| `language` | `auto` | or a code such as `en`, `ar`, `fr` |
| `translate` | `false` / `true` | `true` = whisper translates the speech **to English** |
| `no_timestamps` | `true` | |

Response:

```json
{ "text": " Good evening, and welcome to the news." }
```

The player skips silent chunks (average sample level below ~150) and sends only one
request at a time, dropping old chunks if the server falls behind. This keeps subtitles
close to live on slow hardware.

## 2. Translation to Arabic

`POST http://<server>:11434/v1/chat/completions` — `application/json`

```json
{
  "model": "qwen2.5:3b",
  "temperature": 0.2,
  "stream": false,
  "messages": [
    { "role": "system", "content": "You translate TV subtitles into Modern Standard Arabic. Reply with the Arabic translation only, no notes, no quotes, no transliteration. Keep names as they are." },
    { "role": "user", "content": "Good evening, and welcome to the news." }
  ]
}
```

Read the answer from `choices[0].message.content`.

If the text from step 1 is already mostly Arabic letters, the player shows it directly
and skips this call.

To translate into another language, change the system prompt, for example
`...into French. Reply with the French translation only...`.

## Subtitle modes in CASCO Player

| Mode | Calls |
|---|---|
| Original language | speech (`translate=false`) |
| English | speech (`translate=true`) |
| Arabic | speech (`translate=false`) → translation |

Arabic subtitles lag the speech by several seconds, because each chunk is transcribed and
then translated: roughly 7–10 seconds on a mid-range PC with an NVIDIA graphics card, and
more on the processor alone.

## Example clients

- `test.ps1` — PowerShell, sends a WAV and a translation request.
- `examples/client.py` — Python (standard library only): `python examples/client.py speech.wav --arabic`
