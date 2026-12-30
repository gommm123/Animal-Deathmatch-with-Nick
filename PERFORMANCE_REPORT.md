# Performance: before and after

28 December 2026. Both sides are packaged Shipping builds with the graphics a player gets
(High, 87 % resolution, which is Unreal's own value for High; nothing was lowered). Old and new
game played the same scenes, with the same dice, in the same hour, one at a time with nothing else running.

**This PC has a Ryzen 7 9800X3D, 32 GB and a Radeon RX 9070 XT. There is no RTX 5070 in it,
so nothing here was measured on one.**

## In short

- **The stutter is gone.** The old game stopped for about 20 ms two or three times in the first fight, and for
  up to 62 ms on the select screen. In the new one no frame in any scene took longer than 9.4 ms.
- **The average hardly changed** in fights (-1 to +5 %). It was already far above 120, and what limits it is
  the graphics card drawing the picture. More would have cost picture quality, so it was left alone.
- **The picture is the same**: `Docs/Performance/before_after_storm.png` and `before_after_close.png`.
- The game behind it grew from eight to ten animals.

## Measured

Frames per second. "1 %" and "0.1 %" are the averages of the slowest 1 % and 0.1 % of frames.
"Over 16.7" counts frames too slow for 60 a second.

| Scene | | Average | 1 % | 0.1 % | Worst frame | Over 16.7 ms |
|---|---|---|---|---|---|---|
| Gorilla v tiger, storm, 1440p, fight | before | 156.5 | 118.2 | **61.6** | **20.8 ms** | 2 |
| | after | 154.4 | 130.7 | **123.5** | **8.3 ms** | 0 |
| The same, second run | before | 155.4 | 116.1 | 63.8 | 19.6 ms | 3 |
| | after | 154.6 | 129.9 | 122.9 | 8.5 ms | 0 |
| Bear v kangaroo, storm, 1080p, fight | before | 204.0 | 162.5 | 98.5 | 19.3 ms | 1 |
| | after | 211.5 | 179.5 | 170.0 | 6.1 ms | 0 |
| Crocodile v dire wolf, clear, 1080p, fight | before | 230.4 | 168.7 | 80.8 | 20.8 ms | 2 |
| | after | 229.1 | 192.5 | 175.5 | 6.1 ms | 0 |
| Lion v hippo, clear, 1080p, fight | before | 232.3 | 180.2 | 141.9 | 7.2 ms | 0 |
| | after | 238.5 | 198.0 | 176.1 | 6.0 ms | 0 |
| Character select, 1080p | before, 8 animals | 131.8 | 48.2 | **16.2** | **61.8 ms** | 4 |
| | after, 10 animals | 141.6 | 124.7 | **121.9** | **8.2 ms** | 0 |

Scenes that were smooth already, and stayed so:

| Scene | | Average | 1 % | 0.1 % | Worst frame |
|---|---|---|---|---|---|
| Empty arena, 1080p | before | 254.8 | 169.5 | 160.5 | 6.3 ms |
| | after | 256.5 | 168.9 | 150.6 | 7.0 ms |
| Two animals standing (lion, hippo) | before | 231.5 | 202.9 | 198.5 | 5.0 ms |
| | after | 235.0 | 204.8 | 198.0 | 5.1 ms |
| Heavy blood, lion v hippo | before | 235.2 | 201.8 | 183.2 | 6.6 ms |
| | after | 238.4 | 194.2 | 158.2 | 9.4 ms |
| Heavy blood, gorilla v tiger, storm, 1440p | before | 154.6 | 136.2 | 131.0 | 7.9 ms |
| | after | 154.3 | 129.0 | 119.0 | 8.7 ms |
| Heavy blood, bear v kangaroo, storm | before | 203.6 | 173.0 | 151.5 | 7.1 ms |
| | after | 214.0 | 181.5 | 171.2 | 6.1 ms |

Some of these lows are a little worse than before, by one or two milliseconds on a few frames. That is inside
what the same build differs by from run to run (0.1 % between 158 and 196 for the same blood scene).

### The two new animals (new game only)

| Scene | Average | 1 % | 0.1 % | Worst frame | Over 16.7 ms |
|---|---|---|---|---|---|
| Eagle v kangaroo (light), clear | 229.7 | 195.1 | 188.2 | 5.4 ms | 0 |
| the same with heavy blood | 220.2 | 184.4 | 167.7 | 6.0 ms | 0 |
| Eagle v bear (heavy), storm | 221.0 | 187.0 | 178.5 | 5.8 ms | 0 |
| the same with heavy blood | 221.0 | 188.9 | 180.4 | 5.6 ms | 0 |
| Titanis v gorilla, clear | 214.5 | 173.2 | 141.3 | 7.2 ms | 0 |
| the same with heavy blood | 215.4 | 171.1 | 143.7 | 7.0 ms | 0 |
| Titanis v bear, storm | 207.7 | 175.3 | 167.7 | 6.4 ms | 0 |
| the same with heavy blood | 211.1 | 181.2 | 174.0 | 5.8 ms | 0 |
| Titanis v eagle, storm, 1440p | 158.5 | 136.6 | 130.2 | 7.9 ms | 0 |

The eagle scenes, the storm at 1440p and the select screen were measured once more on the very last build, after small changes to
how the eagle lifts: the same results within 1 %, and nothing over 8.3 ms. The other scenes are from the build just before.

### Where the time goes, and memory

Milliseconds a frame in a fight, average.

| | Game thread | Render thread | Graphics card | One physics step | RAM | Graphics memory |
|---|---|---|---|---|---|---|
| Gorilla v tiger, 1440p storm, before | 0.82 | 1.39 | 5.65 | 0.058 | 934 MB | 2468 MB |
| after | 0.83 | 1.40 | 5.74 | 0.060 | 955 MB | 2629 MB |
| Lion v hippo, 1080p, before | 0.81 | 1.41 | 3.57 | 0.071 | 977 MB | 2214 MB |
| after | 0.74 | 1.35 | 3.43 | 0.067 | 1010 MB | 2239 MB |
| Titanis v gorilla, 1080p | 0.73 | 1.30 | 3.94 | 0.063 | 954 MB | 2340 MB |
| Eagle v bear, 1080p storm | 0.70 | 1.24 | 3.79 | 0.062 | 881 MB | 2242 MB |

A Development build, 1080p storm: gorilla v tiger 193.5 average, 136.0 at 0.1 %, worst 7.6 ms; eagle v bear
202.6, 160.4, 6.3 ms.

## What was slow, and what was done

Found with Unreal Insights traces and a frame-by-frame log, not by guessing. Guesses that turned out wrong were taken out again.

| Cause | Fix |
|---|---|
| When the camera came close, bigger textures were fetched, and room was made for them: 20 ms each time | the two fighters', the ground's and the portraits' textures stay loaded at full size |
| Bones, X-ray flesh, blood, dust and lightning were first drawn in the middle of a fight | drawn invisibly for ten frames before the fight is shown |
| Choosing the clearest side for an X-ray asked the physics with rays: 17 ms | worked out from the shapes already known |
| Blood and dust updated every drop, live or not | only the live ones |
| All animals were loaded, and all portraits set up, in one frame | loaded in the background, one portrait a frame |
| The screen opened before everything had arrived | the ink wipe stays shut until it has |
| Every hair was drawn at any distance | half the hairs, twice as wide, once a hair is thinner than a pixel; not to be told apart at that distance |
| With ten live portraits the block of memory that carries data to the graphics card ran over: 15 to 25 ms | a larger block (`d3d12.UploadHeap.BigBlock.PoolSize`, 128 MB) |

**The price:** the wipe before a fight stays shut for 0.7 to 1.1 seconds, and before the select screen for 2.5.
That time was there before too, as stutter. Graphics memory use rose by up to 160 MB.

The eagle's 406 feathers are one mesh with one material, folded on the graphics card. Titanis' plumage uses the same
two levels of hair as the others.

## Not changed

Render resolution, texture size, models, lights, shadows, reflections, ambient occlusion, fog, plants, effects,
the 120 Hz physics, and the frame rate, which has no cap. No upscaler or frame generation was added.

## Not measured

- **An RTX 5070**, or any other computer than this one.
- Delay between key and movement. Nothing that touches it was changed.
- Each move by itself: a grapple, a knockdown or a carry was measured only as part of whole fights.
- The change between two rounds of a match.
- No film of the old game was made next to one of the new; the comparison is pictures and frame times.

## Measuring again

`bash Tools/bench.sh name bench_fight -Left=eagle -Right=bear -Weather=4`, with `EXE=` for a packaged game and `W= H=` for
another size. Every frame is in a CSV beside the summary. `Tools/slow_frames.py` and `Tools/trace_events.py` find what was slow.
