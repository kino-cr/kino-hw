# kino-hw

Shared raw video frame interchange (`Kino::Video::Frame`: planar `NV12`, `I420`, and `RGBA8`) and direct pure-Crystal FFI hardware video acceleration (`Kino::HW`) for `kino`, `kino-mp4`, and future Kino video shards.

## Features

- **Universal Raw Video Interchange (`Kino::Video::Frame`)**: Planar `NV12` (hardware native), `I420`/`YUV420P` (software native), and `RGBA8` with per-plane strides, `BT.709`/`BT.601`/`BT.2020` limited/full-range metadata, and fast integer conversions (`#to_rgba`, `#to_nv12`, `#to_i420`).
- **Direct Crystal FFI Hardware Acceleration (`Kino::HW`)**:
  - **macOS / iOS**: Apple `VideoToolbox` + `CoreMedia` + `CoreVideo` (`VTDecompressionSession` for decode to `NV12`; `VTCompressionSession` for encode from `NV12`/`I420`/`RGBA8`, verified).
  - **Linux**: Runtime-loaded VA-API (`dlopen("libva.so.2")` + `dlopen("libva-drm.so.2")`, no `libva-dev` required at compile time) via `/dev/dri/renderD*` with `vaDeriveImage` / cached `vaGetImage` NV12 readback; all four hardware decode codecs live-verified bit-exact (`0` byte error) against `ffmpeg` on Intel Arc A310 (`iHD 26.1.5`):
    - **H.264 (`avc1` / `avc3`, Baseline / Main / High)**: SPS/PPS/slice header parser, CABAC, 8x8 transform, raster scaling matrices, weighted prediction, DPB + POC (types 0/1/2) + `RefPicList0`/`RefPicList1` + MMCO, multi-slice pictures (`VAPictureParameterBufferH264` + `VAIQMatrixBufferH264` + `VASliceParameterBufferH264`).
    - **HEVC (`hvc1` / `hev1`, 8-bit Main)**: SPS/PPS/slice segment parser, B-frames, SAO, WPP, tiles, weighted prediction, scaling lists, RPS/DPB (`VAPictureParameterBufferHEVC` + `VAIQMatrixBufferHEVC` + `VASliceParameterBufferHEVC`).
    - **VP9 (`vp09` / `vp9`, 8-bit Profile 0)**: Superframe splitting, uncompressed header parser, persistent loop-filter & segmentation state, lossless & tiled streams, 8-slot reference pool (`VADecPictureParameterBufferVP9` + `VASliceParameterBufferVP9`).
    - **AV1 (`av01` / `av1`, 8-bit Profile 0)**: OBU & tile-group parser, sequence/frame header, CDEF, loop restoration, segmentation, global motion, film grain, 8-slot reference pool (`VADecPictureParameterBufferAV1` + `VASliceParameterBufferAV1`).
    - **VA-API encoding**: Honestly reports `false` from `encode_supported?` so higher-level shards fall back cleanly to software encoders.
  - **Windows**: Media Foundation MFT decode & encode via dynamic `MFTEnumEx` probing (unverified at runtime on Linux/macOS).
- **Direct `IO` Streaming**: Supports both packetized container samples (AVCC/HVCC for `kino-mp4`, MKV, etc.) and Annex-B elementary streams directly over Crystal `IO`.
