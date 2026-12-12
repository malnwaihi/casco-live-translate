# CASCO Live Translate

Free, offline **live subtitles and Arabic translation** for TV and IPTV players, running on
your own Windows PC. No account, no API key, no monthly cost.

- **Speech to text** — [whisper.cpp](https://github.com/ggml-org/whisper.cpp), on your graphics card when you have one
- **Arabic translation** — [Ollama](https://github.com/ollama/ollama) with a small language model (Qwen 2.5)
- **Standard API** — OpenAI-compatible, so any player can use it ([docs/API.md](docs/API.md))

It was built for **CASCO Player** (an Android TV IPTV app): the player sends 5–6 seconds of
a channel's audio at a time and shows the result as subtitles in the original language,
English or Arabic.

```
 TV / player ──audio──►  PC: speech server (8178) ──text──► translation server (11434) ──Arabic──► TV
```

---

## Requirements

| | Minimum | Recommended |
|---|---|---|
| Windows | 10 or 11, 64-bit | |
| Memory | 8 GB RAM | 16 GB RAM |
| Graphics card | not required (CPU works, slower) | NVIDIA with 6 GB+ |
| Free disk space | 5 GB (7 GB with an NVIDIA card; 3 GB for speech only) | 11 GB with `medium` + `qwen2.5:7b` |
| Network | the PC and the TV on the same home/office network | wired PC |

**Graphics cards (as of December 2026):** only **NVIDIA** cards are used for speed. The
speech engine uses CUDA on NVIDIA. whisper.cpp publishes no Windows build for AMD or Intel
cards, so `install.ps1` uses the processor build for them. The translator is the standard
Ollama package, which also uses NVIDIA cards; on AMD or Intel it runs on the processor
(Ollama's separate AMD package is not installed). The processor is enough for
`qwen2.5:3b`, but subtitles arrive later.

---

## Quick start (4 steps)

**1. Download** this repository: **Code ▸ Download ZIP**, then unzip it, for example to
`D:\casco-live-translate`. Or:

```
git clone https://github.com/malnwaihi/casco-live-translate.git
```

**2. Choose your settings** — open **`config.psd1`** in Notepad. Usually you change
nothing. The main choices:

| Setting | What it does | Default |
|---|---|---|
| `SpeechModel` | `tiny` / `base` / `small` / `medium` — bigger is more accurate but slower | `small` |
| `EnableArabic` | `$true` to install the Arabic translator, `$false` for speech only | `$true` |
| `TranslationModel` | `qwen2.5:3b` (~2 GB) or `qwen2.5:7b` (~5 GB, needs 8 GB+ graphics memory) | `qwen2.5:3b` |
| `InstallDir` | where programs and models go; empty = `runtime` folder next to the scripts. Use a new or empty folder — never a drive or a folder with your own files | empty |
| `SpeechPort` / `TranslationPort` | only change if another program uses these ports | `8178` / `11434` |

**3. Install** — open PowerShell **in the project folder** (normal, not administrator):

```
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

Then, once, in PowerShell **as administrator** to let the TV reach the PC:

```
powershell -ExecutionPolicy Bypass -File .\firewall.ps1
```

**4. Start and test:**

```
powershell -ExecutionPolicy Bypass -File .\start.ps1
powershell -ExecutionPolicy Bypass -File .\test.ps1
```

`start.ps1` prints the two addresses to enter in the player, for example:

```
Speech server        http://192.168.1.20:8178   (key: leave empty)
Arabic translation   http://192.168.1.20:11434  model: qwen2.5:3b
```

In **CASCO Player**: open a channel ▸ hold **OK** (or press **MENU**) ▸ **AI subtitles** ▸
**Server settings**, enter the addresses, then choose **Original**, **English** or **Arabic**.

---

## Everyday commands

| Task | Command |
|---|---|
| Start | `.\start.ps1` |
| Stop | `.\stop.ps1` |
| Check it works | `.\test.ps1` (add `-Wav speech.wav` to transcribe a real recording) |
| Start with Windows | `.\autostart.ps1 -Enable` (or `-Disable`) |
| Change model | edit `config.psd1`, then `.\install.ps1`, `.\stop.ps1`, `.\start.ps1` |
| Remove everything | `.\uninstall.ps1` (as administrator to also remove the firewall rules) |

Run each as `powershell -ExecutionPolicy Bypass -File .\<script>.ps1` if script running is
disabled on your PC.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| `running scripts is disabled on this system` | use `powershell -ExecutionPolicy Bypass -File .\script.ps1` |
| `test.ps1` passes but the TV gets no subtitles | run `.\firewall.ps1` as administrator; make sure the Wi-Fi/Ethernet network is **Private** in Windows settings; use the PC's IP that `start.ps1` prints |
| `port ... is already in use` | it's already running, or another app uses the port — change `SpeechPort` / `TranslationPort` in `config.psd1` |
| Subtitles are late | use a smaller `SpeechModel`, or a PC with an NVIDIA graphics card |
| Arabic text is weak | use `SpeechModel = 'small'` or `'medium'`, and `TranslationModel = 'qwen2.5:7b'` if your card has 8 GB+ |
| Installed but the graphics card isn't used | only NVIDIA cards are used (see Requirements). `install.ps1` prints the card it found. If the NVIDIA build crashes, set `Gpu = 'cpu'` and run `.\install.ps1` again to switch to the processor build |

---

## Security

- The servers have **no password**. The firewall rules allow them on **Private** networks
  and only from devices on your own local subnet, so keep them on your home/office network
  and never forward these ports on your router.
- Anyone on that network can use the servers. That includes the translation server's full
  Ollama API (it can download or delete models), so do not run this on a shared or
  untrusted network, such as a hotel, a dormitory or an office guest network.
- `install.ps1` downloads the latest releases from GitHub and Hugging Face and does not
  verify checksums. Run it only on a network you trust.
- Run the servers as your normal user, not as administrator.
- Everything stays on your PC: audio and text are never sent to the internet.

---

## Project layout

```
config.psd1        <- your settings (the only file you need to edit)
install.ps1        downloads engines and models into InstallDir
start.ps1 / stop.ps1
test.ps1           health check, optional real WAV test
firewall.ps1       opens/closes the ports (administrator)
autostart.ps1      start at Windows sign-in
uninstall.ps1      removes everything that install.ps1 added
scripts/common.ps1 shared code
docs/API.md        endpoints for player developers
examples/client.py Python example client
```

---

## Licence and third-party software

The scripts in this repository are MIT-licensed — see [LICENSE](LICENSE).

`install.ps1` downloads these from their official sources; each keeps its own licence:

| Component | Licence |
|---|---|
| whisper.cpp and the Whisper `ggml` models | MIT |
| Ollama | MIT |
| Qwen 2.5 models | Qwen licence — **`qwen2.5:3b` is under the Qwen Research License (non-commercial)**; `qwen2.5:7b` is Apache 2.0. For commercial use choose the 7B model or another model with a commercial licence. |

Check the model page on [ollama.com/library/qwen2.5](https://ollama.com/library/qwen2.5)
for the current terms before commercial use.
