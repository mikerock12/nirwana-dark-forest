# Desempenho e compatibilidade

## Ambiente medido/disponível

- Windows x64, Godot 4.7.2, Compatibility/OpenGL via ANGLE.
- GPU relatada pelo log: Intel HD Graphics 530, driver Direct3D11 26.20.100.7262.
- Resoluções capturadas: 1280×720 e 1600×900.
- JDK 17; Android SDK 35/36; NDK 27.0.12077973.

## Orçamento de implementação

- Física/regras a 60 Hz; inputs de cliente a 30 Hz; snapshots a 20 Hz.
- Blocos de rede de até 1.000 bytes, gzip, descarte de snapshots incompletos/antigos.
- Loot replicado apenas ao mudar; eventos críticos confiáveis.
- Vegetação por MultiMesh/células, culling por distância; sem pathfinding por frame para todos os atores.
- Limites de 18 inimigos solo/24 co-op no perfil normal, com variação por dificuldade.
- Qualidade não altera HP, dano, score ou regras de spawn.

## Medição

Benchmark Windows real de 60 s em 1280×720, Intel HD Graphics 530/ANGLE e perfil padrão: 2.795 frames, 46,58 FPS médios, frame p50 17,60 ms, p95 25,58 ms, p99 41,60 ms e memória estática de aproximadamente 99,9 MB. Evidência: `reports/performance-windows.json`. Não é uma promessa de 60 FPS nem um resultado Android.

O ensaio curto do soak registrou 5,059 s e dez sessões após corrigir a conversão de segundos para milissegundos. O ensaio longo real registrou **2.700,028 s (45 min)** e dez sessões em `reports/soak-45min.json`. Após o pico transitório da segunda recriação, as amostras ficaram próximas de 159 MB; a limpeza final retornou a aproximadamente 123 MB, 7.456 nós e 13.459 objetos. O teste foi headless, com invulnerabilidade de QA, e não mede rendering nem uso de GPU.

Na AVD Android 16 x86_64, em landscape 2400×1080 e GPU do host, a partida com inventário/pausa registrou 215.232 KiB de PSS e 348.016 KiB de RSS (`reports/android-qa.json`). O APK x86_64 é somente QA; a entrega é ARM64. O teste cruzado Windows host ↔ Android confirmou dois participantes e input/movimento autoritativo (`.work/netqa/cross-host-frames.log`).

Os comandos de teste e builds produzem logs em `reports/` e `dist/`. A compilação não é prova de desempenho. Testes Android físicos/thermals não são inferidos do ambiente Windows ou da AVD.
