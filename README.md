# RC Heli Utils for EdgeTX

RC Heli Utils is an EdgeTX Lua TOOL for common RC helicopter setup calculations. It runs entirely on the radio, keeps one local profile per EdgeTX model, and does not change mixers, curves, global variables, or any other model setting.

## Features

- Main- and tail-rotor blade angle calculator
- Angle-to-tip-distance and tip-distance-to-angle calculations
- Separate positive CW and CCW tail pitch limits
- Single-stage and Rotorflight two-stage gear-ratio calculations
- One saved helicopter profile per EdgeTX model
- Metric and imperial units
- 35 built-in helicopter presets from Align, Gaui, Goosky, SAB, Tron, and XLPower
- Editable preset tail limits that can seed future profiles
- Native LVGL touch interface modeled after Rotorflight's EdgeTX tools on color radios
- Encoder- and key-driven monochrome interface for the Taranis X9D+ 2019
- Responsive touch controls for the Radiomaster TX15 and TX16S family

## Compatibility

The application requires **EdgeTX 2.11 or newer** with Lua enabled. The TX16S MK3 requires EdgeTX 2.12 or newer because that is the first stable EdgeTX series supporting that radio.

The color interface uses EdgeTX's native LVGL controls and adapts to these displays:

- TX16S MK1 and MK2: 480x272
- TX15: 480x320
- TX16S MK3: 800x480

The monochrome interface currently supports:

- FrSky Taranis X9D+ 2019: 212x64, controlled with the encoder, `ENT`, and `RTN`

Other radios, OpenTX, and EdgeTX versions older than 2.11 are not currently supported.

## Install from a release

1. Download `rc-heli-utils-edgetx-vX.Y.Z.zip` from the latest GitHub Release.
2. Optionally verify it against the accompanying `.sha256` file.
3. Connect the radio in USB storage mode or insert its SD card into the computer.
4. Extract the ZIP at the **root of the SD card**. The archive already contains the `SCRIPTS/` directory.
5. Safely eject the storage and restart or refresh the radio.
6. Open `System` > `Tools` > `RC Heli Utils`.

Existing `profiles.dat` and `presets.dat` files are not included in release archives, so extracting a new version does not overwrite user data.

## Deploy from a source checkout

Connect the radio in USB storage mode and run:

```bash
./scripts/deploy.sh
```

The deployment helper searches common Linux and macOS mount locations and automatically uses the mounted volume containing the EdgeTX `SCRIPTS` directory. If more than one candidate is found, it stops and asks for an explicit path.

You can still provide the mounted EdgeTX SD-card root explicitly:

```bash
./scripts/deploy.sh /media/user/EDGETX
```

On macOS, a typical command is:

```bash
./scripts/deploy.sh /Volumes/EDGETX
```

Preview the copy without changing the card:

```bash
./scripts/deploy.sh --dry-run
```

The script validates the destination, refuses unsafe paths, copies only the application source, and preserves saved profiles and the editable preset catalog.

## Radio controls

- Tap a card on the main screen to open a calculator or profile editor.
- Tap choices to open native EdgeTX selection menus.
- Tap numeric fields to edit values with the native LVGL number editor.
- Tap the page back button or press `RTN` to return.
- Use the main page back action to close the TOOL.

The physical rotary encoder remains usable through EdgeTX's native LVGL focus handling.

On the Taranis X9D+ 2019:

- rotate the encoder to move through fields;
- press `ENT` to activate an action or start editing a field;
- rotate while editing to change the value;
- press `ENT` again to finish editing;
- press `RTN` to cancel editing or return to the previous screen.

## Profiles

The TOOL identifies the active model through `model.getInfo().filename`, with the displayed model name as a fallback. Each model receives its own profile containing:

- selected preset and gear option;
- metric or imperial display units;
- main and tail blade lengths;
- tail CW and CCW limits;
- transmission type and Z1-Z7 tooth counts.

On color radios, the native LVGL top bar keeps `RC Heli Utils` on the first line and the saved profile name, left aligned, on the second line. The current screen title appears below the top bar. The monochrome header shows the same application and profile information in a compact form. Preset-based profiles show the preset's display name; manual profiles show the active EdgeTX model name. It displays `<no profile>` until a profile has been persisted for the active model.

Open `Edit Profile`, change values, and select `Save Profile` to write them to the SD card. Unsaved profile edits are discarded when leaving the screen.

The profile editor groups all drivetrain fields under `Gear ratio`. A single-stage transmission uses the component names `Motor pinion`, `Main gear`, `Front pulley`, and `Tail pulley`; multi-stage transmissions retain their Rotorflight Z1-Z7 notation. For two-stage transmissions, a `Rotorflight values` section shows the four calculated integer values to enter in the configurator (`Motor pinion`, `Main gear`, `Front pulley`, and `Tail pulley`). Main and tail ratios appear below and update when the preset, gear option, transmission type, or tooth counts change.

Applying a preset initializes blade lengths from the midpoint of its published blade range and copies its current CW/CCW tail defaults. Once created, profile values remain independent from later preset changes.

## Blade angle workflow

The calculator supports two modes:

```text
distance = 2 x blade length x sin(abs(angle))
angle    = asin(distance / (2 x blade length))
```

The screen opens with `Tail rotor` and `Calculate: Angle` selected, using tip distance as the input. You can switch to the main rotor or the inverse calculation when needed. Main-rotor calculations are limited to 25 degrees. Tail calculations accept the full geometrically valid range from 0 through 90 degrees.

For a valid tail result, select `Save Angle` and then:

1. choose `CW` or `CCW`;
2. choose `Profile` or `Preset`;
3. when saving to a preset, choose whether to update the active profile too;
4. confirm the write.

`Save to Preset` is available only when the profile is linked to a preset. Saved preset angles are offered automatically when creating future profiles from that preset.

## Gear ratios in profiles

Supported drivetrains match the mobile application's Rotorflight-oriented definitions:

- Single stage
- Two stage, type 1
- Two stage, type 2
- Two stage, type 3

Set the required drivetrain component tooth counts in `Profile` to see the calculated main and tail ratios. All tooth counts must be positive integers. Gear-ratio configuration and results intentionally live with the saved helicopter profile rather than in a separate calculator screen.

## User data and upgrades

The application stores mutable data in:

```text
/SCRIPTS/RCHELI/profiles.dat
/SCRIPTS/RCHELI/presets.dat
```

Back up these two files before replacing an SD card. The formats are versioned plain text but should normally be edited through the TOOL.

The application merges the editable catalog with the defaults included in each release. New presets are added, distributed metadata is refreshed, saved CW/CCW values are preserved, and unknown older entries are retained instead of being deleted.

If a data file is missing, the TOOL recreates the required defaults. If it is corrupt or cannot be written, the radio displays an error rather than changing the EdgeTX model.

## Development

The SD-card-ready source lives under `sdcard/`. The application UI uses LVGL, while calculation, codec, and catalog modules remain independent from the EdgeTX API so they can run under a desktop Lua interpreter.

Run the test suite with Lua 5.2:

```bash
find sdcard -name '*.lua' -print0 | xargs -0 -n1 luac5.2 -p
lua5.2 tests/test_runner.lua
lua5.2 tests/ui_smoke.lua
lua5.2 tests/bw_ui_smoke.lua
./tests/test_scripts.sh
```

Regenerate the Lua preset catalog from the companion mobile app's JSON export:

```bash
python3 tools/generate_presets.py path/to/model_presets.json \
  sdcard/SCRIPTS/RCHELI/presets/defaults.lua
lua5.2 tools/split_presets.lua sdcard/SCRIPTS/RCHELI/presets/defaults.lua \
  sdcard/SCRIPTS/RCHELI/presets 5
```

The split `bw1.lua` through `bw7.lua` modules contain the same catalog in smaller chunks to reduce peak compilation memory on monochrome radios.

## Creating a release

1. Update `sdcard/SCRIPTS/RCHELI/VERSION` using semantic versioning.
2. Commit and push the change.
3. Create and push the matching tag, for example `v0.2.0` for version `0.2.0`.
4. The GitHub Actions release workflow validates Lua syntax, runs all tests, builds the SD-card ZIP, creates its SHA-256 checksum, and publishes a stable GitHub Release.

The workflow rejects tags that do not match `VERSION`.

## Project layout

```text
sdcard/SCRIPTS/TOOLS/RCHELI.lua       EdgeTX TOOL entry point
sdcard/SCRIPTS/RCHELI/tool.lua        Color/monochrome one-time script selector
sdcard/SCRIPTS/RCHELI/app.lua         Responsive color-radio LVGL interface
sdcard/SCRIPTS/RCHELI/bw_app.lua      Taranis X9D+ 2019 monochrome interface
sdcard/SCRIPTS/RCHELI/lib/            Shared calculations, persistence, and catalog modules
scripts/deploy.sh                      Safe local SD-card deployment
scripts/package.sh                     Reproducible release packaging
tests/                                 Domain, UI smoke, and script tests
tools/generate_presets.py              Mobile JSON to Lua converter
```

## Safety

RC helicopter setup can cause serious injury or property damage. Remove main and tail blades or disconnect motor power while configuring the model, verify directions and limits mechanically, and perform a complete bench test before flight. Calculated values are setup aids, not a substitute for the manufacturer's instructions.

## License

MIT. See [LICENSE](LICENSE).
