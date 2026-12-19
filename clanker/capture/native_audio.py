"""Isolate Wesnoth sound and record the private sink with the X11 frames."""

import os
import shutil
import subprocess
import tempfile
import time
from pathlib import Path


SOUND_PREFS = "sound=yes\nsound_volume=100\nmusic=no\nturn_bell=no\nUI_sound=no\n"


def add_options(parser):
    parser.add_argument("--rev", help="archive gameplay from this commit instead of the default pin")
    parser.add_argument("--audio", action="store_true", help="record game audio using a private PulseAudio daemon")


def resolve_revision(root, revision):
    return subprocess.check_output(
        ["git", "rev-parse", "--verify", "--end-of-options", revision + "^{commit}"], cwd=root, text=True,
    ).strip()


def game_audio(stack, process, out, env, enabled):
    if not enabled:
        return ["--nosound"], env
    if not all(shutil.which(exe) for exe in ("pulseaudio", "pactl")):
        raise SystemExit("Native audio needs pulseaudio and pactl on PATH.")
    with (out / "config/preferences").open("a") as prefs:
        prefs.write(SOUND_PREFS)
    runtime = stack.enter_context(tempfile.TemporaryDirectory(prefix="cp-audio-", dir="/tmp"))
    server = f"unix:{runtime}/native"
    env = {**env, "PULSE_SERVER": server, "PULSE_RUNTIME_PATH": runtime, "PULSE_STATE_PATH": runtime,
           "PULSE_SINK": "wesnoth_capture", "SDL_AUDIODRIVER": "pulseaudio"}
    log = stack.enter_context((out / "pulseaudio.log").open("w"))
    # Do not advertise this daemon on the desktop D-Bus or contend with another capture.
    daemon = stack.enter_context(process([
        "pulseaudio", "-n", "--daemonize=no", "--use-pid-file=no", "--exit-idle-time=-1",
        "-L", "module-native-protocol-unix", "-L", "module-null-sink sink_name=wesnoth_capture rate=48000",
    ], env={**env, "DBUS_SESSION_BUS_ADDRESS": f"unix:path={runtime}/no-dbus"},
        stdout=log, stderr=subprocess.STDOUT))
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline and daemon.poll() is None:
        if Path(runtime, "native").exists():
            monitors = subprocess.run(["pactl", "list", "short", "sources"], env=env, capture_output=True, text=True)
            if "wesnoth_capture.monitor" in monitors.stdout:
                return [], env
        time.sleep(0.05)
    raise SystemExit(f"Private PulseAudio did not start. See {out / 'pulseaudio.log'}")


def start_recorder(stack, process, out, ffmpeg, display, size, env, audio):
    progress = out / "ffmpeg-progress.txt"
    args = [ffmpeg, "-v", "error", "-progress", str(progress), "-stats_period", "0.1",
            "-thread_queue_size", "128", "-f", "x11grab", "-draw_mouse", "0", "-framerate", "30",
            "-video_size", size, "-i", display]
    if audio:
        # Align the input starts against their shared system clock. Do not mix in other audio.
        args += ["-thread_queue_size", "256", "-isync", "0", "-f", "pulse", "-sample_rate", "48000",
                 "-channels", "2", "-fragment_size", "3840", "-i", "wesnoth_capture.monitor",
                 "-map", "0:v", "-map", "1:a", "-c:a", "alac"]
    else:
        args += ["-an"]
    args += ["-c:v", "libx264", "-preset", "ultrafast", "-threads", "2", "-crf", "12",
             "-pix_fmt", "yuv420p", str(out / "capture.mp4")]
    recorder = stack.enter_context(process(args, env=env, stdin=subprocess.PIPE, text=True))
    deadline = time.monotonic() + 8
    while not progress.exists() or "progress=continue" not in progress.read_text():
        if recorder.poll() is not None or time.monotonic() > deadline:
            raise RuntimeError("FFmpeg did not start capturing the board")
        time.sleep(0.05)
    return recorder
