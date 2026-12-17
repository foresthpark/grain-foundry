<p align="center">
  <img src="Assets/AppIcon-readme.png" width="128" alt="Grain Foundry app icon">
</p>

<h1 align="center">Grain Foundry</h1>

<p align="center">
  Film looks for Capture One, built into your camera's own color profile.<br>
  A free macOS app for Apple Silicon.
</p>

<p align="center">
  <a href="https://github.com/foresthpark/grain-foundry/releases">Download</a> ·
  <a href="#how-to-use-it">How to use it</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#license">License</a>
</p>

![Grain Foundry previewing Kodak film looks on a portrait](docs/screenshots/1.png)

Grain Foundry takes a film look, such as Kodak Portra 400 or Fuji Velvia 50, and builds it into a copy of your camera's Capture One color profile. You then pick that profile in Capture One like any other, and every photo starts from the film look.

Because the look lives in the camera profile and not in a style, it's applied before everything else. Exposure, white balance, curves and your own styles all work on top of it, exactly as they would on the camera's normal profile. The camera's own color characterization is kept; only the look is added.

## Features

- **Nearly 300 film looks.** Color and black-and-white stocks from Kodak, Fuji, Agfa, Ilford, Polaroid and more, from the free RawTherapee Film Simulation Collection. Many come in pushed and pulled versions (−, Normal, +, ++).
- **Previewed on your own photo.** Drop in a photo you know well and every look is shown on it, so you're judging skin, sky and shadows you recognize.
- **Before and after.** Open any look full size and drag the divider to compare it with Capture One's normal profile, at any strength.
- **Every Capture One camera.** Works with 1,446 of the 1,455 camera profiles that ship with Capture One 16.9. Cameras you already have profiles for are listed first.
- **Install in one go.** Select one look or a whole film maker, set the strength, and Grain Foundry builds each profile and puts it where Capture One finds it.
- **Everything stays on your Mac.** Profiles are built locally from your own Capture One installation.

![Before-and-after comparison of Kodak Portra 400 against Capture One's profile](docs/screenshots/2.png)

## Install

1. Download `GrainFoundry-<version>.dmg` from [Releases](https://github.com/foresthpark/grain-foundry/releases).
2. Open it and drag Grain Foundry to Applications. It's signed and notarized by Apple.

**Requirements:** an Apple Silicon Mac, macOS 14 or later, and Capture One 16 in Applications.

## How to use it

1. **Pick your camera** in the sidebar.
2. **Get the film looks.** On first launch, one click downloads the RawTherapee Film Simulation Collection (about 420 MB). If you already have it, choose its folder instead.
3. **Drop in one of your photos.** Every look is previewed on it. Hover a look and click the compare button, or right-click it, for the before-and-after view.
4. **Select looks and install.** Click looks to select them, or use Select All for a film maker. Set the strength, choose which Capture One profile to build on (Generic, ProStandard and so on), and click **Install**.
5. **Use them in Capture One.** The new profiles appear under your camera in **Base Characteristics → ICC Profile**, named after the film look. Restart Capture One if they don't show up yet.

![A Grain Foundry profile selected in Capture One's ICC Profile menu](docs/screenshots/3.png)

To remove profiles later, click the **Installed** button in the toolbar. Removed profiles go to the Trash.

## How it works

Capture One describes each camera's color with an ICC input profile. Its core is a 3D lookup table from camera color to Lab. Grain Foundry runs every point of that table through the film look:

`Lab → XYZ D50 → linear sRGB → encoded sRGB → Hald look (tetrahedral) → Lab`

The input curves, output curves, white point and Capture One's private tags are copied byte for byte. Only the table changes, so the profile still behaves like the camera's own.

- **Strength** blends the look's result with the original at each point. At 0% the camera's table is kept byte for byte.
- **Grid size.** Profiles are written with a 65³ table, where the camera's own is usually 33³. That roughly halves the error against applying the look directly. With no look applied, a 65³ profile renders the same as the native one in Capture One 16.9 (whole-image mean within 0.1/255 on the test image). Profiles are 1.7 MB each.
- **Out-of-gamut colors.** Color looks carry colors outside sRGB through unchanged. Black-and-white looks flatten them onto sRGB first.

### Accuracy

- ColorSync loads every generated profile, and 0% strength leaves the table byte-identical.
- Measured between grid points: ordinary film looks average about 0.2 ΔE00 against the look applied directly, with P95 under 1. Steep looks (Negative, bleach bypass) reach 15 to 29 in bright highlights at 33³, and 5 to 13 at 129³.
- Tested in Capture One 16.9 on one Fujifilm X100VI RAW with Linear Response: exports through a 65³ profile match the look applied to Capture One's normal export at a mean of about 0.5 ΔE00 (P95 about 1). A Sony A7 V export was checked by eye only, not measured.
- 9 of Capture One's 1,455 bundled profiles aren't supported, because their output curves aren't identity (Leaf and Mamiya ProPhoto, Phase One Effects B&W).

The full measurements are in [docs/validation.md](docs/validation.md).

## Build from source

Requires Xcode 16 / Swift 6, macOS 14 or later, and Apple Silicon. There are no external dependencies.

```sh
swift build -c release
swift test               # tests that need Capture One or the film looks skip when they're absent
./scripts/build-app.sh   # dist/Grain Foundry.app, ad-hoc signed, for local testing
```

To test the looks download against another copy, launch with `GF_LOOKS_URL`. With `GF_LOOKS_URL` alone, the archive's checksum is **not** checked; add `GF_LOOKS_SHA256` to check it against that copy. A normal launch always checks the pinned checksum.

```sh
open --env GF_LOOKS_URL="file://$PWD/dist/HaldCLUT.zip" "dist/Grain Foundry.app"
```

### Release

```sh
VERSION=1.0.0 ./scripts/release.sh
```

Builds the app, signs it with the Developer ID and hardened runtime, packages `dist/GrainFoundry-<version>.dmg`, then notarizes and staples it. It needs the Developer ID certificate in the keychain and notary credentials saved once with `xcrun notarytool store-credentials grain-foundry --apple-id <email> --team-id <team>`.

### Command line

The same engine is available as a command-line tool:

```sh
B=.build/release/grainfoundry

$B scan --camera x100vi                 # bundled base profiles in the installed Capture One
$B inspect HaldCLUT/Negative.png some.icm
$B measure --base FujiX100VI-Generic --look identity "HaldCLUT/Color/Fuji/Fuji 400H 2.png" --strength 50 100

$B compose --base FujiX100VI-Generic FujiX100VI-ProStandard \
           --look "HaldCLUT/Color/Fuji/Fuji 400H 2.png" HaldCLUT/Black-and-White \
           --strength 50 100 --out out
```

Files are named `<CameraPrefix>-GF <Look> <Variant> <Strength>.icm`, so Capture One groups them with the camera. Existing files are never overwritten without `--force`. `--grid N` sets the table size (adding ` gN` to the name), and `--resample tetrahedral` changes how new points are filled (trilinear by default, which matches ColorSync).

## License

Grain Foundry's code is MIT licensed, see [LICENSE](LICENSE).

The film looks are the RawTherapee Film Simulation Collection 2015-09-20 by Pat David, Pavlov Dmitry and Michael Ezra, licensed [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). They aren't part of this repo. The app downloads them on request from an unmodified mirror on this repo's [`looks-2015-09-20` release](https://github.com/foresthpark/grain-foundry/releases/tag/looks-2015-09-20), so it doesn't add load to RawTherapee's server.

Generated profiles are for your own copy of Capture One. They keep Capture One's proprietary camera data, and Capture One's license agreement (section 4.1) restricts modifying or creating derivative works of its software and bundled materials, which may include these profiles. Check your license before using Grain Foundry, and don't share the profiles you make. Grain Foundry grants no rights in Capture One's material, and its authors don't publish generated profiles.

Camera profiles are Capture One's proprietary data. Grain Foundry reads them from your Capture One installation and never redistributes them. Film stock names are trademarks of their owners, used only to say which film each look approximates. Grain Foundry is not affiliated with Capture One, RawTherapee or any film maker. The Grain Foundry name and icon are not covered by the MIT License. Full details are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
