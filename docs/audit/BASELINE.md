# Baseline independente — 06/12/2026

## Escopo e preservação

- DEG: `D:\PROJETOS\SoftwaresSmellsLikeTech\Nirwana-DarkFlorest\DarkEvilGore`.
- NDE: `D:\PROJETOS\SoftwaresSmellsLikeTech\Nirwana-DarkFlorest\NirwanaDarkExtermination`.
- UNI: `D:\PROJETOS\SoftwaresSmellsLikeTech\Nirwana-DarkFlorest\NirwanaDarkForest`, inexistente antes desta integração.
- Nenhuma origem possui repositório Git independente. O `git rev-parse` das duas sobe ao repositório pai `softwares-smells-like-tech`, no qual toda a pasta `Nirwana-DarkFlorest` aparece como não rastreada. Não há histórico/remoto próprio a preservar.
- Inventários SHA-256 e cópias locais de segurança ficam em `.work`, fora do Git público. Library, `.godot`, editores e caches não são fonte.

## DEG — Dark Evil Gore

- Evidências: `ProjectSettings/ProjectVersion.txt` fixa Unity `6000.5.8f1`; `Packages/manifest.json` contém URP `17.5.0`; código C# em `Assets/DarkEvilGore/Scripts`; cena `Assets/Scenes/Play.unity`.
- Núcleo real: `GameRoot`, `GameSession`, `SurvivorMotor`, `ThirdPersonCamera`, `WorldStreamer`, `HighwayDirector`, `ZombiePawn`, `CombatController`, `InventorySystem`, `LeaderboardStore`.
- Conteúdo: streaming de terreno, floresta, rodovia, cabanas, quatro zumbis, cervo, carros, armas e itens. Co-op implementado é tela dividida local, não LAN.
- Execução existente: `Build/Player/DarkEvilGore.exe` e instalador foram localizados; editor Unity não está instalado nos caminhos verificados. A execução do editor e uma nova compilação Unity não foram possíveis nesta etapa.
- Evidência visual das capturas fornecidas: `print personagem.png` mostra humanoide com proporções/materiais inadequados; `print jogo.png` mostra silhueta/obstrução e iluminação defeituosas. Os FBX esculpidos não serão promovidos a arte final.
- Texturas/referências não têm manifesto de licença local suficiente. Referências pessoais e texturas de proveniência incompleta ficam fora do repositório e da release pública.
- Tamanhos medidos: Assets ~35 MB; Build ~279 MB; Library ~1,9 GB (cache, não copiada para o projeto unificado).

## NDE — Nirwana Dark Extermination

- Evidências: `game/project.godot`, `game/export_presets.cfg`; Godot `4.7.1-stable`, GDScript, renderer Compatibility/Mobile; jogo beat 'em up 2.5D, não survival 3D.
- Núcleo real: autoloads de fluxo, rede ENet, descoberta UDP, input/touch, save; FSM de combate; catálogos JSON; testes headless.
- Conteúdo: dois heróis, 26 inimigos, 20 chefes/fases e dez armas em 2.5D. Esses números não são requisitos do produto unificado e não serão apresentados como sistemas 3D.
- A LAN usa host autoritativo e IP manual, mas o código permite índice de jogador fornecido pelo cliente e não implementa o protocolo/reconexão exigidos; será reescrito com validação e IDs de sessão.
- O save não usa escrita atômica nem recuperação de corrupção; será substituído.
- O preset Android pede API 36/ARM64/landscape, mas o contexto registra ausência de templates/APK no projeto original.
- Tamanhos medidos: game ~158 MB; editores Godot originais ~171 MB e ~256 MB; não integrados à UNI.

## Ambiente confirmado

- GitHub CLI autenticado como `mikerock12`, escopos repo/workflow; repositório de destino ainda não localizado.
- Godot `4.7.2.stable.official.ed1daf0bf`, Git LFS 3.8.1, JDK 17.0.21, Python 3.14/Pillow, FFmpeg e Inno Setup 6 disponíveis.
- Android SDK tem plataformas 35/36, build-tools 34/35/36, NDK 27.0.12077973, emulator/platform-tools. Nenhum dispositivo ADB conectado no inventário; AVDs existentes foram listados.
- Templates Godot não estavam no diretório padrão no início da auditoria.

## Execução isolada de NDE

- Cópia em `.work/origin-run/nde`, sem `.godot` da origem.
- O comando documentado `godot --headless --path ... --script res://tests/headless_qa.gd` falhou em 4.7.2: `ContentDB` não foi resolvido no runner após importação.
- A cena `res://tests/qa.tscn` executou 35 verificações sem falhas: conteúdo, dano, vida verde e instanciação de 26 inimigos/20 chefes. Ao sair, o log registrou duas instâncias ObjectDB e um recurso ainda em uso.
- O boot com `--solo --quit-after 40` terminou sem erro de script.

## Limites desta baseline

A inspeção de código e capturas não equivale a playtest completo das origens. O teste de NDE não prova LAN, gameplay 3D nem compatibilidade da release. Nenhum PASS de funcionalidade do produto unificado é inferido desta baseline.
