# Arquitetura

## Visão geral

Godot 4.7.2-stable, GDScript e renderer Compatibility. A engine fornece renderização, física, glTF, animação e ENet nativos. Não há engine paralela nem runtime C#/C++ a manter.

- `GameApp`: composição do menu, mundo, atores, LAN e apresentação.
- `GameSession`: autoridade das regras, vida/morte, armas, loot e resultado.
- `PlayerState`, `ScoreService`, `InventoryModel`, `WorldClock`: domínio testável sem renderização.
- `SurvivorController`: input, câmera, física e previsão local; não decide dano por conta própria.
- `EnemyActor`, `AnimalActor`, `VehicleActor`: simulação no host e interpolação no cliente.
- `ForestWorld`: terreno, cabanas, estrada, vegetação e posições seguras por seed.
- `EnvironmentDirector`: resposta visual ao estado autoritativo do relógio/clima.
- `NetworkSession`: handshake, lobby, inputs, snapshots, eventos, reconexão e resultado.
- `SettingsStore`, `HistoryStore`, `JsonFile`: preferências/histórico em `user://`, backup e escrita atômica.
- `GameUI`, `HUDOverlay`, `TouchControls`: apresentação e input independentes das regras.

## Autoridade

O host executa tick de 60 Hz. Clientes enviam input a 30 Hz; snapshots são produzidos a 20 Hz, comprimidos em gzip e divididos em blocos de até 1.000 bytes. Eventos de resultado usam canal confiável. Posição/HP arbitrários do cliente não são aceitos como autoridade.

## Recursos e desempenho

O mapa tem 1 km², vegetação em MultiMesh e culling por distância. Atores têm limites fixos; IA faz percepção em intervalos, não pathfinding por frame. Qualidade altera sombras, partículas e alcance visual, não HP/dano/score. Domínio e apresentação usam RNG separados por seed.

## Persistência

Configurações e histórico usam JSON versionado, temporário + rename e `.bak`. O histórico é indexado por `match_id`; sessões interrompidas não superam recordes finalizados. O hash de integridade detecta edição acidental, não é antifraude criptográfico.
