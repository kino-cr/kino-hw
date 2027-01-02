{% if flag?(:win32) %}
  module Kino::HW
    # Runtime-loaded Windows Media Foundation / DXVA backend using dynamic
    # `LoadLibraryA("mfplat.dll")` / `GetProcAddress` probing so building on
    # Windows never requires linking against `mfplat.lib`.
    module MediaFoundation
      @[Link("kernel32")]
      lib LibKernel32
        struct GUID
          data1 : UInt32
          data2 : UInt16
          data3 : UInt16
          data4 : StaticArray(UInt8, 8)
        end

        struct MFTRegisterTypeInfo
          guid_major_type : GUID
          guid_subtype : GUID
        end

        fun load_library_a = LoadLibraryA(lp_lib_file_name : LibC::Char*) : Void*
        fun get_proc_address = GetProcAddress(h_module : Void*, lp_proc_name : LibC::Char*) : Void*
        fun free_library = FreeLibrary(h_lib_module : Void*) : Int32
      end

      alias GUID = LibKernel32::GUID
      alias MFTRegisterTypeInfo = LibKernel32::MFTRegisterTypeInfo

      MF_VERSION                  = 0x00020070_u32
      MFSTARTUP_LITE              = 0x00000001_u32
      MFT_ENUM_FLAG_HARDWARE      = 0x00000004_u32
      MFT_ENUM_FLAG_SORTANDFILTER = 0x00000040_u32

      # Media Foundation category & format GUIDs
      MF_MEDIA_TYPE_VIDEO = GUID.new(
        data1: 0x73646976_u32, data2: 0x0000_u16, data3: 0x0010_u16,
        data4: StaticArray[0x80_u8, 0x00_u8, 0x00_u8, 0xAA_u8, 0x00_u8, 0x38_u8, 0x9B_u8, 0x71_u8],
      )
      MFT_CATEGORY_VIDEO_DECODER = GUID.new(
        data1: 0xd6c02d4b_u32, data2: 0x6833_u16, data3: 0x45b4_u16,
        data4: StaticArray[0x97_u8, 0x1a_u8, 0x05_u8, 0xa4_u8, 0xb0_u8, 0x4b_u8, 0xab_u8, 0x91_u8],
      )
      MFT_CATEGORY_VIDEO_ENCODER = GUID.new(
        data1: 0xf79eac7d_u32, data2: 0xe545_u16, data3: 0x4387_u16,
        data4: StaticArray[0xbd_u8, 0xee_u8, 0xd6_u8, 0x47_u8, 0xd7_u8, 0xbd_u8, 0xe4_u8, 0x2a_u8],
      )

      # MFVideoFormat_* FourCC-based GUIDs: {FourCC, 0x0000, 0x0010, 80-00-00-AA-00-38-9B-71}
      MF_VIDEO_FORMAT_H264 = GUID.new(
        data1: 0x34363248_u32, data2: 0x0000_u16, data3: 0x0010_u16, # 'H264'
        data4: StaticArray[0x80_u8, 0x00_u8, 0x00_u8, 0xAA_u8, 0x00_u8, 0x38_u8, 0x9B_u8, 0x71_u8],
      )
      MF_VIDEO_FORMAT_HEVC = GUID.new(
        data1: 0x43564548_u32, data2: 0x0000_u16, data3: 0x0010_u16, # 'HEVC'
        data4: StaticArray[0x80_u8, 0x00_u8, 0x00_u8, 0xAA_u8, 0x00_u8, 0x38_u8, 0x9B_u8, 0x71_u8],
      )
      MF_VIDEO_FORMAT_VP90 = GUID.new(
        data1: 0x30395056_u32, data2: 0x0000_u16, data3: 0x0010_u16, # 'VP90'
        data4: StaticArray[0x80_u8, 0x00_u8, 0x00_u8, 0xAA_u8, 0x00_u8, 0x38_u8, 0x9B_u8, 0x71_u8],
      )
      MF_VIDEO_FORMAT_AV1 = GUID.new(
        data1: 0x31305641_u32, data2: 0x0000_u16, data3: 0x0010_u16, # 'AV01'
        data4: StaticArray[0x80_u8, 0x00_u8, 0x00_u8, 0xAA_u8, 0x00_u8, 0x38_u8, 0x9B_u8, 0x71_u8],
      )

      alias MFStartupFn = (UInt32, UInt32) -> Int32
      alias MFShutdownFn = -> Int32
      alias MFTEnumExFn = (GUID, UInt32, MFTRegisterTypeInfo*, MFTRegisterTypeInfo*, Void***, UInt32*) -> Int32
      alias CoTaskMemFreeFn = (Void*) -> Void
      alias COMReleaseFn = (Void*) -> UInt32

      struct ProbeResult
        getter? available : Bool
        getter decode_codecs : Set(String)
        getter encode_codecs : Set(String)

        def initialize(
          @available : Bool,
          @decode_codecs : Set(String) = Set(String).new,
          @encode_codecs : Set(String) = Set(String).new,
        )
        end
      end

      @@probe_result : ProbeResult? = nil
      @@mfplat_handle : Void* = Pointer(Void).null
      @@ole32_handle : Void* = Pointer(Void).null

      def self.probe : ProbeResult
        if cached = @@probe_result
          return cached
        end
        result = run_probe
        @@probe_result = result
        result
      end

      def self.normalize_codec(codec : String) : String?
        case codec
        when "avc1", "avc3" then "avc1"
        when "hvc1", "hev1" then "hvc1"
        when "vp09", "vp9"  then "vp09"
        when "av01", "av1"  then "av01"
        end
      end

      private def self.run_probe : ProbeResult
        mfplat = LibKernel32.load_library_a("mfplat.dll")
        return ProbeResult.new(false) if mfplat.null?

        startup_ptr = LibKernel32.get_proc_address(mfplat, "MFStartup")
        shutdown_ptr = LibKernel32.get_proc_address(mfplat, "MFShutdown")
        enum_ptr = LibKernel32.get_proc_address(mfplat, "MFTEnumEx")
        if startup_ptr.null? || shutdown_ptr.null? || enum_ptr.null?
          LibKernel32.free_library(mfplat)
          return ProbeResult.new(false)
        end

        ole32 = LibKernel32.load_library_a("ole32.dll")
        co_free_ptr = ole32.null? ? Pointer(Void).null : LibKernel32.get_proc_address(ole32, "CoTaskMemFree")

        @@mfplat_handle = mfplat
        @@ole32_handle = ole32

        mf_startup = MFStartupFn.new(startup_ptr, Pointer(Void).null)
        mf_shutdown = MFShutdownFn.new(shutdown_ptr, Pointer(Void).null)
        mft_enum_ex = MFTEnumExFn.new(enum_ptr, Pointer(Void).null)
        co_free = co_free_ptr.null? ? nil : CoTaskMemFreeFn.new(co_free_ptr, Pointer(Void).null)

        hr = mf_startup.call(MF_VERSION, MFSTARTUP_LITE)
        return ProbeResult.new(false) if hr < 0

        begin
          decode_codecs = Set(String).new
          encode_codecs = Set(String).new
          flags = MFT_ENUM_FLAG_HARDWARE | MFT_ENUM_FLAG_SORTANDFILTER

          codecs = {
            "avc1" => MF_VIDEO_FORMAT_H264,
            "hvc1" => MF_VIDEO_FORMAT_HEVC,
            "vp09" => MF_VIDEO_FORMAT_VP90,
            "av01" => MF_VIDEO_FORMAT_AV1,
          }

          codecs.each do |name, subtype|
            type_info = MFTRegisterTypeInfo.new(guid_major_type: MF_MEDIA_TYPE_VIDEO, guid_subtype: subtype)
            if has_mft?(mft_enum_ex, co_free, MFT_CATEGORY_VIDEO_DECODER, flags, pointerof(type_info), Pointer(MFTRegisterTypeInfo).null)
              decode_codecs.add(name)
            end
            if has_mft?(mft_enum_ex, co_free, MFT_CATEGORY_VIDEO_ENCODER, flags, Pointer(MFTRegisterTypeInfo).null, pointerof(type_info))
              encode_codecs.add(name)
            end
          end

          ProbeResult.new(
            available: !decode_codecs.empty? || !encode_codecs.empty?,
            decode_codecs: decode_codecs,
            encode_codecs: encode_codecs,
          )
        ensure
          mf_shutdown.call
        end
      end

      private def self.has_mft?(
        mft_enum_ex : MFTEnumExFn,
        co_free : CoTaskMemFreeFn?,
        category : GUID,
        flags : UInt32,
        input_type : MFTRegisterTypeInfo*,
        output_type : MFTRegisterTypeInfo*,
      ) : Bool
        activates = Pointer(Void*).null
        count = 0_u32
        hr = mft_enum_ex.call(category, flags, input_type, output_type, pointerof(activates), pointerof(count))
        return false if hr < 0

        found = count > 0
        unless activates.null?
          count.times do |i|
            obj = activates[i]
            next if obj.null?
            # IUnknown::Release is vtable slot 2
            vtable = obj.as(Void***).value
            release_fn = COMReleaseFn.new(vtable[2], Pointer(Void).null)
            release_fn.call(obj)
          end
          co_free.try(&.call(activates.as(Void*)))
        end
        found
      end
    end

    def self.available? : Bool
      MediaFoundation.probe.available?
    end

    def self.backend_name : String
      if MediaFoundation.probe.available?
        "MediaFoundation"
      else
        "Software (MediaFoundation unavailable)"
      end
    end

    def self.decode_supported?(codec : String) : Bool
      # Media Foundation MFT decoding pipeline is not yet implemented (VideoDecoder#initialize
      # always raises), so honestly report false so callers fall back to software directly.
      false
    end

    def self.encode_supported?(codec : String) : Bool
      # Media Foundation MFT encoding pipeline is not yet implemented (VideoEncoder#initialize
      # always raises), so honestly report false so callers fall back to software directly.
      false
    end

    # Windows Media Foundation / DXVA hardware decoder interface with clean
    # fallback error when unavailable or unsupported.
    class VideoDecoder
      getter codec : String
      getter nal_length_size : Int32 = 4
      getter? closed : Bool = false
      property? zero_copy : Bool = false

      def initialize(@codec : String, codec_config : Bytes = Bytes.empty, *, width : Int32 = 0, height : Int32 = 0)
        unless Kino::HW.decode_supported?(@codec)
          raise Error.new("Hardware video decoding for '#{@codec}' is not available (#{Kino::HW.backend_name})")
        end
        raise Error.new("MediaFoundation MFT decoding pipeline for '#{@codec}' is not yet activated; falling back to software")
      end

      def decode_sample(sample : Bytes, *, pts : Float64 = 0.0, duration : Float64 = 0.0,
                        index : Int32 = 0, keyframe : Bool = false) : Kino::Video::Frame?
        raise Error.new("VideoDecoder is closed") if @closed
        nil
      end

      def close : Nil
        @closed = true
      end
    end

    # Windows Media Foundation / DXVA hardware encoder interface with clean
    # fallback error when unavailable or unsupported.
    class VideoEncoder
      record EncodedSample, data : Bytes, keyframe : Bool

      getter width : Int32
      getter height : Int32
      getter fps : Int32
      getter bitrate : Int32
      getter codec : String
      getter avcc_config : Bytes = Bytes.empty
      getter hvcc_config : Bytes = Bytes.empty
      getter? closed : Bool = false

      def initialize(@width : Int32, @height : Int32, *, @fps : Int32 = 30, @bitrate : Int32 = 2_000_000, @codec : String = "avc1")
        raise ArgumentError.new("Video dimensions must be positive") unless @width > 0 && @height > 0
        unless Kino::HW.encode_supported?(@codec)
          raise Error.new("Hardware video encoding for '#{@codec}' is not available (#{Kino::HW.backend_name})")
        end
        raise Error.new("MediaFoundation MFT encoding pipeline for '#{@codec}' is not yet activated; falling back to software")
      end

      def encode_frame(frame : Kino::Video::Frame) : Array(EncodedSample)
        raise Error.new("VideoEncoder is closed") if @closed
        [] of EncodedSample
      end

      def close : Nil
        @closed = true
      end
    end
  end
{% end %}
