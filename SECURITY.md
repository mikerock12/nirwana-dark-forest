# Segurança

## Escopo

Nirwana: Dark Forest não exige conta nem servidor externo. A LAN é adequada para uma rede de confiança, não para competição pública contra um host adulterado. Não há criptografia ou antifraude forte no protocolo local.

## Relato de vulnerabilidades

Use GitHub Security Advisories do repositório `mikerock12/nirwana-dark-forest`. Não publique tokens, endereços privados, dados pessoais ou exploits antes de um canal seguro.

## Assinatura e segredos

- Keystores, senhas, tokens e certificados nunca entram no Git, screenshots, logs ou builds.
- A assinatura Android usa variáveis de ambiente/segredos do GitHub e arquivo local ignorado.
- O backup do Drive contém somente material criptografado; a chave de recuperação não acompanha o pacote.
- CI em forks/PRs não precisa de segredos e gera APK não assinado para teste.

## Limites conhecidos

O cliente envia inputs e intenções de combate; o host valida posse, estado, cooldown e munição. Em uma LAN hostil, um host modificado continua sendo autoridade por decisão arquitetural. Isolamento de clientes e regras de firewall permanecem responsabilidade da rede local.
