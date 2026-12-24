# DeskNames

[日本語](../README.md) · English

Give each macOS desktop (Space) a name and a color. **Hover over the current name in the menu bar, then click a destination to switch desktops.** Names and colors stay with their desktops when you rearrange them in Mission Control.

![Hovering over 開発 (Development) in the menu bar opens a list of five color-coded desktops](images/overview.png)

The app interface is in Japanese. This guide includes the labels you'll see on screen.

## Build and launch

You need macOS 14 or later and Xcode or Command Line Tools with Swift 6 support. Tested on Apple silicon with macOS 26.6.2 and Swift 6.3.3.

If you need the developer tools, run `xcode-select --install` in Terminal and let the installer finish. Then run the following commands.

```sh
git clone https://github.com/RentoYabuki06/DeskNames.git
cd DeskNames
make run
```

This builds, locally signs, and opens **DeskNames.app** in the project folder. Next time, open it in Finder. Look for two overlapping rectangles and “DeskNames” in the menu bar. The app has no Dock icon. If your menu bar hides automatically, move the pointer to the top edge of the screen.

## First launch

You can name desktops and see the current name in the menu bar right away. To switch from the list or see names in Mission Control, grant Accessibility access.

1. Hover over “DeskNames” and click **アクセシビリティ設定を開く** (Open Accessibility Settings).
2. In **System Settings → Privacy & Security → Accessibility**, enable DeskNames. If it's missing, use **+** to add the copy of `DeskNames.app` you launched.
3. Click a destination again or reopen Mission Control.

<p align="center">
  <img src="images/accessibility.png" width="360" alt="The button above the three unnamed desktops opens Accessibility settings">
</p>

## Name a desktop and switch to it

Click the **pencil** on the right of any row, type a name, choose one of six colors, and click **保存** (Save) or press <kbd>Return</kbd>. You can edit another desktop while staying on your current one. To remove a name, clear the field with **×** and click **解除** (Remove).

The current name replaces “DeskNames” in the menu bar. Rest your pointer on it for about 0.2 seconds to open the list. Your current app keeps keyboard focus.

- **Switch** by clicking a name or number. Mission Control opens briefly to select the desktop. **表示中** marks your current desktop.
- **Dismiss** the preview by moving away from both the menu bar item and the list.
- **Keep the list open** by clicking the menu bar item. Clicking the pencil also keeps the editor open when you move the pointer away.

| Name desktop 3 “デザイン” (Design) and pick purple | Switch from “開発” (Development) to “デザイン” |
| --- | --- |
| ![The inline name editor and six color choices](images/edit.png) | ![The pointer over the Design row in dark mode](images/switch.png) |

A brief banner confirms the destination, including when you switch with a trackpad gesture.

<p align="center">
  <img src="images/banner.png" width="680" alt="A purple dot and the name デザイン appear near the top of the screen">
</p>

## Mission Control

DeskNames overlays the standard desktop labels. You can click through them and drag desktops as usual. During a drag, labels briefly disappear and return in the new order.

**Before moving “開発”**

![Development is second from the left](images/mission-control.png)

**After moving “開発”**

![The same desktop and teal label are now fourth from the left](images/reordered.png)

The compact strip shows the same names.

<p align="center">
  <img src="images/compact.png" width="680" alt="The compact strip with Development fourth from the left">
</p>

The numbers show the current order on each display. DeskNames saves each name and color under the desktop's **UUID**. A new desktop starts unnamed even if it occupies the same position as a deleted one.

*The examples use the app's views with sample data, an illustrated wallpaper, and fictional window contents.*

## Settings and troubleshooting

All three options are on by default.

| Japanese label | Where to find it | Turn it off to… |
| --- | --- | --- |
| ホバーで一覧を開く | Top-right **…** menu | Open the list by clicking only |
| Mission Controlに名前を表示 | Below the list | See only the standard labels in Mission Control |
| 切り替え時に名前を表示 | Below the list | Hide the temporary banner |

- If switching or labels stop working after a rebuild, remove the old Accessibility entry and add the current copy of `DeskNames.app` again.
- If the desktop count or positions are uncertain, DeskNames hides the labels. Finish rearranging, choose **… → 再読み込み** (Reload), and reopen Mission Control.
- Only regular desktops can be named. Dedicated full-screen and Split View spaces are excluded.

## Privacy and compatibility

The app works offline and has no external package dependencies. It stores names and colors in local UserDefaults under `local.desknames.DeskNames`. Entries are retained when a display disconnects. Hover detection checks the pointer position without saving a movement history.

DeskNames reads Space information through the private SkyLight framework. It uses Accessibility to locate and select Mission Control thumbnails exposed by the Dock. System desktop names stay unchanged. Screen Recording access is unnecessary and System Integrity Protection can stay enabled. macOS updates may affect compatibility.

## Update and test

Quit via **… → DeskNamesを終了**, then run these commands in the cloned folder.

```sh
git pull --ff-only
make run
```

Use `make app` to build without launching. Run `make test` to check desktop identity across all 5,040 permutations of seven desktops, multi-display label placement, and other cases. Tests use sample UUIDs and isolated preferences.
