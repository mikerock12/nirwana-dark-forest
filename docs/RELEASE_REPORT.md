# Relatório de release — Nirwana: Dark Forest

## Identidade e publicação inicial

- Produto: **Nirwana: Dark Forest**.
- Desenvolvedora: **Smells Like Tech**.
- Versão inicial: **1.0.0**, tag `v1.0.0` no merge `f3e36b172d5e8d69bf6206d2121418fcbc44a693`.
- Engine: Godot 4.7.2-stable, GDScript, renderer Compatibility.
- Repositório: https://github.com/mikerock12/nirwana-dark-forest
- Release: https://github.com/mikerock12/nirwana-dark-forest/releases/tag/v1.0.0
- Portal: https://softwares.smellsliketech.com.br/games/nirwana-dark-forest/
- Origens DEG e NDE preservadas e auditadas em `docs/audit/`; não são dependências de runtime.

## Fluxo de publicação

- PR1: rebuild e publicação do jogo, CI `47760813252`, merge `f3e36b172d5e8d69bf6206d2121418fcbc44a693`.
- Workflow de release `47762723615`: concluído com sucesso.
- PR2: manifesto de checksum limitado aos três artefatos distribuídos, CI `47765476527`, merge final `891b5d82a67d1bc022853b5a7ec2271f061bbc87`.
- Portal PR120: https://github.com/mikerock12/softwares-smells-like-tech/pull/120, merge `bcd0b53173fb392d309e9822fa7c2883f1595eee`.
- Cloudflare Worker do portal: `8e779955-d3bc-4b5e-8b7e-fd9f5674e84d`.

## Artefatos oficiais 1.0.0

| Artefato | Bytes | SHA-256 |
|---|---:|---|
| `NirwanaDarkForest-Setup-x64.exe` | 40.908.949 | `76fe1394ca04afd67e07a7c8dd965aa5cfe3340370435e365002b1daeac2ee5d` |
| `NirwanaDarkForest-Windows-x64.zip` | 52.126.133 | `40dd75ed4641b3c3bcf4f17db4a617a8947c8a57ff20d0fa4292422b8cfd4907` |
| `NirwanaDarkForest-Android-arm64.apk` | 39.664.434 | `eb3c14cf8a0fa3c60dd0dc2b81bce2da12716996baeb15e3710e28182bc03c0a` |

Downloads diretos:

- https://github.com/mikerock12/nirwana-dark-forest/releases/download/v1.0.0/NirwanaDarkForest-Setup-x64.exe
- https://github.com/mikerock12/nirwana-dark-forest/releases/download/v1.0.0/NirwanaDarkForest-Windows-x64.zip
- https://github.com/mikerock12/nirwana-dark-forest/releases/download/v1.0.0/NirwanaDarkForest-Android-arm64.apk

Os três arquivos foram baixados novamente da release em `.work/release-download/`; seus hashes e tamanhos coincidem com `SHA256SUMS.txt` e com os digests da API do GitHub. O APK usa assinatura v2/v3 e RSA-4096. O certificado público tem SHA-256 `e79583cae5388c0eb15bd819a5479d071802b3a783fcedfdbfdb40bcc9fd3570`. A chave privada não está no repositório.

## Evidências de testes

- Domínio: 59 checks.
- Integração da cena real: 32 checks após incluir tutorial, menus, inventário rolável/legível, pausa, lobby ativo, retomada, touch com escala e ações de UI.
- Protocolo de rede: 10 checks.
- LAN Windows em dois processos: host e cliente exit 0, incluindo entrada, snapshots, reconexão, resultado e ACK.
- Validação de projeto/assets/segredos: 782 validações na suíte da release inicial, zero falhas.
- Setup oficial: instalação, execução, comparação do EXE com o ZIP e desinstalação em pasta isolada aprovados.
- Benchmark Windows real de 60 s: 2.795 frames, 46,58 FPS médios, p95 25,58 ms, p99 41,60 ms, memória estática aproximada de 99,9 MB em Intel HD 530/ANGLE.
- Soak headless real: 2.700,028 s e dez sessões; amostras e limpeza em `reports/soak-45min.json`.
- Android 16 x86_64 emulado: instalação/atualização, tutorial, landscape, mundo 3D, analógicos, inventário, pausa e configurações; memória e limites em `reports/android-qa.json`.
- Windows host ↔ Android emulado: lobby, partida com dois atores e movimento autoritativo do input Android confirmados.
- Portal: 70/70 testes, build e dry-run. Produção com páginas 200, três APIs e redirects oficiais, metadados exatos e área privada 401.

A compilação não é apresentada como prova de funcionalidade. Detalhes e estados parciais estão em `QA_MATRIX.md` e `PERFORMANCE.md`.

## Manutenção 1.0.1 publicada

- PR3: https://github.com/mikerock12/nirwana-dark-forest/pull/3, merge `3b4acabaf024d386766821d0e3911d57a06d8386`.
- CI final `47877485528`; release oficial `47878362694`; tag `v1.0.1`.
- Release: https://github.com/mikerock12/nirwana-dark-forest/releases/tag/v1.0.1
- Setup: 40.910.233 B, SHA-256 `5ae2b4a209d47482e4e07fb2d98a424631096729ed2af7b393705acebc176ce3`.
- ZIP: 52.127.423 B, SHA-256 `8037eb72f25bc46ee2c1c3802bc18498816dd7bebe7c1e082cb88f4c04dcd29f`.
- APK ARM64: 39.664.434 B, SHA-256 `17f0d90c10d708e6bb5eedb81550ba1447cfabb2b14eba1f5ef9a563136c937b`.
- Artefatos baixados da release, conferidos por SHA-256/tamanho/API; Setup oficial instalado/executado/desinstalado.
- Portal PR122 mesclado; Worker `64573a68-c254-4e71-9767-bf44014c26e0`. Produção 1.0.1: páginas 200, três APIs/redirects exatos e privado 401.

## Backup 1.0.1

- Destino: `G:\Meu Drive\Backups\Nirwana - Dark Forest`.
- Snapshot versionado: `07 - Backups Versionados/v1.0.1-20261207-211313Z-3b4acabaf0`.
- 48 arquivos, 2.317.328.838 bytes no manifesto, incluindo fontes, histórico, originais, assets, builds atuais/anteriores, documentação, relatórios e assinatura somente criptografada.
- Leitura local e SHA-256 de todos os arquivos, CRC dos ZIPs, clone/fsck do bundle, importação, domínio e integração no projeto restaurado aprovados.
- Pasta e nove subpastas visualizadas no Google Drive, com proprietário `eu`; hashes remotos de todos os objetos não são fornecidos pela interface usada. Limitações físicas permanecem em `KNOWN_LIMITATIONS.md`.

## Versão 1.0.2 publicada

- Escopo: personagens deixam de andar de costas; câmera por arrasto no toque; controles de toque reorganizados; menu novo; seis trilhas e 77 efeitos originais; partículas de fogo, tiro, impacto e morte de monstros; HUD em PT-BR.
- PR5: https://github.com/mikerock12/nirwana-dark-forest/pull/5, merge `c6a9e58d65c541e871d79ff1a0a52b0838640244`.
- CI final `47974184498`; release oficial `47974695627`; tag `v1.0.2`.
- Release: https://github.com/mikerock12/nirwana-dark-forest/releases/tag/v1.0.2
- Setup: 47.089.523 B, SHA-256 `11f6b8a995fbf2b9e9640d63586f0b2b06fcdf7bb06e3413bfeb332ebbed0abe`.
- ZIP: 58.386.834 B, SHA-256 `7ebe3d375034b1773a314c90f8a5487fc8d0ca7280162419cc722970cf4e120f`.
- APK ARM64: 46.140.053 B, SHA-256 `7e76af972f76281c2cee0aa3d09ed0515a4f66dd55a3a87aabdc86ae11ad26c7`; versionCode 3; certificado igual ao da 1.0.1 (atualização por cima preserva os dados).
- Artefatos baixados da release e conferidos contra `SHA256SUMS.txt` e os digests da API.
- Testes: domínio 59/0, integração 62/0, protocolo 10/0, LAN host/cliente sem falhas, validação do projeto aprovada. EXE exportado executado.
- Android: APK QA x86_64 em AVD Android 16 com GPU do host — menu, preparo, tutorial, partida, analógico com corrida, arrasto de câmera, ataque, pausa e configurações, sem erro de script no logcat. Com SwiftShader o emulador excede o limite de uniforms dos shaders (limitação do emulador, já vista na 1.0.1).
- Portal PR125 mesclado (`0fda8a3`; CI hospedado do portal não iniciou por cobrança da conta, validação local 70/70, build e dry-run); Worker `688f5d84-c166-43ff-b493-b4682b2c972d`. Produção 1.0.2: catálogo e quatro capturas novas 200, três APIs com nome/tamanho/SHA-256 exatos, redirects 302 oficiais e privado 401.

## Versão 1.0.3 publicada

- Escopo: passada sincronizada à velocidade (os clipes cíclicos importados não tinham loop e congelavam a pose, fazendo o corpo deslizar); chão de floresta com textura 1024 sem emendas e normal map, vegetação rasteira em blocos por estação e sombra de contato; sombras do sol e da lua (o sol estava com a inclinação invertida); terreno não cobre mais a estrada; dez armas com fogo automático na submetralhadora; loot espalhado e reposto perto do jogador; 22 animais iniciais até 30; nove tipos de veículo genéricos, sem marcas, até 12 na estrada.
- PR7: https://github.com/mikerock12/nirwana-dark-forest/pull/7, merge `e4dda43bff3e21a24ff93007d70aaba61b55d75b`.
- CI `47993383857` e `47994040758`; release oficial `47994430523`; tag `v1.0.3`.
- Release: https://github.com/mikerock12/nirwana-dark-forest/releases/tag/v1.0.3
- Setup: 50.623.106 B, SHA-256 `4dc73d3097bc0857f8d4ef3a422fefc1947a004a4da8cf64f89b181bf4fdfea5`.
- ZIP: 61.919.208 B, SHA-256 `bd7bbb2275c3c20ccbfd548aa5816db9212167c97441b55eef682cf59ea57c36`.
- APK ARM64: 49.675.305 B, SHA-256 `ae5a0979821d68a41253e3abd08520d956805f7a151fa33383fc829ad7a4fc94`; versionCode 4; certificado igual ao da 1.0.2 (`e79583ca…3570`).
- Artefatos baixados da release e conferidos contra `SHA256SUMS.txt` e os digests da API. A 1.0.2 fica em `.work/release-v1.0.2/`.
- Testes: domínio 59/0, integração 69/0, animação 19/0 (deslize dos pés < 0,3 em humanos, monstros e animais, a 60 quadros reais por segundo), protocolo 10/0, LAN host/cliente sem falhas, validação do projeto com 1.353 checks.
- Android: APK QA x86_64 em AVD Android 16 com GPU do host — partida com chão texturizado, sombras, cervos e pernas alternando ao andar pelo analógico, sem erro de script no logcat.
- Portal PR127 mesclado (`0d51676`; CI hospedado do portal não iniciou por cobrança da conta, validação local 70/70, build e dry-run); Worker `d462ac1f-6bfd-42c8-88fe-1cba39aaf36b`. Produção 1.0.3: catálogo e cinco capturas novas 200, três APIs com nome/tamanho/SHA-256 exatos, redirects 302 oficiais e privado 401.

## Versões 1.0.5–1.0.7 publicadas

- PR10/merge `534d32fa9f9982f6fd72e9e5534752611c932e0d`: lanterna na mão/cinto e replicada, mouse Windows, touchpad Android sem mouse emulado, mira móvel, Esc, FPS, projéteis, vegetação e estrada. CI `48930614770` aprovado.
- A tag `v1.0.5` revelou uma referência viva de `engine.ogg` na release `48930946682`; a tag foi preservada sem artefatos. PR11/merge `0cc1156554278377c8363d6d5586daa678d86a95` reforçou o cleanup do AudioDirector; CI `48931514600` aprovado, mas a release `48931844595` ainda encontrou o playback do veículo.
- PR12/merge `aed60918629ac0b7af4cb82b8416369431be5c40`: teardown da integração aguarda o mixer após destruir a cena. CI `48932699147` e release oficial `48933006288` aprovados; tag `v1.0.7`, versionCode Android 8.
- Setup 53.552.131 B, SHA-256 `4a90eef13af1fd7a27c32592bd8f9c12dc57a66f65f5a98eb5332653d7edc2b7`; ZIP 64.849.215 B, SHA-256 `062a1d82c592b60afbd1a49ef87d45f29983a01527888ca6d7603d2e9dac3074`; APK 52.604.369 B, SHA-256 `534caf37a0a599f84eb96ac6591cb7dc601d54b88a9a5f79cbf600d25a4053bd`.
- Artefatos baixados da release e conferidos contra `SHA256SUMS.txt` e digests da API; APK v2/v3 e certificado `e79583ca…3570`; Windows oficial abriu a estrada e gerou captura real.
- Capturas de lanterna/mira/FPS/estrada identificadas como 1.0.5; a 1.0.7 mantém o visual e corrige o encerramento. Android 16 emulado instalou APK QA x86_64 1.0.5/versionCode 6 por cima, moveu sem girar a câmera pelo mouse emulado, abriu/fechou MENU e mostrou a estrada sem erros Godot.
- Portal PR142/merge `6a9ad785441ae0904773643c29a818aed5798cb2`; CI remoto `48937528629` não executou código por cobrança, com validação local aceita 70/70/build/dry-run. Worker `eed90960-441d-4f23-ae0d-16c1dbe68bb2`; produção com APIs/hashes/redirects e privado 401 aprovados.

## Caminhos locais

- Projeto: `D:\PROJETOS\SoftwaresSmellsLikeTech\Nirwana-DarkFlorest\NirwanaDarkForest`.
- Builds locais: `dist/`.
- Downloads oficiais conferidos: `.work/release-download/`.
- Executável portátil usado no QA: `.work/release-windows-run/NirwanaDarkForest.exe`.
- Originais preservados: `..\DarkEvilGore` e `..\NirwanaDarkExtermination`.

## Backup e limites

O backup final exige execução de `tools/backup_drive.py`, manifesto, leitura de todos os arquivos, CRC, clone/fsck do bundle e testes no projeto restaurado. A cópia local no Drive não é, isoladamente, prova de sincronização remota ou privacidade; a confirmação na nuvem é registrada separadamente.

Android ARM64 físico, atualização em aparelho, áudio ouvido, multitouch real, desempenho/temperatura e cooperativo entre dois aparelhos permanecem sem homologação física. Loopback e emulador são identificados separadamente. Consulte `KNOWN_LIMITATIONS.md`.

## Manutenção e futuras versões

1. Atualize `CHANGELOG.md` e revise o escopo.
2. Execute `./tools/run-tests.ps1` e os QA visuais pertinentes.
3. Use `./tools/release.ps1 -Version X.Y.Z -ConfirmRelease` somente com a árvore limpa e as credenciais protegidas já configuradas.
4. A rotina exige CI do jogo e do portal antes dos merges, aguarda a release por tag, valida produção por versão e executa o backup.
5. `tools/update_portal.py` preserva a versão das capturas por padrão; informe `--screenshot-version` somente quando houver imagens reais dessa versão.
6. Confirme no navegador a sincronização e privacidade do Drive. Nenhum token, keystore ou segredo é gravado nos scripts ou no repositório.

A assinatura local é carregada somente no processo por `tools/use-signing.ps1`. O backup criptografado pode ser restaurado por `tools/restore-signing-backup.ps1`; a senha nunca deve ser escrita em texto puro.
