# Nirwana: Dark Forest

- Produto: survival horror 3D em terceira pessoa, solo e co-op LAN para dois dispositivos.
- Raiz autossuficiente; nunca depender em runtime de `DarkEvilGore` ou `NirwanaDarkExtermination`.
- Origens são somente leitura. Não publicar referências pessoais, keystores ou credenciais.
- Engine fixada após prova de conceito: Godot 4.7.2-stable, GDScript, renderer Compatibility para cobertura Windows/Android.
- Código e identificadores em inglês; interface e documentação em pt-BR, com README bilíngue.
- Regras de sessão, rede e persistência devem funcionar em testes headless.
- Três vidas totais por jogador, 100 HP, host autoritativo, dia virtual padrão de 24 minutos.
- Arte final requer modelos 3D distintos e licença registrada em `assets/ASSET_MANIFEST.csv`; placeholders não são aceitos na release.
- Executar `godot --headless --path . --import` e os testes após cada fatia; não declarar testes físicos sem dispositivo.
