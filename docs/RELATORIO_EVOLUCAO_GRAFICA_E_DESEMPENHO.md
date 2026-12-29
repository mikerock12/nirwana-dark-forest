# Relatório Técnico — Evolução Gráfica e Desempenho · Nirwana: Dark Forest

- **Produto:** Nirwana: Dark Forest (Smells Like Tech)
- **Engine / Renderer:** Godot `4.7.2-stable`, GDScript, `gl_compatibility` (GLES3 / ANGLE)
- **Versão de referência (A):** commit `53f94611173625d217ff1df1b5f10cd6a537e744` (`v1.0.12`), preservada em `.work/baseline-A`
- **Ambiente medido (Windows):** Intel Core i5-6500 (4C/4T @ 3,20 GHz), 16 GB RAM, Intel HD Graphics 530 (Direct3D11 via ANGLE, driver `26.20.100.7262`)
- **Status do Reel:** adiado conforme solicitação do usuário (scripts reproduzíveis e locução pt-BR preservados em `.work/evidencias-reel/` para execução futura)

---

## 1. Resumo Executivo dos Resultados Comprovados (A vs B)

Todos os números abaixo foram coletados **sem gravador ativo**, sem `--fixed-fps`, com a mesma instrumentação (`tests/performance_qa.gd` v2.1-n1), no mesmo hardware e perfil (`medium`, `1280×720`, `vsync=0`, `seed=7419`, percurso determinístico N1a + N1b + N1c de **60 s** após **15 s** de aquecimento), em **3 pares alternados (A/B, B/A, A/B)**.

| Métrica | Mediana A (`53f9461`) | Mediana B (Atualizada) | Ganho | Pares | Critério Editorial (Sec. 5.2) |
|---|---:|---:|---:|:---:|:---:|
| **Frame time p95** | **47,50 ms** | **34,67 ms** | **−27,0%** | **3/3** | **Aprovado** |
| **Frame time p99** | **79,43 ms** | **49,46 ms** | **−37,7%** | **3/3** | **Aprovado** |
| **Draw calls médios** | **463,3** | **263,1** | **−43,2%** | **3/3** | **Aprovado** |
| **Draw calls pico** | **839** | **368** | **−56,1%** | **3/3** | **Aprovado** |
| **Triângulos médios** | **217.377** | **143.137** | **−34,1%** | **3/3** | **Aprovado** |
| **VRAM pico** | **126,99 MB** | **99,75 MB** | **−21,4%** | **3/3** | **Aprovado** |
| **Memória estática** | **118,58 MB** | **107,93 MB** | **−9,0%** | **3/3** | **Aprovado** |
| **Nós na árvore** | **9.181** | **5.776** | **−37,1%** | **3/3** | **Aprovado** |
| FPS médio observado | 32,33 FPS | 37,85 FPS | +17,1% | 3/3 | Variância A (6,52) > delta (5,52) |
| Frame time p50 | 28,85 ms | 25,81 ms | −10,5% | 3/3 | Variância A (6,52) > delta (3,04) |
| Quadros > 33,33 ms | 454 | 170 | −62,6% | 3/3 | Variância A alta entre runs |
| Quadros > 50 ms | 44 | 22 | −50,0% | 3/3 | Variância A alta entre runs |
| Tempo de carga (frio → quente) | 4.983 ms (3º: 4.853 ms) | 9.620 ms (3º quente: **3.804 ms**) | — | 1/3 | 1ª carga compila shaders novos |

### Generalização (Segunda Semente, Resolução Maior e Perfis)

| Ensaio | Resolução / Perfil | Versão | FPS médio | p50 | p95 | p99 | Draw calls | VRAM |
|---|---|---|---:|---:|---:|---:|---:|---:|
| Segunda semente (`9147`, 45 s) | 1280×720 · Médio | A | 32,69 | 28,23 ms | 53,12 ms | 73,44 ms | 538,5 | 126,9 MB |
| Segunda semente (`9147`, 45 s) | 1280×720 · Médio | **B** | **37,52** | **22,43 ms** | **47,84 ms** | **54,53 ms** | **297,5** | **99,9 MB** |
| Janela maior (`1604×881`, 30 s) | Desktop · Médio | A | 32,34 | 29,85 ms | 42,88 ms | 67,90 ms | 513,9 | 131,3 MB |
| Janela maior (`1604×881`, 30 s) | Desktop · Médio | **B** | **36,65** | **27,74 ms** | **33,79 ms** | **39,77 ms** | **262,0** | **108,0 MB** |
| Perfil Baixo (`seed 7419`, 25 s) | 1280×720 · Baixo | B | 28,51 | 30,60 ms | 42,01 ms | 120,08 ms | 154,3 | 99,3 MB |
| Perfil Alto (`seed 7419`, 25 s) | 1280×720 · Alto | B | 26,27 | 27,50 ms | 46,20 ms | 53,05 ms | 284,3 | 100,8 MB |

### Ensaios Isolados (Desligado vs Ligado em B, 20 s)

| Técnica Isolada | Cena | Desligado | Ligado | Decisão |
|---|---|---|---|---|
| **Impostors opacos + LOD (22/23)** | N1a | 38,23 FPS · p95 35,24 ms · >33ms: 95 | **44,05 FPS (+15,2%) · p95 30,27 ms · >33ms: 9** | **Mantida (ON)** |
| **Multithreading GroundClutter (39)** | N1a | 30,51 FPS · p95 47,11 ms · >33ms: 253 | **34,86 FPS (+14,3%) · p95 43,82 ms · >33ms: 185** | **Mantida (ON)** |
| **Shader Água Curva Fresnel (09/10)** | N1b | 41,75 FPS · p95 30,37 ms · p99 34,32 ms | **42,66 FPS · p95 29,30 ms · p99 31,56 ms** | **Mantida (ON)** |
| **Células de árvores N2 (100/200/400 m)** | N1a | 200 m: 36,57 FPS · p95 38,07 ms | 100 m: **37,89 FPS · p95 35,13 ms** / 400 m: 38,97 FPS | **100 m mantida** (melhor culling + granularidade; configurável) |
| **Occlusion Culling cabanas (20)** | N1a | 35,76 FPS · p50 28,61 ms | 35,25 FPS · p50 28,98 ms (−1,4%) | **Desligada por padrão** (`revertida` em mata aberta) |
| **Bloom / Glow (17)** | N1c | 46,06 FPS · p50 19,98 ms · p95 28,81 ms | 41,64 FPS · p50 22,92 ms · p95 32,66 ms (−9,6%) | **Opcional/Alto** (OFF no Médio/Baixo) |
| **Resolução Dinâmica `scaling_3d_scale` (37)** | Full | 37,85 FPS · p50 25,81 ms | 17,26 FPS · p50 62,62 ms (custo de blit FBO no ANGLE) | **Desligada por padrão** (`revertida` no Windows ANGLE) |

---

## 2. Matriz das 45 Técnicas (Windows e Android)

Estados: `nova` · `melhorada` · `existente verificada` · `revertida` · `não aplicável` · `pendente`.

| ID | Técnica | Windows (Intel HD 530) | Android (APK build / físico) | Aplicação, Arquivos e Evidência |
|---|---|---|---|---|
| 01 | Procedural noise | `nova` | `implementada` / físico `pendente` | `assets/shaders/forest_terrain.gdshader` + `assets/textures/macro_noise.png` quebram repetição do solo e misturam rocha em penhascos íngremes; custo < 0,5 ms. |
| 02 | Normal maps | `melhorada` | `implementada` / físico `pendente` | Novos normal maps PBR em cabanas, telhados, pedras e pontes (`cabin_wood_normal.png`, `cabin_roof_normal.png`, `mossy_stone_normal.png`) + atenuação por distância no terreno e asfalto. |
| 03 | Bump mapping | `melhorada` | `implementada` / físico `pendente` | Altura convertida em normal map tangente no pipeline offline `tools/generate_pbr_textures.py` (sem duplicação com 02). |
| 04 | Roughness | `melhorada` | `implementada` / físico `pendente` | Mapas ORM (`cabin_wood_orm.png`, `asphalt_orm.png`) + poças brilhantes (`roughness 0.12`) na chuva em `forest_terrain.gdshader` e asfalto molhado em `world_builder.gd`. |
| 05 | HDRI | `melhorada` | `implementada` / físico `pendente` | Céu procedural aprimorado em `assets/shaders/forest_sky.gdshader` (estrelas 3D sem grade, nuvens em movimento, halo solar/lunar e crepúsculo mantendo ciclo 24 min). |
| 06 | Practical lights | `melhorada` | `implementada` / físico `pendente` | Lanterna priorizada (`world_builder.gd`, `player_controller.gd`); fogueiras distantes (> 68 m) e faróis de veículos (> 95 m) sofrem distance-culling visual mantendo regras intactas. |
| 07 | Soft shadows | `melhorada` | `implementada` / físico `pendente` | `environment_director.gd`: ajuste fino de `shadow_bias` (0,032), `shadow_normal_bias` (1,35), `shadow_blur` (1,15) e splits (2/52 m médio, 4/85 m alto; OFF no baixo). |
| 08 | Ambient occlusion | `melhorada` | `implementada` / físico `pendente` | AO no canal R das texturas ORM (`cabin_wood_orm.png`, `asphalt_orm.png`) + gradiente de base→copa em `foliage_wind.gdshader` e cavidades no terreno (sem escurecer duas vezes). |
| 09 | Planar reflection | `nova` (aprox. Fresnel) | `implementada` / físico `pendente` | Câmera planar descartada por custo; substituída por **reflexo aproximado Fresnel do céu** em `assets/shaders/forest_water.gdshader` (custo líquido nulo em `iso-water-on.json`). |
| 10 | Water refraction | `nova` (distorção UV) | `implementada` / físico `pendente` | **Distorção UV aproximada**, correnteza, espuma de margem e anéis de gotas de chuva em rios curvos seguindo o leito exato (`world_builder.gd` + `forest_water.gdshader`). |
| 11 | Subsurface scattering | `nova` (simulação) | `implementada` / físico `pendente` | **Simulação de translucidez/contraluz** por rim nas copas em `assets/shaders/foliage_wind.gdshader` (OFF no perfil baixo; não rotulada como SSS físico). |
| 12 | Particles | `melhorada` | `implementada` / físico `pendente` | Chuva/neve trocadas de `BoxMesh`/`SphereMesh` (12 tris) para quads texturizados (`rain_streak.png`, `snow_flake.png`), pausa sob abrigo de cabanas (N1b), esporos noturnos e culling de fogueiras. |
| 13 | Volumetric light | `nova` (simulação) | `implementada` / físico `pendente` | Névoa atmosférica de profundidade sempre ativa + **cone volumétrico simulado** na lanterna (`assets/shaders/flashlight_beam.gdshader`, oculto na mira FPS, toggle em Configurações). |
| 14 | Instance scattering | `existente verificada` | `existente verificada` | Distribuição determinística por seed preservada (`world_builder.gd`, `ground_clutter.gd`) evitando estrada, rios, cabanas e spawn. |
| 15 | Depth of field | `não aplicável` | `não aplicável` | Mantido desligado durante exploração e mira para preservar leitura tática e orçamento de GPU em Compatibility. |
| 16 | Motion blur | `não aplicável` | `não aplicável` | Mantido desligado por padrão; prejudica leitura em giros rápidos e combate noturno. |
| 17 | Bloom | `nova` (opcional/Alto) | `implementada` / físico `pendente` | `environment.glow_enabled` calibrado (softlight, threshold 1,05). Medição isolada mostrou −9,6% FPS na Intel HD 530; mantido OFF no Médio/Baixo e disponível no Alto/Configurações. |
| 18 | Color grading | `nova` | `implementada` / físico `pendente` | `environment.adjustment_enabled` com contraste/saturação adaptados ao ciclo dia/noite preservando legibilidade de sombras em telas móveis; toggle persistente em `SettingsStore`. |
| 19 | Frustum culling | `melhorada` | `implementada` / físico `pendente` | Árvores e vegetação rasteira particionadas em células de 100 m com `custom_aabb` expandido para vento; pickups com `visibility_range_end` (55–70 m). |
| 20 | Occlusion culling | `revertida` (OFF padrão) | `revertida` | `BoxOccluder3D` adicionado às cabanas e testado em `iso-occ-on.json`: −1,4% FPS em mata aberta (35,76 → 35,25 FPS). Mantido desligado por padrão. |
| 21 | Draw call batching | `melhorada` | `implementada` / físico `pendente` | Batching de faixas da estrada (−99 DC), pontes (−90 DC), cabanas (−117 DC), chassis de veículos (`_batch_static_parts`), materiais compartilhados em veículos/Kenney. Draw calls médios **−43,2%** (pico **−56,1%**). |
| 22 | LOD | `nova` | `implementada` / físico `pendente` | Árvores 3D completas 0–120 m com histerese para impostors 104–320 m; GroundClutter em dois níveis (3×3 interno completo, anel externo apenas grama/samambaia). |
| 23 | Billboard impostors | `nova` | `implementada` / físico `pendente` | Impostors **100% opacos** (geometria recortada 16 tris sem `discard`, Early-Z total, células 200 m) em `tree_impostor.gdshader`. Ganho isolado: **+15,2% FPS** (38,23 → 44,05 FPS), **−90,5%** quadros > 33,33 ms. |
| 24 | Light baking | `não aplicável` | `não aplicável` | Ciclo dinâmico de 24 min (sol/lua/lanterna/fogueiras) impede congelamento de sombras diretas; AO estático foi pré-computado nas texturas ORM (item 08). |
| 25 | Object pooling | `nova` | `implementada` / físico `pendente` | Pool reutilizável em `scripts/visuals/vfx.gd` para projéteis visíveis, luzes de muzzle flash, faíscas e partículas de impacto com malhas/materiais em cache. |
| 26 | Mesh quantization | `existente verificada` | `existente verificada` | Malhas glTF já importadas em formato comprimido do Godot 4.7; não houve necessidade de quantização destrutiva adicional. |
| 27 | Trim sheets | `nova` | `implementada` / físico `pendente` | Conjunto PBR triplanar compartilhado (`cabin_wood`, `cabin_roof`, `mossy_stone`) reutilizado em todas as 9 cabanas, 6 pontes, placas e detalhes. |
| 28 | Tree shaking | `existente verificada` | `existente verificada` | `export_presets.cfg` exclui `tools/*,tests/*,.work/*,docs/audit/*`; `validate_project.py` audita 100% das referências de recursos (1.518 checks). |
| 29 | Audio synthesis | `melhorada` (DSP) | `implementada` / físico `pendente` | Mantido acervo original OGG de baixo custo; adicionado filtro passa-baixa dinâmico (`AudioEffectLowPassFilter`) no bus `Ambience` quando abrigado dentro de cabanas (`audio_director.gd`). |
| 30 | Procedural generation | `existente verificada` | `existente verificada` | Geração determinística por seed preservada; posições de árvores, cabanas, terreno e obstáculos idênticas entre perfis e pares LAN (validado por `network_qa.gd`). |
| 31 | GPU instancing | `melhorada` | `implementada` / físico `pendente` | MultiMesh estendido a faixas da estrada, pontes, impostors, vegetação rasteira particionada e GroundClutter; nós reduzidos em **−37,1%** (9.181 → 5.776). |
| 32 | HLOD | `melhorada` | `implementada` / físico `pendente` | Grupos distantes de árvores agregados em lotes de impostors por células de 200 m (104–320 m) com transição com histerese. |
| 33 | Texture streaming | `existente verificada` | `existente verificada` | Carga sob demanda de recursos Godot com VRAM comprimida (sem streaming de mip nativo no GL Compatibility; limites de VRAM caíram 21,4%). |
| 34 | World streaming | `melhorada` | `implementada` / físico `pendente` | `GroundClutter` transmite chunks 24×24 m com margem de histerese (`RADIUS+1`), preparando dados fora da thread principal e aplicando no máximo 2 chunks/quadro. |
| 35 | Mipmapping | `nova` | `implementada` / físico `pendente` | Ativado `mipmaps/generate=true` em **29 texturas 3D** (antes desativado em `asphalt.png`, `asphalt_normal.png` e `colormap.png`), eliminando cintilação do asfalto. |
| 36 | Texture compression | `nova` | `implementada` / físico `pendente` | Migradas **29 texturas 3D** de `compress/mode=0` (sem compressão) para `compress/mode=2` (VRAM S3TC/BPTC no Windows, ETC2/ASTC no Android). VRAM pico: **127,0 → 99,8 MB (−21,4%)**. |
| 37 | Dynamic resolution | `revertida` (OFF padrão) | `pendente` (validação física) | Implementada com histerese em `game_app.gd` (`scaling_3d_scale`, HUD nativo). No Windows ANGLE, o FBO extra derrubou FPS de 37,85 → 17,26; mantida desligada por padrão (opção manual preservada). |
| 38 | DLSS, FSR e XeSS | `não aplicável` | `não aplicável` | Sem suporte nativo em `gl_compatibility` (GLES3); preservada a pilha sem troca de renderer nem dependências externas. |
| 39 | Multithreading | `nova` | `implementada` / físico `pendente` | `GroundClutter` usa `WorkerThreadPool` serializado com `FastNoiseLite` exclusivo da thread para preparar chunks sem travar a thread principal. Ganho isolado: **+14,3% FPS** (30,51 → 34,86 FPS). |
| 40 | Asynchronous loading | `existente verificada` | `existente verificada` | Assets pré-carregados por cena única leve (~3,8 s quente); fluxo determinístico mantido sem risco de dessincronia em LAN. |
| 41 | Shader precompilation | `nova` | `implementada` / físico `pendente` | Warmup automático de 1 quadro em `GameApp._warmup_shaders()` ao iniciar partida, compilando os 6 shaders novos antecipadamente para evitar travamento no primeiro uso. |
| 42 | Spatial partitioning | `melhorada` | `implementada` / físico `pendente` | Células de 100 m para árvores, vegetação rasteira e `StaticBody3D` unificados por célula (−3.100 nós de colisão individuais mantendo física idêntica). |
| 43 | Physics LOD | `nova` (cosmético) | `implementada` / físico `pendente` | Animação cosmética de `WorldPickup` suspensa acima de 48 m; colisão, projéteis, veículos e terreno preservados a 60 Hz autoritativos. |
| 44 | AI LOD | `melhorada` | `implementada` / físico `pendente` | `EnemyActor` mantém percepção a 0,20 s próximo a qualquer jogador vivo (co-op LAN seguro) e relaxa para 0,38 s apenas quando > 75 m de todos os jogadores. |
| 45 | Performance profiling | `melhorada` | `implementada` / físico `pendente` | `tests/performance_qa.gd` corrigido: lê GPU/renderer reais do `RenderingServer`, separa aquecimento (15 s) da medição (60 s), mede p50/p95/p99, > 33,33 ms, draw calls, triângulos e VRAM. |

---

## 3. Builds Gerados, Validação e Pendências por Plataforma

| Jogo / Plataforma | Status | Artefatos / Evidências | Pendências |
|---|---|---|---|
| **Nirwana • Windows x64** | **Implementado e testado em software** | `dist/Windows/NirwanaDarkForest.exe`, `dist/NirwanaDarkForest-Windows-x64.zip` (59,4 MB), `dist/NirwanaDarkForest-Setup-x64.exe` (48,3 MB). Testes: `domain` (61/0), `integration` (159/0), `animation` (38/0), `network-protocol` (10/0), `network` LAN 2 processos (0 falhas), `soak` 10 sessões (0 falhas), `validate_project.py` (1.518/0). | Nenhuma regressão pendente no Windows; 60 FPS estáveis dependem de GPU intermediária dedicada (Intel HD 530 integrada atingiu 37,85 FPS médios / p50 25,8 ms em 720p Médio). |
| **Nirwana • Android ARM64 / QA** | **Compilado (sem dispositivo físico conectado)** | `dist/NirwanaDarkForest-Android-arm64-unsigned.apk` (55,2 MB), `dist/NirwanaDarkForest-Android-QA-x86_64-unsigned.apk` (56,5 MB). Texturas já reimportadas com `import_etc2_astc=true` e mipmaps. | **Pendente:** ensaio térmico de 15 min, FPS real, leitura de sombras, áudio em alto-falante, multitouch e co-op LAN Windows ↔ Android físico (ex.: POCO X7 Pro). |

---

## 4. Opções Persistentes e Caminho de Reversão

Todas as novas opções persistem em `user://ndf_settings.json` (`SettingsStore` schema 2) e estão expostas na tela **Configurações** (`scripts/ui/game_ui.gd`):
- `render_scale` (escala 3D), `dynamic_resolution` (padrão OFF), `bloom_enabled` (padrão OFF no Médio/Baixo), `color_grading_enabled` (ON), `foliage_wind_enabled` (ON), `impostors_enabled` (ON), `volumetric_beam_enabled` (ON).
- Cada recurso também pode ser revertido individualmente em tempo de QA via `--feature=<chave>=0` (`impostors`, `foliage_wind`, `procedural_noise`, `water_shader`, `bloom`, `color_grading`, `fog`, `volumetric_beam`, `clutter_threads`, `occlusion`, `pooling`, `tree_cell_size`) ou via `git checkout 53f9461 -- <arquivo>` sem afetar regras de jogo, saves ou rede LAN.
