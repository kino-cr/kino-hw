{% if flag?(:linux) %}
  module Kino::HW::VAAPI
    # Shared VA-API encode buffer structures (<va/va.h>) and H.264 encode
    # structures (<va/va_enc_h264.h>).
    lib LibEnc
      struct VACodedBufferSegment
        size : UInt32
        bit_offset : UInt32
        status : UInt32
        reserved : UInt32
        buf : UInt8*
        next : VACodedBufferSegment*
        va_reserved : StaticArray(UInt32, 4)
      end

      struct VAEncPackedHeaderParameterBuffer
        type : UInt32
        bit_length : UInt32
        has_emulation_bytes : UInt8
        _pad0 : StaticArray(UInt8, 3)
        va_reserved : StaticArray(UInt32, 4)
      end

      struct VAEncMiscParameterRateControl
        bits_per_second : UInt32
        target_percentage : UInt32
        window_size : UInt32
        initial_qp : UInt32
        min_qp : UInt32
        basic_unit_size : UInt32
        rc_flags : UInt32
        icq_quality_factor : UInt32
        max_qp : UInt32
        quality_factor : UInt32
        target_frame_size : UInt32
        va_reserved : StaticArray(UInt32, 4)
      end

      struct VAEncMiscParameterFrameRate
        framerate : UInt32
        framerate_flags : UInt32
        va_reserved : StaticArray(UInt32, 4)
      end

      struct VAEncMiscParameterHRD
        initial_buffer_fullness : UInt32
        buffer_size : UInt32
        va_reserved : StaticArray(UInt32, 4)
      end

      struct VAEncMiscRateControlBuf
        type : Int32
        rc : VAEncMiscParameterRateControl
      end

      struct VAEncMiscFrameRateBuf
        type : Int32
        fr : VAEncMiscParameterFrameRate
      end

      struct VAEncMiscHRDBuf
        type : Int32
        hrd : VAEncMiscParameterHRD
      end

      struct VAEncSequenceParameterBufferH264
        seq_parameter_set_id : UInt8
        level_idc : UInt8
        _pad0 : UInt16
        intra_period : UInt32
        intra_idr_period : UInt32
        ip_period : UInt32
        bits_per_second : UInt32
        max_num_ref_frames : UInt32
        picture_width_in_mbs : UInt16
        picture_height_in_mbs : UInt16
        seq_fields : UInt32
        bit_depth_luma_minus8 : UInt8
        bit_depth_chroma_minus8 : UInt8
        num_ref_frames_in_pic_order_cnt_cycle : UInt8
        _pad1 : UInt8
        offset_for_non_ref_pic : Int32
        offset_for_top_to_bottom_field : Int32
        offset_for_ref_frame : StaticArray(Int32, 256)
        frame_cropping_flag : UInt8
        _pad2 : StaticArray(UInt8, 3)
        frame_crop_left_offset : UInt32
        frame_crop_right_offset : UInt32
        frame_crop_top_offset : UInt32
        frame_crop_bottom_offset : UInt32
        vui_parameters_present_flag : UInt8
        _pad3 : StaticArray(UInt8, 3)
        vui_fields : UInt32
        aspect_ratio_idc : UInt8
        _pad4 : StaticArray(UInt8, 3)
        sar_width : UInt32
        sar_height : UInt32
        num_units_in_tick : UInt32
        time_scale : UInt32
        va_reserved : StaticArray(UInt32, 4)
      end

      struct VAEncPictureParameterBufferH264
        curr_pic : LibH264::VAPictureH264
        reference_frames : StaticArray(LibH264::VAPictureH264, 16)
        coded_buf : UInt32
        pic_parameter_set_id : UInt8
        seq_parameter_set_id : UInt8
        last_picture : UInt8
        _pad0 : UInt8
        frame_num : UInt16
        pic_init_qp : UInt8
        num_ref_idx_l0_active_minus1 : UInt8
        num_ref_idx_l1_active_minus1 : UInt8
        chroma_qp_index_offset : Int8
        second_chroma_qp_index_offset : Int8
        _pad1 : UInt8
        pic_fields : UInt32
        va_reserved : StaticArray(UInt32, 4)
      end

      struct VAEncSliceParameterBufferH264
        macroblock_address : UInt32
        num_macroblocks : UInt32
        macroblock_info : UInt32
        slice_type : UInt8
        pic_parameter_set_id : UInt8
        idr_pic_id : UInt16
        pic_order_cnt_lsb : UInt16
        _pad0 : UInt16
        delta_pic_order_cnt_bottom : Int32
        delta_pic_order_cnt : StaticArray(Int32, 2)
        direct_spatial_mv_pred_flag : UInt8
        num_ref_idx_active_override_flag : UInt8
        num_ref_idx_l0_active_minus1 : UInt8
        num_ref_idx_l1_active_minus1 : UInt8
        ref_pic_list0 : StaticArray(LibH264::VAPictureH264, 32)
        ref_pic_list1 : StaticArray(LibH264::VAPictureH264, 32)
        luma_log2_weight_denom : UInt8
        chroma_log2_weight_denom : UInt8
        luma_weight_l0_flag : UInt8
        _pad1 : UInt8
        luma_weight_l0 : StaticArray(Int16, 32)
        luma_offset_l0 : StaticArray(Int16, 32)
        chroma_weight_l0_flag : UInt8
        _pad2 : UInt8
        chroma_weight_l0 : StaticArray(StaticArray(Int16, 2), 32)
        chroma_offset_l0 : StaticArray(StaticArray(Int16, 2), 32)
        luma_weight_l1_flag : UInt8
        _pad3 : UInt8
        luma_weight_l1 : StaticArray(Int16, 32)
        luma_offset_l1 : StaticArray(Int16, 32)
        chroma_weight_l1_flag : UInt8
        _pad4 : UInt8
        chroma_weight_l1 : StaticArray(StaticArray(Int16, 2), 32)
        chroma_offset_l1 : StaticArray(StaticArray(Int16, 2), 32)
        cabac_init_idc : UInt8
        slice_qp_delta : Int8
        disable_deblocking_filter_idc : UInt8
        slice_alpha_c0_offset_div2 : Int8
        slice_beta_offset_div2 : Int8
        _pad5 : UInt8
        va_reserved : StaticArray(UInt32, 4)
      end
    end

    # Minimal bit writer with RBSP stop bit & emulation prevention for packed NAL headers.
    class NALBitWriter
      @bits = [] of Int32

      def write_bits(val : Int32, n : Int32) : Nil
        (n - 1).downto(0) { |i| @bits << ((val >> i) & 1) }
      end

      def write_bool(v : Bool) : Nil
        @bits << (v ? 1 : 0)
      end

      def write_ue(val : Int32) : Nil
        code = val + 1
        bits = 0
        tmp = code
        while tmp > 0
          bits += 1
          tmp >>= 1
        end
        (bits - 1).times { @bits << 0 }
        write_bits(code, bits)
      end

      def write_se(val : Int32) : Nil
        code = val <= 0 ? (-2 * val) : (2 * val - 1)
        write_ue(code)
      end

      # Returns raw NAL bytes (header + RBSP with emulation prevention) and bit count before byte alignment.
      def finish_nal(header_bytes : Bytes) : Bytes
        @bits << 1 # rbsp_stop_one_bit
        while (@bits.size & 7) != 0
          @bits << 0
        end
        io = IO::Memory.new(header_bytes.size + @bits.size // 8 + 8)
        io.write(header_bytes)
        zeros = 0
        (@bits.size // 8).times do |i|
          b = 0_u8
          8.times { |j| b = (b << 1) | @bits[i * 8 + j].to_u8 }
          if zeros == 2 && b <= 3_u8
            io.write_byte(0x03_u8)
            zeros = 0
          end
          io.write_byte(b)
          zeros = b == 0_u8 ? zeros + 1 : 0
        end
        io.to_slice
      end

      def finish_annex_b(header_bytes : Bytes) : {Bytes, UInt32}
        nal = finish_nal(header_bytes)
        out = Bytes.new(4 + nal.size)
        out[3] = 1_u8
        out[4, nal.size].copy_from(nal)
        {out, (out.size * 8).to_u32}
      end
    end

    # H.264 Constrained Baseline / Main low-delay IPPP VA-API encode parameter builder.
    class H264EncoderState
      getter width : Int32
      getter height : Int32
      getter mb_w : Int32
      getter mb_h : Int32
      getter fps : Int32
      getter bitrate : Int32
      getter gop_size : Int32
      getter sps_nal : Bytes
      getter pps_nal : Bytes
      getter sps_annex_b : Bytes
      getter pps_annex_b : Bytes
      getter avcc_config : Bytes

      @profile_idc : Int32
      @level_idc : Int32
      @cabac : Bool
      @frame_index : Int32 = 0
      @frame_num : Int32 = 0
      @idr_pic_id : Int32 = 0
      @ref_surface : UInt32 = VA_INVALID_ID
      @ref_frame_num : Int32 = 0
      @ref_poc : Int32 = 0
      @recon_slot : Int32 = 0

      def initialize(@width : Int32, @height : Int32, @fps : Int32, @bitrate : Int32, profile : Int32)
        @mb_w = (@width + 15) // 16
        @mb_h = (@height + 15) // 16
        @gop_size = Math.max(1, @fps)
        @cabac = (profile == VA_PROFILE_H264_MAIN || profile == VA_PROFILE_H264_HIGH)
        @profile_idc = case profile
                       when VA_PROFILE_H264_HIGH then 100
                       when VA_PROFILE_H264_MAIN then 77
                       else                           66
                       end
        @level_idc = compute_level_idc(@mb_w * @mb_h, @fps)

        @sps_nal = build_sps_nal
        @pps_nal = build_pps_nal
        @sps_annex_b = prepend_start_code(@sps_nal)
        @pps_annex_b = prepend_start_code(@pps_nal)
        @avcc_config = Kino::HW::AnnexB.build_avcc(@sps_nal, @pps_nal)
      end

      def next_frame_params(recon_surfaces : Array(UInt32), coded_buf : UInt32)
        is_idr = (@frame_index % @gop_size) == 0
        if is_idr
          @frame_num = 0
          @idr_pic_id = (@idr_pic_id + 1) & 0xFFFF
          @ref_surface = VA_INVALID_ID
        end

        poc = (@frame_index % @gop_size) * 2
        recon_surf = recon_surfaces[@recon_slot]

        seq = build_seq_param
        pic = build_pic_param(recon_surf, coded_buf, is_idr, poc)
        slice = build_slice_param(is_idr, poc)

        # Advance state for next frame
        @ref_surface = recon_surf
        @ref_frame_num = @frame_num
        @ref_poc = poc
        @recon_slot = (@recon_slot + 1) % recon_surfaces.size
        @frame_num = (@frame_num + 1) & 0xFF # log2_max_frame_num = 8
        @frame_index += 1

        {is_idr, seq, pic, slice}
      end

      private def compute_level_idc(mbs : Int32, fps : Int32) : Int32
        mbps = mbs * fps
        if mbs <= 1620 && mbps <= 40_500
          30
        elsif mbs <= 3600 && mbps <= 108_000
          31
        elsif mbs <= 8192 && mbps <= 245_760
          40
        elsif mbs <= 8704 && mbps <= 522_240
          42
        else
          51
        end
      end

      private def crop_right : Int32
        (@mb_w * 16 - @width) // 2
      end

      private def crop_bottom : Int32
        (@mb_h * 16 - @height) // 2
      end

      private def build_seq_param : LibEnc::VAEncSequenceParameterBufferH264
        s = LibEnc::VAEncSequenceParameterBufferH264.new
        s.seq_parameter_set_id = 0_u8
        s.level_idc = @level_idc.to_u8
        s.intra_period = @gop_size.to_u32
        s.intra_idr_period = @gop_size.to_u32
        s.ip_period = 1_u32
        s.bits_per_second = @bitrate.to_u32
        s.max_num_ref_frames = 1_u32
        s.picture_width_in_mbs = @mb_w.to_u16
        s.picture_height_in_mbs = @mb_h.to_u16

        sf = 0_u32
        sf |= 1_u32         # chroma_format_idc = 1 (4:2:0)
        sf |= (1_u32 << 2)  # frame_mbs_only_flag = 1
        sf |= (1_u32 << 5)  # direct_8x8_inference_flag = 1
        sf |= (4_u32 << 6)  # log2_max_frame_num_minus4 = 4 (8 bits)
        sf |= (0_u32 << 10) # pic_order_cnt_type = 0
        sf |= (4_u32 << 12) # log2_max_pic_order_cnt_lsb_minus4 = 4 (8 bits)
        s.seq_fields = sf

        cr = crop_right
        cb = crop_bottom
        if cr > 0 || cb > 0
          s.frame_cropping_flag = 1_u8
          s.frame_crop_right_offset = cr.to_u32
          s.frame_crop_bottom_offset = cb.to_u32
        end

        s.vui_parameters_present_flag = 1_u8
        s.vui_fields = (1_u32 << 1) | (1_u32 << 13) # timing_info_present_flag | fixed_frame_rate_flag
        s.num_units_in_tick = 1_u32
        s.time_scale = (@fps * 2).to_u32
        s
      end

      private def build_pic_param(recon_surf : UInt32, coded_buf : UInt32, is_idr : Bool, poc : Int32) : LibEnc::VAEncPictureParameterBufferH264
        p = LibEnc::VAEncPictureParameterBufferH264.new
        curr = LibH264::VAPictureH264.new
        curr.picture_id = recon_surf
        curr.frame_idx = @frame_num.to_u32
        curr.flags = 0_u32
        curr.top_field_order_cnt = poc
        curr.bottom_field_order_cnt = poc
        p.curr_pic = curr

        refs = StaticArray(LibH264::VAPictureH264, 16).new(H264Context.invalid_va_pic)
        if !is_idr && @ref_surface != VA_INVALID_ID
          r0 = LibH264::VAPictureH264.new
          r0.picture_id = @ref_surface
          r0.frame_idx = @ref_frame_num.to_u32
          r0.flags = VA_PICTURE_H264_SHORT_TERM_REFERENCE
          r0.top_field_order_cnt = @ref_poc
          r0.bottom_field_order_cnt = @ref_poc
          refs[0] = r0
        end
        p.reference_frames = refs
        p.coded_buf = coded_buf
        p.pic_parameter_set_id = 0_u8
        p.seq_parameter_set_id = 0_u8
        p.last_picture = 0_u8
        p.frame_num = @frame_num.to_u16
        p.pic_init_qp = 20_u8
        p.num_ref_idx_l0_active_minus1 = 0_u8
        p.num_ref_idx_l1_active_minus1 = 0_u8

        pf = 0_u32
        pf |= (is_idr ? 1_u32 : 0_u32)        # idr_pic_flag
        pf |= (1_u32 << 1)                    # reference_pic_flag = 1
        pf |= ((@cabac ? 1_u32 : 0_u32) << 3) # entropy_coding_mode_flag
        pf |= (1_u32 << 9)                    # deblocking_filter_control_present_flag
        p.pic_fields = pf
        p
      end

      private def build_slice_param(is_idr : Bool, poc : Int32) : LibEnc::VAEncSliceParameterBufferH264
        sl = LibEnc::VAEncSliceParameterBufferH264.new
        sl.macroblock_address = 0_u32
        sl.num_macroblocks = (@mb_w * @mb_h).to_u32
        sl.macroblock_info = VA_INVALID_ID
        sl.slice_type = is_idr ? 2_u8 : 0_u8
        sl.pic_parameter_set_id = 0_u8
        sl.idr_pic_id = @idr_pic_id.to_u16
        sl.pic_order_cnt_lsb = (poc & 0xFF).to_u16
        sl.direct_spatial_mv_pred_flag = 1_u8
        sl.num_ref_idx_active_override_flag = 0_u8
        sl.num_ref_idx_l0_active_minus1 = 0_u8
        sl.num_ref_idx_l1_active_minus1 = 0_u8

        l0 = StaticArray(LibH264::VAPictureH264, 32).new(H264Context.invalid_va_pic)
        l1 = StaticArray(LibH264::VAPictureH264, 32).new(H264Context.invalid_va_pic)
        if !is_idr && @ref_surface != VA_INVALID_ID
          r0 = LibH264::VAPictureH264.new
          r0.picture_id = @ref_surface
          r0.frame_idx = @ref_frame_num.to_u32
          r0.flags = VA_PICTURE_H264_SHORT_TERM_REFERENCE
          r0.top_field_order_cnt = @ref_poc
          r0.bottom_field_order_cnt = @ref_poc
          l0[0] = r0
        end
        sl.ref_pic_list0 = l0
        sl.ref_pic_list1 = l1
        sl.cabac_init_idc = 0_u8
        sl.slice_qp_delta = 0_i8
        sl.disable_deblocking_filter_idc = 0_u8
        sl
      end

      private def build_sps_nal : Bytes
        bw = NALBitWriter.new
        bw.write_bits(@profile_idc, 8)
        constraints = @profile_idc == 66 ? 0xC0 : 0x00 # constraint_set0 + constraint_set1 for CBP
        bw.write_bits(constraints, 8)
        bw.write_bits(@level_idc, 8)
        bw.write_ue(0) # sps_id
        if @profile_idc == 100
          bw.write_ue(1)      # chroma_format_idc = 4:2:0
          bw.write_ue(0)      # bit_depth_luma_minus8
          bw.write_ue(0)      # bit_depth_chroma_minus8
          bw.write_bits(0, 1) # qpprime_y_zero_transform_bypass_flag
          bw.write_bits(0, 1) # seq_scaling_matrix_present_flag
        end
        bw.write_ue(4)      # log2_max_frame_num_minus4 = 4 (8 bits)
        bw.write_ue(0)      # pic_order_cnt_type = 0
        bw.write_ue(4)      # log2_max_pic_order_cnt_lsb_minus4 = 4 (8 bits)
        bw.write_ue(1)      # max_num_ref_frames = 1
        bw.write_bits(0, 1) # gaps_in_frame_num_value_allowed_flag
        bw.write_ue(@mb_w - 1)
        bw.write_ue(@mb_h - 1)
        bw.write_bits(1, 1) # frame_mbs_only_flag
        bw.write_bits(1, 1) # direct_8x8_inference_flag

        cr = crop_right
        cb = crop_bottom
        if cr > 0 || cb > 0
          bw.write_bits(1, 1)
          bw.write_ue(0)
          bw.write_ue(cr)
          bw.write_ue(0)
          bw.write_ue(cb)
        else
          bw.write_bits(0, 1)
        end

        # VUI with timing_info
        bw.write_bits(1, 1)         # vui_parameters_present_flag
        bw.write_bits(0, 1)         # aspect_ratio_info_present_flag
        bw.write_bits(0, 1)         # overscan_info_present_flag
        bw.write_bits(0, 1)         # video_signal_type_present_flag
        bw.write_bits(0, 1)         # chroma_loc_info_present_flag
        bw.write_bits(1, 1)         # timing_info_present_flag
        bw.write_bits(1, 32)        # num_units_in_tick
        bw.write_bits(@fps * 2, 32) # time_scale
        bw.write_bits(1, 1)         # fixed_frame_rate_flag
        bw.write_bits(0, 1)         # nal_hrd_parameters_present_flag
        bw.write_bits(0, 1)         # vcl_hrd_parameters_present_flag
        bw.write_bits(0, 1)         # pic_struct_present_flag
        bw.write_bits(0, 1)         # bitstream_restriction_flag

        bw.finish_nal(Bytes[0x67_u8])
      end

      private def build_pps_nal : Bytes
        bw = NALBitWriter.new
        bw.write_ue(0) # pps_id
        bw.write_ue(0) # sps_id
        bw.write_bool(@cabac)
        bw.write_bits(0, 1) # bottom_field_pic_order_in_frame_present_flag
        bw.write_ue(0)      # num_slice_groups_minus1
        bw.write_ue(0)      # num_ref_idx_l0_default_active_minus1
        bw.write_ue(0)      # num_ref_idx_l1_default_active_minus1
        bw.write_bits(0, 1) # weighted_pred_flag
        bw.write_bits(0, 2) # weighted_bipred_idc
        bw.write_se(-6)     # pic_init_qp_minus26 (20 - 26 = -6)
        bw.write_se(0)      # pic_init_qs_minus26
        bw.write_se(0)      # chroma_qp_index_offset
        bw.write_bits(1, 1) # deblocking_filter_control_present_flag
        bw.write_bits(0, 1) # constrained_intra_pred_flag
        bw.write_bits(0, 1) # redundant_pic_cnt_present_flag
        bw.finish_nal(Bytes[0x68_u8])
      end

      private def prepend_start_code(nal : Bytes) : Bytes
        out = Bytes.new(4 + nal.size)
        out[3] = 1_u8
        out[4, nal.size].copy_from(nal)
        out
      end
    end
  end
{% end %}
