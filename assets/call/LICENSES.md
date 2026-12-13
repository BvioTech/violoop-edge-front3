# Licenses of the files in this folder

The repository's `LICENSE` (GPL-3.0-or-later) does **not** cover the images
here. The packaged form of this list is
`../../packaging/debian/copyright`.

| File | Copyright | License |
| --- | --- | --- |
| `wall-visortech-base.png`, `wall-phone-shortcut.png`, `wall-phone-shortcut-active.png`, `wall-phone-receiver.glb` | 2026 BvioTech | **Proprietary, all rights reserved - not under the GPL.** Wall-phone base artwork, docked/off-hook home call shortcut images, and 3D detachable receiver model exported from VioLoop-Call-UI / VioLoop-Box-UI. Made available only for use with this program; see `LicenseRef-BvioTech-Proprietary` in `packaging/debian/copyright`. |

They are not embedded in the executable: like the mascot model, they are
installed as files beside it, under
`/opt/violoop-edge-kiosk-qt/assets/call/`, and the program reads them at run
time as data.
