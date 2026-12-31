<p align="center"><img src="docs/icon.svg" width="88" height="88" alt="bscreen icon"></p>

<p align="center"><img src="docs/banner.svg" alt="bscreen" width="100%"></p>

<p align="center"><img src="docs/badge-blood.svg" alt="Blood 0.0.28"> <img src="docs/badge-version.svg" alt="version 0.1.0"> <img src="docs/badge-license.svg" alt="MIT"> <img src="docs/badge-deps.svg" alt="pkg/image"> <img src="docs/badge-tests.svg" alt="tests green"></p>

# bscreen

**Visual regression runner in Blood: screenshots through [blood-browser](https://github.com/context-dot-dev/blood-browser), pixel diff through `pkg/image`.**

`bscreen` captures pages as PNG, compares them pixel by pixel against baselines, writes an overlay diff image (changed pixels in hot coral on a dimmed baseline) and a Markdown report. One native binary (Blood 0.0.28), zero Python.

## Demo

<p align="center"><img src="docs/demo.svg" alt="bscreen terminal demo" width="100%"></p>

<p align="center"><img src="docs/flow.svg" alt="bscreen pipeline" width="100%"></p>

## Build and run

```sh
blood check .
blood test
blood build bscreen.main -o target/bscreen

bscreen snap URL -o FILE [--width N] [--height N] [--full-page] [--wait-for SEL]
bscreen diff A.png B.png [--diff OUT.png] [--tolerance N]
bscreen suite FILE.toml [--update] [--report FILE]
bscreen doctor
bscreen help | --version
```

Needs `blood-browser serve --port 9223` (page API; `--server` or `$BSCREEN_SERVER` overrides the default `http://127.0.0.1:9223`). `doctor` checks it.

### Suite format

```toml
name = "site"
out = "snapshots"          # baselines: snapshots/<name>.png, diffs: snapshots/<name>.diff.png

[[page]]
name = "home"
url = "https://example.com"
width = 1280
height = 720
full_page = false
wait_for = "h1"            # optional CSS selector to wait for
```

`bscreen suite suite.toml --update` writes baselines; a normal run compares each page against its baseline and exits 1 on any mismatch (and writes `snapshots/<name>.diff.png`). `--report FILE` writes a Markdown table.

### Real output

```sh
$ bscreen doctor
blood-browser page API http://127.0.0.1:9223 -> OK {"ok":true}

$ bscreen snap https://example.com -o a.png --width 800 --height 600
saved a.png (78809 bytes PNG) from https://example.com

$ bscreen diff a.png b.png
diff: 800x600, 0/480000 pixels differ (0.00%), max delta 0, tolerance 0

$ bscreen diff a.png c.png --diff d.png; echo "exit=$?"
diff: 800x600, 479998/480000 pixels differ (100.00%), max delta 255, tolerance 0
diff image: d.png (2257 bytes PNG)
exit=1

$ bscreen suite suite.toml --update
suite demo: 2 pages, baselines in snaps/
new  example -> snaps/example.png (78809 bytes PNG, 800x600)
new  plain -> snaps/plain.png (5216 bytes PNG, 400x300)
suite demo: 0 ok, 2 written, 0 failed

$ bscreen suite suite.toml --report report.md
suite demo: 2 pages, baselines in snaps/
ok    example (800x600, 480000 pixels, tolerance 0)
ok    plain (400x300, 120000 pixels, tolerance 0)
suite demo: 2 ok, 0 written, 0 failed
report: report.md (124 bytes)
```

On a mismatch:

```
FAIL  example: 800x600, 479998/480000 pixels differ (100.00%), max delta 255, tolerance 0
      diff image: snaps/example.diff.png (2257 bytes PNG)
suite demo: 1 ok, 0 written, 1 failed
```

## How it works

```
bscreen (one binary)
  ├─ fetch.blood  POST /v1/screenshot (no json:true) -> raw PNG bytes; /health for doctor
  ├─ diff.blood   image.decode -> image.diff (tolerance) -> DiffMetrics; overlay image;
  │               image.png_encode -> PNG; metrics with 2-decimal percentage
  ├─ suite.blood  pkg/toml -> Suite { name, out, pages: [Page] }
  └─ main.blood   snap | diff | suite | doctor | help
```

- Comparison runs inside `pkg/image` (`image.diff`, SIMD path) with per-pixel tolerance = max channel delta (0..255). `mismatched` counts pixels whose delta exceeds the tolerance; `max delta` is the largest observed.
- The overlay dims unchanged pixels to grayscale (`lum/3 + 20`) and paints changed pixels `rgb(255, 64, 96)` — easy to eyeball in a browser.
- Size mismatch is a hard error (`size mismatch: WxH vs WxH`), not a diff.

## Limits and boundaries

- Pixel-exact by default: antialiasing, fonts, scrollbars and animations can differ between runs; use `--tolerance N` or `--wait-for` (deterministic page state) to stabilize. There is no automatic baseline masking.
- Needs the blood-browser HTTP page API on `:9223`; `bscreen` does not drive CDP and cannot click/scroll before capture (only `wait_for` and `full_page`).
- Baselines are PNG files in `out/`; `--update` overwrites them. There is no history/approval UI, only the Markdown report.
- 8 unit tests (`blood test`) + `scripts/smoke.sh` against live blood-browser (snap, identical diff, 100% diff + overlay, suite update/pass/FAIL, report, error paths).

## Provenance

Built on the Blood toolbox of this workspace: [blood-browser](https://github.com/context-dot-dev/blood-browser) for screenshots and the Blood first-party `pkg/image` (PNG codec + `image.diff`) for the comparison — a visual regression tool with no Python, no Node and no ImageMagick.

## License

MIT — see [LICENSE](LICENSE).
