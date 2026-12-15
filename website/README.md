# Website

This website is built using [Docusaurus 2](https://docusaurus.io/), a modern static website generator.

### Installation

```
$ yarn
```

### Local Development

```
$ yarn start
```

This command starts a local development server and opens up a browser window. Most changes are reflected live without having to restart the server.

### Build

```
$ yarn build
```

This command generates static content into the `build` directory and can be served using any static contents hosting service.

### Brand

The site follows the AWS brand (2026) and is laid out to match its sibling, the
[Blockchain Snapshots on AWS](https://awslabs.github.io/blockchain-snapshots/) site: a Black
header and hero with a terminal window, a 1120 px content column, arrow links, and AWS blocks
that open each section (one block is 1/24 of the page width, 60 px at 1440 px). The palette, type roles and the mapping onto Docusaurus and Infima
are in `src/css/custom.css`; the block strips are in `src/components/BrandBlocks/` (the
compositions are in `presets.js`), with glyph outlines copied unchanged from the AWS Brand
Library.

- **Fonts.** `src/css/fonts/` holds four Ember Modern files: Text Regular and Medium, Display
  Medium and Mono Regular. They are unchanged copies of the files the
  [Blockchain Snapshots on AWS](https://awslabs.github.io/blockchain-snapshots/) site ships, which
  its CSS says are the ones aws.amazon.com serves (SHA-256 below). The Mono file is the
  aws.amazon.com build, which differs from the Brand Library's Mono Regular. To remove the fonts,
  delete `src/css/fonts/` and the `@font-face` block in `src/css/custom.css`; the font stacks then
  fall back to Helvetica or Arial. Display Regular and Semi-Mono aren't shipped, so subheads use
  Text and labels use Mono.
  - `AmazonEmberModernDisplay_Md.woff2`: 529f16f595d5e1a4b0fd30447e95d124ccd2991794de008a8a67c348031d66db
  - `AmazonEmberModernMono_Rg.woff2`: e37f9d5a95c2508b64c45aca3119932bfa3757b98eeca93f11fdc29891346a51
  - `AmazonEmberModern_Md.woff2`: 5f0de7a5be965f6d677e9c4db8ff3b916d627b9b013e3a05373e5c72f512f5bc
  - `AmazonEmberModern_Rg.woff2`: 8210b1b594fd929c5178a9b3a5641ee2ed37de0a3d77ad8d30460a71c5e7c13f
- **Logos.** `static/img/AWS_Logo_*.svg` are the library's originals. Don't recolor or edit
  them.
- **Rules to keep.** Surfaces are White, Off-White or Black. Text is Black or White, with
  Warm Gray only for secondary text (24 px and up on light surfaces). No colored text, no
  gradients, shadows, transparency or rounded corners. Sentence case in navigation, buttons
  and labels. Smile Orange is never a background.

### Deployment

Deployment is automated. On every push to `main`, the
[`website-deploy.yaml`](../.github/workflows/website-deploy.yaml) GitHub Actions
workflow builds the site and publishes it to GitHub Pages using GitHub's
first-party Pages actions (build → `upload-pages-artifact` → `deploy-pages` to
the `github-pages` environment). There is no manual deploy step and no push to a
`gh-pages` branch.

The Docusaurus `yarn deploy` / `npm run deploy` command (which would build and
push to a `gh-pages` branch) is **not** used by this repository.

### Diagrams

The blueprint pages import the blueprint READMEs, whose architecture diagrams are Mermaid
flowcharts in fenced `mermaid` code blocks. GitHub renders them natively, and the site
renders them in the browser with `@docusaurus/theme-mermaid` (enabled by `markdown.mermaid`
and `themes` in `docusaurus.config.js`).

`mermaid` is a direct dependency on purpose, kept on the 11.x line: the theme accepts any
`mermaid` from 11.6.0, and with 12.4.1 the second diagram on a page rendered empty. Check
that both diagrams on a blueprint page (for example `/docs/blueprints/base`) still render
before moving to Mermaid 12.

Mermaid's tooltip handlers call `selection.transition()`, which exists only after `d3-transition`
has been loaded. d3 is marked side-effect free, so webpack leaves `d3-transition` out of the
bundle, and every mouse-out from a diagram node throws `tooltipElem.transition is not a function`
(mermaid-js/mermaid#8845). The `keepD3Transition` plugin in `docusaurus.config.js` keeps d3's
entry module, and with it `d3-transition`, in the lazily loaded Mermaid chunk. Remove the plugin
once Mermaid imports `d3-transition` itself (mermaid-js/mermaid#8846). After changing `mermaid`,
`d3` or the bundler, move the mouse over and off a diagram node and check the browser console.
