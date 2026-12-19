# Rider and Lightkeeper recovery proof (#369)

These three refreshed clips use Wesnoth 1.18.8 and gameplay commit `035698c00faf6bb3359c48f9a09b6d7ce5c02fb0`. They contain native game audio. No sound was added in post. The scripts use an isolated PulseAudio server and null sink. FFmpeg records its monitor and a private Xvfb display on the same clock, with lossless ALAC in the raw MP4. Music is off. The MP4 uses H.264 and AAC; the WebM uses VP9 and Opus. Both use the same take and trim.

## Record

Run in Fish from the repository root. See the [Rider](rider-proof.md) and [Lightkeeper](lightkeeper.md) guides for the fixture setup. For `--audio`, also put `pulseaudio` and `pactl` on `PATH`. Use an FFmpeg build with the `pulse` and `x11grab` inputs and the encoders below. Omitting `--rev` preserves each driver's original pin. Omitting `--audio` records silently.

```fish
set rev 035698c00faf6bb3359c48f9a09b6d7ce5c02fb0
set ff /nix/store/dk9609vd2g1nxq1sbyyc85723zvgbslk-ffmpeg-full-9.0.2-bin/bin/ffmpeg
set run (mktemp -d /tmp/cp369-capture.XXXXXX)
python3 -B clanker/capture/rider-proof.py second_wind $run/rider --rank 4 --rev $rev --audio --ffmpeg $ff
python3 -B clanker/capture/record.py $run/mend --demo lightkeeper --rev $rev --audio --ffmpeg $ff
for case in rescue0 rescue4
    python3 -B clanker/capture/lightkeeper.py $run/$case --case $case --rev $rev --audio --ffmpeg $ff; or exit 1
end
```

## Encode

Use Rider take 1 and keep the full width so the first Momentum and gold labels stay in frame. Rescue Beacon cuts from the control to rank 4; the cut joins the original audio as well as the pictures. No overlay or scale change is applied.

```fish
mkdir $run/media
function encode_pair -a ff stem poster
    set -e argv[1..3]
    $ff -v error -nostdin $argv -c:v libx264 -threads 3 -crf 22 -pix_fmt yuv420p \
        -movflags +faststart -c:a aac -b:a 128k $stem.mp4; or return 1
    $ff -v error -nostdin $argv -c:v libvpx-vp9 -threads 3 -b:v 0 -crf 28 \
        -row-mt 1 -deadline good -cpu-used 5 -c:a libopus -b:a 96k $stem.webm; or return 1
    $ff -v error -ss $poster -i $stem.mp4 -frames:v 1 -c:v libwebp -quality 85 $stem.webp
end
encode_pair $ff $run/media/rider-second-wind-rank-4 4.30 \
    -ss 0.4 -i $run/rider/r4-take1/capture.mp4 -vf crop=1024:500:0:130
encode_pair $ff $run/media/radiant-mend 1.90 \
    -ss 0.3 -i $run/mend/capture.mp4 -vf crop=420:474:335:28
encode_pair $ff $run/media/rescue-beacon-rank-4 15.0 \
    -ss 0.85 -i $run/rescue0/capture.mp4 -ss 0.85 -i $run/rescue4/capture.mp4 \
    -filter_complex '[0:v]crop=964:698:60:70,setpts=PTS-STARTPTS[v0];[1:v]crop=964:698:60:70,setpts=PTS-STARTPTS[v1];[0:a]asetpts=PTS-STARTPTS[a0];[1:a]asetpts=PTS-STARTPTS[a1];[v0][a0][v1][a1]concat=n=2:v=1:a=1[v][a]' \
    -map '[v]' -map '[a]'
```

## Verify

Use NumPy and set `heal` to the Wesnoth installation's `data/core/sounds/heal.wav`. Run the waveform check against both final formats. It measures the cue in the recording; it does not add the reference sound to the recording.

```fish
for file in $run/media/*
    $ff -v error -xerror -i $file -f null -; or exit 1
end
for ext in mp4 webm
    python3 -B clanker/capture/count-heal-cues.py --ffmpeg $ff --expect 1 $heal \
        $run/media/rider-second-wind-rank-4.$ext $run/media/radiant-mend.$ext; or exit 1
    python3 -B clanker/capture/count-heal-cues.py --ffmpeg $ff --expect 2 $heal \
        $run/media/rescue-beacon-rank-4.$ext; or exit 1
end
```

| Clip | Visible in both formats | Stock heal cues in each format |
| --- | --- | --- |
| Second Wind R4 | At 4.30 s: `+8`, `28/39 HP`, `Momentum: 4 MP, 1 attack` and `+5 gold`. The second kill leaves 28 HP and no movement or attack. Both fresh takes match. | One at 3.734 s, none on the second kill. The two baseline raw takes at `82ba7e3` also each recorded one cue. |
| Radiant Mend R4 | At 1.90 s: two `+8` labels and `Cleansed`. The distant creep stays at 9 HP. | One at 1.219 s for the two-target heal. |
| Rescue Beacon R4 | At 15.0 s: `Rescue Beacon: +4 MP` and `9/5 MP`. The control shows `5/5 MP`. The routes reach `(17,24)` and `(21,26)`, respectively, and both leave one attack in the log. | One at 2.115 s in the control and one at 12.425 s in the rank-4 run. |

FFmpeg decoded all six videos and three posters without errors. Offline Chromium played each video through the end from `file://`, with nonzero decoded audio measured through Web Audio. It decoded all three local posters. No shared HTML was edited for these captures.

This capture set does not reverify other ranks or branches. The Rescue Beacon fixture does not test item heals, lowest-HP selection among multiple eligible heroes, or a network turn handoff.
