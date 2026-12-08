# Changelog

Todas as mudanças relevantes são registradas aqui. O formato segue as convenções de Keep a Changelog e versionamento semântico.

## [1.0.2] — 2026-12-07

### Corrigido

- Personagens, monstros e animais andavam de costas: o modelo agora olha para a direção do movimento e se vira para o alvo ao atacar.
- Câmera no toque não girava: arrastar o lado direito da tela (inclusive com o dedo em ATACAR ou MIRAR) gira a câmera com sensibilidade ajustável.
- Painéis de menu presos no canto superior esquerdo e sem ajuste à tela; todos centralizados, roláveis e adaptados a telas largas e estreitas.
- Tamanho dos controles de toque limitado corretamente entre 70% e 150%.
- Vazamento de streams de áudio e materiais de efeitos ao encerrar o jogo.

### Adicionado

- Controles de toque reorganizados: analógico flutuante à esquerda, ATACAR grande no canto direito com MIRAR, RECARREGAR, ESQUIVAR, TROCAR ARMA, PEGAR e AGACHAR em arco ao alcance do polegar; LUZ, CURAR, MOCHILA e MENU no topo. Ícones com rótulos, área segura, modo canhoto, vibração leve, PEGAR destacado quando há item próximo e editor de posições com botão CONCLUIR.
- Mira assistida leve no toque e troca de arma em ciclo (botão, roda do mouse e direcional do gamepad).
- Menu principal novo: floresta em camadas com parallax, lua, névoa animada, vaga-lumes e olhos na mata; tema visual completo para botões, listas, controles deslizantes e caixas; sons de interface.
- Trilha sonora original: menu, dia, noite, inverno, combate e resultados, com transição suave entre faixas e redução durante eventos.
- Efeitos sonoros: cinco armas, recarga, golpes, passos por terreno (grama, estrada, neve), gritos, alertas e mortes de zumbis, vampiros, bruxas e lobisomens, animais, dor e morte dos sobreviventes, batimento com vida baixa, uso de itens (comer, beber, bandagem, kit médico, coleta, cozinhar), lanterna, ping, veículos e buzina, trovões e avisos de dia, noite e vida perdida.
- Ambiências de floresta diurna e noturna, vento, chuva, neve e fogo; fogueiras com chamas, brasas, fumaça e luz tremulante; clarão de disparo, impactos e fumaça na morte de monstros; chuva e neve mais densas.
- Estação, clima e fase da lua exibidos em português no HUD.

## [1.0.1] — 2026-12-07

### Corrigido

- Substituição de menus adiada ao fim do frame para não liberar botões durante seus próprios sinais.
- Fechamento do tutorial retoma a simulação e atualiza lua, clima e iluminação antes da partida.
- Inventário rolável, nomes legíveis, ações fixas e pausa centralizados na área visível; pausa solo e retorno das configurações retomam corretamente.
- Ações de inventário e pausa não são mais consumidas pelo personagem antes da interface; áreas de toque verificadas com viewport escalado.
- Atualizações de lobby não substituem o HUD nem os controles durante uma partida ativa ou reconexão.
- Fechamento de painéis adiado ao fim do frame.

### Adicionado

- Regressões para tutorial, menus, inventário, pausa e retomada.
- Rotina controlada de release, atualização de portal com procedência das capturas e verificação de produção por versão.
- Backup com manifesto SHA-256, leitura de todos os arquivos, CRC, clone/fsck e execução do projeto restaurado.

## [1.0.0] — 2026-12-07

### Adicionado

- Survival horror 3D em terceira pessoa, solo e co-op LAN para dois dispositivos.
- Dois sobreviventes rigged, quatro famílias de criaturas com duas variantes de regras, fauna e tráfego.
- Floresta de 1 km², cabanas, fogueiras, estrada, rios, pontes e loot.
- Três vidas totais por jogador, HP/stamina/fome, respawn, espectador e mochila recuperável.
- Faca, facão, pistola, espingarda e rifle; munição, recarga, inventário, drops e preparo de carne.
- Dia virtual de 24 minutos, oito fases lunares, quatro estações, chuva, tempestade, neblina e neve.
- Host autoritativo ENet, descoberta UDP, IP manual, inputs numerados, snapshots comprimidos/fragmentados e reconexão.
- Score idempotente, estatísticas, histórico local versionado, escrita atômica e exportação JSON.
- HUD responsivo, tutorial, remapeamento, gamepad, dois analógicos touch, personalização e acessibilidade.
- Builds Windows/Android, instalador, testes de domínio/integração/rede e automação de release.

### Corrigido durante a integração

- Substituição dos modelos e da iluminação defeituosos de DEG por assets licenciados e materiais próprios.
- Correção da orientação dos triângulos do terreno, nivelamento das cabanas e tamanho dos controles ancorados.
- Separação entre lobby e HUD durante reconexão para impedir acesso a nós liberados.
- Fragmentação de snapshots abaixo da MTU e envio de loot somente quando alterado.
