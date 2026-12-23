# AURA 4 GB VRAM Fork (`aura-4VRAM`)

A focused fork of [AURA v1.1.6](https://github.com/nogueiraaaabb/aura/tree/aura-1.1.6) adding **automatic `< 5 GiB` VRAM tiering, D3D12MA pool sizing, compaction throttling, and 3-level texture streaming drops** so 4 GB GPUs (tested on **NVIDIA GeForce GTX 1650 SUPER 4 GB + 16 GB DDR5**) stay **under Windows' DXGI VRAM budget** instead of thrashing over PCIe.

> **Zero impact on >= 6 GB GPUs:** every memory policy change is gated behind `cardmem::small_vram()` (effective DXGI local-memory budget `< 5 GiB`).

---

## Real-World Benchmark (GTX 1650 SUPER 4 GB · Ryzen 5 7500F · 16 GB DDR5)

Tested in active gameplay at **`1280×720` · FSR Quality (`848×480` internal) · FSR 3.1.6 Frame Generation 2×** (Windows 11, NVIDIA Driver `610.88`, Series S profile):

| Metric | Stock AURA 1.1.6 | `aura-4VRAM` (`aura-1.1.6-4gb-vram`) | Improvement |
| --- | --- | --- | --- |
| **VRAM usage (`card_mb`)** | `4,243 MB` (`-1,423 MB` over budget) | **`2,860 – 3,069 MB`** | **-1.2 to -1.38 GB VRAM** |
| **DXGI Budget (`~3,132 MB`)** | Permanently OOM (WDDM paging) | **Under budget (`+121 MB` headroom)** | Zero WDDM texture thrash |
| **`Geometry` in VRAM** | `650 – 722 MB` | **`0 MB`** (L0 system RAM) | **-650+ MB VRAM freed** |
| **`Copies` in VRAM** | `609 MB` | **`394 MB`** (`~209 MB` Uploaded in L0) | **-215 MB VRAM freed** |
| **AURA mip copies / frame** | `8.7 – 38.6 ms` | **`1.17 ms`** | **~95% reduction** |
| **Frame hitches (session)** | Dozens / hundreds | **5 hitches total** | Smooth frame pacing |
| **Median GPU frame time** | `64 – 98 ms` | **`40.0 ms`** (`p90: 47.7 ms`) | **~2× faster** |
| **Base FPS (FSR Quality)** | `10 – 18 FPS` | **`23.5` median / `29.6` max (`18.5` min)** | **~47 – 59 FPS w/ FSR FG 2×** |

---

## What Changed

All changes are contained in **12 files** (`+189 / -28` lines):

1. **Explicit L1 GDDR6 vs. L0 System-RAM Tiering (`heaps.rs`, `pieces.rs`, `ownedslab.rs`, `shadow.rs`, `host.rs`, `cardmem.rs`):**
   - **Moved to L0 (`D3D12_HEAP_TYPE_CUSTOM` + `WRITE_BACK` + `MEMORY_POOL_L0`) on `< 5 GiB` GPUs:**
     - Streamed geometry tiles (`Kind::CardGeometryTiles` → `Kind::Shared` via `UpdateTileMappings`, plus non-sparse `pieces.rs` fallback).
     - CPU-uploaded copy buffers (`ownedslab` `PoolKind::Uploaded` and `shadow.rs` `uploaded_copy` > 1 MiB via `Host::uav_buffer_l0`).
   - **Kept in fast GDDR6 VRAM (L1):**
     - Render targets, depth buffers, `AliasPool`, `FedHeap`, `Streamed` textures, and GPU-written UAV buffers (`owned_copy` / `PoolKind::Owned` — keeping these in VRAM avoids >100 ms PCIe stalls in `CS_Primary_GatherCopy`).
   - **Lowered copy admission & mirror caps** (`CARD_MOST` & `WINDOW_MAPPED_MOST` capped at `256 MiB` on `< 5 GiB` GPUs; reserve floor lowered from `256 MiB` → `64 MiB`).
2. **Smaller Texture & Copy Heap Granularity (`texheap.rs`, `ownedslab.rs`):**
   - D3D12MA streamed texture pool block size reduced from `32 MiB` → **`16 MiB`** across the 5 size-segregated pools on `< 5 GiB` GPUs.
   - Reuse copy slab capacity reduced from `4 MiB` → **`2 MiB`** for faster slab reclamation.
3. **Compaction Throttling (`mips.rs`, `mips/maintenance.rs`, `texheap.rs`):**
   - Replaced aggressive `48 textures / 32 MiB` per-frame compaction under pressure with **`8 textures / 6 MiB`**, an **8-frame cooldown**, and a **`64 MiB` minimum stranded-space gate** on `< 5 GiB` GPUs, eliminating `layer: mip handles' copies` stalls.
4. **3-Level Streamed Texture Detail (`cardmem.rs`, `larp-game/src/settings.rs`, `larp-hle/src/settings.rs`):**
   - Raised `MOST_TEXTURE_DROP` from `2` → `3`, exposed **`3 levels down`** in `settings.ini` and the live **F10 → Picture → Texture detail** menu, and enabled automatic band-0 fallback on `< 5 GiB` GPUs under emergency level-4 VRAM pressure.

---

## Recommended 4 GB GPU Settings

### `settings.ini` (inside `data/<title_id>/settings.ini`)
```ini
resolution = 1280x720
upscaler = fsr
upscaler_mode = quality        # or "balanced" for even higher FPS
frame_generation = 2x
frame_generator = fsr
reflex = on
texture_detail = 3 levels down
draw_scale = 30%
crowd_density = 25%
traffic_density = 25%
grass_lod = 0.25
```

### `options.ini`
```ini
dyn_lod = 18,24,0.4,0.6
stream_budget = 700
unmap_evict = on
```

> **NVIDIA note:** Make sure the NVIDIA driver shader heap fix (`0x001abc0f = 0x40000000`) is applied (handled automatically by AURA's `nvprofile` or NVIDIA Profile Inspector), and keep at least **16 GB system RAM** so L0 geometry/upload buffers have comfortable headroom.

---

## Building From Source (Windows x64)

Requirements: Rust `1.98.1` (`x86_64-pc-windows-msvc`), MSVC build tools (`cl.exe` / `link.exe`), Windows 11 SDK (`10.0.26100.0`+), and `dxc.exe` (`DXC` env var).

```powershell
# Run unit tests for modified GPU/settings modules
cargo test -p larp-gpu -p larp-game -p larp-hle --lib -- cardmem:: texheap:: ownedslab:: maintenance:: heaps:: settings::

# Build optimized release binary (use x86-64-v3 for portable builds, or native for your own CPU)
$env:RUSTFLAGS = '-C target-cpu=x86-64-v3'
$env:AURA_BUILD_ID = '4gb-vram'
cargo build --release --locked -p larp
```

Replace `engine\aura.exe` with `target\release\aura.exe` (keep a backup of the original `aura.exe` first).

---

## Credits

Built on top of [AURA](https://github.com/nogueiraaaabb/aura) / VODKA (`larp`). No game files, assets, or proprietary SDK binaries are included in this repository.
