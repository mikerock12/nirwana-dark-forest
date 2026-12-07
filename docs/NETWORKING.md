# Multiplayer local via Wi-Fi

## Requisitos

Dois dispositivos com a mesma versão/conteúdo, na mesma rede local ou hotspot. Não são necessários internet, conta, DNS remoto, Steam, port forwarding ou mensalidade.

## Host

1. Abra **Criar sala LAN**.
2. Escolha personagem e regras.
3. Informe ao parceiro o IPv4 mostrado no lobby.
4. Autorize somente o aplicativo/porta UDP local se o firewall solicitar; não desative o firewall global.
5. O parceiro marca **Pronto** e o host inicia.

## Cliente

- Use **Encontrar / Entrar por IP** para descobrir a sala ou informar `IP:porta`.
- Porta padrão do jogo: UDP 24560; descoberta: UDP 24561.
- Broadcast pode ser bloqueado; o IP manual permanece disponível.
- Isolamento de clientes no roteador impede comunicação; use outra rede ou um hotspot que permita comunicação local.

## Reconexão e encerramento

O host preserva HP, vidas, inventário, posição e score do participante por 45 s. Entrada de um terceiro após o início é rejeitada. Se o host cair, não há migração automática: a sessão termina como interrompida se a janela expirar. O resultado final usa `match_id` e ACK; duplicatas não criam outro registro.

## Protocolo

Versão 1, conteúdo `forest-1`. ENet/UDP para o jogo e UDP broadcast para ofertas. Snapshots frequentes são não confiáveis, comprimidos e fragmentados; regras/lobby/resultado usam canais confiáveis. A LAN não é proteção contra host adulterado nem ambiente competitivo público.
