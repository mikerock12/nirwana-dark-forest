# Nirwana: Dark Forest

![Versão](https://img.shields.io/badge/vers%C3%A3o-1.0.12-b45f3c)
![CI](https://github.com/mikerock12/nirwana-dark-forest/actions/workflows/ci.yml/badge.svg)
![Windows](https://img.shields.io/badge/Windows-x64-3f6f58)
![Android](https://img.shields.io/badge/Android-ARM64-3f6f58)
![Godot](https://img.shields.io/badge/Godot-4.7.2-478cbf)

Survival horror 3D em terceira pessoa da **Smells Like Tech**, para Windows e Android, solo ou cooperativo local via Wi-Fi entre dois dispositivos.

> Explore uma floresta dinâmica e hostil. Enfrente zumbis, vampiros, bruxas e lobisomens, encontre armas e recursos e sobreviva durante ciclos de dia e noite, mudanças climáticas e diferentes estações do ano. Jogue sozinho ou em cooperativo local via Wi-Fi, inclusive entre Windows e Android, e dispute seus próprios recordes de sobrevivência.

![Estrada asfaltada da versão 1.0.5 com pista contínua, acostamento e tráfego](docs/media/road-1-0-5.png)

![Lanterna sempre na mão do sobrevivente e contador de FPS da versão 1.0.9](docs/media/flashlight-hand-1-0-9.png)

![Mira em primeira pessoa (FPS) com arma, mãos e lanterna na versão 1.0.9](docs/media/fps-aim-1-0-9.png)

![Menu principal da versão 1.0.2](docs/media/menu-1-0-2.png)

## Funcionalidades

- Mundo 3D de 1 km² com elevação, vegetação, chão detalhado com vegetação rasteira, sombras do sol e da lua, cabanas utilizáveis, fogueiras, estrada com tráfego variado (carros, van, esportivos, ônibus, caminhões e motoniveladora), rios e pontes.
- Dois sobreviventes rigged com passada sincronizada à velocidade (sem deslizar); quatro famílias de monstros com duas variantes de regras; cervos, coelhos e javalis em abundância.
- Dez armas (faca, facão, taco com pregos, machado, pistola, revólver, submetralhadora automática, espingarda, carabina e rifle de caça); loot farto que se renova perto do jogador, munição, recarga, inventário, drops e preparo de carne.
- Três vidas totais por participante, respawn, espectador, mochila recuperável, HP/stamina/fome.
- Dia virtual padrão de 24 minutos, oito luas, quatro estações, chuva, tempestade, neblina e neve.
- Score idempotente, estatísticas, recordes e histórico local exportável.
- Tutorial PT-BR, remapeamento, gamepad e controles de toque multitouch (analógico flutuante, câmera/mira por arrasto, botões em arco para o polegar) personalizáveis.
- Lanterna sempre na mão esquerda acompanhando naturalmente mãos e braços, mira em primeira pessoa (FPS) com arma e mãos visíveis retornando à terceira pessoa ao soltar, projéteis animados e contador de FPS opcional amarelo com contorno preto.
- Trilha sonora original por momento (menu, dia, noite, inverno, combate e resultados), efeitos de armas, passos, monstros, itens, clima e fogo.
- LAN host-authoritative com descoberta UDP, IP manual, reconexão e resultado confirmado.

## Downloads

Os artefatos oficiais ficam em [GitHub Releases](https://github.com/mikerock12/nirwana-dark-forest/releases/latest):

- **Instalador Windows:** `NirwanaDarkForest-Setup-x64.exe`.
- **Windows portátil:** `NirwanaDarkForest-Windows-x64.zip`, contendo `NirwanaDarkForest.exe`.
- **Android:** `NirwanaDarkForest-Android-arm64.apk`.
- **Integridade:** `SHA256SUMS.txt`.

Não use builds de QA ou artefatos de CI como se fossem a release estável.

## Instalação

### Windows

1. Execute o instalador e escolha a pasta, ou extraia o ZIP.
2. Execute `NirwanaDarkForest.exe`; a engine não precisa estar instalada.
3. No firewall, permita somente o aplicativo/porta local se for hospedar LAN. Não desative o firewall.

Ambiente de referência executado: Windows x64, renderer Compatibility, Intel HD Graphics 530, 1280×720 e 1600×900. Isso não é promessa de desempenho universal nem homologação de todas as GPUs.

### Android

1. Instale o APK ARM64 em um aparelho compatível com Android 7.0/API 24 ou superior.
2. Autorize a instalação da origem escolhida pelo sistema.
3. O jogo usa landscape. Configurações e histórico permanecem locais.
4. A atualização usa a mesma identidade de assinatura. Não desinstale antes de atualizar se quiser preservar os dados.

A validação em aparelho físico, áudio/desempenho/touch real e coop entre dois aparelhos deve ser consultada em `docs/QA_MATRIX.md`; emulador não equivale a hardware físico.

## Controles

Resumo Windows: **WASD**, mouse, **Shift** sprint, **Ctrl** agachar (de novo, ou segurar, deita), **Espaço** pular, **Alt** esquiva, **botão esquerdo** ataque, **direito** mira, **R** recarga, **E** coleta, **H** cura/comida, **1–4** armas, **F** lanterna, **Tab** mochila e **Esc** menu.

No Android, o analógico esquerdo move e o direito controla a câmera. Botões dedicados ficam ao redor/acima dos analógicos. Posição, tamanho, opacidade e modo canhoto são ajustáveis; o tutorial pode ser reaberto na pausa.

Consulte [controles completos e acessibilidade](docs/CONTROLS.md).

## Co-op local via Wi-Fi

1. Conecte os dois dispositivos à mesma Wi-Fi ou hotspot.
2. No host: **Criar sala LAN**, escolha personagem/regras e informe o IPv4 mostrado.
3. No cliente: **Encontrar / Entrar por IP**, selecione a sala ou digite `IP:24560`.
4. Ambos ficam prontos; o host inicia.

Não exige conta, internet, Steam ou port forwarding. Broadcast pode ser bloqueado; use IP manual. Isolamento de clientes pode impedir a conexão. O host precisa permanecer ativo e não há migração automática nesta versão. Mais detalhes em [NETWORKING.md](docs/NETWORKING.md).

## Compilação

### Pré-requisitos

- Godot **4.7.2-stable** standard, GDScript.
- Export templates da mesma versão.
- JDK 17 e Android SDK/build-tools para APK; API 36, ARM64.
- Inno Setup 6 para o instalador Windows.
- Python 3 e Pillow somente para regenerar arte/áudio procedurais.

```powershell
# Importar e testar
./tools/run-tests.ps1

# Windows portátil + instalador
./tools/build-windows.ps1

# Android de teste sem assinatura de produção
./tools/build-android.ps1 -SkipSigning

# Android assinado, com variáveis de ambiente protegidas
./tools/build-android.ps1

./tools/checksums.ps1
```

A assinatura exige `NDF_KEYSTORE`, `NDF_KEYSTORE_PASSWORD`, `NDF_KEY_ALIAS` e `NDF_KEY_PASSWORD`. Nenhum keystore ou segredo deve ser commitado. A CI gera APK não assinado em PRs; a release usa segredos protegidos.

## Testes e arquitetura

- `tests/domain_qa.gd`: 61 verificações de regras, score, inventário, relógio e persistência.
- `tests/integration_qa.gd`: 159 verificações na cena real, combate, co-op LAN (contato sem tremor entre heróis, spawn do 2º jogador acima do terreno, respawn fora de troncos, resgate anti-afundamento, desengate em cantos, postura remota, orientação `yaw`, fila de pulo, reconciliação local, recuperação de toque no Android e registro autoritativo de tiros), mira FPS, projéteis, lanterna na mão, postura (agachar/deitar), apoio no solo de animais/pickups/fogueiras, veículos, menus com Esc, FPS, terreno, inventário, pausa, lobby, HUD e multitouch com escala.
- `tests/animation_qa.gd`: 38 verificações de passada sem deslize, apoio no chão e orientação da fauna, postura de frente sem girar/deitar de lado e movimento natural da lanterna na mão.
- `tests/network_protocol_qa.gd`: fragmentação, perda, duplicidade, reordenação e entradas inválidas.
- `tests/network_qa.gd`: dois processos completos, host/cliente, reconexão, resultado e ACK.

Leia [arquitetura](docs/ARCHITECTURE.md), [matriz de QA](docs/QA_MATRIX.md), [limitações](docs/KNOWN_LIMITATIONS.md), [desempenho](docs/PERFORMANCE.md) e [relatório de release](docs/RELEASE_REPORT.md).

## Licenças e créditos

O código e os recursos originais são da Smells Like Tech; a publicação pública não aplica automaticamente uma licença aberta. Consulte [LICENSE](LICENSE), [CHANGELOG](CHANGELOG.md), [ROADMAP](ROADMAP.md) e [SECURITY.md](SECURITY.md).

KayKit, Kenney, Rosswet Mobile, byzmod3d, CDmir/TinyWorlds, Teh_Bucket/Saltflower/bloons e os autores de Cinzel/Inter são creditados em [THIRD_PARTY_NOTICES.md](docs/THIRD_PARTY_NOTICES.md). O manifesto contém origem, alterações, bytes e SHA-256 por asset. Nenhuma música da banda Nirvana ou asset de Resident Evil é usado.

---

## English

**Nirwana: Dark Forest** is a third-person 3D survival horror game by **Smells Like Tech** for Windows and Android, playable solo or in two-device LAN co-op.

Explore a hostile forest, fight zombies, vampires, witches and werewolves, scavenge weapons and supplies, hunt and cook food, and survive changing daylight, weather and seasons. Each player has three total lives and 100 HP; food and medicine never grant extra lives.

### Install and play

Download the signed Android ARM64 APK, Windows installer or portable ZIP from [GitHub Releases](https://github.com/mikerock12/nirwana-dark-forest/releases/latest) and verify `SHA256SUMS.txt`. Windows does not require Godot. Android requires an ARM64 device with API 24 or later.

Windows uses WASD/mouse, Shift/Ctrl/Space/Alt, left/right mouse buttons, R, E, H, 1–4, F, Tab and Escape. Ctrl crouches, a second press or a hold goes prone, and Space jumps (a melee attack in the air is a flying kick). Gamepad and key rebinding are supported. Android uses independent translucent left/right analog sticks for movement/camera and dedicated action buttons, including jump. Touch layout, scale, opacity and left-handed mode are customizable.

For LAN, connect two devices to the same Wi-Fi/hotspot. The host creates a room and shares its local IPv4; the client uses discovery or manual `IP:24560`. No internet account, remote server or port forwarding is required. Client isolation may block LAN traffic. The host must stay online; host migration is not included in 1.0.0.

### Build from source

Install Godot **4.7.2-stable**, matching export templates, JDK 17, Android SDK/build-tools and optionally Inno Setup 6. Run `./tools/run-tests.ps1`, then `build-windows.ps1` or `build-android.ps1`. Android release signing uses protected environment variables and is never committed. Pull requests build unsigned Android artifacts.

See [architecture](docs/ARCHITECTURE.md), [controls](docs/CONTROLS.md), [networking](docs/NETWORKING.md), [QA](docs/QA_MATRIX.md), [known limitations](docs/KNOWN_LIMITATIONS.md) and [third-party notices](docs/THIRD_PARTY_NOTICES.md). Original code/assets remain Smells Like Tech property; third-party resources retain their own licenses.
