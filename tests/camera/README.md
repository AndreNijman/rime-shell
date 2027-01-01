# The camera's tests, and measuring a camera

| What | Needs |
|---|---|
| `tests/camera-app-logic-test.js` | node |
| `tests/run-camera-test.sh` | a C++ compiler, Qt6Core, ffmpeg |
| `tests/run-camera-app-test.sh` | the app in a headless labwc; PipeWire for the part about microphones |

None of them needs a camera. `RIME_CAMERA_FAKE=scene` draws one in raw, with
noise, a focus that has to be found and settings that hold two frames late. A
folder there instead, with bursts in `main/`, `wide/` and `front/`, plays those.
`RIME_CAMERA_FAKE_DARK=60` makes the drawn scene that many times darker, and
`RIME_CAMERA_FAKE_MOVING=1` has something cross it: with both, a film shows how
much noise is left and whether anything leaves a trail.
`RIME_CAMERA_FAKE_SHARP=1` keeps it in focus, to compare two films.

## Colours

`source-v4l2.cpp` has a table for each camera of a phone: its black level, its
gains, and the matrix from its colours to sRGB's. A matrix that was not measured
on that sensor is marked as a placeholder, and skies and skin will be a little
off. To measure one:

1. Photograph a colour chart with 24 fields in daylight, in shade and under a
   warm lamp, filling a third of the picture, with *Keep the raw photo too* on.
2. Read the mean of each field from the DNG, after black (1023 is white).
3. Divide by the grey fields' red and blue against green: those are the white
   gains for that light, which go in `whites`.
4. Solve for the 3 by 3 matrix, its rows adding up to 1, that takes the 24
   fields nearest to the chart's published linear sRGB values.

The gain curve and the delays are measured the same way: a grey card, one
setting changed at a time, and the frame in which its mean changes.
