---
name: playwright-device-test
description: >-
  Test any website on device profiles — iPhone (e.g. iPhone 17), Pixel, Galaxy,
  iPad, foldables, desktop — using Playwright device emulation. Two modes:
  interactive `npx playwright open --device="..."` and a screenshot matrix
  across several devices. Use whenever the user wants to check how a site looks
  or behaves on a phone or tablet, says "проверь на айфоне", "mobile view",
  "responsive check", "на разных устройствах", mentions `--device`, or gives a
  URL together with a device name — including local DDEV (ddev.site) sites.
---

# Playwright Device Testing

Emulate real devices (viewport, user agent, DPR, touch, mobile browser quirks)
with the Playwright CLI. No project setup needed — `npx` provides Playwright.
If the project has Playwright in `node_modules`, `npx` resolves to it and device
names come from that version.

Two modes:

1. **Interactive** — `npx playwright open` for the user to click around themselves.
2. **Screenshot matrix** — capture the same URL on several devices, analyze the
   images, report issues per device.

Boundaries: for persistent `.spec.ts` E2E suites in a repo use `drupal-playwright-test`;
for interactive MCP browser control without device focus use `playwright-testing`.

## Prerequisites: browser engines

Device profiles are tied to a browser engine — a device family renders with the
engine it really uses, which is what makes emulation realistic:

- iPhone / iPad profiles → **WebKit** (real Safari on iOS; Chrome on iOS is
  WebKit too, so this is the faithful choice)
- Pixel, Galaxy, Desktop profiles → **Chromium** (Chrome/Android)
- Override with `-b chromium|firefox|webkit` after `--device` if needed.

If a command fails with "Executable doesn't exist", install the engine once:

```bash
npx playwright install chromium   # Android + desktop profiles
npx playwright install webkit     # iPhone / iPad profiles
```

The helpers below pin ONE Playwright version (project-local install first, else
the newest npx-cache entry with browsers present) so device names and browser
revisions stay consistent between runs — bare `npx playwright` can resolve to
different cached versions between calls.

## Step 1: List available devices first

Device names differ between Playwright versions — "iPhone 17" only exists in
newer releases — so never guess a name. Verify with the helper (paths are
relative to this skill's base directory):

```bash
bash scripts/list-devices.sh           # all device names (portrait)
bash scripts/list-devices.sh iphone    # filter by substring
```

Pick the matrix from the actual output. A good default set:

| Class                     | Prefer                  | Fallback         |
|---------------------------|-------------------------|------------------|
| Newest iPhone             | iPhone 17 Pro           | iPhone 16 Pro    |
| Small iPhone (tightest)   | iPhone SE (3rd gen)     | iPhone SE        |
| Android phone             | Pixel 9                 | Galaxy S24       |
| Tablet (iPad)             | iPad Pro 11             | iPad Mini        |
| Tablet (Android)          | Galaxy Tab S9           | Galaxy Tab S4    |
| Desktop                   | Desktop Chrome          | Desktop Chrome   |

Orientations: `device-shots.sh` captures every profile in BOTH orientations —
it appends ` landscape` (a separate profile name, e.g. `iPhone 17 landscape`)
whenever that variant exists in the installed version; desktop profiles have
none and are shot once. For manual/interactive runs append ` landscape` yourself.

## Step 2: Interactive inspection

```bash
npx playwright open --device="iPhone 17" https://url.ddev.site
```

Opens a headed browser with full device emulation; the user clicks around.
Useful flags:

```bash
--ignore-https-errors          # self-signed certs (DDEV)
--color-scheme=dark            # dark mode check
--lang=ru                      # locale
--viewport-size="414, 896"     # custom size instead of --device
--load-storage=state.json      # logged-in session (see Step 3)
```

## Step 3: Screenshot matrix

```bash
bash scripts/device-shots.sh https://url.ddev.site shots \
  "iPhone 17" "iPhone SE (3rd gen)" "Pixel 9" "iPad Pro 11" "Galaxy Tab S9" "Desktop Chrome"
```

- Writes full-page PNGs per orientation: `shots/<device-slug>.png` (portrait)
  and `<device-slug>-landscape.png` when the landscape profile exists.
  `PW_ORIENTATIONS=portrait` to skip landscape shots.
- A failing device doesn't stop the loop — check stderr (missing engine →
  install hint, bad name → run `scripts/list-devices.sh`).
- `PW_WAIT_MS=5000` to give JS-heavy pages more settle time (default 3000).
- Pages behind login: `npx playwright open --device="iPhone 17"
  --save-storage=state.json <url>`, log in interactively, close the browser,
  then run the script with `PW_LOAD_STORAGE=state.json`.

## Step 4: Analyze and report

Read the PNGs (image tool) and compare across devices. Look for:

- horizontal overflow / content cut at the right edge
- site rendered as zoomed-out desktop (missing viewport meta or breakpoints)
- tap targets too small; burger menu overlapping content
- inputs with font < 16px (iOS zooms the page on focus)
- hover-only menus unreachable on touch
- fixed/sticky bars covering content; notch/safe-area collisions
- distorted images; optional dark-mode pass with `--color-scheme=dark`

Report per device what is broken and where, then fix and re-run only the
failing devices:

| Device               | Status | Issues                                     |
|----------------------|--------|--------------------------------------------|
| iPhone 17            | ✅     | —                                          |
| iPhone SE (3rd gen)  | ❌     | header overlaps hero, horizontal scroll    |

## DDEV environments

- URL: `https://<project>.ddev.site` (see `ddev describe`); `ddev start` first.
- Both helpers already pass `--ignore-https-errors` for mkcert/self-signed certs.
- If HTTPS still fails (no mkcert CA on host), use the `http://` variant of the URL.

## Scripted per-device check (optional)

For one-off scripted assertions when the project has `@playwright/test`:

```typescript
import { test, expect, devices } from '@playwright/test';

test.use({ ...devices['iPhone 17'] });

test('no horizontal overflow', async ({ page }) => {
  await page.goto('https://url.ddev.site');
  const overflow = await page.evaluate(() =>
    document.documentElement.scrollWidth - document.documentElement.clientWidth);
  expect(overflow).toBe(0);
});
```
