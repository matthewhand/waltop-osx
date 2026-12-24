# waltop-osx

**Pen pressure for the WALTOP Slim Tablet 12.1" (`172f:0031`) on macOS — in userspace, no kext, no SIP changes.**

[Windows 11 version](https://github.com/matthewhand/waltop-win11) · [Download for Windows](https://github.com/matthewhand/waltop-win11/releases/latest) · [macOS build checks](https://github.com/matthewhand/waltop-osx/actions/workflows/macos.yml)

On the tested Mac, the tablet delivered position and buttons but applications
received flat pressure. `waltopd` reads the pressure through IOKit and republishes
it with the rest of the pen state as CoreGraphics tablet events.

**Status: working.** Verified drawing with pressure in Krita on one machine — see
[Testing scope](#testing-scope). No kernel extension involved.

> **Compatibility** — Hands-on testing covered one Intel Mac with macOS 14.
> Automated checks on Intel and Apple Silicon build the Swift tools and test
> event encoding. Physical drawing on Apple Silicon remains unverified.

---

## The device

| | |
|---|---|
| USB ID | `172f:0031` (vendor `0x172F`, product `0x0031`) |
| Marketing name | WALTOP Slim Tablet 12.1" |
| Reported by | `Slim Tablet` / `WALTOP International Corp.` |
| Interface | 1x USB 1.10 HID, 1 interrupt endpoint, 12 Mb/s |
| Coordinate range | `0..10000` × `0..6250` (as reported by the author's unit) |
| Pressure range | `0..1023` (as reported by the author's unit) |

These values come from the one unit this project was developed on. Other units,
rebadged variants, or firmware revisions have not been examined.

Not supported: **tilt** and **multi-touch**. The shim only handles X, Y, pressure,
tip, barrel and in-range; no tilt or touch data was seen from the author's unit.

---

![WALTOP SlimTablet retail box](docs/tablet-reference.jpg)

<sub>*WALTOP SlimTablet retail box. Photo: [DonanımHaber forum listing](https://forum.donanimhaber.com/satildi-waltop-slim-a4-12-1-grafik-tablet-az-kullanilmis-eksiksiz-temiz--113088510), posted by tysonpearl.*</sub>

![The tablet from above, with the printed shortcut overlay and the Tablet Application Guide booklet](docs/tablet-top-down.jpg)

<sub>*The tablet from above, with its printed shortcut overlay and the "Tablet Application
Guide" booklet. Photo: [DonanımHaber forum listing](https://forum.donanimhaber.com/satildi-waltop-slim-a4-12-1-grafik-tablet-az-kullanilmis-eksiksiz-temiz--113088510), posted by tysonpearl.*</sub>

![The tablet's drawing surface at an angle, showing the row of hotkey squares](docs/tablet-surface.jpg)

<sub>*The drawing surface and hotkey squares. Photo: [DonanımHaber forum listing](https://forum.donanimhaber.com/satildi-waltop-slim-a4-12-1-grafik-tablet-az-kullanilmis-eksiksiz-temiz--113088510), posted by tysonpearl.*</sub>

<sub>*All three photos come from a used-sale listing titled "[SATILDI]Waltop Slim A4 12.1'
Grafik Tablet" on the DonanımHaber forum (December 2015). They are not of the author's
unit, and the USB ID of the tablet in the listing is not known. No licence was stated;
they are used for identification only and will be removed on request. See
[ATTRIBUTIONS.md](ATTRIBUTIONS.md).*</sub>

---

## How the pen data reaches Krita

### 1. Pressure reaches IOKit but applications report zero

The tested device exposes a pressure element with range 0–1023 on Digitizers
page `0x0D`, usage `0x30`. This is the standard **Tip Pressure** usage. The same
number means X on Generic Desktop page `0x01`. Digitizers usage `0x33` means
Touch. See the [USB HID Usage Tables, section 16](https://usb.org/sites/default/files/hut1_2.pdf#page=162).

An earlier explanation confused the two usage pages. The precise reason why
the native events had flat pressure remains unknown. The [Windows investigation](https://github.com/matthewhand/waltop-win11/blob/main/docs/protocol.md)
also found unusual X/Y units, a separate descriptor field.

Here is the raw pressure series captured during a real stroke.

```
635 → 651 → 664 → 675 → 683 → 690 → 697 → 701 → 704 → 707 → 710 → 712 → 713 → 714
→ 710 → 704 → 695 → 683 → 668 → 649 → 629 → 604 → 576 → 544 → 502 → 460 → 418 → 373 → 324 → 269 → 0
```

A clean analog ramp, peak, and decay.

### 2. Krita needs a matching proximity event

Even with pressure available, a Qt application (Krita) registered **no tablet at all** —
no pressure, no click, nothing. Qt registers a tablet device only when a proximity
event carries the **same device id** as the point events and has the **"enter" flag
set** (`qnsview_tablet.mm:76-82`). The first shim got both wrong, so Qt read every
proximity event as *"device 0 has left"*, deregistered the pen, and silently discarded
all 1638 tablet point events it was sent.

Fixing `makeProximity()` (see the source) is what made drawing work at all.

---

## The fix: `waltopd`

The single-file Swift program runs in userspace.

1. **Seizes** the device (`kIOHIDOptionsTypeSeizeDevice`) to prevent duplicate native events.
2. **Reads the raw HID elements** — X, Y, pressure, tip, barrel, in-range — itself.
3. **Republishes** them as correctly-formed CoreGraphics tablet events (a proximity
   *enter*, then a stream of `tabletPointer` events carrying real pressure and the tip
   button bit).

Applications using Qt additionally need to trust the tablet event's own button bits:

```
QT_MAC_TABLET_IGNORE_BUTTON_MAPPING=1
```

Without it Qt decides "pen down" from its internal mouse state, which a synthetic
tablet event never updates.

---

## Install

The repository contains **source only — no prebuilt binary in the tree**. Build it
once with the Xcode Command Line Tools (`xcode-select --install` if `swiftc` is
missing):

```sh
git clone https://github.com/matthewhand/waltop-osx.git
cd waltop-osx
swiftc -O -o tools/waltopd tools/waltopd.swift
./tools/waltopd --selftest
```

This produces `tools/waltopd`: a single self-contained executable with no runtime
dependencies, which you can copy anywhere.

*(No prebuilt binary is published at present. The repository itself never stores a
binary — see [.gitignore](.gitignore).)*

---

## Usage

Save and quit Krita first. From the repository root run

```sh
./kritadraw.sh
```

The launcher builds the shim when needed, waits for it to acquire the tablet,
then starts Krita with `QT_MAC_TABLET_IGNORE_BUTTON_MAPPING=1` for this launch
only. Leave the terminal open. Quitting Krita or pressing Ctrl-C stops the
shim started by this launcher. It refuses to terminate an existing session.

For a manual launch, run `./tools/waltopd` in the foreground. Once the log
says `[ready] SEIZED`, use a second terminal to run
`open --env QT_MAC_TABLET_IGNORE_BUTTON_MAPPING=1 -a Krita`. Stop the shim
with Ctrl-C. If you used the old launcher's session-wide setting, you can
remove it with `launchctl unsetenv QT_MAC_TABLET_IGNORE_BUTTON_MAPPING`.

### Options

| Flag | Effect |
|---|---|
| `--list` | List attached HID devices with vendor/product IDs, then exit |
| `--selftest` | Run the built-in event-encoding regression tests, then exit |
| `--no-seize` | Do not seize the device (debug; broken events interleave) |
| `--csv` | Record position and pressure samples. Off by default. The older `--no-csv` flag is still accepted. |
| `--log-file PATH` | Write the log to `PATH` (default `./waltopd.log`) |
| `--debug` | Log every raw HID event |
| `--help` | Show usage |

### Output

| File | Contents |
|---|---|
| `waltopd.log` | Per-stroke summaries, 5-second stats, readiness checks |
| `waltopd-samples.csv` | With `--csv`, record `timestamp,mode,x,y,pressure_raw,pressure_norm,tip` up to 60 times per second. |

The launcher writes logs inside `tools/`. Manual runs use the current directory unless you set `--log-file`. Both `--debug` and `--csv` can record drawing coordinates. Review any log before sharing it.
Each new log retains the previous file with a `.1` suffix. With CSV logging off, existing CSV files are left alone.

---

## Troubleshooting

**Nothing draws at all.** Check `waltopd.log` for `[ready] SEIZED the tablet`. Check the terminal app's Input Monitoring and Accessibility permissions in System Settings.
If you started Krita before the shim, save your work, quit Krita and use `./kritadraw.sh`.

**"tablet not found".** The shim matches `172f:0031` exactly. Run:

```sh
./tools/waltopd --list
```

and look for vendor `0x172f`. Confirm your device is attached and, if it is a different
WALTOP model, change `VENDOR`/`PRODUCT` at the top of `waltopd.swift`.

**Pressure is erratic or double.** You are running with `--no-seize`, so the OS's broken
events are interleaving with the shim's. Drop the flag.

**"another waltopd is already running".** Quit the previous launcher session or stop the foreground process with Ctrl-C.

**Pressure still 0 in the log.** Look for `[warn] no pressure element bound`. Your unit
may declare pressure differently; the element cookies are logged at startup as
`[hid] bound x=… pressure=…`.

**Coordinates land on the wrong display.** The shim currently maps the tablet across the
main display only (`CGMainDisplayID()`). Multi-monitor mapping is not implemented.

---

## Testing scope

The original hands-on drawing test used one machine and one tablet. The CI
checks cover compilation, HID usage matching, event encoding, the launcher
and startup without a tablet. They cannot verify the feel of a physical pen.

| | |
|---|---|
| OS | macOS 14.8.7 (Sonoma) |
| Architecture | Intel (`x86_64`) |
| Application | Krita 5.3.4.1 (Qt 5) |

### Explicit non-claims

- Not tested on any other `172f:*` product, or on any rebadged or similar-looking
  tablet. Other models may have different descriptors.
- Physical drawing tests on Apple Silicon and other macOS versions are still needed.
- Not tested with any application other than Krita.
- Assumes the tablet reports X/Y/pressure at the standard element locations and a
  `0..10000 × 0..6250` area. Other firmware revisions may differ — `--list` and the
  `[hid] bound` log line are your first stop if so.

---

## Design

The shim reads IOKit elements and posts CoreGraphics events. It leaves the
USB descriptor, installed drivers and system security settings alone. The
built-in `--selftest` checks pressure usage matching, device IDs, proximity,
button states and pressure encoding without posting events. The standalone
`tools/selftest.swift` diagnostic is different and posts test events.

## Layout

```
waltop-osx/
├── README.md              this file
├── ATTRIBUTIONS.md        third-party material (photo sources)
├── kritadraw.sh           one-command launch for Krita
├── LICENSE                MIT
├── docs/
│   ├── tablet-reference.jpg   retail box (third-party photo)
│   ├── tablet-top-down.jpg    tablet from above (third-party photo)
│   └── tablet-surface.jpg     drawing surface (third-party photo)
└── tools/
    ├── waltopd.swift      the shim (single file; build to `waltopd`)
    ├── selftest.swift     standalone CGEvent delivery probe
    ├── PressureTap.swift  pressure reported to applications via CoreGraphics
    ├── ModeSwitch.swift   feature-report mode switch probe
    └── ModeSweep.swift    descriptor-capture across modes
```

Compiled binaries and runtime output (`*.log`, `*.csv`, `*.lock`) are git-ignored;
only source is committed. Build the shim with the command in [Install](#install).

---

## License

MIT — see [LICENSE](LICENSE). The photos in `docs/` are third-party images from a
DonanımHaber forum listing; no licence was stated and they are not covered by the MIT
licence. See [ATTRIBUTIONS.md](ATTRIBUTIONS.md).
