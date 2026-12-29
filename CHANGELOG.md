# Changelog

Todas as mudanças relevantes são registradas aqui. O formato segue as convenções de Keep a Changelog e versionamento semântico.

## [1.0.13] — 2026-12-28

### Adicionado

- Evolução gráfica completa para Godot 4.7.2 `gl_compatibility` (Windows e Android): céu procedural com estrelas 3D sem grade, nuvens em movimento e halo solar/lunar (`assets/shaders/forest_sky.gdshader`); terreno com ruído procedural anti-tiling, rocha em encostas/penhascos e poças molhadas na chuva (`forest_terrain.gdshader`); rios curvos com reflexo aproximado Fresnel, correnteza, espuma e gotas de chuva (`forest_water.gdshader`); vento e translucidez simulada na vegetação (`foliage_wind.gdshader`, `clutter_wind.gdshader`); feixe volumétrico simulado na lanterna (`flashlight_beam.gdshader`); color grading cinematográfico, névoa atmosférica de profundidade e bloom opcional.
- Materiais PBR originais (albedo, normal map e ORM com AO/rugosidade) para cabanas, telhados, pedras, pontes e asfalto (`tools/generate_pbr_textures.py`), devidamente registrados em `assets/ASSET_MANIFEST.csv`.
- Novas opções gráficas persistentes na tela de Configurações (`SettingsStore` schema 2): escala de renderização 3D, resolução dinâmica 3D (opt-in), bloom controlado, color grading, vento na vegetação, impostors distantes e feixe simulado na lanterna.
- Filtro passa-baixa dinâmico no bus `Ambience` ao entrar em cabanas (`AudioDirector`), abafando chuva e vento em abrigo.
- Harness de benchmark reproduzível N1a–N1c com telemetria real de GPU/renderer, aquecimento separado e contadores de p50/p95/p99, draw calls, triângulos e VRAM (`tests/performance_qa.gd` v2.1-n1), além do relatório técnico e matriz das 45 técnicas em `docs/RELATORIO_EVOLUCAO_GRAFICA_E_DESEMPENHO.md`.

### Otimizado

- Mipmapping e compressão VRAM (`compress/mode=2`, S3TC/BPTC e ETC2/ASTC) ativados em 29 texturas 3D, eliminando cintilação do asfalto e reduzindo VRAM pico em 21,4% (126,99 → 99,75 MB em 1280×720 Médio).
- Impostors 100% opacos de pinheiros (geometria recortada sem `discard`, Early-Z total) com LOD e células espaciais de 100 m para árvores e vegetação rasteira; ganho isolado de +15,2% FPS e redução de 90,5% em quadros acima de 33,33 ms.
- Draw call batching para faixas da estrada, pontes, cabanas, chassis de veículos e materiais compartilhados: draw calls médios caíram 43,2% (463,3 → 263,1) e pico caiu 56,1% (839 → 368).
- Streaming multithread de `GroundClutter` via `WorkerThreadPool` (+14,3% FPS isolado), object pooling de projéteis/impactos/muzzle flash em `Vfx`, distance-culling visual de fogueiras e faróis, warmup de shaders na abertura da partida, AI LOD acima de 75 m de todos os jogadores e pausa de chuva/neve sob abrigo de cabanas.
- Em benchmark A/B alternado (3 pares de 60 s + 15 s aquecimento, Windows Intel HD 530 / ANGLE, 1280×720 Médio): p95 caiu 27,0% (47,50 → 34,67 ms), p99 caiu 37,7% (79,43 → 49,46 ms), triângulos caíram 34,1% e nós caíram 37,1%.

### Corrigido

- Guarda de instância válida em `GameApp._update_creature_audio()` antes de tipar animais/inimigos recém-removidos no mesmo quadro.
- Chuva e neve não atravessam mais o teto das cabanas sobre o jogador abrigado.

## [1.0.12] — 2026-12-23

### Corrigido

- Co-op local via Wi-Fi (Windows e Android) — fim do travamento do 2º jogador no spawn ou em cantos: `ForestWorld.player_spawn_position(index)` agora calcula a altura exata do solo (`surface_height_at`) para cada participante e evita árvores/cabanas (antes o 2º jogador nascia usando o `y` do 1º jogador, ficando enterrado em 49% das seeds até 1,36 m abaixo do terreno).
- Respawn seguro e resgate anti-afundamento: `safe_position()` passa a evitar todos os troncos de árvores (`tree_obstacles`) além de cabanas, estrada e rios; `SurvivorController._recover_from_terrain()` resgata imediatamente qualquer jogador que desça abaixo da superfície do terreno e `_settle_feet()` amplia a busca vertical para 1,6 m.
- Prevenção de encurralamento em cantos e paredes: `floor_block_on_wall = false` com deslizamento suave em paredes, cápsula de monstros/animais não trava mais o jogador contra cantos, mesa das cabanas encostada na parede para eliminar o vão estreito atrás dela, e desengate automático (`_unstick_from_walls()`) ao deitar/levantar perto de paredes.
- Resiliência de rede e controles touch no co-op: `MatchRules.PROTOCOL_VERSION` incrementado para `2` para impedir conexão silenciosa entre versões incompatíveis; `_last_sequences` limpo no início/reinício de partida; postura sincronizada diretamente por estado (`posture`) com pacote de `held` compacto; reconexão automática em primeiro plano a cada 2,5 s após queda rápida de Wi-Fi; liberação automática de dedos presos no `TouchControls` em perda de foco/pausa/inventário ou reaproveitamento de índice de toque no Android; cursor sempre visível no tutorial/menus no Windows.

## [1.0.11] — 2026-12-23

### Corrigido

- Co-op local via Wi-Fi (Windows e Android) — contato entre heróis sem tremor, empurrão nem caminhada travada: removida a colisão física jogador-contra-jogador (`collision_mask` sem camada 2) e restringido o degrau/subida (`_try_step`) apenas à geometria estática do mundo (camada 1), impedindo que um herói tente escalar ou empurrar o outro ao encostar.
- Sincronização de direção, ações e movimento remoto no co-op: o cliente agora envia `yaw` e `pitch` reais da câmera no pacote de input e acumula comandos pontuais (`jump`, `dodge`, `crouch`) entre ticks de 60 Hz e envios a 30 Hz; o host aplica o `yaw`/`pitch` remoto ao movimento e fila as ações sem sobrescrever nem duplicar comandos.
- Reconciliação suave e fim dos bugs visuais e atrasos no cliente: o cliente não gera mais monstros/animais/itens duplicados localmente (`SpawnDirector.is_authority = is_host`), itens do chão e inventários trafegam por canal confiável ordenado (`rpc_state_chunk`) evitando perda do loot inicial sob Wi-Fi, os snapshots contínuos sobem para 30 Hz compactos e quantizados, a reconciliação local não sobrescreve mira/orientação do jogador nem reverte a arma recém-trocada, e parceiros, monstros, animais e veículos usam interpolação contínua a 60 Hz com teletransporte limpo em saltos grandes.
- Replicação confiável de eventos e combate em rede: troca de arma (`weapon_switch`), lanterna (`flashlight`) e magias da bruxa (`hazard`) são replicados entre cliente e host; o personagem selecionado no lobby (host e reconexão) é preservado em vez de cair para o padrão fixo.
- Registro confiável de tiros em monstros no co-op e solo: cápsulas de monstros ajustadas ao porte real (lobisomem/bruxa), orientação visual e posição da boca da arma atualizadas antes do cálculo do disparo, fallback de linha de visão pelo olho verificado quando a mão em 3ª pessoa sofre oclusão próxima, e detecção autoritativa de acerto ao longo do tronco/altura do alvo com verificação estrita de parede (camada 1) e réplica exata de impacto/projétil nos clientes.

## [1.0.10] — 2026-12-22

### Corrigido

- Animais (`deer`, `boar` e `rabbit`) não afundam mais no chão ao caminhar ou correr (Windows e Android): cervos e javalis agora são normalizados pelo esqueleto animado com os cascos no nível exato do solo (`y = 0`), escala realista e orientação frontal do javali corrigida; `AnimalActor` e `EnemyActor` usam física `CharacterBody3D` aterrada com `floor_snap_length` e ajuste de apoio no solo por raycast em ladeiras.
- Objetos do cenário e itens coletáveis não flutuam nem ficam enterrados no terreno: `surface_height_at` cobre asfalto, acostamento inclinado e malha do terreno; árvores, pedras, ruína, placas, fogueiras externas e de cabanas, pickups/loots (iniciais, cabanas, espalhados e largados), vegetação rasteira e anéis de maldição da bruxa respeitam a altura e a inclinação reais da superfície.

## [1.0.9] — 2026-12-22

### Corrigido

- Agachar e deitar mantêm o sobrevivente voltado para a frente e apoiado no chão, sem girar de lado nem flutuar, tanto no Windows quanto no Android.
- A lanterna permanece sempre presa na mão esquerda (`handslot_l`), nunca dentro do ombro nem flutuando acima do corpo, acompanhando naturalmente o movimento das mãos e dos braços ao andar, correr, agachar e rastejar.
- Ao acionar a mira (botão direito/LT no Windows ou botão MIRAR no Android), a câmera é deslocada para a frente da cabeça em visão em primeira pessoa (FPS), exibindo apenas a arma equipada e as mãos do sobrevivente (e a lanterna na mão esquerda quando acesa); ao soltar/desativar a mira, retorna à câmera em terceira pessoa.

## [1.0.8] — 2026-12-14

### Corrigido

- Agachar não gira mais o sobrevivente em loop. A dobra dos joelhos era reaplicada sobre a pose já dobrada a cada quadro.
- Deitar usa uma cápsula deitada, com a barriga acima do chão. O encaixe no piso fica curto o bastante para não puxar o corpo para dentro do terreno.
- Andar não enterra mais o personagem em trechos do mapa. O acostamento tem colisão na altura do chão visível, o terreno empurra dos dois lados da malha e o corpo é reapoiado quando afunda.
- O disparo sai da boca da arma na direção do ponto que o retículo acerta. Uma reta paralela, deslocada pela câmera no ombro, passava ao lado do inimigo mesmo com a mira em cima dele.

## [1.0.7] — 2026-12-12

### Corrigido

- A integração a 60 Hz fixos aguarda o mixer depois que a cena e os players de motor dos veículos são destruídos, eliminando a referência de `engine.ogg` detectada no encerramento do CI/release.

## [1.0.6] — 2026-12-12

### Corrigido

- O encerramento do jogo desconecta os streams e limpa os caches de áudio, evitando que o playback Ogg dos veículos sobreviva à destruição da cena.

## [1.0.5] — 2026-12-12

### Corrigido

- A lanterna agora tem modelo próprio: fica na mão esquerda enquanto ligada, aponta para a direção da câmera e volta ao cinto ao desligar. Seu estado também aparece nos demais jogadores no co-op.
- A câmera recebe movimento do mouse no Windows antes da camada de interface; touchpads Android que emitem movimento de mouse também funcionam.
- `Esc` fecha o inventário, volta das configurações/tutorial e retoma a pausa. O mouse é capturado novamente ao retornar à partida.
- Grama, vegetação, pedras e detalhes usam a altura exata do triângulo renderizado do terreno, em vez da altura analítica que diferia da malha.
- A estrada tem asfalto contínuo, UVs corretas, textura e normal map originais, desgaste sem buracos falsos, meio-fio e acostamento regular. A superfície visual e a colisão continuam planas, e a chuva reduz a rugosidade do material renderizado.

### Adicionado

- Mira móvel com mouse, toque ou touchpad, limitada à área útil da tela; o disparo segue o raio da câmera que passa pelo retículo.
- Projéteis luminosos animados da boca da arma até o ponto atingido, também apresentados nos clientes co-op.
- Opção persistente **Mostrar FPS em tempo real**, com texto amarelo e contorno preto no canto superior esquerdo.
- Regressões para os novos controles, lanterna, FPS, projéteis, contato da vegetação e materiais/física da estrada. O harness LAN no Windows preserva os handles dos processos para ler corretamente seus códigos de saída.

## [1.0.4] — 2026-12-08

### Corrigido

- A colisão da estrada agora é um plano de altura fixa, separado do asfalto visual. Buracos, rachaduras e o acostamento irregular (pedras, grama, terra ondulada) não movem a superfície que os carros usam, então eles não flutuam nem quicam. O tráfego, a fila e os tipos de veículo continuam os mesmos.
- O sobrevivente sobe meio-fio, degraus baixos e obstáculos de até cerca de 0,5 m em vez de parar na quina.
- Agachar não achata mais o modelo. A cápsula fica mais baixa, o corpo desce e os joelhos dobram.
- O chão e a porta de cada cabana ficam no nível do terreno ao redor. Dá para entrar: a porta não tem uma parede no vão e o piso não flutua nem fica enterrado.

### Adicionado

- Pulo com Espaço, direcional esquerdo do gamepad e o botão PULAR no toque.
- Pulo seguido de ataque corpo a corpo no ar vira uma voadora: o golpe sai com o marcador `flying_kick` para o combate, com alcance um pouco maior.
- Segundo toque em agachar, ou segurar o botão, deita o personagem e o faz rastejar, com cápsula ainda mais baixa e a pose deitada.

## [1.0.3] — 2026-12-08

### Corrigido

- Personagens deslizavam pelo cenário: os clipes de caminhada e corrida importados não repetiam, tocavam uma vez e congelavam enquanto o corpo seguia andando. Agora andar, correr e mirar em movimento repetem em ciclo, com a velocidade da passada calculada pela velocidade real de cada personagem, monstro e animal (também no co-op, medida pelo deslocamento recebido da rede).
- Atirar, recarregar ou curar correndo usa só o tronco, sem travar as pernas; mirando, o sobrevivente anda de lado e de costas com os clipes certos. A morte mantém a pose até o retorno.
- O sol e a lua iluminavam o mundo por baixo (rotação invertida): o chão recebia só luz ambiente e nada projetava sombra. Agora o sol nasce, cruza o céu e se põe com sombras nítidas; a lua projeta sombras à noite.
- O chão escurecia duas vezes (tom da estação e fator de luz do dia somados à iluminação). Textura nova, mais clara e com mipmaps e filtro anisotrópico, sem serrilhado à distância.
- O terreno cobria a estrada em vários trechos; o asfalto voltou a aparecer em toda a extensão.

### Adicionado

- Chão da floresta detalhado: textura original sem emendas com folhas, agulhas de pinheiro, galhos e pedrinhas, relevo por normal map e manchas de musgo e terra em larga escala.
- Vegetação rasteira densa em blocos ao redor do jogador: tufos de grama, samambaias, folhas caídas, pedrinhas, galhos e cogumelos, gerados de forma determinística pela semente do mundo (todos os jogadores veem o mesmo chão) e reduzidos no perfil gráfico baixo.
- Sombra de contato sob sobreviventes, monstros, animais e veículos, inclusive no perfil baixo sem sombras dinâmicas.
- Cinco armas novas: machado, taco com pregos, revólver .38, submetralhadora automática (segure para disparar) e rifle de caça com luneta; munição .38.
- Loot muito mais farto: 120 itens espalhados mais perto do início, suprimentos em todas as cabanas (geralmente com uma arma) e reposição contínua de itens perto de cada jogador. Armas e munição no chão emitem um feixe de luz visível entre as árvores. Monstros derrubam munição com mais frequência.
- Mais animais: 22 no início, até 30 ao mesmo tempo, reaparecendo perto de cada jogador e fora do campo de visão; cervo rende 3 carnes, javali 2 e coelho 1.
- Tráfego variado e mais frequente: sedã, compacto clássico, van, esportivo, muscle car, picape, ônibus, caminhão e motoniveladora pelo acostamento, todos modelos genéricos sem marcas reais, com som de motor próprio, cores sincronizadas no co-op e fila atrás de veículos lentos.
- Teclas 1–4 escolhem a melhor arma de cada grupo (corpo a corpo, pistolas, espingarda, rifles) e alternam dentro dele.
- Teste automatizado de passada: mede o deslizamento dos pés de todos os modelos em velocidades reais de jogo.

## [1.0.2] — 2026-12-07

### Corrigido

- Personagens, monstros e animais andavam de costas: o modelo agora olha para a direção do movimento e se vira para o alvo ao atacar.
- Câmera no toque não girava: arrastar o lado direito da tela (inclusive com o dedo em ATACAR ou MIRAR) gira a câmera com sensibilidade ajustável.
- Painéis de menu presos no canto superior esquerdo e sem ajuste à tela; todos centralizados, roláveis e adaptados a telas largas e estreitas.
- Tamanho dos controles de toque limitado corretamente entre 70% e 150%.
- Vazamento de streams de áudio e materiais de efeitos ao encerrar o jogo.

### Adicionado

- Controles de toque reorganizados: analógico flutuante à esquerda, ATACAR grande no canto direito com MIRAR, RECARREGAR, ESQUIVAR, TROCAR ARMA, PEGAR e AGACHAR em arco ao alcance do polegar; LUZ, CURAR, MOCHILA e MENU no topo. Ícones com rótulos, área segura, modo canhoto, vibração leve, PEGAR destacado quando há item próximo e editor de posições com botão CONCLUIR.
- Mira assistida leve no toque e troca de arma em ciclo (botão, roda do mouse e direcional do gamepad).
- Menu principal novo: floresta em camadas com parallax, lua, névoa animada, vaga-lumes e olhos na mata; tema visual completo para botões, listas, controles deslizantes e caixas; sons de interface.
- Trilha sonora original: menu, dia, noite, inverno, combate e resultados, com transição suave entre faixas e redução durante eventos.
- Efeitos sonoros: cinco armas, recarga, golpes, passos por terreno (grama, estrada, neve), gritos, alertas e mortes de zumbis, vampiros, bruxas e lobisomens, animais, dor e morte dos sobreviventes, batimento com vida baixa, uso de itens (comer, beber, bandagem, kit médico, coleta, cozinhar), lanterna, ping, veículos e buzina, trovões e avisos de dia, noite e vida perdida.
- Ambiências de floresta diurna e noturna, vento, chuva, neve e fogo; fogueiras com chamas, brasas, fumaça e luz tremulante; clarão de disparo, impactos e fumaça na morte de monstros; chuva e neve mais densas.
- Estação, clima e fase da lua exibidos em português no HUD.

## [1.0.1] — 2026-12-07

### Corrigido

- Substituição de menus adiada ao fim do frame para não liberar botões durante seus próprios sinais.
- Fechamento do tutorial retoma a simulação e atualiza lua, clima e iluminação antes da partida.
- Inventário rolável, nomes legíveis, ações fixas e pausa centralizados na área visível; pausa solo e retorno das configurações retomam corretamente.
- Ações de inventário e pausa não são mais consumidas pelo personagem antes da interface; áreas de toque verificadas com viewport escalado.
- Atualizações de lobby não substituem o HUD nem os controles durante uma partida ativa ou reconexão.
- Fechamento de painéis adiado ao fim do frame.

### Adicionado

- Regressões para tutorial, menus, inventário, pausa e retomada.
- Rotina controlada de release, atualização de portal com procedência das capturas e verificação de produção por versão.
- Backup com manifesto SHA-256, leitura de todos os arquivos, CRC, clone/fsck e execução do projeto restaurado.

## [1.0.0] — 2026-12-07

### Adicionado

- Survival horror 3D em terceira pessoa, solo e co-op LAN para dois dispositivos.
- Dois sobreviventes rigged, quatro famílias de criaturas com duas variantes de regras, fauna e tráfego.
- Floresta de 1 km², cabanas, fogueiras, estrada, rios, pontes e loot.
- Três vidas totais por jogador, HP/stamina/fome, respawn, espectador e mochila recuperável.
- Faca, facão, pistola, espingarda e rifle; munição, recarga, inventário, drops e preparo de carne.
- Dia virtual de 24 minutos, oito fases lunares, quatro estações, chuva, tempestade, neblina e neve.
- Host autoritativo ENet, descoberta UDP, IP manual, inputs numerados, snapshots comprimidos/fragmentados e reconexão.
- Score idempotente, estatísticas, histórico local versionado, escrita atômica e exportação JSON.
- HUD responsivo, tutorial, remapeamento, gamepad, dois analógicos touch, personalização e acessibilidade.
- Builds Windows/Android, instalador, testes de domínio/integração/rede e automação de release.

### Corrigido durante a integração

- Substituição dos modelos e da iluminação defeituosos de DEG por assets licenciados e materiais próprios.
- Correção da orientação dos triângulos do terreno, nivelamento das cabanas e tamanho dos controles ancorados.
- Separação entre lobby e HUD durante reconexão para impedir acesso a nós liberados.
- Fragmentação de snapshots abaixo da MTU e envio de loot somente quando alterado.
