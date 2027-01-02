{% if flag?(:linux) %}
  module Kino::HW::VAAPI
    # VP9 VA-API encode structures matching <va/va_enc_vp9.h>.
    lib LibEncVP9
      struct VAEncSequenceParameterBufferVP9
        max_frame_width : UInt32
        max_frame_height : UInt32
        kf_auto : UInt32
        kf_min_dist : UInt32
        kf_max_dist : UInt32
        bits_per_second : UInt32
        intra_period : UInt32
        va_reserved : StaticArray(UInt32, 4)
      end

      struct VAEncPictureParameterBufferVP9
        frame_width_src : UInt32
        frame_height_src : UInt32
        frame_width_dst : UInt32
        frame_height_dst : UInt32
        reconstructed_frame : UInt32
        reference_frames : StaticArray(UInt32, 8)
        coded_buf : UInt32
        ref_flags : UInt32
        pic_flags : UInt32
        refresh_frame_flags : UInt8
        luma_ac_qindex : UInt8
        luma_dc_qindex_delta : Int8
        chroma_ac_qindex_delta : Int8
        chroma_dc_qindex_delta : Int8
        filter_level : UInt8
        sharpness_level : UInt8
        ref_lf_delta : StaticArray(Int8, 4)
        mode_lf_delta : StaticArray(Int8, 2)
        _pad0 : UInt8
        bit_offset_ref_lf_delta : UInt16
        bit_offset_mode_lf_delta : UInt16
        bit_offset_lf_level : UInt16
        bit_offset_qindex : UInt16
        bit_offset_first_partition_size : UInt16
        bit_offset_segmentation : UInt16
        bit_size_segmentation : UInt16
        log2_tile_rows : UInt8
        log2_tile_columns : UInt8
        skip_frame_flag : UInt8
        number_skip_frames : UInt8
        skip_frames_size : UInt32
        va_reserved : StaticArray(UInt32, 8)
      end
    end

    # VP9 Profile 0 (8-bit 4:2:0) low-delay IPPP VA-API encode parameter builder.
    class VP9EncoderState
      getter width : Int32
      getter height : Int32
      getter fps : Int32
      getter bitrate : Int32
      getter gop_size : Int32

      @frame_index : Int32 = 0
      @ref_surface : UInt32 = VA_INVALID_ID
      @recon_slot : Int32 = 0

      def initialize(@width : Int32, @height : Int32, @fps : Int32, @bitrate : Int32)
        @gop_size = Math.max(1, @fps)
      end

      def next_frame_params(recon_surfaces : Array(UInt32), coded_buf : UInt32)
        is_kf = (@frame_index % @gop_size) == 0
        @ref_surface = VA_INVALID_ID if is_kf

        recon_surf = recon_surfaces[@recon_slot]

        seq = LibEncVP9::VAEncSequenceParameterBufferVP9.new
        seq.max_frame_width = @width.to_u32
        seq.max_frame_height = @height.to_u32
        seq.kf_auto = 0_u32
        seq.kf_min_dist = 1_u32
        seq.kf_max_dist = @gop_size.to_u32
        seq.bits_per_second = @bitrate.to_u32
        seq.intra_period = @gop_size.to_u32

        pic = LibEncVP9::VAEncPictureParameterBufferVP9.new
        pic.frame_width_src = @width.to_u32
        pic.frame_height_src = @height.to_u32
        pic.frame_width_dst = @width.to_u32
        pic.frame_height_dst = @height.to_u32
        pic.reconstructed_frame = recon_surf

        refs = StaticArray(UInt32, 8).new(VA_INVALID_ID)
        if !is_kf && @ref_surface != VA_INVALID_ID
          8.times { |i| refs[i] = @ref_surface }
        end
        pic.reference_frames = refs
        pic.coded_buf = coded_buf

        rf = 0_u32
        if is_kf
          rf |= 1_u32 # force_kf
        else
          rf |= (1_u32 << 1) # ref_frame_ctrl_l0 = LAST (bit 0)
        end
        pic.ref_flags = rf

        pf = 0_u32
        pf |= (is_kf ? 0_u32 : 1_u32) # frame_type: 0=KEY, 1=INTER
        pf |= (1_u32 << 1)            # show_frame = 1
        pf |= (1_u32 << 8)            # frame_parallel_decoding_mode = 1
        pic.pic_flags = pf

        pic.refresh_frame_flags = is_kf ? 0xFF_u8 : 0x01_u8
        pic.luma_ac_qindex = 60_u8
        pic.filter_level = 10_u8
        pic.sharpness_level = 0_u8
        pic.ref_lf_delta = StaticArray[1_i8, 0_i8, -1_i8, -1_i8]
        pic.mode_lf_delta = StaticArray[0_i8, 0_i8]

        @ref_surface = recon_surf
        @recon_slot = (@recon_slot + 1) % recon_surfaces.size
        @frame_index += 1

        {is_kf, seq, pic}
      end
    end
  end
{% end %}
