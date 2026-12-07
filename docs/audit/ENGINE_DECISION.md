# Decisão de engine

## Resultado

**Godot 4.7.2-stable + GDScript + Compatibility**, sujeito aos gates de importação, execução e exportação. Não será feita uma engine própria em C++/Rust.

## Comparação ponderada

| Critério | Peso | DEG / Unity 6 | NDE / Godot 4.7.1 | Nova UNI / Godot 4.7.2 |
|---|---:|---:|---:|---:|
| Gameplay 3D e arquitetura | 25% | 3: núcleo 3D existe, mas sem editor e com defeitos visuais | 1: 2.5D incompatível sem reconstrução | 4: componentes 3D nativos, sistemas a reconstruir |
| Portabilidade Windows/Android | 25% | 1: toolchain Unity ausente | 4: preset e editor locais, Android ainda não exportado | 4: SDK/JDK presentes; templates a instalar |
| Multiplayer LAN | 20% | 1: apenas split-screen | 3: ENet/UDP implementado, endurecimento necessário | 4: ENet/UDP nativos, protocolo único a implementar |
| Maturidade/reuso | 15% | 3: sistemas 3D úteis como referência | 4: menus/input/rede úteis como referência | 4: reimplementação orientada pelas duas origens |
| Arte/performance | 10% | 1: capturas reprovadas; modelos substituídos | 1: arte 2D incompatível | 4: GLB rigged, instancing/LOD e perfis medíveis |
| Licenças/toolchain | 5% | 2: editor/licenças de assets não comprovados localmente | 4: Godot MIT e áudio procedural documentado | 5: engine MIT e pacotes CC0/CC-BY com manifesto |

Totais ponderados: Unity 1,95/5; Godot NDE 2,75/5; UNI Godot 4,05/5. As notas de UNI são uma decisão de engenharia, não evidência de jogo já funcionando. Um gate de build/export pode reduzir a nota e forçar revisão.

## Por que não C++/Rust

Uma base raylib ou engine nova não melhora modelos nem iluminação por si só. Exigiria recriar importação glTF/animação, física, câmera, UI, touch, ciclo de renderização Android, empacotamento e rede antes do gameplay. Isso aumenta risco e tempo sem benefício mensurável para duas pessoas e orçamento limitado de atores. GDScript executa regras e orquestração; renderização, física, animação, glTF e ENet já são nativos em C++. Perfis e testes de frame time decidirão otimizações; GDExtension C++ só será considerado para gargalo medido.

## Regras técnicas

- Uma cena Main e uma simulação integrada; domínio separado de apresentação.
- Compatibility para reduzir requisitos e cobrir GPUs móveis; sem volumétricos/Forward+ como dependência.
- Modelos GLB com esqueletos/animações, vegetação instanciada, limites fixos de atores e orçamento por perfil.
- ENet UDP 24560 e descoberta UDP 24561; entrada IPv4 manual sempre disponível.
- Versões e resultados de import/export/testes serão registrados no log de integração.
