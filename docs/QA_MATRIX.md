# Matriz de QA

Estados: **PASS** = evidência executada no ambiente indicado; **PARCIAL** = somente o subconjunto descrito; **PENDENTE** = requer build/dispositivo/ensaio ainda não concluído.

| ID | Estado | Evidência |
|---|---|---|
| M01 | PASS | `docs/audit/BASELINE.md`, inventários SHA-256 de DEG/NDE e execução isolada NDE |
| M02 | PASS | ZIPs locais com CRC; originais somente leitura; verificação externa adicional no backup final |
| M03 | PASS | `MERGE_MATRIX.md` e `INTEGRATION_LOG.md`; serviços centrais únicos |
| M04 | PASS | Import/boot locais e suíte; release oficial executada e instalador testado em pasta isolada |
| M05 | PASS | Manifesto de 54 assets com origem/hash/licença; rigs/animações importados |
| B01 | PASS | Windows portátil e Setup oficiais executados; hash do EXE instalado igual ao ZIP; desinstalação limpa |
| B02 | PASS | 1.0.5: APK QA x86_64 versionCode 6 instalado por cima no AVD Android 16, landscape 2400×1080, partida solo, analógico sem desvio da câmera por mouse emulado, MENU/CONTINUAR e estrada/vegetação renderizados sem erros Godot; captura `docs/media/android-road-1-0-5.png`. Em `reports/android-qa.json`: APK x86_64 QA instalado, landscape, tutorial, partida, analógicos, inventário, pausa e configurações em AVD; ARM64 físico separado; 1.0.3: APK QA x86_64 (versionCode 4) em AVD Android 16 com GPU do host — partida com chão texturizado, sombras, cervos por perto, passada alternando as pernas ao andar pelo analógico (`docs/media/android-emulator-walk-1-0-3.png`), sem erros de script no logcat; 1.0.2: APK x86_64 QA em AVD Android 16 com GPU do host — menu novo, preparo, tutorial, partida, analógico flutuante com corrida, arrasto de câmera, ataque virando para o alvo, pausa e configurações, sem erros de script no logcat |
| B03 | PASS | Reinstalação `pm install -r` preservou identidade/tutorial; JSON atômico/corrupção testados; atualização física separada |
| P01 | PARCIAL | Rigs, câmera, movimento e ações reais; 1.0.2 corrige personagens andando de costas (teste de orientação) e câmera touch; 1.0.3 corrige o deslizamento dos pés (clipes em ciclo e passada pela velocidade real), medido em `tests/animation_qa.gd` para todos os modelos; 1.0.4: degrau de 0,45 m, meio-fio da estrada, pulo, voadora, agachar sem achatar o modelo e deitar, na integração headless; playtest físico completo não declarado |
| P02 | PASS | Domínio: 3→2→1→0, duas ressuscitações, fim único |
| P03 | PASS | Dois processos completos e eliminação individual; físico pendente |
| P04 | PASS | Mortes simultâneas, proteção/respawn e eventos repetidos |
| W01 | PARCIAL | Mapa/cabanas/obstáculos executados; conectividade e spawn visual têm teste de integração; 1.0.3: chão detalhado, vegetação rasteira por blocos, sombras de sol/lua e estrada visível conferidos em capturas Windows (dia, fim de tarde, noite e tráfego); 1.0.4: colisão da estrada em altura fixa, visuais sem colisão, e as nove portas de cabana alinhadas e transitáveis, na integração headless |
| W02 | PASS | 24 min/dia e pausa ativa no domínio; capturas diurnas/noturnas |
| W03 | PARCIAL | Oito luas/estações/transições no domínio; matriz visual completa em coleta |
| E01 | PASS | Quatro famílias, variantes, modelos distintos, telegraph/oclusão e combate real |
| E02 | PASS | Fuga, carne crua, preparo/consumo e zero score de fauna; 1.0.3: 22 animais no início e pelo menos 15 a menos de 70 m do jogador na integração |
| T01 | PASS | Veículo fere jogador/monstro/fauna e não repete impacto; 1.0.3: nove tipos genéricos renderizados e capturados em jogo |
| T02 | PARCIAL | Snapshots de veículos; dois clientes observando o mesmo impacto físico pendente |
| I01 | PASS | Coleta atômica e drops/divisão sem duplicação |
| I02 | PASS | Raycast real, munição, recarga, melee, cura, descarte e compartilhamento; 1.0.3: revólver com munição .38, seleção por grupo, loot perto do início (≥15 itens, ≥6 tipos de arma) e reposição perto do jogador |
| N01 | PASS | Windows host + Windows cliente em dois processos, descoberta e IP manual |
| N02/N03 | PARCIAL | Windows host ↔ Android emulado conectou, iniciou dois atores e confirmou input/movimento autoritativo; Android–Android e aparelhos físicos pendentes |
| N04 | PARCIAL | Sem servidor externo e IP manual; roteador sem internet físico pendente |
| N05 | PARCIAL | IP/porta/payload inválidos; sala cheia/versão têm validação no handshake |
| N06 | PARCIAL | Perda, reordenação, duplicidade e recuperação de blocos; RTT/perda de rede física pendente |
| N07 | PASS | Queda/reconexão com estado preservado, ACK; host sem migração |
| N08 | PARCIAL | Menu co-op não pausa host; background Android físico pendente |
| N09 | PASS | Estado convergente em loopback; coleta/morte idempotentes no domínio |
| S01 | PASS | Score, assistência, ambiente e tempo ativo |
| S02 | PASS | Mesmo match_id, ACK duplicado, arquivo corrompido recuperável |
| S03 | PASS | Filtros por modo/dificuldade e interrompidas não ranqueadas |
| V01 | PARCIAL | Capturas reais coletadas; catálogo visual completo em revisão |
| F01 | PARCIAL | Compatibility/perfis implementados; todas as GPUs não presumidas |
| F02 | PASS | `reports/soak-45min.json`: 2.700,028 s, dez sessões, limpeza e amostras de memória/objetos |
| A01 | PASS | Licenças/créditos/hashes; sem refs privadas ou placeholders de personagem |

## Evidências automatizadas atuais

- Domínio: 61 checks, zero falhas.
- Animação: 38 checks — deslizamento dos pés abaixo de 30% para sobreviventes, bruxa, zumbis, vampiro, cervo, coelho e javali em velocidades reais; cervo, javali e coelho firmes sobre o solo (cascos em `y = 0`, javali voltado para frente); agachar/deitar de frente sem girar de lado; lanterna presa na mão esquerda acompanhando o balanço do braço; tiro correndo em camadas, morte e retorno.
- Integração: 159 checks, incluindo sincronização e anti-travamento co-op (spawn do 2º jogador acima do solo em ladeiras, respawn sem troncos, resgate anti-afundamento, desengate de cantos/deitar em cabanas, recuperação de toque preso no Android, heróis encostando sem tremer nem escalar, `yaw`/`pitch` e postura remotos, preservação de `jump` no pacote de input, reconciliação local sem sobrescrever mira e acerto autoritativo de tiros em monstros em movimento), apoio no solo para todos os animais em movimento sobre ladeiras, todos os pickups/loots (155/155) e fogueiras (10/10), mira FPS à frente da cabeça (exibindo apenas arma e mãos, com retorno para terceira pessoa ao soltar, no Windows e no toque Android), lanterna sempre na mão esquerda e replicação, postura agachada/deitada de frente, mouse/touchpad, `Esc` no inventário/pausa/configurações, FPS amarelo com contorno, projétil animado, asfalto com UV/normal/rugosidade molhada, contato da grama com o triângulo do terreno, loot, fauna, tráfego, menus, tutorial, inventário, pausa, lobby, escala touch, ações de UI, corrida, arrasto de câmera, troca de arma e orientação do personagem.
- Protocolo: 10 checks, zero falhas.
- LAN: dois processos exit 0; input, snapshot 30 Hz, não-duplicação de spawns no cliente, replicação de lanterna cliente→host, reconexão, match_id, ACK e persistência única.

Áudio da 1.0.2 (trilhas e efeitos) foi gerado, importado e validado por manifesto/decodificação no Godot; audição em alto-falante de aparelho físico não foi homologada.

Capturas da 1.0.3 em `docs/media/*-1-0-3.png` vêm do executável Windows em modo de captura (`--capture`, `--qa-hour`, `--qa-traffic` para a fila de veículos parados); não são de aparelho Android.

Capturas da 1.0.5 em `docs/media/*-1-0-5.png`: estrada com fila de QA, lanterna acesa, mira deslocada/projétil e opção de FPS, todas do jogo Windows real em 1280×720 sem composição. A integração também foi executada com janela Windows real, cobrindo o evento de mouse capturado e os retornos por `Esc`.

Esta tabela é atualizada quando um novo relatório muda o estado; não representa homologação física automática.
