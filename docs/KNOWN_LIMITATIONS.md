# Limitações conhecidas

- A arte usa realismo estilizado/low-poly; não é apresentada como fotorealismo. Os veículos são modelos genéricos procedurais e não reproduzem marcas ou modelos reais.
- Os clipes dos zumbis/vampiros Kenney movem membros rígidos em pêndulo; a passada acompanha a velocidade, mas não há apoio de pé por IK.
- Não há migração automática de host. Se o host sair e a janela de reconexão expirar, a sessão é interrompida.
- LAN pressupõe rede de confiança; não há antifraude forte nem criptografia própria.
- Broadcast UDP pode ser bloqueado. IP manual é o fallback, mas isolamento de clientes impede conexão.
- Android em background pode ser suspenso pelo SO. Solo pausa; host Android deve permanecer ativo.
- O mapa é finito (1 km²), com limites naturais; não é floresta infinita.
- Não há split-screen, Bluetooth, matchmaking, ranking online, loja ou servidor externo.
- APK ARM64 físico, aquecimento, áudio ouvido, multitouch real e coop entre dois aparelhos requerem homologação específica. Emulador e loopback não substituem esses testes.
- A validação em uma GPU Intel HD 530 via ANGLE não prova compatibilidade com toda GPU/driver.

A matriz de QA registra o que foi efetivamente executado e o que permanece pendente. Nenhuma limitação deve ser interpretada como aprovação implícita.
