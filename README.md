# AURA 4VRAM (`aura-4VRAM`)

> **Fork otimizado do [AURA v1.1.6](https://github.com/nogueiraaaabb/aura/tree/aura-1.1.6) para placas de vídeo NVIDIA com 4 GB e 6 GB de VRAM** (como **GTX 1650 / 1650 SUPER 4 GB** e **GTX 1660 / 1660 SUPER / 1660 Ti / RTX 2060 6 GB**).
>
> **Optimized fork of [AURA v1.1.6](https://github.com/nogueiraaaabb/aura/tree/aura-1.1.6) for 4 GB and 6 GB VRAM NVIDIA GPUs** (such as **GTX 1650 / 1650 SUPER 4 GB** and **GTX 1660 / 1660 SUPER / 1660 Ti / RTX 2060 6 GB**).

> **Download (Release mais recente / Latest Release):** [v1.2.2 — 4 GB & 6 GB VRAM Edition](https://github.com/Rafael-Lop/aura-4VRAM/releases/tag/v1.2.2)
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
| **Fim do thrashing de compactação (`v1.2.0`)** | Em pools de `16 MiB` (4 GB e 6 GB), exige fragmentação real (`>= 160 MiB` livres e `>= 25%` do heap), pausa compactação ao atingir o limite de VRAM e usa fatias suaves (`4` texturas / `2 MiB`, cooldown de `60` frames em 4 GB) — eliminando picos de `20-55 ms` em `layer: mip handles' copies`. |
| **Alívio de VRAM no `detile_gpu` (`v1.2.0`)** | Em 4 GB, limita arenas de scratch na GPU de `3` (`48 MiB`) para `1` (`16 MiB`) normalmente e `0` sob pressão de VRAM (fallback limpo para CPU), liberando `32-48 MiB` extras de VRAM. |
| **Coalescência de loads em pixel shaders (`v1.2.1`)** | Novo passe global no tradutor de shaders (`LARP_CBV_WIDE_LOADS`, ativo por padrão) que agrupa leituras escalares consecutivas (`Load2`/`Load3`/`Load4`) dentro de blocos de 16 bytes em materiais, pedestres, folhagem e veículos (`-161` loads em `PS_DeferredPedTexturedNC`, `-159` em `PS_DeferredTextured`, `-40%` em folhagem). |
| **4 shaders nativos Turing Wave32 (`v1.2.0` + `v1.2.2`)** | Substituições HLSL SM 6.6: `CS_Prop_BatchNoCull` (`fdd56d97a806bcca`, caiu de #1 para `0` aparições no top-5) + 3 pixel shaders revividos com o fix `#2811 USER_ZERO` da NVIDIA (`43e24028d4a1faef` `PS_DeferredTextured`, `64ea0f3428db6a24` e `6539386abadf88c7` `PS_PropFoliageDeferredTo_GBuffer`). |
| **Filtro `firefly` com `groupshared`** | Cache de tile `16x16` em `groupshared` para luminância — economiza **~1.3 a 1.5 ms por frame** sem qualquer perda visual. |
| **Cursor do mouse oculto no mapa/menus no controle (`v1.2.2`)** | Esconde automaticamente a setinha do Windows ao abrir o mapa e menus jogando no controle (ignora `WM_MOUSEMOVE` sintético; reaparece ao mexer o mouse `>= 2 px` ou clicar; overlay F10 continua normal; `LARP_HIDE_PAD_CURSOR=0` desativa). |
| **Alívio de `-96 MB` de RAM em PCs de 16 GB (`v1.2.2`)** | Reduz o cache `dstorage` zlib de `192 MB` para `96 MB` em sistemas com 16 GB de RAM (sem impacto em 24 GB+). |
| **Detalhe de texturas `3 levels down`** | Adiciona a opção `3 levels down` no menu F10 e no `settings.ini` para manter GPUs de 4 GB confortavelmente abaixo do limite DXGI do Windows. |
| **Compilação `x86-64-v3` (universal) + `znver3` (Ryzen Zen 3/4) com Fat LTO + PGO** | Releases prontos com Fat LTO e Profile-Guided Optimization em duas variantes: universal `x86-64-v3` (Intel e AMD AVX2) e dedicada `znver3` (Ryzen 5000/7000). |

### Resultados reais medidos

#### GTX 1650 SUPER 4 GB · Ryzen 5 7500F · 16 GB DDR5 (`1280x720` FSR Quality + FSR FG 2x — sessão de 1h38min na `v1.2.2`)
| Métrica | AURA v1.1.6 padrão | `aura-4VRAM` `v1.2.2` | Ganho |
|---|---|---|---|
| **Frame mediano (1h38min)** | `55-100 ms` (travando) | **`42.1 ms` (`23.8` base / `47.5 FPS` FG)** | **~2x mais rápido** |
| **Áreas abertas / mar (`p10`)** | instável | **`33.8 ms` (`29.6` base / `59.2 FPS` FG)** | **Cravado nos 30 base / 60 FG** |
| **Congelamentos `>= 500 ms`** | frequentes (`100-3000+ ms`) | **`0` em 1h38min** (maior engasgo: **`181 ms`**) | **Zero travadas longas** |
| **`materiais/geometria`** | `15.16+ ms` | **`12.12 ms` média (`11.75 ms` med)** | **`-3.0+ ms`** |
| **Compactação / `no_room`** | `12.499` texturas (`1.554 MB`) | **`84` texturas (`2.0 MB`), `no_room=0`** | **-99.8% thrashing** |
| **`CS_Prop_BatchNoCull`** | `2.4-5.4 ms` (pico `10.7 ms`) | **`0 / 1130` janelas no top-5** | **Eliminado** |

#### GTX 1660 6 GB · Ryzen 5 5600G · 16 GB DDR4 (`1920x1080` FSR Balanced + FSR FG 2x — sessão de 2h48min na `v1.2.1`)
- **Frame mediano:** `48.7 ms` (`41.1 FPS` FG) -> **`42.3 ms` (`47.3 FPS` FG, +15%)**.
- **GPU média:** `44.2 ms` -> **`37.9 ms` (`-6.3 ms`)**; `materiais/geometria`: `11.58 ms` -> **`9.16 ms` (`-2.42 ms`)**.
- **`0 / 419` estouros de VRAM** em 2h48min de gameplay contínuo.

### Como instalar (arrastar e soltar)
1. Tenha o **AURA v1.1.6** instalado e configurado com o seu jogo.
2. Feche o jogo e o launcher do AURA.
3. Baixe em [Releases](https://github.com/Rafael-Lop/aura-4VRAM/releases):
   - **`aura-v1.2.2-4gb-6gb-universal.zip`** (qualquer CPU moderna Intel/AMD com AVX2) **ou**
   - **`aura-v1.2.2-znver3-4gb-6gb.zip`** (otimizado especificamente para AMD Ryzen 5000/7000 Zen 3/Zen 4).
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

---

## English

### What `aura-4VRAM` adds on top of AURA v1.1.6

| Area | What it does |
|---|---|
| **Automatic 4 GB & 6 GB VRAM tiers** | Detects Windows' DXGI budget automatically: **`Small4Gb`** (`< 4.25 GiB`) places streamed Geometry and CPU-uploaded Copies in L0 system RAM; **`Medium6Gb`** (`4.25 - 6.25 GiB`) keeps Geometry in fast VRAM while headroom exists and spills only overflow to L0. GPUs with `>= 8 GB` stay 100% stock. |
| **Compaction thrashing fix (`v1.2.0`)** | Requires genuine fragmentation (`>= 160 MiB` free and `>= 25%` slack) on `16 MiB` pools, pauses compaction when over DXGI budget, and uses tiny cooldown-throttled slices (`4` tex / `2 MiB`, 60-frame cooldown on 4 GB). |
| **`detile_gpu` VRAM cap (`v1.2.0`)** | Caps `Small4Gb` GPU detile scratch to `1` arena (`16 MiB`) normally and `0` under VRAM pressure (clean CPU offload), freeing `32-48 MiB` VRAM. |
| **Global 16B pixel-shader struct load coalescing (`v1.2.1`)** | `LARP_CBV_WIDE_LOADS` (default on) merges contiguous scalar SRV struct loads into `Load2`/`Load3`/`Load4` inside 16-byte blocks (`-161` loads in `PS_DeferredPedTexturedNC`, `-159` in `PS_DeferredTextured`, `-40%` in foliage). |
| **4 native Turing Wave32 shader replacements (`v1.2.0` + `v1.2.2`)** | Hand-written SM 6.6 HLSL: `CS_Prop_BatchNoCull` (`fdd56d97a806bcca`, `0 / 1130` top-5 appearances) + 3 pixel shaders revived with the `#2811` NVIDIA `USER_ZERO` dynamic row fix (`43e24028d4a1faef`, `64ea0f3428db6a24`, `6539386abadf88c7`). |
| **`groupshared` firefly filter** | `16x16` shared-memory luma tile cache saves **~1.3-1.5 ms/frame** with identical visuals. |
| **Gamepad auto-hide mouse cursor (`v1.2.2`)** | Automatically hides the Windows cursor on Map & Menus while using a gamepad (ignores synthetic `WM_MOUSEMOVE`, unhides on `>= 2 px` real mouse movement or click; F10 overlay untouched; `LARP_HIDE_PAD_CURSOR=0` disables). |
| **`-96 MB` 16 GB RAM relief (`v1.2.2`)** | Lowers `dstorage` zlib working set from `192 MB` to `96 MB` on 16 GB RAM systems (unchanged on 24 GB+). |
| **`3 levels down` texture detail** | Exposes a 3-level streaming drop in F10 / `settings.ini` to keep 4 GB cards cleanly under budget. |
| **Universal `x86-64-v3` & dedicated `znver3` Fat LTO + PGO builds** | Pre-built binaries optimized with Fat LTO + PGO for all modern AVX2 CPUs (`x86-64-v3`) and specifically for AMD Ryzen Zen 3/4 (`znver3`). |

### Install (drag & drop)
1. Start from a working **AURA v1.1.6** installation.
2. Close the game and the AURA launcher.
3. Download **`aura-v1.2.2-4gb-6gb-universal.zip`** (or **`aura-v1.2.2-znver3-4gb-6gb.zip`** for Ryzen 5000/7000) from [Releases](https://github.com/Rafael-Lop/aura-4VRAM/releases).
4. Extract and drop the **`engine`** folder into your **`AURA`** directory (replacing `engine\aura.exe` and adding the 4 `.dxil` files under `engine\shader-replace\`).

For deep technical details and build instructions, see [README-4GB-VRAM.md](README-4GB-VRAM.md).

---

## Credits & License / Créditos e Licença

- Built on **[AURA v1.1.6](https://github.com/nogueiraaaabb/aura)**, **[VODKA](https://git.gtahub.st/skuza/vodka)**, and **[larp](https://github.com/larpcity/larp)**.
- This project is independent and not affiliated with any game developer or publisher.
- Licensed under **[GPL-3.0-or-later](LICENSE)**.
