# Licenses of the files in this folder

The repository's `LICENSE` (GPL-3.0-or-later) does **not** cover the images
here. The packaged form of this list is `../../packaging/debian/copyright`.

| File | Copyright | License |
| --- | --- | --- |
| `notif_hero.png`, `notif_approve_hero.png` | 2026 BvioTech | **Proprietary, all rights reserved - not under the GPL.** The 首页弹窗 / 需要审批的弹窗 hero art from edge-front2's `assets/images/notification/`. |
| `robot.png` | 2026 BvioTech | **Proprietary, all rights reserved - not under the GPL.** The mascot that peeks under a bare prompt, from edge-front2's `assets/images/home/`. |

They are not embedded in the executable: like the mascot model, they are
installed as files beside it, under
`/opt/violoop-edge-kiosk-qt/assets/prompt/`, and the program reads them at run
time as image data.
