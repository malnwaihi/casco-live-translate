# ============================================================================
#  CASCO Live Translate - settings
#  This is the ONLY file you normally need to edit.
#  After changing anything here, run  .\install.ps1  again, then  .\start.ps1
# ============================================================================
@{
    # --- Speech to text (whisper.cpp) --------------------------------------
    # tiny   75 MB   fastest, weakest
    # base  142 MB   OK for English on a CPU
    # small 466 MB   recommended - much better Arabic and accents
    # medium 1.5 GB  best quality, needs a graphics card with 6 GB+ memory
    SpeechModel      = 'small'

    # auto = use an NVIDIA graphics card if one is found (CUDA build). AMD and Intel cards use
    #        the processor build, because whisper.cpp publishes no Windows build for them yet.
    # cpu  = always use the processor
    Gpu              = 'auto'

    # Port the speech server listens on
    SpeechPort       = 8178

    # CPU threads for speech (0 = automatic)
    Threads          = 0

    # --- Arabic translation (Ollama + a small language model) -------------
    # $true  = also install the translator, so the player can show Arabic subtitles
    # $false = speech to text only (original language, or English)
    EnableArabic     = $true

    # qwen2.5:3b  ~2 GB  default, runs on most PCs
    # qwen2.5:7b  ~5 GB  better translations, needs 8 GB+ graphics memory
    TranslationModel = 'qwen2.5:3b'

    # Port the translation server listens on
    TranslationPort  = 11434

    # --- Where to put programs and models -----------------------------------
    # Empty = a "runtime" folder next to these scripts.
    # Or a full path, for example 'D:\AI\casco-runtime'
    # Use a NEW or EMPTY folder made just for this project. install.ps1 refuses a folder
    # that already holds other files, and never a whole drive such as 'D:\'.
    InstallDir       = ''
}
