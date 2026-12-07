#!/usr/bin/env python3
"""Offline focus ambient sound generator using ffmpeg + PipeWire/PulseAudio."""

import json
import os
import shutil
import signal
import subprocess
import sys

PRESETS = {
    "rain": "anoisesrc=color=pink:amplitude=0.18,highpass=f=450,lowpass=f=3200,tremolo=f=0.25:d=0.35",
    "fire": "anoisesrc=color=brown:amplitude=0.30,lowpass=f=700,tremolo=f=1.8:d=0.45",
    "waves": "anoisesrc=color=pink:amplitude=0.22,lowpass=f=900,tremolo=f=0.14:d=0.72",
    "brown": "anoisesrc=color=brown:amplitude=0.26,lowpass=f=600",
}


def player_command():
    if shutil.which("pw-play"):
        return ["pw-play", "--rate", "44100", "--channels", "2", "--format", "s16", "-"]
    if shutil.which("paplay"):
        return ["paplay", "--raw", "--rate=44100", "--channels=2", "--format=s16le", "-"]
    return None


def available():
    return bool(shutil.which("ffmpeg") and (player_command() is not None or shutil.which("ffplay")))


def play(preset):
    if preset not in PRESETS or not available():
        sys.exit(1)
    filt = PRESETS[preset]
    p_cmd = player_command()
    children = []

    def cleanup(_sig=None, _frame=None):
        for proc in children:
            if proc.poll() is None:
                proc.terminate()
        sys.exit(0)

    signal.signal(signal.SIGTERM, cleanup)
    signal.signal(signal.SIGINT, cleanup)

    if p_cmd is not None:
        ff = subprocess.Popen(
            ["ffmpeg", "-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i", filt,
             "-f", "s16le", "-acodec", "pcm_s16le", "-ar", "44100", "-ac", "2", "-"],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        )
        pl = subprocess.Popen(p_cmd, stdin=ff.stdout, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        ff.stdout.close()
        children.extend([pl, ff])
        pl.wait()
        cleanup()
    else:
        ffplay = subprocess.Popen(
            ["ffplay", "-nodisp", "-loglevel", "error", "-f", "lavfi", "-i", filt],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        children.append(ffplay)
        ffplay.wait()
        cleanup()


def main():
    action = sys.argv[1] if len(sys.argv) > 1 else "status"
    if action == "status":
        print(json.dumps({"available": available(), "presets": list(PRESETS)}))
    elif action == "play" and len(sys.argv) >= 3:
        play(sys.argv[2])
    else:
        sys.exit(1)


if __name__ == "__main__":
    main()
