# Russian Nesting Dolls

## Overview

A 20-second short rendered with Metal on Apple silicon. Two wooden shells lift to reveal a third doll, then settle back together on a dining table. The camera and five moving parts follow a fixed 240-frame animation. A single pass through the renderer supplies both halves of the film.

The target is **3840 × 2160 at 24 fps**, with four samples per pixel and lossless 48 kHz stereo sound.

[Watch the finished film](https://kurtmeehanpro.github.io/projects.html).

## Requirements

- Apple silicon Mac with unified memory, Metal, a macOS SDK and hardware H.264 encoding through VideoToolbox.
- Upstream LLVM **23.1.4** with its matching `clang++` and `ld64.lld`. The build uses C++17, Objective-C++ ARC and `-fno-lto`.
- FFmpeg with the PNG, PAM, FLAC, ALAC and H.264 codecs, `h264_videotoolbox`, SSIM and PSNR filters. Use the macOS versions of Bash, Perl with Digest::SHA, awk, shasum and stat.
- Allow at least **11 GB free** per run for the forward frames, the complete raw sequence, checks and MP4.

The scene and raw frame checks require exact hashes. Different drivers, math libraries or devices can yield different bytes. A mismatch stops the run before release. The encoded MP4 can vary between hardware encoders. The checks measure fidelity and timing after decoding.

## Build and test on the host

If you have earlier runs, [verify the migration](#moving-earlier-runs) before rebuilding. To skip soundtrack creation during host tests, use `/bin/bash tests/host.sh --no-media`.

From the repository root, set `LLVM_BIN` to the existing LLVM bundle's `bin` directory. Replace the example path with its location. Set `SDKROOT` if the Command Line Tools SDK is elsewhere. The host tests validate the scene, animation, audio and verification logic. Preflight checks the required tools, input files and available disk space.

```sh
export LLVM_BIN="$HOME/opt/LLVM-23.1.4-macOS-ARM64/bin"
/bin/bash scripts/build.sh
/bin/bash tests/host.sh
/bin/bash scripts/film.sh preflight 01
```

## Render and export

Use an unused two-digit run ID from `01` to `99`. All generated run files go under `data/out/NN/`. Git ignores `data/`. Build products remain in `build/` and scene inputs remain in `assets/`.

```sh
/bin/bash scripts/film.sh render 01
/bin/bash scripts/film.sh export 01
```

1. Metal validates three stills and renders 240 frames to `data/out/01/film.nv12`. The same directory holds the soundtrack and `render.sha256`.
2. Export verifies the render receipt, assembles a 480-frame forward and reverse sequence and encodes it with VideoToolbox (H.264, quality 90) and lossless ALAC audio.

The finished film is **`data/out/01/nesting-dolls.mp4`**. A passing run creates `data/out/01/checks/accepted.sha256`. Diagnostics stay in the run directory. Recheck a current run from the repository root with these commands.

```sh
/usr/bin/perl scripts/receipt.pl render 01
/usr/bin/perl scripts/receipt.pl accepted 01
```

Verification checks frame timing, full decoding, audio length and image fidelity. The mean and minimum SSIM thresholds are 0.995 and 0.985. Aggregate and minimum PSNR must reach 40 and 37 dB. Turnaround SSIM must reach 0.990.

## Moving earlier runs

Stop all writers first. **Before rebuilding**, check the selected IDs from the repository root. The example moves one run. To check a batch for collisions before moving any run, list all selected IDs on each command. Run `move` only after `check` succeeds.

```sh
/bin/bash scripts/migrate.sh check 01
/bin/bash scripts/migrate.sh move 01
```

This is the only operation that moves an old `out/NN/` directory to `data/out/NN/`. The original root remains ignored as a safeguard. The helper refuses links, occupied destinations and cross-volume moves. It verifies the directory identity after each rename and leaves unrelated files alone. Each rename is separate. If interrupted, check both locations and continue with only the remaining IDs.

Verify each moved run without changing its original receipts. Run the two checks independently.

```sh
/usr/bin/perl scripts/receipt.pl legacy-render 01
/usr/bin/perl scripts/receipt.pl accepted 01
```

- `legacy-render` maps only the seven recorded `out/01/` file paths for that ID to `data/out/01/` in memory. The repository-relative `inputs.sha256` and `build/products.sha256` entries keep their original meanings. A rebuild can change the latter. Older receipts cannot authorize a new export.
- `accepted` checks the final deliverable and evidence relative to the run. The original command `(cd data/out/01 && shasum -a 256 -c checks/accepted.sha256)` still works for a trusted receipt.
- Deleted raw files produce `MISSING` and a nonzero render check. Changed bytes produce `MISMATCH`. Report those results separately from the final deliverable check. Keep the original receipts and leave deleted intermediates absent.

## Performance Timings

The project began with a CPU renderer, then moved to Metal for frame rendering and VideoToolbox for hardware video encoding. Each stage was timed independently on the same 10-second scene (240 frames at 3840 × 2160). Metal delivered the substantial performance gain. VideoToolbox was 0.4 seconds slower than CPU encoding for this short clip, so the individual timings matter as much as the overall result. The hardware pipeline passed image-quality and audio verification.

| Stage | CPU | GPU (HW) | Speedup\* |
| --- | ---: | ---: | ---: |
| Frame rendering | 116.0 s | 4.3 s | 26.8× |
| H.264 encoding | 4.5 s | 4.9 s | 0.9× |
| Combined stage times | 120.5 s | 9.2 s | 13.1× |

\* Speedup = CPU time ÷ hardware time.

## Source and assets

| Location | Contents |
| --- | --- |
| `assets/models/` | Five triangulated OBJ meshes with normals, UVs and material labels. The Metal shaders define the finish. |
| `assets/frames.csv` | Camera eye, target, vertical field of view and five world-space translations. X points right, Y up and Z toward the front camera. The tabletop is at Y = 0. |
| `assets/portrait.png` | The 4096 × 2048 straight-alpha portrait texture. Clear areas expose the wood. |
| `assets/taps.flac` | The generated ten-second tap track stored losslessly. |
| `src/` | Scene assembly, procedural chairs, cherry texture and fictional newspaper, Metal host, frame assembly and video checks. |
| `shaders/` | Projection, visibility, wood, portrait, room, reflections, lighting, depth of field and NV12 conversion. |
| `scripts/` and `tests/` | Build, orchestration, audio placement, export, evidence checks and host tests. |
| `inputs.sha256` | Checksums of the nine supplied assets and six shader sources. |

The return motion reuses the wooden tap sounds, timed to contact with the table.
