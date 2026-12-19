"""Count stock Wesnoth heal.wav cues in a capture by waveform correlation."""

import argparse
import subprocess

import numpy as np

RATE = 8000


def decode(ffmpeg, path, video_timeline=False):
    align = ["-af", "aresample=8000:async=1:first_pts=0"] if video_timeline else []
    data = subprocess.check_output([
        ffmpeg, "-v", "error", "-xerror", "-i", path, "-map", "0:a:0", *align,
        "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-",
    ])
    return np.frombuffer(data, dtype="<f4").astype(np.float64)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stock_heal", help="path to the engine data/core/sounds/heal.wav")
    parser.add_argument("clips", nargs="+")
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--expect", type=int, help="fail unless each clip has this many matches")
    args = parser.parse_args()
    cue = decode(args.ffmpeg, args.stock_heal)
    size = len(cue)
    failed = False
    for path in args.clips:
        samples = decode(args.ffmpeg, path, video_timeline=True)
        n = len(samples)
        fft_size = 1 << (n + size - 1).bit_length()
        dot = np.fft.irfft(np.fft.rfft(samples, fft_size) * np.fft.rfft(cue[::-1], fft_size))
        energy = np.concatenate(([0.0], np.cumsum(samples ** 2)))
        norm = np.sqrt(np.maximum(energy[size:] - energy[:-size], 1e-10)) * np.linalg.norm(cue)
        scores = dot[size - 1:n] / norm
        matches = []
        while scores.size:
            index = int(np.argmax(scores))
            if scores[index] < 0.60:
                break
            matches.append((index / RATE, scores[index]))
            # Suppress neighboring offsets of the same cue, not another heal.
            scores[max(0, index - RATE // 5):index + RATE // 5] = 0
        times = ", ".join(f"{time:.3f}s (r={score:.3f})" for time, score in sorted(matches))
        print(f"{path}: {len(matches)} heal cue(s)" + (f" at {times}" if times else ""))
        failed |= args.expect is not None and len(matches) != args.expect
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
