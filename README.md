# AURA 4VRAM (`aura-4VRAM`)

> **Fork otimizado do [AURA v1.1.6](https://github.com/nogueiraaaabb/aura/tree/aura-1.1.6) para placas de vídeo NVIDIA com 4 GB e 6 GB de VRAM** (como **GTX 1650 / 1650 SUPER 4 GB** e **GTX 1660 / 1660 SUPER / 1660 Ti / RTX 2060 6 GB**).
>
> **Optimized fork of [AURA v1.1.6](https://github.com/nogueiraaaabb/aura/tree/aura-1.1.6) for 4 GB and 6 GB VRAM NVIDIA GPUs** (such as **GTX 1650 / 1650 SUPER 4 GB** and **GTX 1660 / 1660 SUPER / 1660 Ti / RTX 2060 6 GB**).

> **Download (Release mais recente / Latest Release):** [v1.2.3 — 4 GB & 6 GB VRAM Edition](https://github.com/Rafael-Lop/aura-4VRAM/releases/tag/v1.2.3)
>
> **Sem suporte / Not supported:** GTX 10xx, RX 580/570, CPUs sem AVX2 / CPUs without AVX2.
> **Placas >= 8 GB / >= 8 GB GPUs:** zero impacto — todas as políticas de VRAM são isoladas automaticamente por tier DXGI (`< 6.25 GiB`).
>
> Este repositório e seus releases **não contêm arquivos, código, saves ou cache do jogo**. / This repository and its releases contain **no game files, code, saves, or shader cache**.

---

## Português (Brasil)

### O que o `aura-4VRAM` muda em relação ao AURA v1.1.6

| Área | O que faz |
|---|---|
| **Tiers automáticos de VRAM (4 GB & 6 GB)** | Detecta automaticamente o orçamento DXGI da placa: **`Small4Gb`** (`< 4.25 GiB`) mantém geometria de streaming e cópias de upload na RAM (L0) sem estourar a VRAM; **`Medium6Gb`** (`4.25 - 6.25 GiB`) usa VRAM local primeiro e só transborda excesso para L0 (ideal para DDR4). Placas `>= 8 GB` seguem o comportamento padrão. |
| **Prioridade WDDM em camadas (`v1.2.3`)** | Usa `ID3D12Device1::SetResidencyPriority` (adaptado de Darner #1180) nos heaps duradouros, render targets, FrameGen, `FedHeap` e slabs UAV de `Copies` (`HIGH`), mantendo texturas frias de streaming em `NORMAL` e heaps L0 em `LOW` — evitando que o WDDM despeje buffers críticos de GPU pro PCIe (`LARP_RESIDENCY_PRIORITY=0` desativa). |
| **Compactação inteligente sem thrashing (`v1.2.0` + `v1.2.3`)** | Em pools de `16 MiB` (4 GB e 6 GB), ignora folga normal (`>= 160 MiB` e `>= 25%` sob orçamento) e recupera buracos presos quando acima do orçamento DXGI (`>= 128 MiB` e `>= 15%`) em fatias suaves (`8` texturas / `4 MiB`, cooldown de `20` frames em 4 GB) — sem picos em `layer: mip handles' copies`. |
| **FSR FG sem ghosting + ANR FG 2x/3x/4x com pacing corrigido (`v1.2.3`)** | Filtra resets espúrios de câmera e sanitiza jitter/motion vectors no Frame Generation (eliminando rastros em carros no FSR), adiciona suporte a **ANR FG 2x / 3x / 4x** com troca ao vivo no `F10` e corrige o pacing (`1/2`, `1/3-2/3`, `1/4-2/4-3/4`) e o `catch_up()` para jitter ultrabaixo (`0.1-1.2 ms`). |
| **Alívio de RAM para PCs de 16 GB (`v1.2.2` + `v1.2.3`)** | Remove páginas zeradas ociosas do working set sob pressão de RAM (`LARP_TRIM_EMPTY_PAGES`, economizando `~200-430 MB`), reduz heaps `ReadBack`/`Shared` para `32 MiB`, reduz `dstorage` zlib para `96 MB` e remove alocações `Vec` em `CopyDescriptors`. |
| **Alívio de VRAM no `detile_gpu` (`v1.2.0`)** | Em 4 GB, limita arenas de scratch na GPU de `3` (`48 MiB`) para `1` (`16 MiB`) normalmente e `0` sob pressão de VRAM (fallback limpo para CPU), liberando `32-48 MiB` extras de VRAM. |
| **Coalescência de loads em pixel shaders (`v1.2.1`)** | Novo passe global no tradutor de shaders (`LARP_CBV_WIDE_LOADS`, ativo por padrão) que agrupa leituras escalares consecutivas (`Load2`/`Load3`/`Load4`) dentro de blocos de 16 bytes em materiais, pedestres, folhagem e veículos (`-161` loads em `PS_DeferredPedTexturedNC`, `-159` em `PS_DeferredTextured`, `-40%` em folhagem). |
| **4 shaders nativos Turing Wave32 (`v1.2.0` + `v1.2.2`)** | Substituições HLSL SM 6.6: `CS_Prop_BatchNoCull` (`fdd56d97a806bcca`, caiu de #1 para `0` aparições no top-5) + 3 pixel shaders revividos com o fix `#2811 USER_ZERO` da NVIDIA (`43e24028d4a1faef` `PS_DeferredTextured`, `64ea0f3428db6a24` e `6539386abadf88c7` `PS_PropFoliageDeferredTo_GBuffer`). |
| **Filtro `firefly` com `groupshared`** | Cache de tile `16x16` em `groupshared` para luminância — economiza **~1.3 a 1.5 ms por frame** sem qualquer perda visual. |
| **Cursor do mouse oculto no mapa/menus no controle (`v1.2.2`)** | Esconde automaticamente a setinha do Windows ao abrir o mapa e menus jogando no controle (ignora `WM_MOUSEMOVE` sintético; reaparece ao mexer o mouse `>= 2 px` ou clicar; overlay F10 continua normal; `LARP_HIDE_PAD_CURSOR=0` desativa). |
| **Detalhe de texturas `3 levels down` + telemetria estendida** | Adiciona `3 levels down` no F10 / `settings.ini` e registra `over_budget_mb`, `copies_card_mb`, `copies_pc_mb`, `emptypages_trimmed_mb` e `residency_prio` no `card memory summary`. |
| **Compilação `x86-64-v3` (universal) + `znver3` (Ryzen Zen 3/4) com Fat LTO + PGO** | Releases prontos com Fat LTO e Profile-Guided Optimization em duas variantes: universal `x86-64-v3` (Intel e AMD AVX2) e dedicada `znver3` (Ryzen 5000/7000). |

### Resultados reais medidos

#### GTX 1650 SUPER 4 GB · Ryzen 5 7500F · 16 GB DDR5 (`1280x720` FSR Quality + FSR FG 2x — `v1.2.3`)
| Métrica | AURA v1.1.6 padrão | `aura-4VRAM` `v1.2.3` | Ganho |
|---|---|---|---|
| **Frame mediano (estrada / costa / cidade)** | `55-100 ms` (travando) | **`38.5-42.2 ms` (`47-52 FPS` FG, até `59 FPS` no mar)** | **~2x mais rápido** |
| **Jitter de pacing (FSR FG 2x)** | alto / irregular | **`0.3 ms` em 30 FPS (piso `0.1 ms`) / `1.1 ms` geral** | **Pacing cravado** |
| **VRAM típica em jogo** | estourando `3.500-4.100 MB` | **`2.950-3.050 MB`** (`0` estouros por longos trechos) | **-500 a -1.000 MB** |
| **`materiais/geometria`** | `15.16+ ms` | **`11.7 ms` (suave) / `12.6 ms` geral** | **`-2.5 a -3.5 ms`** |
| **Ghosting / rastros em carros (FSR FG)** | forte em movimento | **Eliminado** (filtro de reset + sanitização de MVs) | **Imagem limpa** |
| **`CS_Prop_BatchNoCull`** | `2.4-5.4 ms` (pico `10.7 ms`) | **`0` aparições no top-5** | **Eliminado** |

#### GTX 1660 6 GB · Ryzen 5 5600G · 16 GB DDR4 (`1920x1080` FSR Balanced + FSR/ANR FG 2x)
- **GPU mediana:** `44.2 ms` -> **`35.9 ms` (`-8.3 ms`!)** com `0` estouros de VRAM e **`-427 MB`** de RAM economizados via `emptypages`.
- **Suporte completo a ANR FG 2x/3x/4x** com pacing corrigido e troca ao vivo no F10.

### Como instalar (arrastar e soltar)
1. Tenha o **AURA v1.1.6** instalado e configurado com o seu jogo.
2. Feche o jogo e o launcher do AURA.
3. Baixe em [Releases](https://github.com/Rafael-Lop/aura-4VRAM/releases):
   - **`aura-v1.2.3-4gb-6gb-universal.zip`** (qualquer CPU moderna Intel/AMD com AVX2) **ou**
   - **`aura-v1.2.3-znver3-4gb-6gb.zip`** (otimizado especificamente para AMD Ryzen 5000/7000 Zen 3/Zen 4).
4. Extraia e arraste a pasta **`engine`** para dentro da sua pasta **`AURA`** (substituindo `engine\aura.exe` e adicionando os 4 `.dxil` em `engine\shader-replace\`).

### Configurações recomendadas (`data\7952987A\settings.ini`)

<details>
<summary><b>GTX 1650 / 1650 SUPER 4 GB</b></summary>

```ini
resolution = 1280x720
upscaler = fsr
upscaler_mode = quality
frame_generation = 2x
frame_generator = fsr
reflex = on
local_exposure = off
texture_detail = 3 levels down
draw_scale = 30%
crowd_density = 25%
traffic_density = 25%
grass_lod = 0.25

[untested]
hair_simulation_quality = low
hair_gpu_memory_budget = low
fur_display_quality = low
tessellation = low
pom_quality = low
tree_tessellation_enabled = off
vehicle_max_texture_quality = low
weapon_max_texture_quality = low
```
No `options.ini`: `stream_budget = 500`
</details>

<details>
<summary><b>GTX 1660 / 1660 SUPER / 1660 Ti / RTX 2060 6 GB</b></summary>

```ini
resolution = 1920x1080
upscaler = fsr
upscaler_mode = balanced       # ou "performance" para mais FPS
frame_generation = 2x
frame_generator = fsr
reflex = off
local_exposure = off
texture_detail = 2 levels down
draw_scale = 40%
crowd_density = 25%
traffic_density = 25%
grass_lod = 0.25
```
No `options.ini`: `stream_budget = 1000` (ou `700` se o PC tiver pouca RAM livre)
</details>

### Clima dinâmico e chuva (Opcional)
Na build `1.0.2.1` o clima costuma ficar travado em sol no Capítulo 1 e muitos presets de chuva são secos:
- **Recomendado (mod de 1 DLL, sem ViceHook/menu):** baixe a release mais recente de **[VarIable-Weather-Everywhere](https://github.com/Adstar123/VarIable-Weather-Everywhere/releases)** (`v0.2.4+`) e copie `VarIableWeather.dll` + `VarIableWeather.ini` para a pasta `AURA\mods\` (crie a pasta se não existir).
  - Para ativar/desativar sem apagar os arquivos, mude `enabled = 1` ou `enabled = 0` no `VarIableWeather.ini` (mantenha `LARP_WEATHER_FIX` desligado, padrão no AURA).
  - Para deixar as gotas mais visíveis: ligue `F10 > Picture > Rain fix = on` (compatível com o mod) e use `particle_quality = medium` no `settings.ini`.
- **Sem mod externo:** basta ligar `F10 > Picture > Rain fix = on` para corrigir os presets secos mantendo o ciclo nativo do jogo.

---

## English

### What `aura-4VRAM` adds on top of AURA v1.1.6

| Area | What it does |
|---|---|
| **Automatic 4 GB & 6 GB VRAM tiers** | Detects Windows' DXGI budget automatically: **`Small4Gb`** (`< 4.25 GiB`) places streamed Geometry and CPU-uploaded Copies in L0 system RAM; **`Medium6Gb`** (`4.25 - 6.25 GiB`) keeps Geometry in fast VRAM while headroom exists and spills only overflow to L0. GPUs with `>= 8 GB` stay 100% stock. |
| **Tiered WDDM residency priority (`v1.2.3`)** | Uses `ID3D12Device1::SetResidencyPriority` (adapted from Darner #1180) on long-lived heaps, render targets, FrameGen surfaces, `FedHeap`, and GPU-written `Copies` UAV slabs (`HIGH`), leaving cold streamed textures `NORMAL` and L0 heaps `LOW` (`LARP_RESIDENCY_PRIORITY=0` disables). |
| **Smart compaction without thrashing (`v1.2.0` + `v1.2.3`)** | Skips normal multi-pool slack (`>= 160 MiB` and `>= 25%` under budget) and gently recovers stranded holes when over the DXGI budget (`>= 128 MiB` and `>= 15%`, `8` tex / `4 MiB` with 20-frame cooldown on 4 GB). |
| **Ghosting-free FSR FG + ANR FG 2x/3x/4x pacing (`v1.2.3`)** | Filters spurious camera resets and sanitizes jitter/motion vectors (eliminating car ghosting in FSR FG), adds live-switchable **ANR FG 2x / 3x / 4x**, and fixes multi-frame `schedule_waiting()` / `catch_up()` / `Cadence::permit()` pacing (`0.1-1.2 ms` jitter). |
| **16 GB system RAM relief (`v1.2.2` + `v1.2.3`)** | Trims zero-only idle title heap pages from the working set under RAM pressure (`LARP_TRIM_EMPTY_PAGES`, saving `~200-430 MB`), shrinks `ReadBack`/`Shared` heaps to `32 MiB`, lowers `dstorage` zlib cache to `96 MB`, and eliminates per-call `Vec` allocations in `CopyDescriptors`. |
| **`detile_gpu` VRAM cap (`v1.2.0`)** | Caps `Small4Gb` GPU detile scratch to `1` arena (`16 MiB`) normally and `0` under VRAM pressure (clean CPU offload), freeing `32-48 MiB` VRAM. |
| **Global 16B pixel-shader struct load coalescing (`v1.2.1`)** | `LARP_CBV_WIDE_LOADS` (default on) merges contiguous scalar SRV struct loads into `Load2`/`Load3`/`Load4` inside 16-byte blocks (`-161` loads in `PS_DeferredPedTexturedNC`, `-159` in `PS_DeferredTextured`, `-40%` in foliage). |
| **4 native Turing Wave32 shader replacements (`v1.2.0` + `v1.2.2`)** | Hand-written SM 6.6 HLSL: `CS_Prop_BatchNoCull` (`fdd56d97a806bcca`, `0` top-5 appearances) + 3 pixel shaders revived with the `#2811` NVIDIA `USER_ZERO` dynamic row fix (`43e24028d4a1faef`, `64ea0f3428db6a24`, `6539386abadf88c7`). |
| **`groupshared` firefly filter** | `16x16` shared-memory luma tile cache saves **~1.3-1.5 ms/frame** with identical visuals. |
| **Gamepad auto-hide mouse cursor (`v1.2.2`)** | Automatically hides the Windows cursor on Map & Menus while using a gamepad (ignores synthetic `WM_MOUSEMOVE`, unhides on `>= 2 px` real mouse movement or click; F10 overlay untouched; `LARP_HIDE_PAD_CURSOR=0` disables). |
| **`3 levels down` texture detail + extended telemetry** | Exposes a 3-level streaming drop in F10 / `settings.ini` and logs `over_budget_mb`, `copies_card_mb`, `copies_pc_mb`, `emptypages_trimmed_mb`, and `residency_prio` in `card memory summary`. |
| **Universal `x86-64-v3` & dedicated `znver3` Fat LTO + PGO builds** | Pre-built binaries optimized with Fat LTO + PGO for all modern AVX2 CPUs (`x86-64-v3`) and specifically for AMD Ryzen Zen 3/4 (`znver3`). |

### Install (drag & drop)
1. Start from a working **AURA v1.1.6** installation.
2. Close the game and the AURA launcher.
3. Download **`aura-v1.2.3-4gb-6gb-universal.zip`** (or **`aura-v1.2.3-znver3-4gb-6gb.zip`** for Ryzen 5000/7000) from [Releases](https://github.com/Rafael-Lop/aura-4VRAM/releases).
4. Extract and drop the **`engine`** folder into your **`AURA`** directory (replacing `engine\aura.exe` and adding the 4 `.dxil` files under `engine\shader-replace\`).

For deep technical details and build instructions, see [README-4GB-VRAM.md](README-4GB-VRAM.md).

### Dynamic weather & rain (Optional)
Build `1.0.2.1` stays mostly sunny in Chapter 1 and ships dry precipitation presets on several rain types:
- **Recommended (single-DLL mod, no ViceHook needed):** download the latest release of **[VarIable-Weather-Everywhere](https://github.com/Adstar123/VarIable-Weather-Everywhere/releases)** (`v0.2.4+`) and drop `VarIableWeather.dll` + `VarIableWeather.ini` into `AURA\mods\` (toggle via `enabled = 1` / `0` in `VarIableWeather.ini`; keep `LARP_WEATHER_FIX` off, which is AURA's default). You can also enable `F10 > Picture > Rain fix = on` alongside it and raise `particle_quality = medium` for more visible rain streaks.
- **Built-in only (no external mod):** toggle `F10 > Picture > Rain fix = on` to fix dry presets while keeping the vanilla cycle.

---

## Credits & License / Créditos e Licença

- Built on **[AURA v1.1.6](https://github.com/nogueiraaaabb/aura)**, **[VODKA](https://git.gtahub.st/skuza/vodka)**, and **[larp](https://github.com/larpcity/larp)**.
- This project is independent and not affiliated with any game developer or publisher.
- Licensed under **[GPL-3.0-or-later](LICENSE)**.
