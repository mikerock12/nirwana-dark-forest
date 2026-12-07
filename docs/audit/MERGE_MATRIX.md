# Matriz de fusão

Decisões referem-se ao produto unificado, não ao estado dos originais. Código entre engines não é copiado como se fosse compatível.

| Sistema | Evidência DEG | Evidência NDE | Decisão | Destino | Justificativa/risco | Aceite |
|---|---|---|---|---|---|---|
| Movimento/câmera | `SurvivorMotor.cs`, `ThirdPersonCamera.cs` | input e câmera 2D | Portar conceitos DEG; input NDE como referência | `scripts/player` | Terceira pessoa 360°, ombro, colisão; touch/multitouch novo | P01 |
| Personagens | FBX/humanoides visivelmente inadequados | sprites 2D de referências | Substituir arte; preservar seleção homem/mulher | `assets/models/characters` | Novos GLB rigged, aparência humana correta, sem refs privadas | P01/M05 |
| Sessão/vidas | `GameSession.cs`, uma queda/revive incompatível | continues por fase incompatíveis | Reimplementar | `scripts/core` | Três vidas totais, 100 HP, eliminação individual | P02–P04 |
| Floresta/terreno/POIs | `WorldStreamer.cs`, `MeshFactory.cs`, `CabinBuilder.cs` | fases 2D | Portar layout e reimplementar | `scripts/world` | Mapa híbrido, cabanas utilizáveis, células visuais, sem runtime Unity | W01 |
| Estrada/tráfego | `HighwayDirector.cs`, `VehiclePawn.cs` | ausente | Portar/reimplementar e ampliar | `scripts/world` | Duas direções, sweep, cooldown por impacto, dano a três vítimas | T01/T02 |
| Zumbis | quatro variantes e percepção em `ZombiePawn.cs` | catálogo 2D | Combinar comportamento; substituir arte | `scripts/ai` | Pelo menos duas variantes visuais/comportamentais | E01 |
| Vampiros/bruxas/lobisomens | ausentes | fichas/sprites 2D | Reimplementar com modelos 3D próprios/licenciados | `scripts/ai`, `data/enemies.json` | Ataques telegrafados, noite/lua, alcance e contra-jogo | E01/W03 |
| Fauna/caça | `DeerPawn.cs`, carro/arma matam | consumíveis 2D | Portar/reimplementar | `scripts/ai`, `scripts/items` | Fuga, carne crua, preparo e cura sem vida extra/score | E02 |
| Armas/combate | catálogo pistola/shotgun/rifle/melee | hitbox/FSM 2D | Combinar e reescrever para host 3D | `scripts/player`, `data/weapons.json` | Dano apenas no host, munição/cadência/reload/LOS | I02 |
| Inventário/loot | oito slots e drops | pickups/save 2D | Reimplementar transações atômicas | `scripts/items` | IDs únicos, coleta concorrente e drops sem duplicação | I01/I02 |
| Relógio/lua/clima/estações | atmosfera fixa | ausente | Substituir | `scripts/world` | 24 min/dia, oito luas, quatro estações, transições e réplica | W02/W03 |
| Rede LAN | ausente; split-screen | `network_manager.gd` ENet/UDP | Portar arquitetura e reescrever protocolo | `scripts/net` | Dois dispositivos, validação, snapshots, reconexão e resultado ACK | N01–N09 |
| Score/histórico | tempo/kills e `LeaderboardStore.cs` | records/save JSON | Combinar e reescrever | `scripts/core`, `scripts/persistence` | Fórmula única, idempotência, escrita atômica, match_id | S01–S03 |
| UI/HUD | menu/HUD C# | menus/touch GDScript | Reimplementar UI 3D usando o fluxo NDE | `scripts/ui` | Solo/LAN/histórico/opções; touch independente e acessível | B01/B02/P01 |
| Áudio | buses/procedural C# | WAVs procedurais e buses | Reimplementar director; selecionar somente recursos com origem clara | `scripts/core`, `assets/audio` | Mixer, clima/combate, sem músicas protegidas | A01 |
| Builds/testes | build Unity existente, sem editor | QA Godot e presets sem templates | Nova toolchain Godot | `tools`, `.github/workflows`, `tests` | Windows/Android reais; físico não presumido | M04/B01/B02/F01/F02 |

## Contribuições descartadas

- Nenhum FBX/textura de referência DEG entra na arte pública final: qualidade reprovada e/ou proveniência insuficiente.
- Nenhum sprite/fase/chefe 2D de NDE é apresentado como recurso 3D. Conceitos de famílias, input e fluxo permanecem rastreáveis.
- Split-screen, revive, vida verde, almas/loja, 20 fases e ranking global não substituem as regras explícitas do produto unificado.
