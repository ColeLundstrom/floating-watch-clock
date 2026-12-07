# Floating Watch Clock for macOS

A round, always-on-top analog clock for your desktop, with ten original watch-inspired faces. Click the middle to swap dials; drag it wherever you want it. The app uses your Mac’s local time and remembers its size, position, and dial.

![Three Floating Watch Clock faces](docs/preview.png)

- Metallic hour, minute, and seconds hands, plus a magnified date.
- Two faces also show the weekday.
- Right-click the face or use the clock in the menu bar. Choose **Resize**, scroll to size it, and click once to finish.
- Choose **Close Clock** to hide it. Reopen it from the menu-bar clock, or choose **Quit Floating Clock** to exit.
- No network access, account, or Accessibility permission needed.

## Build and run

Requires macOS 13 or newer, Xcode Command Line Tools, and Python 3.10 or newer with Pillow. If you don’t already have Command Line Tools, run `xcode-select --install`.

```sh
git clone https://github.com/ColeLundstrom/floating-watch-clock.git
cd floating-watch-clock
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
PYTHON_BIN=.venv/bin/python bash build.sh
open "Floating Clock.app"
```

The build targets the Mac you build on, compiles the Swift/AppKit app, generates its dial artwork, signs the bundle locally, and runs self-tests. This repository does not distribute a notarized app. You don’t need to disable Gatekeeper to build it locally.

## Make a face

The art is drawn from scratch by `build_art.py`. Start by changing one of the color, marker, and metal choices in its face list. `build_refraction.py` generates the matching date-lens art from the new dial. Rerun the build to try it. Run the app executable with `--export-previews` followed by an output directory to render every dial with its hands.

This is an independent project inspired by classic mechanical watch designs, including Rolex-style fluted bezels and date magnifiers. It is not affiliated with, endorsed by, or distributed by Rolex. No Rolex images or logos are included.
