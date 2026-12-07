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

Os comandos de teste e builds produzem logs em `reports/` e `dist/`. A compilação não é prova de desempenho. Frame time p50/p95/p99, memória, sessão longa e dez sessões consecutivas só são marcados após execução e arquivo de evidência. Testes Android físicos/thermals não são inferidos do ambiente Windows.
