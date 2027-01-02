require "spec"
require "../src/kino-hw"

private def make_gradient_rgba(width : Int32, height : Int32, shift : Int32) : Bytes
  rgba = Bytes.new(width * height * 4)
  height.times do |row|
    width.times do |col|
      off = (row * width + col) * 4
      rgba[off] = ((col * 255 // Math.max(1, width - 1) + shift) & 0xFF).to_u8
      rgba[off + 1] = ((row * 255 // Math.max(1, height - 1)) & 0xFF).to_u8
      rgba[off + 2] = (((col + row) * 128 // Math.max(1, width + height) + shift) & 0xFF).to_u8
      rgba[off + 3] = 255_u8
    end
  end
  rgba
end

private def rgb_psnr(a : Bytes, b : Bytes, width : Int32, height : Int32) : Float64
  mse = 0.0
  pixels = width * height
  pixels.times do |idx|
    base = idx * 4
    3.times do |channel|
      diff = a[base + channel].to_f64 - b[base + channel].to_f64
      mse += diff * diff
    end
  end
  mse /= (pixels * 3).to_f64
  return 99.0 if mse < 1e-6
  10.0 * Math.log10((255.0 * 255.0) / mse)
end

describe Kino::HW do
  it "converts Frame cleanly between RGBA8, NV12, and I420" do
    width = 32
    height = 24
    rgba = make_gradient_rgba(width, height, 0)
    frame = Kino::Video::Frame.from_rgba(rgba, width, height)

    y_nv12 = Bytes.new(width * height)
    uv_nv12 = Bytes.new(width * (height // 2))
    frame.to_nv12(y_nv12, uv_nv12)

    nv12_frame = Kino::Video::Frame.new(
      width, height, Kino::Video::PixelFormat::NV12,
      [y_nv12, uv_nv12], [width, width],
      color_space: Kino::Video::ColorSpace::BT601,
      color_range: Kino::Video::ColorRange::Limited,
    )

    y_i420 = Bytes.new(width * height)
    u_i420 = Bytes.new((width // 2) * (height // 2))
    v_i420 = Bytes.new((width // 2) * (height // 2))
    nv12_frame.to_i420(y_i420, u_i420, v_i420)

    i420_frame = Kino::Video::Frame.new(
      width, height, Kino::Video::PixelFormat::I420,
      [y_i420, u_i420, v_i420], [width, width // 2, width // 2],
      color_space: Kino::Video::ColorSpace::BT601,
      color_range: Kino::Video::ColorRange::Limited,
    )

    nv12_rgba = nv12_frame.to_rgba
    i420_rgba = i420_frame.to_rgba
    nv12_rgba.should eq(i420_rgba)
    rgb_psnr(rgba, nv12_rgba, width, height).should be > 35.0
  end

  it "round-trips hardware H.264 encode and decode over IO streams when hardware acceleration is available" do
    next unless Kino::HW.available? && Kino::HW.encode_supported?("avc1") && Kino::HW.decode_supported?("avc1")

    width = 128
    height = 96
    src_frames = Array(Bytes).new(6) { |idx| make_gradient_rgba(width, height, idx * 12) }

    annex_b_io = IO::Memory.new
    enc = Kino::HW::AnnexBStreamEncoder.new(annex_b_io, width, height, fps: 30, bitrate: 1_500_000)
    begin
      src_frames.each_with_index do |rgba, idx|
        enc.write_frame(Kino::Video::Frame.from_rgba(rgba, width, height, index: idx))
      end
    ensure
      enc.close
    end

    annex_b_io.size.should be > 64
    annex_b_io.rewind

    decoded = [] of Kino::Video::Frame
    dec = Kino::HW::AnnexBStreamDecoder.new(annex_b_io, fps: 30.0)
    begin
      while frame = dec.read_frame
        decoded << frame
      end
    ensure
      dec.close
    end

    decoded.size.should eq(src_frames.size)
    decoded.each_with_index do |dec_frame, idx|
      dec_frame.width.should eq(width)
      dec_frame.height.should eq(height)
      dec_frame.pixel_format.should eq(Kino::Video::PixelFormat::NV12)
      psnr = rgb_psnr(src_frames[idx], dec_frame.to_rgba, width, height)
      psnr.should be > 28.0
    end
  end

  it "hardware-decodes real ffmpeg H.264 Annex-B streams when hardware acceleration is available" do
    next unless Kino::HW.available? && Kino::HW.decode_supported?("avc1")
    ffmpeg = Process.find_executable("ffmpeg")
    next unless ffmpeg

    h264_tmp = File.tempfile("kino-hw-src", ".h264")
    begin
      status = Process.run(
        ffmpeg,
        [
          "-y", "-v", "error",
          "-f", "lavfi", "-i", "testsrc2=size=160x120:rate=30:duration=0.3",
          "-c:v", "libx264", "-profile:v", "baseline", "-pix_fmt", "yuv420p",
          "-f", "h264", h264_tmp.path,
        ],
        output: Process::Redirect::Close,
        error: Process::Redirect::Close,
      )
      next unless status.success?

      frames = [] of Kino::Video::Frame
      File.open(h264_tmp.path, "rb") do |io|
        dec = Kino::HW::AnnexBStreamDecoder.new(io, fps: 30.0)
        begin
          while frame = dec.read_frame
            frames << frame
          end
        ensure
          dec.close
        end
      end

      frames.size.should be >= 8
      frames.first.width.should eq(160)
      frames.first.height.should eq(120)
      frames.first.pixel_format.should eq(Kino::Video::PixelFormat::NV12)
      rgba = frames.first.to_rgba
      rgba.size.should eq(160 * 120 * 4)
      rgba.any? { |byte| byte != 0_u8 && byte != 255_u8 }.should be_true
    ensure
      h264_tmp.delete
    end
  end

  it "honestly reports decode_supported? and encode_supported? per platform backend" do
    Kino::HW.decode_supported?("vp09").should eq(Kino::HW.decode_supported?("vp9"))
    Kino::HW.decode_supported?("av01").should eq(Kino::HW.decode_supported?("av1"))
    Kino::HW.decode_supported?("unknown_codec").should be_false
    Kino::HW.encode_supported?("unknown_codec").should be_false

    {% if flag?(:darwin) %}
      Kino::HW.available?.should be_true
      Kino::HW.backend_name.should eq("VideoToolbox")
      Kino::HW.decode_supported?("avc1").should be_true
      Kino::HW.decode_supported?("avc3").should be_true
      Kino::HW.decode_supported?("hvc1").should be_true
      Kino::HW.decode_supported?("hev1").should be_true
      %w[apch apcn apcs apco ap4h ap4x].each do |fourcc|
        Kino::HW.decode_supported?(fourcc).should be_true
      end
      Kino::HW.encode_supported?("avc1").should be_true
      Kino::HW.encode_supported?("hvc1").should be_true
      Kino::HW.encode_supported?("vp09").should be_false
    {% elsif flag?(:win32) %}
      # Media Foundation dynamically probes installed MFTs via MFTEnumEx;
      # ProRes is never supported and codec aliases must agree.
      Kino::HW.decode_supported?("apch").should be_false
      Kino::HW.decode_supported?("avc1").should eq(Kino::HW.decode_supported?("avc3"))
      Kino::HW.decode_supported?("hvc1").should eq(Kino::HW.decode_supported?("hev1"))
      Kino::HW.encode_supported?("vp09").should be_false
    {% else %}
      # Linux VA-API (requires per-codec slice parameter builders) and fallback
      # backends do not implement decode/encode submission yet, so they must
      # honestly report false.
      %w[avc1 avc3 hvc1 hev1 vp09 vp9 av01 av1 apch].each do |codec|
        Kino::HW.decode_supported?(codec).should be_false
        Kino::HW.encode_supported?(codec).should be_false
      end
    {% end %}
  end

  it "alpha-blends RGBA overlays onto frames with clipping via Frame#composite_rgba" do
    width = 8
    height = 6
    base_rgba = Bytes.new(width * height * 4)
    (width * height).times do |i|
      base_rgba[i * 4] = 20_u8
      base_rgba[i * 4 + 1] = 40_u8
      base_rgba[i * 4 + 2] = 60_u8
      base_rgba[i * 4 + 3] = 255_u8
    end
    base = Kino::Video::Frame.from_rgba(base_rgba, width, height, pts: 1.25, duration: 0.04, index: 7, keyframe: true)

    # 4x4 overlay: top-left opaque red, top-right 50% green, bottom-left transparent, bottom-right opaque blue
    ov_w = 4
    ov_h = 4
    overlay = Bytes.new(ov_w * ov_h * 4, 0_u8)
    # (0,0) opaque red
    overlay[0] = 200_u8; overlay[1] = 0_u8; overlay[2] = 0_u8; overlay[3] = 255_u8
    # (1,0) ~50% green (alpha=128)
    overlay[4] = 0_u8; overlay[5] = 200_u8; overlay[6] = 0_u8; overlay[7] = 128_u8
    # (2,0) fully transparent (alpha=0)
    overlay[8] = 255_u8; overlay[9] = 255_u8; overlay[10] = 255_u8; overlay[11] = 0_u8

    comp = base.composite_rgba(overlay, 2, 1, ov_w, ov_h)
    comp.pixel_format.should eq(Kino::Video::PixelFormat::RGBA8)
    comp.width.should eq(width)
    comp.height.should eq(height)
    comp.pts.should eq(1.25)
    comp.duration.should eq(0.04)
    comp.index.should eq(7)
    comp.keyframe?.should be_true

    out = comp.to_rgba
    # Unchanged background pixel at (0,0)
    out[0].should eq(20_u8)
    out[1].should eq(40_u8)
    out[2].should eq(60_u8)
    out[3].should eq(255_u8)

    # Opaque red at (2,1)
    p_red = (1 * width + 2) * 4
    out[p_red].should eq(200_u8)
    out[p_red + 1].should eq(0_u8)
    out[p_red + 2].should eq(0_u8)
    out[p_red + 3].should eq(255_u8)

    # ~50% green at (3,1)
    p_half = (1 * width + 3) * 4
    out[p_half].should eq(((0 * 128 + 20 * 127 + 127) // 255).to_u8)
    out[p_half + 1].should eq(((200 * 128 + 40 * 127 + 127) // 255).to_u8)
    out[p_half + 2].should eq(((0 * 128 + 60 * 127 + 127) // 255).to_u8)
    out[p_half + 3].should eq(255_u8)

    # Transparent pixel at (4,1) remains untouched background
    p_trans = (1 * width + 4) * 4
    out[p_trans].should eq(20_u8)
    out[p_trans + 1].should eq(40_u8)
    out[p_trans + 2].should eq(60_u8)

    # Original frame buffer was not mutated
    base.planes[0][p_red].should eq(20_u8)

    # Clipping at negative and overflowing coordinates does not raise
    clipped = base.composite_rgba(overlay, -1, -1, ov_w, ov_h)
    clipped_out = clipped.to_rgba
    # Overlay pixel (1,1) is transparent, (1,0) was clipped by y=-1, so (0,0) stays background
    clipped_out[0].should eq(20_u8)

    offscreen = base.composite_rgba(overlay, 100, 100, ov_w, ov_h)
    offscreen.to_rgba.should eq(base_rgba)
  end

  it "hardware-decodes ffmpeg VP9 samples via VideoToolbox when supported" do
    next unless Kino::HW.available? && Kino::HW.decode_supported?("vp09")
    ffmpeg = Process.find_executable("ffmpeg")
    next unless ffmpeg

    mp4_tmp = File.tempfile("kino-hw-vp9", ".mp4")
    begin
      status = Process.run(
        ffmpeg,
        [
          "-y", "-v", "error",
          "-f", "lavfi", "-i", "testsrc2=size=160x120:rate=30:duration=0.2",
          "-c:v", "libvpx-vp9", "-pix_fmt", "yuv420p",
          mp4_tmp.path,
        ],
        output: Process::Redirect::Close,
        error: Process::Redirect::Close,
      )
      next unless status.success?

      mp4_bytes = File.read(mp4_tmp.path).to_slice
      vpcc = extract_mp4_box(mp4_bytes, "vpcC") || raise "missing vpcC box"
      samples = extract_mp4_samples(mp4_bytes)
      samples.size.should be >= 4

      frames = [] of Kino::Video::Frame
      dec = Kino::HW::VideoDecoder.new("vp09", vpcc, width: 160, height: 120)
      begin
        samples.each_with_index do |sample, idx|
          if frame = dec.decode_sample(sample, pts: idx / 30.0, duration: 1.0 / 30.0, index: idx, keyframe: idx == 0)
            frames << frame
          end
        end
      ensure
        dec.close
      end

      frames.size.should be >= 4
      frames.first.width.should eq(160)
      frames.first.height.should eq(120)
      frames.first.pixel_format.should eq(Kino::Video::PixelFormat::NV12)
      rgba = frames.first.to_rgba
      rgba.any? { |byte| byte != 0_u8 && byte != 255_u8 }.should be_true
    ensure
      mp4_tmp.delete
    end
  end

  it "hardware-decodes ffmpeg AV1 samples via VideoToolbox when supported" do
    next unless Kino::HW.available? && Kino::HW.decode_supported?("av01")
    ffmpeg = Process.find_executable("ffmpeg")
    next unless ffmpeg

    mp4_tmp = File.tempfile("kino-hw-av1", ".mp4")
    begin
      status = Process.run(
        ffmpeg,
        [
          "-y", "-v", "error",
          "-f", "lavfi", "-i", "testsrc2=size=160x120:rate=30:duration=0.2",
          "-c:v", "libsvtav1", "-pix_fmt", "yuv420p",
          mp4_tmp.path,
        ],
        output: Process::Redirect::Close,
        error: Process::Redirect::Close,
      )
      next unless status.success?

      mp4_bytes = File.read(mp4_tmp.path).to_slice
      av1c = extract_mp4_box(mp4_bytes, "av1C") || raise "missing av1C box"
      samples = extract_mp4_samples(mp4_bytes)
      samples.size.should be >= 4

      frames = [] of Kino::Video::Frame
      dec = Kino::HW::VideoDecoder.new("av01", av1c, width: 160, height: 120)
      begin
        samples.each_with_index do |sample, idx|
          if frame = dec.decode_sample(sample, pts: idx / 30.0, duration: 1.0 / 30.0, index: idx, keyframe: idx == 0)
            frames << frame
          end
        end
      ensure
        dec.close
      end

      frames.size.should be >= 4
      frames.first.width.should eq(160)
      frames.first.height.should eq(120)
      frames.first.pixel_format.should eq(Kino::Video::PixelFormat::NV12)
      rgba = frames.first.to_rgba
      rgba.any? { |byte| byte != 0_u8 && byte != 255_u8 }.should be_true
    ensure
      mp4_tmp.delete
    end
  end

  it "hardware-decodes ffmpeg ProRes samples via VideoToolbox when supported" do
    next unless Kino::HW.available? && Kino::HW.decode_supported?("apch")
    ffmpeg = Process.find_executable("ffmpeg")
    next unless ffmpeg

    [
      {"apco", "0", "yuv422p10le"},
      {"apch", "3", "yuv422p10le"},
      {"ap4h", "4", "yuva444p10le"},
    ].each do |fourcc, profile_num, pix_fmt|
      mov_tmp = File.tempfile("kino-hw-prores-#{fourcc}", ".mov")
      begin
        status = Process.run(
          ffmpeg,
          [
            "-y", "-v", "error",
            "-f", "lavfi", "-i", "testsrc2=size=160x120:rate=30:duration=0.15",
            "-c:v", "prores_ks", "-profile:v", profile_num, "-pix_fmt", pix_fmt,
            mov_tmp.path,
          ],
          output: Process::Redirect::Close,
          error: Process::Redirect::Close,
        )
        next unless status.success?

        mov_bytes = File.read(mov_tmp.path).to_slice
        samples = extract_mp4_samples(mov_bytes)
        samples.size.should be >= 3

        frames = [] of Kino::Video::Frame
        dec = Kino::HW::VideoDecoder.new(fourcc, width: 160, height: 120)
        begin
          samples.each_with_index do |sample, idx|
            if frame = dec.decode_sample(sample, pts: idx / 30.0, duration: 1.0 / 30.0, index: idx, keyframe: true)
              frames << frame
            end
          end
        ensure
          dec.close
        end

        frames.size.should eq(samples.size)
        frames.first.width.should eq(160)
        frames.first.height.should eq(120)
        frames.first.pixel_format.should eq(Kino::Video::PixelFormat::NV12)
        rgba = frames.first.to_rgba
        rgba.any? { |byte| byte != 0_u8 && byte != 255_u8 }.should be_true
      ensure
        mov_tmp.delete
      end
    end
  end
end

private def mp4_child_offset(btype : String) : Int32?
  case btype
  when "moov", "trak", "mdia", "minf", "stbl" then 8
  when "stsd"                                 then 16
  when "vp09", "av01"                         then 8 + 78
  end
end

private def extract_mp4_box(data : Bytes, target : String, start_pos : Int32 = 0, end_pos : Int32 = data.size) : Bytes?
  be = IO::ByteFormat::BigEndian
  pos = start_pos
  while pos + 8 <= end_pos
    size = be.decode(UInt32, data[pos, 4]).to_i32
    size = end_pos - pos if size == 0
    break if size < 8 || pos + size > end_pos
    btype = String.new(data[pos + 4, 4])
    return data[pos + 8, size - 8] if btype == target

    if child_off = mp4_child_offset(btype)
      found = extract_mp4_box(data, target, pos + child_off, pos + size)
      return found if found
    end
    pos += size
  end
  nil
end

private def extract_mp4_samples(data : Bytes) : Array(Bytes)
  be = IO::ByteFormat::BigEndian
  stsz = extract_mp4_box(data, "stsz")
  stco = extract_mp4_box(data, "stco")
  return [] of Bytes unless stsz && stco && stsz.size >= 12 && stco.size >= 8

  sample_size = be.decode(UInt32, stsz[4, 4]).to_i32
  sample_count = be.decode(UInt32, stsz[8, 4]).to_i32
  chunk_offset = be.decode(UInt32, stco[8, 4]).to_i32

  samples = [] of Bytes
  offset = chunk_offset
  sample_count.times do |i|
    sz = sample_size > 0 ? sample_size : be.decode(UInt32, stsz[12 + i * 4, 4]).to_i32
    break if offset + sz > data.size
    samples << data[offset, sz]
    offset += sz
  end
  samples
end
