# Assets Kenney — guia rápido (CC0, ver LICENSE.md)

Todos os `.glb` são autocontidos (textura embutida, material `colormap`). Use `load("res://assets/kenney/...") as PackedScene` e `instantiate()`. Tamanhos em metros (unidades do Godot); os kits usam tiles de 1 unidade.

## models/trains/ (Train Kit)
- `train-electric-subway-a/b/c.glb` — metrô ~1.35 x 1.93 x 2.6 (x,y,z; comprimento 2.6 em Z)
- `train-electric-bullet-a/b.glb` — trem bala ~1.32 x 2.0 x 2.8
- `train-electric-city-a/b.glb`, `train-diesel-a.glb` (~1.2 x 1.96 x 2.4), `train-locomotive-passenger-a.glb`, `train-tram-modern.glb`
- vagões: `train-carriage-container-blue/red/green.glb`, `train-carriage-box.glb`, `train-carriage-tank.glb` (~1.0 x 1.26 x 2.7)
- Dica: escale ~2.5–4x para o mundo do jogo (pista com 2.5 m entre centros, player ~1.8 m).

## models/tracks/ (Train Kit)
- `railroad-straight.glb` e `railroad-rail-straight.glb` — trilho reto, 1.0 x 0.1 x 4.0 (4 m de comprimento em Z)
- `railroad-straight-bump-up.glb`, `railroad-straight-bump-down.glb` (+ versões `railroad-rail-*`) — rampa/descida
- `railroad-curve.glb`, `railroad-corner-large-ramp.glb`, `railroad-rail-corner-large-ramp.glb`
- `track.glb`, `track-detailed.glb`, `track-single-detailed.glb` — segmento 1x1 com dormentes
- túneis: em `models/props/`: `tunnel.glb`, `tunnel-low.glb`, `tunnel-assembled-a.glb` (1.0 x 0.73 x 1.0)

## models/cars/ (Car Kit)
- `race-future.glb` (carro voador/futurista), `race.glb`, `sedan-sports.glb`, `hatchback-sports.glb`, `police.glb`, `taxi.glb`, `suv.glb`, `sedan.glb`, `ambulance.glb` — todos com `Textures/colormap.png` irmão; comprimento no eixo Z.

## models/city/ (City Kit Commercial + Suburban)
- arranha-céus: `building-skyscraper-a..e.glb` (~1.36 x 2.88 x 1.36)
- comerciais: `building-a..e.glb` (~0.9 x 1.3 x 0.9), `low-detail-building-a..h.glb` (0.5 x 2.0 x 0.5), `detail-awning.glb`, `detail-overhang.glb`
- suburbanas (pasta models/city-suburban/): `building-type-a..f.glb` (~1.3 x 0.8 x 1.0), `tree-large.glb`, `tree-small.glb`, `fence.glb`, `planter.glb`
- Dica: escale 3–6x e posicione dos lados da pista (|x| > 8) para skyline; use `low-detail` à distância.

## models/props/ (City Kit Roads)
- `light-curved.glb`, `light-square.glb` (postes de luz ~0.67 alto), `electricity-pole.glb`
- `construction-barrier.glb`, `construction-cone.glb`, `construction-light.glb`, `dumpster.glb`, `road-sign-empty.glb`, `road-side.glb`
- pasta models/road-block/ (Road Block Kit): `rail-straight.glb`, `rail-corner.glb`, `rail-crossing.glb`, `rail-hill.glb` (tiles 1x1), `tunnel.glb`, `tunnel-low.glb`, `tree-forest.glb`, `tree-pine-tall.glb`, `tree.glb`, `rocks-grey-large.glb`

## models/characters/ (Animated Characters Protagonists)
- Modelos (rig 47 nós, ~3.6 de altura em T-pose): `character-medium.glb` (masculino), `character-small.glb`, `character-large.glb`, `character-feminine.glb`
- Animações separadas (mesmo rig): `run.glb` (anim "Run"), `jump.glb` ("Jump"), `crouch.glb` ("Crouch"), `idle.glb` ("Idle"), `walk.glb`, `death.glb`
- Skins (tint/recorte): `skins/adventurer.png`, `criminal-masculine.png`, `cyborg-feminine.png`, `skater-feminine.png`, `skater-masculine.png`
- Como tocar animação externa no Godot: instancie o modelo, ache o `AnimationPlayer`, e adicione a biblioteca do glb de animação (`var ap = anim_scene.instantiate().find_child("AnimationPlayer"); player.get_animation_library("").add_animation_library("ext", ap.get_animation_library(""))`) — ou use `models/mini/` que já traz tudo embutido.

## models/mini/ (Mini Characters — MELHOR para o runner: animações embutidas no próprio glb!)
- `character-male-a.glb`, `character-male-b.glb`, `character-female-a.glb`, `character-female-c.glb`, `character-knight.glb`, `character-alien.glb`
- ~0.77 de altura (escale ~2.3x). Animações embutidas no AnimationPlayer: `sprint`, `jump`, `fall`, `crouch`, `idle`, `walk`, `die`, `emote-yes`, `emote-no`, `pick-up`, etc. — perfeito para corrida/pulo/rolar/morte e para os personagens da loja.

## skyboxes/
- `skybox-day.png`, `skybox-morning.png`, `skybox-night.png` — 4096x2048 equiretangulares. Use em `PanoramaSkyMaterial` (`Sky.sky_material = PanoramaSkyMaterial.new(); mat.panorama = load(...)`) para combinar com os 3 temas.

## ui/
- fontes: `fonts/Kenney Future.ttf`, `fonts/Kenney Future Narrow.ttf` (aplicar em `Theme`/`Label` via `add_theme_font_override` ou `LabelSettings`)
- botões 9-slice (StyleBoxTexture): `buttons/{blue,green,red,yellow,grey}/button_rectangle_depth_gloss.png`, `button_rectangle_gloss.png`, `button_rectangle_depth_gradient.png`, `button_round_depth_gloss.png`, `button_square_depth_gloss.png`, barras `slide_horizontal_color.png`, `slide_horizontal_grey.png` (para barras de progresso/XP/time)
- ícones: `icons/icon_play_light.png`, `icon_arrow_up_light.png`, `icon_arrow_down_light.png`, `icon_repeat_light.png`, `divider.png`

## audio/ (ogg, ótimos para UI e feedback)
- `interface/`: click_001..003, confirmation_001/002, back_001, error_001, open_001, close_001, drop_001, bong_001, select_001, switch_001, tick_001, question_001, pluck_001, maximize_001, minimize_001
- `impact/`: impactMetal_heavy_000, impactMetal_medium_000, impactGlass_heavy_000, impactPlank_medium_000, impactPlate_heavy_000, impactGeneric_light_000, impactBell_heavy_000, footstep_concrete_000..002
- `jingles/`: jingles_STEEL00/04/08, jingles_PIZZI00/03, jingles_SAX00, jingles_HIT00, jingles_NES00 (para nível alcançado / game over / recompensa)
- `ui/`: click1, click2, rollover1, switch1

**IMPORTANTE:** cada pasta de modelos tem um `Textures/colormap.png` próprio que os `.glb` referenciam por caminho relativo — não mova/renomeie os .glb para fora da sua pasta nem apague os `Textures/`.
