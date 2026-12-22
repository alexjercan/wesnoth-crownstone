# Player website

The player website is a static site built from the TypeScript project in `web/`. It has an overview page, a hero grid, one page per hero, a searchable item shop, one page per item, four mechanics pages, and a credits page. The build writes the site to `web/dist/`. Git ignores `web/dist/`, so do not commit it.

## Layout

- `web/webpack.config.ts` runs two compilers in order:
    1. `renderer` bundles `src/site/render.tsx` for Node into `web/.cache/render.cjs`.
    2. `client` bundles `src/client/main.ts` and `src/styles/site.css` for the browser with hashed file names. Its `SitePlugin` then runs the renderer and writes every page and image to `dist/`.
- `src/site/data/` loads the game data into typed models. There is one module for each source:
    - `units.ts`: `units/heroes.cfg`
    - `site.ts`: `data/hero-rework.json`, and the joined hero and item models
    - `catalog.ts`: `lua/shop_catalog.lua`, through `web/scripts/catalog.lua`
    - `guides.ts`: `data/hero-guides.json`
    - `images.ts`: Wesnoth and add-on images
    - `credits.ts`: `web/data/wesnoth-credits.csv`
- `src/site/content/` holds the text and media data that is not in the game files. The website is the source of truth for the mechanics:
    - `mechanics/`: one TSX file for each mechanics section. `<Ref to="id">` links to a hero, skill, item, family or section by id.
    - `skills.ts`: the role of each hero, and the rank demos and hex diagrams of each skill
    - `item-icons/`: the 16x16 SVG source of each item icon. `scripts/generate_item_icons.py` renders them to `images/items/`.
    - `pass-map/`: Wesnoth renders of Crownstone Pass for the map views on the objectives page, from `scripts/render_pass_map.py`. `data/pass-map.ts` places the markers from `maps/Crownstone_Pass.map` and groups the camp markers as `lua/camps.lua` does. See [regenerate the map](map.md#edit-or-regenerate).
    - Item families are in `FAMILIES` in `src/site/config.ts`.
- `src/site/pages/` holds one TSX component for each page type. `src/site/components/` holds shared parts: the layout, images, the filter bar and the previous/next footer. Preact renders the components to static HTML at build time. The pages do not load Preact.
- `src/client/` holds the browser script as small modules: menu, filters, item preview, skill tabs and demos, map views, arrow keys, and the table of contents. Every page works without the script.
- `src/shared/text.ts` holds the search and effect text rules that the pages and the script share.
- `dist/media` is a link to `clanker/media`, so the build does not copy the demo videos.

The build fails if a source is missing or does not match. For example, it fails on a wrong hero or item count, a hero with no skill content, an item with no family, a missing image, or a Wesnoth image with no credit row.

To change the site, edit the game data or the code and content in `web/src/`, then build again.

## Build and preview

Run these commands from the project root in fish. The first command installs the packages from `web/package-lock.json`:

```fish
nix develop --command npm --prefix web ci
nix develop --command npm --prefix web run build
python3 -m http.server 8000 --bind 127.0.0.1 -d web/dist
```

Then open <http://127.0.0.1:8000/>. Each route is a directory with an `index.html`, so links such as `/hero/duelist` and `/items/?q=vampirism` work after a refresh.

For live editing, use the dev server. It rebuilds when the code, the content or the game data changes, and it serves the videos from `clanker/media`:

```fish
nix develop --command npm --prefix web run dev
```

To host the site below a sub-path, build with a base path. When you copy the site to a host, follow the `dist/media` link:

```fish
nix develop --command npm --prefix web run build -- --env base=/crownstone/
cp -rL web/dist /tmp/claude-1000/site
```

## Publish

The **Deploy website** workflow (`.github/workflows/pages.yml`) builds the site with the base path `/wesnoth-crownstone/` and deploys it to <https://alexjercan.github.io/wesnoth-crownstone/>. It runs on pushes to `master` that change the site, the media or the game data. To deploy by hand, run it from the Actions tab.

After you add a Wesnoth image, refresh the credits from the Wesnoth `copyrights.csv`:

```fish
nix develop --command npm --prefix web run build -- --env refreshCredits=/path/to/copyrights.csv
```

## Checks

Run all checks after changes to the site, heroes or items:

```fish
nix develop --command npm --prefix web run check
```

`check` runs these steps in order:

1. `typecheck` runs `tsc` in strict mode on the site, the script, the tests and the webpack config.
2. `build` builds the site.
3. `test` (`web/test/static.ts`) checks every route, the 10 hero and 41 item pages, headings, ids, image text, internal links, anchors, CSS references and the media link.
4. `test:browser` (`web/test/browser.ts`) needs Chromium. It loads every page at desktop and phone width and checks for console errors, failed requests, sideways overflow, fonts and images. It also checks:
    - the phone menu and refresh on direct links
    - hero and item filters, search with punctuation, the clear button and the empty result
    - URL state and the back button
    - skill tabs and keys, demo buttons and videos, and the control clips
    - keyboard focus, and the pages without JavaScript

Node runs the TypeScript tests directly, so they need no build step.

## Assets and licenses

The site code is MIT, like the add-on. Wesnoth images and the demo videos are GPL v2 or later. Montaga and Open Sans are under the SIL Open Font License; the license texts are in `web/src/fonts/`. The `/credits/` page lists every source.
