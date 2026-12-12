# Nirwana: Dark Forest

- Produto: survival horror 3D em terceira pessoa, solo e co-op LAN para dois dispositivos.
- Raiz autossuficiente; nunca depender em runtime de `DarkEvilGore` ou `NirwanaDarkExtermination`.
- Origens são somente leitura. Não publicar referências pessoais, keystores ou credenciais.
- Entrega atual 1.0.7 (12/12/2026): lanterna visível/replicada, mouse/touchpad, Esc, FPS, mira móvel, projéteis, vegetação e asfalto corrigidos. PRs 10–12, release `48933006288`, merge `aed60918629ac0b7af4cb82b8416369431be5c40`. Testes 61+117+24, protocolo/LAN e 1.410 validações; Android emulado validado, físico pendente. Detalhes em `docs/RELEASE_REPORT.md`.
- Engine fixada após prova de conceito: Godot 4.7.2-stable, GDScript, renderer Compatibility para cobertura Windows/Android.
- Código e identificadores em inglês; interface e documentação em pt-BR, com README bilíngue.
- Regras de sessão, rede e persistência devem funcionar em testes headless.
- Três vidas totais por jogador, 100 HP, host autoritativo, dia virtual padrão de 24 minutos.
- Arte final requer modelos 3D distintos e licença registrada em `assets/ASSET_MANIFEST.csv`; placeholders não são aceitos na release.
- Executar `godot --headless --path . --import` e os testes após cada fatia; não declarar testes físicos sem dispositivo.
