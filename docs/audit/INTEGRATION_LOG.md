# Log de integração

| Origem | Destino | Transformação | Licença | Teste/resultado |
|---|---|---|---|---|
| DEG `SurvivorMotor.cs`, `ThirdPersonCamera.cs` | `scripts/player` | Reimplementação Godot de câmera, colisão, sprint, crouch e aim | Conceitos do proprietário | Pendente |
| DEG `WorldStreamer.cs`, `HighwayDirector.cs`, `VehiclePawn.cs` | `scripts/world` | Reimplementação de floresta finita, estrada e impactos autoritativos | Conceitos do proprietário | Pendente |
| DEG `ZombiePawn.cs` | `scripts/ai` | FSM/percepção reescritas; arte descartada | Conceitos do proprietário | Pendente |
| DEG `CombatController.cs`, `InventorySystem.cs` | `scripts/player`, `scripts/items` | Catálogo e transações 3D com autoridade do host | Conceitos do proprietário | Pendente |
| NDE `network_manager.gd` | `scripts/net` | ENet/descoberta preservados como arquitetura; protocolo reescrito | Código do proprietário | Pendente |
| NDE `input_manager.gd`, `ui/touch/*` | `scripts/player`, `scripts/ui` | Ações abstratas e multitouch reescritos para 3D | Conceitos do proprietário | Pendente |
| NDE `save_manager.gd` | `scripts/persistence` | JSON versionado, temp+replace, backup, histórico por match_id | Conceitos do proprietário | Pendente |
| DEG `Assets/Resources/Models/*` e referências | Não integrados | Substituição por arte rigged licenciada | Qualidade/proveniência insuficientes | Capturas auditadas |
| NDE sprites 2D | Não integrados | Produto 3D exige novos modelos | Evita referências pessoais | Matriz M03 |

Nenhum caminho de origem é dependência de runtime. Resultados e hashes de cada pacote de terceiros serão adicionados junto aos arquivos importados.
