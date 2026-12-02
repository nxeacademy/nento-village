# Third-Party Assets — Credits & Licenses

All assets below are **CC0 1.0 Universal (public domain)** — free for commercial use and
redistribution, no attribution required. Credits are recorded anyway as good practice.
Download date for all entries: **2026-12-02**. Processing applied to textures (per design §5
grade): desaturate ~25%, contrast −10%, downscaled to ship sizes, saved as quality-88 JPG
(opaque) / PNG (alpha). Models are shipped unmodified from their packages.

## Textures — `assets/textures/external/`

| File(s) | Asset | Author / Source | License | Original → Processed |
|---|---|---|---|---|
| `grass_ambientcg_1024.jpg`, `grass_ambientcg_512.jpg` | Grass001 (Color map, 1K-JPG pack) | ambientCG — https://ambientcg.com/view?id=Grass001 | CC0 1.0 (license verified at https://ambientcg.com/license — "Creative Commons CC0 1.0 Universal License"; the ZIP itself ships no license file) | 1024×1024 JPG 1,764,300 B → 288,549 B (1024) / 73,792 B (512) |
| `dirt_ambientcg_1024.jpg`, `dirt_ambientcg_512.jpg` | Ground037 (Color map, 1K-JPG pack) | ambientCG — https://ambientcg.com/view?id=Ground037 | CC0 1.0 (same verification as above) | 1024×1024 JPG 2,187,764 B → 504,392 B (1024) / 108,689 B (512) |
| `road_asphalt_polyhaven_1024.jpg`, `road_asphalt_polyhaven_512.jpg` | aerial_asphalt_01 (Diffuse, 1K) | Poly Haven — https://polyhaven.com/a/aerial_asphalt_01 | CC0 (verified at https://polyhaven.com/license; file MD5 `b41fc0114556f15fe59b260cf0978b89` matches the Poly Haven API record) | 1024×1024 JPG 635,143 B → 369,194 B (1024) / 70,329 B (512) |
| `foliage_sprites/foliage_sprite_0001_256.png`, `_0010_`, `_0025_`, `_0040_` | Foliage Sprites (PNG/Flat: sprite_0001, 0010, 0025, 0040) | Kenney — https://kenney.nl/assets/foliage-sprites | CC0 1.0 — **License.txt verified inside the downloaded package** (copy: `assets/models/external/licenses/Kenney_FoliageSprites_License.txt`) | 1024×1024 PNG ~7–23 KB each → cropped + 256×256 PNG, 3–19 KB each |

Note: Kenney Foliage Sprites are white tintable silhouettes by design — tint green via
material/modulate in-engine for grass cards.

Intended use: grass_ambientcg = terrain grass albedo; dirt_ambientcg = dirt/path ground;
road_asphalt_polyhaven = road albedo; foliage sprites = alpha grass/foliage cards.

## Models — `assets/models/external/kenney_nature/` (26 GLBs)

Trees: `tree_default`, `tree_oak`, `tree_detailed`, `tree_fat`, `tree_small`, `tree_tall`,
`tree_simple`, `tree_thin`, `tree_palm`, `tree_pineDefaultA`, `tree_pineDefaultB`,
`tree_pineRoundA`, `tree_pineTallA`, `tree_pineSmallA` · Plants/props: `plant_bush`,
`plant_bushDetailed`, `plant_flatTall`, `grass`, `flower_redA`, `flower_yellowA`,
`flower_purpleA`, `mushroom_red`, `rock_largeA`, `rock_smallA`, `stump_round`, `log`.

- Pack: **Nature Kit 2.1** (330 assets; only the 26 above were copied in)
- Author: **Kenney** — https://kenney.nl/assets/nature-kit
- License: **CC0 1.0 — License.txt verified inside the downloaded package**
  (copy: `assets/models/external/licenses/Kenney_NatureKit_License.txt`)
- Format: GLB (from the pack's "Models/GLTF format"), unmodified, ~5–25 KB each.

## Models — `assets/models/external/kenney_fantasy_town/` (5 GLBs)

`stall.glb`, `stall-red.glb`, `stall-green.glb`, `stall-bench.glb`, `stall-stool.glb`

- Pack: **Fantasy Town Kit 2.0** — Author: **Kenney** — https://kenney.nl/assets/fantasy-town-kit
- License: **CC0 1.0 — License.txt verified inside the downloaded package**
  (copy: `assets/models/external/licenses/Kenney_FantasyTownKit_License.txt`)
- Format: GLB, unmodified, 12–27 KB each. Intended use: market stalls.

## Not landed (attempted, failed — see agent report)

- **Quaternius Stylized Nature MegaKit** (CC0, itch.io): itch.io direct download is
  login/JS-gated; two attempts (page scrape + download_url endpoint) returned no file.
  Kenney Nature Kit GLBs above cover the tree/prop need instead.
- Poly Haven `fir_tree_01` model was evaluated but not shipped (multi-file glTF + many
  texture maps, heavier than the Kenney GLBs for the same job).

## Size accounting

- Textures external: 1,462,409 B (~1.39 MB)
- Models external: 399,480 B (~0.38 MB, incl. license copies)
- **Total added: ~1.78 MB** (budget was ≤ +7 MB net in APK)
