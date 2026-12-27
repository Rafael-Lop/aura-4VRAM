# AURA 4VRAM (`aura-4VRAM`)

> **Fork otimizado do [AURA v1.1.6](https://github.com/nogueiraaaabb/aura/tree/aura-1.1.6) para placas de vídeo NVIDIA com 4 GB e 6 GB de VRAM** (como **GTX 1650 / 1650 SUPER 4 GB** e **GTX 1660 / 1660 SUPER / 1660 Ti / RTX 2060 6 GB**).
>
> **Optimized fork of [AURA v1.1.6](https://github.com/nogueiraaaabb/aura/tree/aura-1.1.6) for 4 GB and 6 GB VRAM NVIDIA GPUs** (such as **GTX 1650 / 1650 SUPER 4 GB** and **GTX 1660 / 1660 SUPER / 1660 Ti / RTX 2060 6 GB**).

> **Download (Release mais recente / Latest Release):** [v1.2.0 — 4 GB & 6 GB VRAM Edition](https://github.com/Rafael-Lop/aura-4VRAM/releases/tag/v1.2.0)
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
| **Tiers automáticos de VRAM (4 GB & 6 GB)** | Detecta automaticamente o orçamento DXGI da placa: **`Small4Gb`** (`< 4.25 GiB`) mantém geometria de streaming e cópias de upload na RAM (L0) sem estourar a VRAM; **`Medium6Gb`** (`4.25 – 6.25 GiB`) usa VRAM local primeiro e só transborda excesso para L0 (ideal para DDR4). Placas `>= 8 GB` seguem o comportamento padrão. |
| **Fim do thrashing de compactação (`v1.2.0`)** | Em pools de `16 MiB` (4 GB e 6 GB), exige fragmentação real (`>= 160 MiB` livres e `>= 25%` do heap), pausa compactação ao atingir o limite de VRAM e usa fatias suaves (`4` texturas / `2 MiB`, cooldown de `60` frames em 4 GB) — eliminando picos de `20–55 ms` em `layer: mip handles' copies`. |
| **Alívio de VRAM no `detile_gpu` (`v1.2.0`)** | Em 4 GB, limita arenas de scratch na GPU de `3` (`48 MiB`) para `1` (`16 MiB`) normalmente e `0` sob pressão de VRAM (fallback limpo para CPU), liberando `32–48 MiB` extras de VRAM. |
| **Filtro `firefly` com `groupshared`** | Cache de tile `16×16` em `groupshared` para luminância — economiza **~1.3 a 1.5 ms por frame** sem qualquer perda visual. |
| **Shader nativo Wave32 (`CS_Prop_BatchNoCull`)** | Substituição HLSL SM 6.6 (`shaders/replace/fdd56d97a806bcca.compute.hlsl`, `8.3 KB` vs `44.4 KB` traduzido), sem `groupshared`/barreiras e com atômicos coalescidos por warp — caiu de #1 shader mais pesado (`2.4–5.4 ms`, pico `10.7 ms`) para **`0` aparições** no top-5. |
| **Detalhe de texturas `3 levels down`** | Adiciona a opção `3 levels down` no menu F10 e no `settings.ini` para manter GPUs de 4 GB confortavelmente abaixo do limite DXGI do Windows. |
| **Compilação universal `x86-64-v3` + Fat LTO + PGO** | Binário único otimizado com Fat LTO e Profile-Guided Optimization, compatível com Ryzen Zen 3 (5600G), Zen 4 (7500F) e Intel modernos com AVX2. |

### Resultados reais medidos

#### GTX 1650 SUPER 4 GB · Ryzen 5 7500F · 16 GB DDR5 (`1280×720` FSR Quality + FSR FG 2×)
| Métrica | AURA v1.1.6 padrão | `aura-4VRAM` `v1.2.0` | Ganho |
|---|---|---|---|
| **VRAM em uso (`card_mb`)** | `4.243 MB` (estourando no PCIe) | **`3.064 MB` mediano** (`< 3.173 MB` budget) | **-1.2 GB VRAM** |
| **`layer: mip handles' copies`** | `14.24 ms` média / `55.4 ms` pico | **`1.25 ms` média / `2.4 ms` pico** | **Pico 23× menor** |
| **Compactação / sessão** | `12.499` texturas (`1.554 MB`) | **`176` texturas (`4.0 MB`)** | **-99.7% thrashing** |
| **Travamentos de GPU (`gpu_wait`)** | Picos de `100–248 ms` | **`0.0 ms`** (frame máx `60.0 ms`) | **Zero stutter de GPU** |
| **`CS_Prop_BatchNoCull`** | `2.4–5.4 ms` (pico `10.7 ms`) | **`0` aparições no top-5** | **Eliminado** |
| **Desempenho na cidade** | `10–18 FPS` base (travando) | **`~45 FPS` com FG** (picos `54+ FPS`, liso) | **~2× mais rápido e estável** |

#### GTX 1660 6 GB · Ryzen 5 5600G · 16 GB DDR4 (`1920×1080` FSR + FSR FG 2×)
- **`0 / 129` estouros de VRAM** em 85 minutos de gameplay (`4.301 MB` mediano / `4.717 MB` pico de `5.102 MB`).

### Como instalar (arrastar e soltar)
1. Tenha o **AURA v1.1.6** instalado e configurado com o seu jogo.
2. Feche o jogo e o launcher do AURA.
3. Baixe **`aura-v1.1.6-4gb-6gb-v6-universal.zip`** em [Releases](https://github.com/Rafael-Lop/aura-4VRAM/releases).
4. Extraia e arraste a pasta **`engine`** para dentro da sua pasta **`AURA`** (substituindo `engine\aura.exe` e adicionando `engine\shader-replace\fdd56d97a806bcca.compute.dxil`).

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
```
No `options.ini`: `stream_budget = 500`
</details>

<details>
<summary><b>GTX 1660 / 1660 SUPER / 1660 Ti / RTX 2060 6 GB</b></summary>

```ini
resolution = 1920x1080
upscaler = fsr
upscaler_mode = performance    # ou "balanced" para mais nitidez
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

---

## English

### What `aura-4VRAM` adds on top of AURA v1.1.6

| Area | What it does |
|---|---|
| **Automatic 4 GB & 6 GB VRAM tiers** | Detects Windows' DXGI budget automatically: **`Small4Gb`** (`< 4.25 GiB`) places streamed Geometry and CPU-uploaded Copies in L0 system RAM; **`Medium6Gb`** (`4.25 – 6.25 GiB`) keeps Geometry in fast VRAM while headroom exists and spills only overflow to L0. GPUs with `>= 8 GB` stay 100% stock. |
| **Compaction thrashing fix (`v1.2.0`)** | Requires genuine fragmentation (`>= 160 MiB` free and `>= 25%` slack) on `16 MiB` pools, pauses compaction when over DXGI budget, and uses tiny cooldown-throttled slices (`4` tex / `2 MiB`, 60-frame cooldown on 4 GB) — cutting `layer: mip handles' copies` from `14.24 ms` (max `55.4 ms`) to **`1.25 ms` (max `2.4 ms`)**. |
| **`detile_gpu` VRAM cap (`v1.2.0`)** | Caps `Small4Gb` GPU detile scratch to `1` arena (`16 MiB`) normally and `0` under VRAM pressure (clean CPU offload), freeing `32–48 MiB` VRAM. |
| **`groupshared` firefly filter** | `16×16` shared-memory luma tile cache saves **~1.3–1.5 ms/frame** with identical visuals. |
| **Native Wave32 `CS_Prop_BatchNoCull`** | Hand-written SM 6.6 HLSL (`shaders/replace/fdd56d97a806bcca.compute.hlsl`, `8.3 KB` vs `44.4 KB` translated), zero LDS/barriers, warp-coalesced atomics — dropped from #1 pass (`2.4–5.4 ms`, max `10.7 ms`) to **`0` top-5 appearances**. |
| **`3 levels down` texture detail** | Exposes a 3-level streaming drop in F10 / `settings.ini` to keep 4 GB cards cleanly under budget. |
| **Universal `x86-64-v3` + Fat LTO + PGO build** | Single optimized binary for Zen 3, Zen 4, and modern AVX2 Intel CPUs. |

### Install (drag & drop)
1. Start from a working **AURA v1.1.6** installation.
2. Close the game and the AURA launcher.
3. Download **`aura-v1.1.6-4gb-6gb-v6-universal.zip`** from [Releases](https://github.com/Rafael-Lop/aura-4VRAM/releases).
4. Extract and drop the **`engine`** folder into your **`AURA`** directory (replacing `engine\aura.exe` and adding `engine\shader-replace\fdd56d97a806bcca.compute.dxil`).

For deep technical details and build instructions, see [README-4GB-VRAM.md](README-4GB-VRAM.md).

---

## Credits & License / Créditos e Licença

- Built on **[AURA v1.1.6](https://github.com/nogueiraaaabb/aura)**, **[VODKA](https://git.gtahub.st/skuza/vodka)**, and **[larp](https://github.com/larpcity/larp)**.
- This project is independent and not affiliated with any game developer or publisher.
- Licensed under **[GPL-3.0-or-later](LICENSE)**.
