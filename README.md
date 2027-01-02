# kino-hw

Shared raw video frame interchange (`Kino::Video::Frame`: planar `NV12`, `I420`, and `RGBA8`) and direct pure-Crystal FFI hardware video acceleration (`Kino::HW`) for `kino`, `kino-mp4`, and future Kino video shards.

## Features

- **Universal Raw Video Interchange (`Kino::Video::Frame`)**: Planar `NV12` (hardware native), `I420`/`YUV420P` (software native), and `RGBA8` with per-plane strides, `BT.709`/`BT.601`/`BT.2020` limited/full-range metadata, and fast integer conversions (`#to_rgba`, `#to_nv12`, `#to_i420`).
- **Direct Crystal FFI Hardware Acceleration (`Kino::HW`)**:
  - **macOS / iOS**: Apple `VideoToolbox` + `CoreMedia` + `CoreVideo` (`VTDecompressionSession` for decode to `NV12`; `VTCompressionSession` for encode from `NV12`/`I420`/`RGBA8`, verified).
  - **Linux**: Runtime-loaded VA-API (`dlopen("libva.so.2")` + `dlopen("libva-drm.so.2")`, no `libva-dev` required at compile time) via `/dev/dri/renderD*` with `vaDeriveImage` / cached `vaGetImage` NV12 readback:
    - **VP9 (`vp09` / `vp9`, 8-bit Profile 0)**: Full superframe splitting, uncompressed header parsing, persistent loop-filter & segmentation state, and 8-slot reference pool (`VADecPictureParameterBufferVP9` + `VASliceParameterBufferVP9`); live-verified bit-exact against `ffmpeg` on Intel Arc A310 (`iHD`).
    - **H.264 (`avc1` / `avc3`, Baseline / Main / High)**: SPS/PPS/slice header parser, raster scaling lists, DPB + POC (types 0/1/2) + `RefPicList0`/`RefPicList1` + MMCO (`VAPictureParameterBufferH264` + `VAIQMatrixBufferH264` + `VASliceParameterBufferH264`); ABI and parser unit-tested (enabled automatically when the VA-API driver exposes H.264 VLD profiles; Fedora's `intel-media-driver-free` omits H.264/HEVC/AV1 VLD).
    - **HEVC (`hvc1`), AV1 (`av01`), and VA-API encoding**: Honestly report `false` from `decode_supported?` / `encode_supported?` so higher-level shards (`kino`, `kino-hevc`, `kino-av1`, etc.) fall back cleanly to pure-Crystal software codecs.
  - **Windows**: Media Foundation MFT decode & encode via dynamic `MFTEnumEx` probing (unverified at runtime on Linux/macOS).
- **Direct `IO` Streaming**: Supports both packetized container samples (AVCC/HVCC for `kino-mp4`, MKV, etc.) and Annex-B elementary streams directly over Crystal `IO`.
