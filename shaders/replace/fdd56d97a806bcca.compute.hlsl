// fdd56d97a806bcca, compute: CS_Prop_BatchNoCull_c47eb2b0_Wrapped
//
// Hand-optimized [WaveSize(32)] replacement for Turing / Wave32 GPUs (GTX 1650 Super / GTX 1660).
//
// What the shader does:
//   Each threadgroup of 64 threads processes one prop batch (group_id -> batch_desc_off via
//   table 1 +0x00). Each active lane processes one prop instance:
//     1. Loads instance position/scale/fade data from either a dynamic heap buffer (s0 != 0,
//        stride from t255) or inline in the scene buffer (table 0 +0x0ac0, stride 64 B).
//     2. Computes distance fade alpha (optional near-fade bitmask + far-fade ramp) and culls
//        instances where invScale <= 0 or alpha <= 0.
//     3. Selects primary LOD (0..3) and optional cross-fade factor against the 4 LOD thresholds
//        and fade ranges, snapping/quantizing near 0 and 1.
//     4. Emits draw items for the primary LOD (and for LOD+1 if cross-fading), in either single-
//        pass mode or 4-cascade mode ((flags & 2) != 0).
//
// Optimizations vs. the 44 KB translated DXIL (6,326 LLVM IR lines):
//   1. Zero LDS / zero GroupMemoryBarrierWithGroupSync (uses SV_GroupIndex directly instead of
//      emulating 64-lane group index via LDS atomic + barrier).
//   2. Wave-coalesces ALL global InterlockedAdd atomics across active lanes sharing the same
//      LOD/batch (up to 32x fewer serialized L2 atomic transactions per warp on uav_batch,
//      uav_batch_counts, and uav_batch fallback counters).
//   3. Contiguous warp-allocated inst_slot turns packed instance stores into coalesced 128 B
//      cacheline writes.
//   4. Vectorized Load2/Load3/Load4 reads and 128-bit Store4 draw-item writes (4x fewer store ops).
//   5. Replaces 7x unrolled copies (28 inlined emit sites) with a single unified EmitLod helper
//      gated by WaveActiveAnyTrue(lod == k), cutting shader size ~8x and boosting SM occupancy.
//
// Interface (matches host_shader_unpromoted):
//   b0 space0: UserData (12 dwords = uint4 ud[3])
//     ud[1].x = table 0 base, ud[1].y = table 1 base, ud[1].z = base instance offset,
//     ud[2].y = USER_GROUP_BASE
//   t252 space1: table_lists, t253 space1: view_shifts, t255 space1: view_strides
//   ResourceDescriptorHeap (SM 6.6)

#include "view_heap_layout.hlsli"

cbuffer UserData : register(b0, space0)
{
    uint4 ud[3];
};

ByteAddressBuffer table_lists  : register(t252, space1);
ByteAddressBuffer view_shifts  : register(t253, space1);
ByteAddressBuffer view_strides : register(t255, space1);

static const uint MAX_BYTE = 2147483584u;

uint view_shift(uint e)
{
    return view_shifts.Load(min(e, 2097151u) << 2u);
}

uint clamp_off(uint byte_off, uint extra_bytes, uint shift)
{
    return min(byte_off, MAX_BYTE - extra_bytes - shift) + shift;
}

void resolve_srv(uint e, out ByteAddressBuffer buf, out uint shift)
{
    bool placed = (e >> 31u) != 0u;
    uint slot = min(placed ? HEAP_VIEW_SLOT : e, NULL_SLOT);
    buf = ResourceDescriptorHeap[slot];
    shift = placed ? (e << 4u) : view_shift(e);
}

void resolve_uav(uint e, out RWByteAddressBuffer buf, out uint shift)
{
    bool placed = (e >> 31u) != 0u;
    uint slot = min(e, NULL_SLOT);
    buf = ResourceDescriptorHeap[slot];
    shift = placed ? (e << 4u) : view_shift(e);
}

uint load_u1(ByteAddressBuffer buf, uint shift, uint byte_off)
{
    return buf.Load(clamp_off(byte_off, 0u, shift));
}

uint2 load_u2(ByteAddressBuffer buf, uint shift, uint byte_off)
{
    return buf.Load2(clamp_off(byte_off, 4u, shift));
}

uint3 load_u3(ByteAddressBuffer buf, uint shift, uint byte_off)
{
    return buf.Load3(clamp_off(byte_off, 8u, shift));
}

uint4 load_u4(ByteAddressBuffer buf, uint shift, uint byte_off)
{
    return buf.Load4(clamp_off(byte_off, 12u, shift));
}

// Legacy GFX10 fmul semantics: 0 * x == 0 even if x is Inf/NaN.
float mul_legacy(float a, float b)
{
    return (a == 0.0f) ? 0.0f : (a * b);
}

float eval_far_fade(float dist, float far_start, float far_end)
{
    float f_lo = min(far_start, far_end + asfloat(0xb3d6bf95u)); // far_end - 1e-7f
    if (dist >= f_lo)
    {
        return saturate(1.0f - (dist - f_lo) * rcp(far_end - f_lo));
    }
    return 1.0f;
}

// Emits draw items for one wave-uniform (target_lod, cascade) submesh range.
// PRECONDITION: All active lanes in the current Wave32 share the exact same
// group_id and target_lod, so every scalar parameter below is 100% wave-uniform.
void emit_lod(
    uint target_lod,
    uint packed_val,
    uint inst_lo16,
    uint inst_count,
    uint flags,
    uint4 s8_11,
    uint draw_args_base,
    uint fallback_base,
    uint batch_count_base,
    uint batch_start_idx,
    uint cascade_stride,
    uint4 lod_inst_base,
    uint4 lod_ranges,
    ByteAddressBuffer buf_scene,
    uint shift_scene,
    RWByteAddressBuffer uav_batch,
    uint shift_batch,
    RWByteAddressBuffer uav_global_counter,
    uint shift_global,
    RWByteAddressBuffer uav_draw_items,
    uint shift_draw_items,
    RWByteAddressBuffer uav_batch_counts,
    uint shift_counts)
{
    uint inst_buf_off = (target_lod == 0u) ? lod_inst_base.x :
                        (target_lod == 1u) ? lod_inst_base.y :
                        (target_lod == 2u) ? lod_inst_base.z : lod_inst_base.w;
    if (inst_buf_off == 0xffffffffu)
        return;

    uint lod_lo = (target_lod == 0u) ? 0u :
                  (target_lod == 1u) ? lod_ranges.x :
                  (target_lod == 2u) ? lod_ranges.y : lod_ranges.z;
    uint lod_hi = (target_lod == 0u) ? lod_ranges.x :
                  (target_lod == 1u) ? lod_ranges.y :
                  (target_lod == 2u) ? lod_ranges.z : lod_ranges.w;

    uint num_cascades = ((flags & 2u) != 0u) ? 4u : 1u;

    uint lane_count = WaveActiveCountBits(true);
    uint lane_rank  = WavePrefixCountBits(true);

    uint s8  = s8_11.x;
    uint s9  = s8_11.y;
    uint s10 = s8_11.z;
    uint s11 = s8_11.w;

    uint w1_base = (s8 & 0x7fffffffu) | ((s8 >> 10u) & 0x00200000u);
    uint w2_inst = (int(s8) > -1) ? (((inst_lo16 << 6u) + s9) >> 4u) : inst_lo16;

    [loop]
    for (uint c = 0u; c < num_cascades; ++c)
    {
        uint c_off  = c * cascade_stride;
        uint sub_lo = lod_lo + c_off;
        uint sub_hi = lod_hi + c_off;
        if (sub_hi <= sub_lo)
            continue;

        // First submesh allocates per-lane inst_slot via a single wave-coalesced atomic.
        uint inst_slot = 0u;

        [loop]
        for (uint sub = sub_lo; sub < sub_hi; ++sub)
        {
            uint global_sub    = sub + batch_start_idx;
            uint draw_args_off = draw_args_base + 4u + global_sub * 20u;

            if (sub == sub_lo)
            {
                uint base_slot = 0u;
                if (WaveIsFirstLane())
                {
                    uav_batch.InterlockedAdd(clamp_off(draw_args_off, 0u, shift_batch), lane_count, base_slot);
                }
                inst_slot = WaveReadLaneFirst(base_slot) + lane_rank;

                // Coalesced write of packed instance header to per-LOD instance list.
                uint inst_store_off = inst_buf_off + ((c * inst_count + inst_slot) << 2u);
                uav_batch.Store(clamp_off(inst_store_off, 0u, shift_batch), packed_val);
            }
            else
            {
                if (WaveIsFirstLane())
                {
                    uav_batch.InterlockedAdd(clamp_off(draw_args_off, 0u, shift_batch), lane_count);
                }
            }

            uint desc_idx = global_sub - c_off;
            if (desc_idx >= s11)
                continue;

            uint3 desc    = load_u3(buf_scene, shift_scene, s10 + desc_idx * 12u);
            uint  d0      = desc.x;
            uint  d1      = desc.y;
            uint  d2      = desc.z;
            uint  count24 = d1 & 0x00ffffffu;

            if (d0 == 0u)
            {
                if (count24 != 0u && WaveIsFirstLane())
                {
                    uint fb_off = fallback_base + (global_sub << 4u);
                    uav_batch.InterlockedAdd(clamp_off(fb_off, 0u, shift_batch), lane_count * count24);
                }
                continue;
            }

            uint batch_count_idx = batch_count_base + global_sub;

            if (d2 != 0u && WaveIsFirstLane())
            {
                uav_batch_counts.InterlockedAdd(clamp_off(batch_count_idx << 2u, 0u, shift_counts), lane_count * d2);
            }

            if (count24 == 0u)
                continue;

            uint base_item = 0u;
            if (WaveIsFirstLane())
            {
                uav_global_counter.InterlockedAdd(clamp_off(0u, 0u, shift_global), lane_count * count24, base_item);
            }
            uint item_start = WaveReadLaneFirst(base_item) + lane_rank * count24;

            uint w0 = d0 | (d2 & 0x80000000u) | ((d1 >> 24u) << 21u);
            uint w1 = w1_base | (batch_count_idx << 22u);
            uint w2 = ((batch_count_idx << 14u) & 0xff000000u) | w2_inst;
            uint w3_hi = inst_slot << 16u;

            [loop]
            for (uint j = 0u; j < count24; ++j)
            {
                uint4 item = uint4(w0, w1, w2, (j << 6u) | w3_hi);
                uav_draw_items.Store4(clamp_off((item_start + j) << 4u, 12u, shift_draw_items), item);
            }
        }
    }
}

[WaveSize(32)]
[numthreads(64, 1, 1)]
void main(uint3 gid : SV_GroupID, uint gtid : SV_GroupIndex)
{
    uint t0_list = (ud[1].x >> 5u) << 2u;
    uint t1_list = (ud[1].y >> 5u) << 2u;

    uint group_id = gid.x + ud[2].y;
    uint v0_abs   = ud[1].z + (group_id << 6u) + gtid;

    // Resolve group lookup SRV (table 1 +0x00) and scene SRV (table 0 +0x0ac0).
    ByteAddressBuffer buf_groups;
    uint shift_groups;
    resolve_srv(table_lists.Load(t1_list), buf_groups, shift_groups);

    uint batch_desc_off = load_u1(buf_groups, shift_groups, group_id << 2u);

    ByteAddressBuffer buf_scene;
    uint shift_scene;
    resolve_srv(table_lists.Load(t0_list + 344u), buf_scene, shift_scene);

    uint2 inst_range = load_u2(buf_scene, shift_scene, batch_desc_off + 60u);
    uint  inst_idx   = v0_abs - inst_range.x;
    uint  inst_count = inst_range.y;

    if (inst_idx >= inst_count)
        return;

    uint s1           = load_u1(buf_scene, shift_scene, batch_desc_off);
    uint lod_info_off = load_u1(buf_scene, shift_scene, batch_desc_off + 8u);
    uint dyn_srv_idx  = load_u1(buf_scene, shift_scene, batch_desc_off + 40u);

    uint4  cam_and_flags = load_u4(buf_scene, shift_scene, s1 + 0x108u);
    float3 cam_pos       = asfloat(cam_and_flags.xyz);
    uint   flags         = cam_and_flags.w;

    // Load per-instance position/scale/fade-height data.
    float px = 0.0f, py = 0.0f, pz = 0.0f;
    float f48 = 0.0f, f56 = 0.0f;
    uint  u60 = 0u;

    if (dyn_srv_idx != 0u)
    {
        uint dyn_slot   = dyn_srv_idx & 0x07ffffffu;
        uint dyn_stride = view_strides.Load(min(dyn_slot, 2097151u) << 2u) & 0x3fffffffu;
        uint dyn_shift  = view_shift(dyn_slot);
        ByteAddressBuffer buf_dyn = ResourceDescriptorHeap[min(dyn_slot, NULL_SLOT)];

        uint base = inst_idx * dyn_stride;
        px  = asfloat(load_u1(buf_dyn, dyn_shift, base + 12u));
        py  = asfloat(load_u1(buf_dyn, dyn_shift, base + 28u));
        uint2 d44 = load_u2(buf_dyn, dyn_shift, base + 44u);
        uint2 d56 = load_u2(buf_dyn, dyn_shift, base + 56u);
        pz  = asfloat(d44.x);
        f48 = asfloat(d44.y);
        f56 = asfloat(d56.x);
        u60 = d56.y;
    }
    else
    {
        uint inst_off = load_u1(buf_scene, shift_scene, batch_desc_off + 44u);
        if (inst_off != 0xffffffffu)
        {
            uint base = inst_off + (inst_idx << 6u);
            px  = asfloat(load_u1(buf_scene, shift_scene, base + 12u));
            py  = asfloat(load_u1(buf_scene, shift_scene, base + 28u));
            uint2 d44 = load_u2(buf_scene, shift_scene, base + 44u);
            uint2 d56 = load_u2(buf_scene, shift_scene, base + 56u);
            pz  = asfloat(d44.x);
            f48 = asfloat(d44.y);
            f56 = asfloat(d56.x);
            u60 = d56.y;
        }
    }

    float inv_scale = rcp(min(f48, f56));
    float alpha     = 1.0f;

    float3 dpos = cam_pos - float3(px, py, pz);
    float  dist = sqrt(mul_legacy(dpos.x, dpos.x) + dpos.y * dpos.y + dpos.z * dpos.z);

    if ((flags & 8u) == 0u)
    {
        uint bitmask_off   = load_u1(buf_scene, shift_scene, batch_desc_off + 52u);
        bool has_near_fade = false;
        if (bitmask_off != 0xffffffffu)
        {
            uint word_off = ((inst_idx >> 3u) & 0x1ffffffcu) + bitmask_off;
            uint mask_w   = load_u1(buf_scene, shift_scene, word_off);
            has_near_fade = (mask_w & (1u << (inst_idx & 31u))) != 0u;
        }

        float4 fade_params = asfloat(load_u4(buf_scene, shift_scene, lod_info_off + 0x58u));
        if (has_near_fade)
        {
            float near_h   = f16tof32(u60 & 0xffffu);
            float near_min = near_h * fade_params.w;
            float near_max = max(near_min + fade_params.z, near_min + asfloat(0x33d6bf95u)); // + 1e-7f
            if (dist > near_max)
            {
                alpha = eval_far_fade(dist, fade_params.x, fade_params.y);
            }
            else
            {
                alpha = saturate(mul_legacy(dist - near_min, rcp(near_max - near_min)));
            }
        }
        else
        {
            alpha = eval_far_fade(dist, fade_params.x, fade_params.y);
        }
    }

    if (!(inv_scale > 0.0f && alpha > 0.0f))
        return;

    // LOD selection and cross-fade factor.
    float4 lod_dist = asfloat(load_u4(buf_scene, shift_scene, lod_info_off + 0x48u));

    uint max_lod = 3u;
    if (!(lod_dist.w >= 0.0f))
    {
        max_lod = (lod_dist.z < 0.0f) ? ((lod_dist.y >= 0.0f) ? 1u : 0u) : 2u;
    }

    uint  lod  = max_lod;
    float fade = -1.0f;

    if (max_lod != 0u && !(lod_dist.y < 0.0f))
    {
        if (lod_dist.x >= 0.0f && lod_dist.x > dist)
        {
            lod = 0u;
            float delta = lod_dist.x - dist;
            float r0    = asfloat(load_u1(buf_scene, shift_scene, lod_info_off + 48u));
            fade = (delta < r0) ? mul_legacy(delta, rcp(r0)) : -1.0f;
        }
        else
        {
            uint  found_lod = max_lod;
            float found_d   = -1.0f;
            bool  found     = false;

            for (uint k = 1u; k < max_lod; ++k)
            {
                float dk = (k == 2u) ? lod_dist.z : ((k == 3u) ? lod_dist.w : lod_dist.y);
                if (dk >= 0.0f && dk > dist)
                {
                    found_lod = k;
                    found_d   = dk;
                    found     = true;
                    break;
                }
            }

            if (found)
            {
                lod = found_lod;
                float delta = found_d - dist;
                float r     = 0.0f;
                if (found_lod != 3u)
                {
                    float3 fade_r = asfloat(load_u3(buf_scene, shift_scene, lod_info_off + 48u));
                    r = (found_lod == 2u) ? fade_r.z : ((found_lod == 1u) ? fade_r.y : fade_r.x);
                }
                fade = (delta < r) ? mul_legacy(delta, rcp(r)) : -1.0f;
            }
        }
    }

    uint lod_flags = load_u1(buf_scene, shift_scene, lod_info_off + 0x44u);
    if ((lod_flags & 1u) != 0u && fade > -1.0f)
    {
        if (fade < 0.5f && lod < max_lod)
            lod += 1u;
        fade = -1.0f;
    }

    if (fade >= 0.0f)
    {
        if (fade < asfloat(0x3b808081u)) // 1/255
        {
            if (lod < max_lod)
                lod += 1u;
            fade = -1.0f;
        }
        else if (!(asfloat(0x3f7efeffu) >= fade)) // > 254/255
        {
            fade = -1.0f;
        }
    }

    bool  has_crossfade = (fade >= 0.0f) && (lod < max_lod);
    float primary_fade  = has_crossfade ? fade : 1.0f;

    // Resolve output UAV handles once for the entire wave.
    RWByteAddressBuffer uav_batch;
    uint shift_batch;
    resolve_uav(table_lists.Load(t0_list + 740u), uav_batch, shift_batch);

    uint3 t1_uavs = table_lists.Load3(t1_list + 4u);

    RWByteAddressBuffer uav_global_counter;
    uint shift_global;
    resolve_uav(t1_uavs.x, uav_global_counter, shift_global);

    RWByteAddressBuffer uav_draw_items;
    uint shift_draw_items;
    resolve_uav(t1_uavs.y, uav_draw_items, shift_draw_items);

    RWByteAddressBuffer uav_batch_counts;
    uint shift_counts;
    resolve_uav(t1_uavs.z, uav_batch_counts, shift_counts);

    // Load threadgroup-uniform batch emission tables once.
    uint4 lod_inst_base    = load_u4(buf_scene, shift_scene, batch_desc_off + 12u);
    uint  draw_args_base   = load_u1(buf_scene, shift_scene, batch_desc_off + 36u);
    uint4 s8_11            = load_u4(buf_scene, shift_scene, batch_desc_off + 68u);
    uint  fallback_base    = load_u1(buf_scene, shift_scene, batch_desc_off + 88u);

    uint  batch_start_idx  = load_u1(buf_scene, shift_scene, lod_info_off + 0x68u);
    uint4 lod_ranges       = load_u4(buf_scene, shift_scene, lod_info_off + 0x6cu);
    uint  cascade_stride   = load_u1(buf_scene, shift_scene, lod_info_off + 0x80u);
    uint  batch_count_base = load_u1(buf_scene, shift_scene, lod_info_off + 0x88u);

    // Pack primary instance word.
    uint  inst_lo16      = inst_idx & 0xffffu;
    uint  alpha_u8       = uint(alpha * 255.0f);
    uint  base_pack      = (alpha_u8 << 24u) | inst_lo16;

    float a_prim         = saturate(alpha + alpha) * saturate(primary_fade + primary_fade);
    uint  a_prim_bits    = (a_prim >= 0.0f) ? ((uint(a_prim * 255.0f) << 16u) & 0x00ff0000u) : 0x00ff0000u;
    uint  packed_primary = base_pack | a_prim_bits;

    // Emit primary LOD (0..3), wave-grouped by exact LOD for 100% uniform atomics.
    [loop]
    for (uint k = 0u; k < 4u; ++k)
    {
        if (WaveActiveAnyTrue(lod == k))
        {
            if (lod == k)
            {
                emit_lod(
                    k, packed_primary, inst_lo16, inst_count, flags, s8_11,
                    draw_args_base, fallback_base, batch_count_base, batch_start_idx,
                    cascade_stride, lod_inst_base, lod_ranges,
                    buf_scene, shift_scene,
                    uav_batch, shift_batch,
                    uav_global_counter, shift_global,
                    uav_draw_items, shift_draw_items,
                    uav_batch_counts, shift_counts);
            }
        }
    }

    // Emit cross-fade next LOD (lod + 1, for lod in 0..2) if any lane in the wave cross-fades.
    if (WaveActiveAnyTrue(has_crossfade))
    {
        if (has_crossfade)
        {
            float a_fade      = saturate((1.0f - primary_fade) * 2.0f) * alpha;
            uint  a_fade_bits = (a_fade >= 0.0f) ? ((uint(a_fade * 255.0f) << 16u) & 0x00ff0000u) : 0x00ff0000u;
            uint  packed_fade = base_pack | a_fade_bits;

            [loop]
            for (uint k = 0u; k < 3u; ++k)
            {
                if (WaveActiveAnyTrue(lod == k))
                {
                    if (lod == k)
                    {
                        emit_lod(
                            k + 1u, packed_fade, inst_lo16, inst_count, flags, s8_11,
                            draw_args_base, fallback_base, batch_count_base, batch_start_idx,
                            cascade_stride, lod_inst_base, lod_ranges,
                            buf_scene, shift_scene,
                            uav_batch, shift_batch,
                            uav_global_counter, shift_global,
                            uav_draw_items, shift_draw_items,
                            uav_batch_counts, shift_counts);
                    }
                }
            }
        }
    }
}
