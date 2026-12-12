"""Minimal client for CASCO Live Translate (Python 3, standard library only).

    python client.py speech.wav                 # text in the spoken language
    python client.py speech.wav --english       # whisper translates to English
    python client.py speech.wav --arabic        # text, then Arabic translation
    python client.py speech.wav --server 192.168.1.20

The WAV should be 16 kHz mono 16-bit, a few seconds long.
"""
import argparse
import json
import sys
import urllib.error
import urllib.request
import uuid

SYSTEM_PROMPT = ("You translate TV subtitles into Modern Standard Arabic. Reply with the Arabic "
                 "translation only, no notes, no quotes, no transliteration. Keep names as they are.")


def transcribe(server, port, wav_bytes, to_english=False):
    boundary = uuid.uuid4().hex
    fields = {"response_format": "json", "language": "auto",
              "translate": "true" if to_english else "false", "no_timestamps": "true"}
    body = b""
    for name, value in fields.items():
        body += (f"--{boundary}\r\nContent-Disposition: form-data; name=\"{name}\"\r\n\r\n{value}\r\n").encode()
    body += (f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"chunk.wav\"\r\n"
             f"Content-Type: audio/wav\r\n\r\n").encode() + wav_bytes + f"\r\n--{boundary}--\r\n".encode()
    req = urllib.request.Request(f"http://{server}:{port}/v1/audio/transcriptions", data=body,
                                 headers={"Content-Type": f"multipart/form-data; boundary={boundary}"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.load(r).get("text", "").strip()


def to_arabic(server, port, model, text):
    payload = {"model": model, "temperature": 0.2, "stream": False,
               "messages": [{"role": "system", "content": SYSTEM_PROMPT},
                            {"role": "user", "content": text}]}
    req = urllib.request.Request(f"http://{server}:{port}/v1/chat/completions",
                                 data=json.dumps(payload).encode("utf-8"),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.load(r)["choices"][0]["message"]["content"].strip()


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("wav")
    p.add_argument("--server", default="127.0.0.1")
    p.add_argument("--speech-port", type=int, default=8178)
    p.add_argument("--translation-port", type=int, default=11434)
    p.add_argument("--model", default="qwen2.5:3b", help="translation model (same as config.psd1)")
    g = p.add_mutually_exclusive_group()
    g.add_argument("--english", action="store_true")
    g.add_argument("--arabic", action="store_true")
    a = p.parse_args()

    # Arabic text must not crash on a Windows console or a redirected file with a legacy encoding.
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")

    try:
        with open(a.wav, "rb") as f:
            text = transcribe(a.server, a.speech_port, f.read(), to_english=a.english)
        print("Heard:", text)
        if a.arabic and text:
            print("Arabic:", to_arabic(a.server, a.translation_port, a.model, text))
    except OSError as e:  # a missing WAV file, or HTTPError / URLError (both are OSError)
        if isinstance(e, urllib.error.HTTPError):
            detail = e.read().decode("utf-8", "replace")[:300]
            sys.exit(f"Server answered HTTP {e.code}: {detail}")
        if isinstance(e, urllib.error.URLError):
            sys.exit(f"Could not reach the server ({e.reason}). Is it running? Start it with start.ps1")
        sys.exit(f"Error: {e}")


if __name__ == "__main__":
    main()
