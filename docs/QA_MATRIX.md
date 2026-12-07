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
| B02 | PASS | `reports/android-qa.json`: APK x86_64 QA instalado, landscape, tutorial, partida, analógicos, inventário, pausa e configurações em AVD; ARM64 físico separado |
| B03 | PASS | Reinstalação `pm install -r` preservou identidade/tutorial; JSON atômico/corrupção testados; atualização física separada |
| P01 | PARCIAL | Rigs, câmera, movimento e ações reais; playtest físico completo não declarado |
| P02 | PASS | Domínio: 3→2→1→0, duas ressuscitações, fim único |
| P03 | PASS | Dois processos completos e eliminação individual; físico pendente |
| P04 | PASS | Mortes simultâneas, proteção/respawn e eventos repetidos |
| W01 | PARCIAL | Mapa/cabanas/obstáculos executados; conectividade e spawn visual têm teste de integração |
| W02 | PASS | 24 min/dia e pausa ativa no domínio; capturas diurnas/noturnas |
| W03 | PARCIAL | Oito luas/estações/transições no domínio; matriz visual completa em coleta |
| E01 | PASS | Quatro famílias, variantes, modelos distintos, telegraph/oclusão e combate real |
| E02 | PASS | Fuga, carne crua, preparo/consumo e zero score de fauna |
| T01 | PASS | Veículo fere jogador/monstro/fauna e não repete impacto |
| T02 | PARCIAL | Snapshots de veículos; dois clientes observando o mesmo impacto físico pendente |
| I01 | PASS | Coleta atômica e drops/divisão sem duplicação |
| I02 | PASS | Raycast real, munição, recarga, melee, cura, descarte e compartilhamento |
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

- Domínio: 59 checks, zero falhas.
- Integração: 32 checks, incluindo tráfego, menus, tutorial, inventário rolável/legível, pausa, lobby ativo, retomada, escala touch e ações de UI.
- Protocolo: 10 checks, zero falhas.
- LAN: dois processos exit 0; input, snapshot, reconexão, match_id, ACK e persistência única.

Esta tabela é atualizada quando um novo relatório muda o estado; não representa homologação física automática.
