# Validation log

## 2026-12-16 — off-grid accuracy, Fuji X100VI (Capture One 16.9.0.10)

Environment: macOS 15 (Darwin 24.5.0), Apple Silicon, Swift 6.1.2 / Xcode 16.4, release build. Engine: ColorSync, relative colorimetric. 22 Swift tests pass.

Method (`grainfoundry measure`): 100,000 deterministic camera RGB samples (256-step gray ramp + SplitMix64 uniform, seed 1).
- **Direct:** the native profile → ColorSync → Lab, then the look applied in float64 to that exact Lab.
- **Baked:** the composed profile → ColorSync → Lab.

The table reports CIEDE2000 between the two. That isolates what baking the look into the 33³ grid costs, because ColorSync interpolates both profiles the same way. It uses the production look math on both sides, so it does **not** check that the math is right (the ColorSync sRGB-camera test, the identity tests and the audit's manual LittleCMS checks cover that).

| Base | Look @100% | Gamut | Mean | P95 | P99 | Max | Worst region |
|---|---|---|---:|---:|---:|---:|---|
| Generic | identity (noise floor) | extend | 0.000 | 0.001 | 0.001 | 0.002 | — |
| ProStandard | identity | extend | 0.000 | 0.001 | 0.001 | 0.140 | out of sRGB |
| Generic | Fuji 400H 2 | extend | 0.209 | 0.599 | 1.011 | 2.63 | mid blues |
| Generic | Kodak Portra 400 2 | extend | 0.249 | 0.744 | 1.233 | 3.51 | dark blue-cyans |
| Generic | Fuji Velvia 50 | extend | 0.145 | 0.442 | 0.767 | 2.17 | dark blues |
| Generic | Kodak Ektar 100 (level 16) | extend | 0.161 | 0.431 | 0.732 | 2.17 | near-white, saturated reds |
| Generic | Ilford Delta 100 | clip | 0.103 | 0.328 | 0.961 | 4.70 | dark saturated reds (L* only) |
| Generic | BleachBypass1 | extend | 0.509 | 1.995 | 4.398 | 16.32 | bright saturated blues near L* 100 |
| Generic | Negative | extend | 0.458 | 1.932 | 4.633 | 27.07 | near-white highlights (inversion) |
| ProStandard | Kodak Portra 400 2 | extend | 0.249 | 0.757 | 1.286 | 4.09 | |
| ProStandard | BleachBypass1 | extend | 0.539 | 2.245 | 5.125 | 15.25 | |
| ProStandard | Negative | extend | 0.452 | 1.857 | 4.511 | 28.96 | |

Other findings:
- At 0%, every look and both policies gave ΔE00 0.000: the CLUT bytes are untouched.
- At 1%, colour looks stayed at max ≤ 0.13.
- At 50%, errors were about half of the 100% figures.
- With `clip`, 1% already shows max 2.2 (400H, Ilford) against a clipped direct reference. Clip error comes mostly from the clip boundary, not from strength.
- For 400H at 100%, clip was slightly worse than extend (max 3.94 vs 2.63).

### Reading

- **Ordinary film looks (400H, Portra, Velvia, Ektar, Ilford):** mean about 0.2 and P95 under 1 ΔE00. The worst samples reach 2–4.7, in dark saturated blues and reds. That's close enough to try in Capture One.
- **Steep looks (Negative, bleach bypass):** large worst cases (15–29) in bright, near-white or saturated highlights. There the look changes faster than a 33³ grid can follow, and some direct values exceed L* 100, beyond what a v2 Lab code can encode.

## 2026-12-16 — grid density (phase D), Fuji X100VI Generic

`compose`/`measure --grid N`. New nodes interpolate the base CLUT in post-input-curve coordinates; input curves, output curves and every other tag are kept as they were.

**Resampling alone (identity look, no creative change) vs native:**

| Grid | Resampling | Mean | P99 | Max | Gray ramp max |
|---|---|---:|---:|---:|---:|
| 33 (native) | — | 0.000 | 0.001 | 0.002 | 0.001 |
| 65 | tetrahedral | 0.048 | 0.436 | 1.352 | 0.519 |
| 65 | trilinear | 0.001 | 0.004 | 0.008 | 0.007 |
| 129 | tetrahedral | 0.059 | 0.497 | 1.336 | 0.564 |

ColorSync interpolates mft2 CLUTs trilinearly. Because 65 = 2·32 + 1 nests the 33 grid, trilinear resampling reproduces the native transform exactly under ColorSync. Tetrahedral resampling shifts the camera's own colours by up to 1.35 ΔE00. **Resampling is only safe if it matches the renderer's interpolation, and Capture One's is unknown.** Trilinear is the default; `--resample tetrahedral` exists for the Capture One test.

**Looks at 100%, trilinear resampling (mean / P99 / max ΔE00):**

| Look | 33³ | 65³ | 129³ |
|---|---|---|---|
| Fuji 400H 2 | 0.21 / 1.01 / 2.63 | 0.12 / 0.49 / 1.61 | 0.08 / 0.30 / 0.96 |
| Kodak Portra 400 2 | 0.25 / 1.23 / 3.51 | 0.13 / 0.57 / 1.71 | 0.09 / 0.32 / 0.97 |
| Ilford Delta 100 (clip) | 0.10 / 0.96 / 4.70 | 0.06 / 0.40 / 3.31 | 0.05 / 0.18 / 1.98 |
| BleachBypass1 | 0.51 / 4.40 / 16.3 | 0.22 / 2.00 / 11.1 | 0.13 / 1.53 / 4.83 |
| Negative | 0.46 / 4.63 / 27.1 | 0.15 / 2.04 / 17.3 | 0.05 / 0.78 / 12.6 |

Profile size: 33³ 0.22 MB, 65³ 1.7 MB, 129³ 13 MB. Capture One 16.9 ships 65³ input profiles itself (PhaseOneIQ180 Flat Art), so it accepts at least that size; 129³ is untested in Capture One.

Negative's remaining worst case is near-white camera RGB (≈0.97–0.99), where the inversion is steepest; denser grids shrink it but don't remove it.

### Capture One test set (`out/c1-test/`; results below)

1. **Interpolation:** `identity … g65` (trilinear) and `identity … g65 tet` vs native FujiX100VI-Generic. The one that renders identically to native shows Capture One's interpolation, and that one should be the default.
2. **Grid benefit:** Negative, BleachBypass1 and Portra 400 2 at 33 / g65 / g129. Look at bright highlights and saturated blues.
3. Also confirm that Capture One loads the 13 MB g129 profiles.

### Capture One results (screenshots of DSCF8019.RAF, X100VI, Capture One 16.9)

- **Native Generic vs `identity g65` vs `identity g65 tet`:** whole-image mean RGB within 0.1/255 of each other, and identical in dark regions. Capture One loads 65³ input profiles and renders a resampled base like the native one. The screenshot can't tell which interpolation Capture One uses, and the choice isn't visible.
- **BleachBypass1 g65 vs g129:** mean absolute pixel difference 0.09/255 after alignment, so 129³ adds nothing visible. The look renders as expected (muted colour, hard contrast, brighter image); the sky goes almost to white, partly because Capture One's curve applies after the input profile.

### Capture One export comparison (`grainfoundry compare`)

DSCF8019.RAF, Capture One 16.9, Linear Response for all variants, 16-bit TIFF, sRGB IEC61966-2.1, 5152×7728 (39.8 M pixels).

The reference is the HaldCLUT applied to the native-Generic export, i.e. "Capture One rendering, then the look". It is compared with the export through the baked profile, i.e. "the look inside the input profile, then Capture One's processing". ΔE00 per pixel:

| Look | Grid | Mean | Median | P95 | P99 | Max |
|---|---|---:|---:|---:|---:|---:|
| Negative | 65³ | 0.46 | 0.36 | 0.94 | 1.41 | 46.0 |
| Negative | 33³ | 0.47 | 0.36 | 0.94 | 1.60 | 46.0 |
| BleachBypass1 | 65³ | 0.45 | 0.35 | 1.19 | 2.07 | 7.3 |
| BleachBypass1 | 33³ | 0.49 | 0.37 | 1.31 | 2.48 | 12.8 |
| Kodak Portra 400 2 | 65³ | 0.54 | 0.46 | 1.23 | 1.64 | 6.1 |
| Kodak Portra 400 2 | 33³ | 0.60 | 0.51 | 1.37 | 1.83 | 6.0 |
| Fuji 400H 2 | 65³ | 0.41 | 0.35 | 0.87 | 1.28 | 9.4 |
| Fuji 400H 2 | 33³ | 0.42 | 0.36 | 0.91 | 1.30 | 9.6 |

**Reading:**

- In Capture One, baking the look into the input profile gives practically the same result as applying the HaldCLUT to the rendered image: mean about 0.5 ΔE00, P95 about 1. Capture One's processing after the input profile (with Linear Response) does not distort the look.
- 65³ is equal or better everywhere. The clearest gain is BleachBypass1 highlights (P95 2.44 → 1.49, max 12.8 → 7.3). For gentle looks the gain is small (Portra mean 0.60 → 0.54).
- The extreme maxima (Negative 46) sit in highlights that are clipped in the native export (sunlit moss, specular ferns). The reference has no data there, while the baked profile still sees the unclipped camera data. That is a limit of the reference method, not an error in the profile.
- The flat error of about 0.4 even in smooth areas is about four times the ColorSync simulation. That points to small differences in Capture One's own pipeline (output conversion, rounding), not to the grid.
- At 33³, BleachBypass1's heatmap shows blocky edges typical of a coarse grid; at 65³ they are fainter.

**Decision confirmed:** 65³ stays the default.

**Decision:** 65³ trilinear is the `compose` default. At 0% the base grid is kept byte-identical. Base grids larger than 65 are never downsampled.

Not done: identifying Capture One's interpolation (no visible difference, low priority), a LittleCMS engine in the package, RAW comparisons against RawTherapee, visual signoff.
