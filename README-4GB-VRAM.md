# AURA 4 GB & 6 GB VRAM Fork (`aura-4VRAM`)

A focused fork of [AURA v1.1.6](https://github.com/nogueiraaaabb/aura/tree/aura-1.1.6) adding **automatic 4 GB & 6 GB VRAM tiering, D3D12MA pool sizing, compaction throttling, and 3-level texture streaming drops** so 4 GB and 6 GB GPUs stay **under Windows' DXGI VRAM budget** instead of thrashing over PCIe.

> **Zero impact on >= 8 GB GPUs:** every memory policy change is gated behind `cardmem::vram_tier()`:
> - **`Small4Gb`** (`< 4.25 GiB` DXGI budget — 4 GB GPUs like GTX 1650 / 1650 Super, RX 6500 XT)
> - **`Medium6Gb`** (`4.25 – 6.25 GiB` DXGI budget — 6 GB GPUs like GTX 1660 / 1660 Super / 1660 Ti, RTX 2060 6 GB, RTX 3050 6 GB)
> - **`Normal`** (`>= 6.25 GiB` DXGI budget — 8 GB+ GPUs keep 100% upstream AURA behavior)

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

All changes are cleanly tiered by `cardmem::vram_tier()` across **12 files**:

| Policy | `Small4Gb` (`< 4.25 GiB` DXGI) | `Medium6Gb` (`4.25 – 6.25 GiB` DXGI) | `Normal` (`>= 6.25 GiB`) |
| --- | --- | --- | --- |
| **Streamed `Geometry` tiles** (`heaps.rs`, `pieces.rs`) | Always L0 (`Kind::Shared`) | Local VRAM first; spill overflow to L0 only above `target - 384 MiB` (DDR4-friendly) | Local VRAM |
| **CPU-uploaded `Copies`** (`ownedslab.rs`, `shadow.rs`) | L0 (`PoolKind::Uploaded` + `uav_buffer_l0`) | L0 (~210 MB freed, read-only) | Local VRAM |
| **GPU-written `owned_copy` UAVs** (`host.rs`, `ownedslab.rs`) | Local VRAM (avoids >100 ms PCIe stalls in `CS_Primary_GatherCopy`) | Local VRAM | Local VRAM |
| **D3D12MA texture blocks** (`texheap.rs`) | `16 MiB` (`>= 160 MiB` & `>= 25%` slack; skipped when over budget) | `16 MiB` (`>= 160 MiB` & `>= 25%` slack; skipped when over budget) | `32 / 64 / 128 MiB` |
| **Compaction slice & cooldown** (`mips.rs`, `maintenance.rs`) | `4 tex / 2 MiB`, 60-frame cooldown; paused at budget | `12 tex / 8 MiB`, 6-frame cooldown | Stock (`48 tex / 32 MiB`) |
| **GPU detile scratch arenas** (`detile_gpu.rs`) | Capped at `1` (`16 MiB`), `0` under VRAM pressure (CPU fallback) | Stock (`3` = `48 MiB`) | Stock (`3` = `48 MiB`) |
| **Reserve floor / Copy slab** (`cardmem.rs`, `ownedslab.rs`) | `64 MiB` / `2 MiB` | `128 MiB` / `4 MiB` | `256 MiB` / `4–8 MiB` |
| **`3 levels down` textures** (`settings.rs`, `cardmem.rs`) | Available + auto band-0 at level 4 | Available in F10 / `settings.ini` (optional) | Available in F10 / `settings.ini` |
| **Firefly filter (`firefly.rs`)** | `16×16` `groupshared` luma tile cache (all GPUs) | `16×16` `groupshared` luma tile cache | `16×16` `groupshared` luma tile cache |
| **`CS_Prop_BatchNoCull` (`shaders/replace/fdd56d97a806bcca.compute.hlsl`)** | Native `[WaveSize(32)]` HLSL, zero LDS, wave-coalesced atomics (`8.3 KB` vs `44.4 KB` translated) | Same | Same |

---

## Recommended Settings

### 4 GB GPUs (GTX 1650 / 1650 SUPER) — `settings.ini`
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

### 6 GB GPUs (GTX 1660 / 1660 Super / 1660 Ti / RTX 2060 6 GB) — `settings.ini`
```ini
resolution = 1920x1080
upscaler = fsr                 # or "dlss" on RTX 2060/3050 6 GB
upscaler_mode = balanced       # or "quality"
frame_generation = 2x
frame_generator = fsr
reflex = on
texture_detail = 1 level down  # or "2 levels down" if VRAM nears budget
draw_scale = 50%
crowd_density = 40%
traffic_density = 40%
grass_lod = 0.4
```

### `options.ini` (4 GB & 6 GB)
```ini
dyn_lod = 18,24,0.4,0.6
stream_budget = 700            # 4 GB: 700 | 6 GB: 1000
unmap_evict = on
```

> **APU / Ryzen G-series note (e.g. Ryzen 5 5600G + GTX 1660):** Make sure your display cable is plugged into the discrete GPU and set BIOS **UMA Frame Buffer Size** to the minimum (e.g. 64–512 MB) so the unused integrated Vega GPU does not reserve 2 GB of your 16 GB DDR4 RAM.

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
