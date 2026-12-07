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
