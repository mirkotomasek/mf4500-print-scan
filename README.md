# mf4500-print-scan

Print and scan from a Mac with a Canon i-SENSYS / imageCLASS **MF4500 series** printer
(such as the MF4570dn) **without installing a driver**. These printers only speak Canon's
proprietary UFR II LT language; this app makes them look like an AirPrint printer to macOS.

> A fork of [**pkhr/mf4700-print-scan**](https://github.com/pkhr/mf4700-print-scan), which did the hard part:
> the open UFR II LT encoder, the scan client and the app. This fork adds the MF4500 series,
> two-sided printing, paper types and more. See [What this fork changes](#what-this-fork-changes)
> and [Credits](#credits). For an MF4700-series printer, use the original.

![The app's panel while printing](docs/panel.jpg)

Not made, endorsed or supported by Canon.

## Features

* Printing from any Mac app at 600 or 1200x600 dpi, one- or two-sided, with copies and collation
* 15 paper and envelope sizes, 10 paper types
* Toner Save, blurring/smudging, barcode and white-speck corrections, page alignment
* Scanning to PDF from the printer's own SCAN button, and combining two feeder passes of a two-sided stack
* Printer status and toner level in the menu bar

It can't do these yet: USB, custom paper sizes, brightness and contrast.

## Status

Developed with one MF4570dn over Ethernet/Wi-Fi, on macOS 27 and Apple silicon. Reports from other models are welcome.

| | Checked against Canon's driver output | On paper |
|---|---|---|
| Plain A4, text and photos | yes | yes |
| Two-sided | yes | printed; the page count was right |
| Paper types, 1200x600, Toner Save, corrections | yes | not yet |
| Scanning from the glass | n/a | yes |
| Scanning from the feeder, two-sided scans | n/a | not yet with this model |

"Checked" means that, given the same page bitmap, the encoder's output is byte-identical to that of Canon's
driver, apart from the timestamp, the size field and empty packets. Toner Save and grey shading are done
in the bitmap: they follow a tone curve measured from Canon's output, within about one percentage point.

## Install

There is no ready-made download; build it with the Xcode command line tools (`xcode-select --install`):

```sh
git clone https://github.com/mirkotomasek/mf4500-print-scan.git
cd mf4500-print-scan
./app/build.sh      # -> build/Canon MF4500 Print & Scan.app
```

1. Move the app to Applications and open it. Allow it to find devices on your local network.
2. Click **Add to Mac** in its panel. The printer is called **Canon MF4500 Open**.
3. Print from any app. Keep the app running: jobs sent while it is closed wait in the queue.
   **Open at Login** is in its menu-bar menu.

The app needs macOS 14 or later. It finds the printer by its Bonjour name (`CanonMF4500`), else by looking for an
MF4500- or MF4700-series printer on the network. To set the address yourself:

```sh
defaults write local.mf4500-airprint PrinterURI "socket://192.168.1.20:9100"
```

## Settings

| Setting | Where |
|---|---|
| Two-sided, paper size, paper type | Print dialog |
| Draft = Toner Save, High = 1200x600 dpi | Print dialog, quality |
| Toner Save for all jobs (keeps full resolution, unlike Draft) | Menu bar > Print Settings |
| Blurring/smudging, barcodes, white specks | Menu bar > Print Settings |
| Page alignment, if the printer feeds paper off-centre | Menu bar > Print Settings |

The paper type should match what is set on the printer's panel, or the printer may stop and ask. As in Canon's
driver, cardstock, labels, envelopes and transparencies are printed one-sided. Try a single sheet first.

## Scanning

Put pages on the glass or in the feeder. On the printer press **SCAN > Computer > *this Mac's name*** and pick
Color Scan or B&W Scan. The PDF is saved on the Desktop and opened.

The feeder scans one side. For two-sided sheets, scan the stack, turn it over, scan it again, then drop both PDFs
on **Two-Sided Scan…** in the menu.

![Two-Sided Scan](docs/two-sided.jpg)

## How it works

```
any app -> macOS AirPrint -> localhost:8631 (/usr/bin/ippeveprinter, started by the app)
        -> rastertoufr2lt (bundled encoder) -> /usr/bin/nc -> printer, port 9100
```

* The AirPrint server listens on this Mac only and nothing is offered on the network.
* No driver, admin rights or system service is involved.
* The printer's language is documented in [FORMAT.md](FORMAT.md).
* For scanning, the app sends the printer a small packet every 4 seconds to stay in its computer list.

## Development

```sh
make rastertoufr2lt mfnpscan duplexmerge
make test                        # byte-exact comparison with Canon's output; needs `brew install jbigkit`
./app/Snapshot/run.sh            # renders the app's views to build/snapshots
```

`tools/` has scripts to inspect, decode and compare print jobs. `test/soak` is the original project's long-running
test; it has not been run for this fork.

The format was worked out by watching what Canon's driver sends. Please keep it that way: no decompiled code, and no
Canon files in the repository. Remove names and host names from any print job before attaching it to an issue.

## What this fork changes

Based on mf4700-print-scan 2.7 ([`c3a08d7`](https://github.com/pkhr/mf4700-print-scan/commit/c3a08d75162c581ecb289f92cb0205f3d317ef70)). Changed in December 2026:

* MF4500-series detection, names and settings
* Two-sided printing on the long or short edge
* Tone curves measured from the MF4500 driver, whose mid-greys are about twice as dark as the MF4700's
* Paper types, 1200x600 dpi and Toner Save from the print dialog
* A Print Settings menu: blurring/smudging, barcodes, white specks, page alignment
* Fix: #10 and Monarch envelopes were refused because their sizes were off by 0.01 mm
* Fix: the "Off" setting of the blurring/smudging correction is `FF`, not `00`
* New printer picture and app icon, drawn from scratch

## Credits

* [**pkhr**](https://github.com/pkhr) wrote [mf4700-print-scan](https://github.com/pkhr/mf4700-print-scan), on which nearly all of this is built.
* [JBIG-KIT](https://www.cl.cam.ac.uk/~mgk25/jbigkit/) by Markus Kuhn (GPL-2.0-or-later) is included in `vendor/jbigkit`.
* The scan client follows the MFNP protocol as documented by the [SANE](http://www.sane-project.org/) project's pixma backend.
* The changes in this fork were written with [Claude Code](https://claude.com/claude-code).

## License

Copyright (C) 2026 pkhr (original work)<br>
Copyright (C) 2026 mirkotomasek (changes in this fork)

This program is free software: you can redistribute it and/or modify it under the terms of the GNU General Public
License as published by the Free Software Foundation, either version 2 of the License, or (at your option) any later
version. It comes with ABSOLUTELY NO WARRANTY. See [LICENSE](LICENSE).

Canon, i-SENSYS, imageCLASS and UFR II are trademarks of Canon Inc.; AirPrint, Mac and macOS are trademarks of Apple Inc.
The names only say which products this works with. No Canon code, drivers or artwork are included.
