# Metro Rush 3D

Endless runner 3D estilo Subway Surfers (original próprio, sem assets/marca do original).
Engine: **Godot 4.7** (mobile renderer), alvo Android 7+ (minSdk 24), 60 FPS em mid-range.

## Estrutura

- `scenes/` — MainMenu, Game, Shop (UI montada por código)
- `scripts/` — gameplay (chunks procedurais, player, obstáculos, moedas, power-ups, HUD, loja)
- `autoload/` — GameState (save.cfg: moedas, recordes, missões diárias, níveis/XP, chaves,
  ranking top 5, caixa misteriosa, bônus diário) e AudioManager
- `assets/kenney/` — modelos Kenney CC0 (trens, trilhos, prédios, postes, personagens
  animados, skyboxes, fontes e UI) com **fallback procedural** se algum load falhar
- `assets/` — SFX e música sintetizados (`tools/gen_audio.py` regenera tudo)
- `build/` — APKs e vídeo demo

## Features (estilo Subway Surfers)

- 3 pistas: pular, rolar, **trens parados e em movimento** (65% vêm de encontro ao
  jogador, com faróis acesos e balanço), **trem-teto com rampa** (corra pela rampa
  e colete moedas no teto) e **carros voadores** Kenney que vêm de encontro — pule
  por cima (com arco de moedas por cima para a dica)
- Personagem padrão "corredor" vestido: **camisa rosa da Peppa Pig** (estampa nas
  costas e frente), **bermuda verde do Ben 10** (Omnitrix) e **boné azul da Patrulha
  Canina** (escudo da patinha) — modelo virado para frente, costas para a câmera
  (paleta `assets/outfit/player_colormap.png` + estampas em `assets/outfit/`)
- **Hoverboard**: compre na loja (vira inventário), ative com o botão 🛹 no HUD,
  tecla B/H ou duplo toque; protege de uma batida e dura 30s (+bônus do board)
- Power-ups: ímã, 2x pontos, jetpack, super tênis, hoverboard — com barra de tempo no HUD
- Moedas em linhas, arcos e sobre trens; popup "+N" e partículas de coleta
- **Chaves 🔑**: ao bater, "CONTINUAR" revive no mesmo ponto com 2.5s de invencibilidade
- Missões diárias (resumo com barras no menu + detalhes na loja), recompensa diária de login,
  **caixa misteriosa** (500 ●: moedas, chave ou board), ranking local top 5
- Loja: personagens Kenney animados (cada um com modelo próprio), hoverboards e
  upgrades — alguns itens exigem **nível de jogador**
- **Sistema de níveis por moedas**: 1 moeda = 1 XP (+XP por distância no fim da corrida);
  curva crescente; ao subir: recompensa em moedas, chave a cada 3 níveis, som e popup;
  bônus de score de +2% por nível (teto +50%); barra de XP no menu, HUD e game over
- Visual: skyboxes por tema (dia/manhã/noite), glow, luz de preenchimento, FOV aumenta
  com a velocidade, screen shake em impacto, flash em power-up, anúncio "Nova cidade",
  trilhos Kenney, skyline de prédios, postes e árvores — tudo com fallback procedural
- Botão **⟳ ATUALIZAR** no menu (integra com o autoload opcional `UpdateManager`)
- Sons: pulo, rolagem, moeda, power-up, hoverboard, batida, game over, compra, clique,
  level up, revive e caixa misteriosa

## Rodar

```bash
godot --path .                       # editor
godot --path . res://scenes/main_menu.tscn
METRO_DEMO=1 godot --path .          # modo demo: IA joga sozinha (tutorial/menu automáticos)
```

Controles: setas/WASD/espaço (pular)/S (rolar)/ESC (pausa); **B ou H** liga o hoverboard;
touch: swipe para pista/pulo/rolagem, duplo toque liga o hoverboard.

## Build Android

Requisitos já configurados nesta máquina: SDK em `~/Android/Sdk` (platform android-36 +
build-tools 36.1.0), JDK 17 em `~/Android/jdk`, templates de export 4.7.2 em
`~/.local/share/godot/export_templates/4.7.2.stable/`. O preset usa **Gradle build**
(`gradle_build/use_gradle_build=true`, template instalado em `android/build`,
versão esperada em `android/.build_version` = `4.7.2.stable`) para incluir o plugin
Android **UpdateInstaller** (`android/plugins/UpdateInstaller.{gdap,aar}`, fonte em
`/tmp/plugin_build`). A primeira build baixa dependências do Gradle (~1–2 min);
builds seguintes levam ~1 min.

```bash
# release (keystore próprio em build/metro-rush-release.keystore)
godot --headless --path . --export-release "Android Release" build/metro-rush-release.apk
```

⚠️ Guarde `build/metro-rush-release.keystore` + senha (`metro2026`) — é a identidade
do app na Play Store. Para **.aab** (obrigatório na Play Store) ajuste o formato de
export no preset; o APK release assinado funciona para instalação direta.

Instalar via adb: `~/Android/Sdk/platform-tools/adb install -r build/metro-rush-release.apk`

## Atualização in-app (botão ⟳ ATUALIZAR)

O jogo verifica sozinho se existe versão nova e o menu tem o botão **⟳ ATUALIZAR**
(mostra selo "NOVA VERSÃO!" quando `UpdateManager.has_update` é true).

- `autoload/update_manager.gd` (singleton `UpdateManager`): consulta
  `https://github.com/lloupp/metro-rush-3d/releases/latest/download/version.json`,
  compara `version_code`, mostra as novidades, baixa o APK em `user://update.apk`
  com barra de progresso, confere o **sha256** e chama o plugin nativo
  `UpdateInstaller.installApk()` (abre o instalador do Android; pede permissão
  "instalar apps desconhecidos" se preciso). Sem plugin (ex.: desktop) cai no
  fallback `OS.shell_open(apk_url)`.
- Plugin nativo `android/plugins/UpdateInstaller` (Java): método
  `installApk(path)` copia o APK para `filesDir` e dispara o intent de instalação
  via FileProvider do próprio Godot (autoridade `<package>.fileprovider`), além de
  `canInstall()` e `openInstallPermissionSettings()`. Permissões:
  `INTERNET` (preset) e `REQUEST_INSTALL_PACKAGES` (manifest do plugin).

### Publicar uma nova versão

1. Ajuste a versão em DOIS lugares (o script confere se batem):
   - `export_presets.cfg`: `version/code` e `version/name` (nos dois presets)
   - `autoload/update_manager.gd`: `VERSION_CODE` e `VERSION_NAME`
2. Build release (seção acima).
3. Publique no GitHub Releases do repositório de updates:

```bash
tools/publish_update.sh "Notas da versão 1.2.0" # usa build/metro-rush-release.apk
# ou: tools/publish_update.sh "Notas" caminho/do/apk
```

O script gera `build/update/{metro-rush.apk,version.json}` (com size + sha256) e
sobe/cria a release `vX.Y.Z` no repo `lloupp/metro-rush-3d`, marcada como *latest*.
Quem tem o app instalado só toca em **⟳ ATUALIZAR** → **ATUALIZAR AGORA** → **INSTALAR**.

Teste local do updater (sem celular): `tools/test_update.gd` aponta para um servidor
HTTP local com um `version.json` de teste (`godot --headless --path . --script tools/test_update.gd`).

## Assets de terceiros

`assets/kenney/` — 13 pacotes **Kenney (CC0 1.0)**: Train Kit, City Kit (Commercial/Suburban/Roads),
Road Block Kit, Animated Characters Protagonists, Mini Characters, Skyboxes, UI Pack,
Interface Sounds, Impact Sounds, Music Jingles, UI Audio. Lista completa, dimensões e
dicas de uso em `assets/kenney/MANIFEST.md`; licença em `assets/kenney/LICENSE.md`.
Cada pasta de modelos tem seu `Textures/colormap.png` — os `.glb` referenciam esse PNG
por caminho relativo; se apagar/reimportar em outro lugar, rode
`godot --headless --path . --import`. Se algum modelo faltar, o jogo cai no
fallback procedural.

## Vídeo demo

- `build/demo_3min.mp4` — demo atual (3 min, 720x1280, 30 fps, com áudio): menu com botão ATUALIZAR → autopilot joga (temas cidade/estação/túnel noturno, hoverboard, níveis por moedas, trens) → game over → recomeça sozinho.
- `build/demo_5min.mp4` — demo antiga (5 min, sem áudio, visual anterior aos assets Kenney).

Gravação: `Xvfb :99 -screen 0 720x1280x24` + `DISPLAY=:99 METRO_DEMO=1 godot --path .` + `ffmpeg -f x11grab -framerate 30 -video_size 720x1280 -i :99 -f pulse -i alsa_output.pci-0000_00_1f.3.analog-stereo.monitor -t 180 -c:v libx264 -preset veryfast -crf 24 -pix_fmt yuv420p -c:a aac -b:a 128k -shortest -movflags +faststart build/demo_3min.mp4`
