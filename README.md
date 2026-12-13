# WiitarThing Stage Tour

Community Preview 2 for Windows. An unofficial fork of [Meowmaritus/WiitarThing](https://github.com/Meowmaritus/WiitarThing) for connecting Wii Guitar Hero guitars to Stage Tour.

Fork changes were developed with **OpenAI Codex**, using the original source, automated tests and feedback from a player using a Mayflash DolphinBar. Source and tests are included.

Upstream source baseline is [`a927813`](https://github.com/Meowmaritus/WiitarThing/commit/a92781337b1ae9d99e6b59925183718006c1a25e). This preview uses executable version **2.7.0.8**.

## What's new in Preview 2

- **Auto Connect** now honors fixed player slots, skips occupied slots and safely handles more connection requests than free slots. A duplicate request leaves the current player connected.
- Changing instruments clears the previous buttons and replaces the mapping as one operation. This fixes an exception when a report was being sent at the same time. Pending timer callbacks from an old connection are ignored.

## Features

- Connects Wii Guitar Hero guitars through a Wiimote using a DolphinBar or compatible Bluetooth adapter.
- Outputs a virtual Xbox 360 gamepad using ViGEmBus, with mappings for Stage Tour's **Other Guitar** scheme.
- Supports five frets, up/down strumming, Start, Star Power, analog whammy and tilt.
- Offers four player slots with independent virtual controllers.
- Retains WiitarThing's guitar calibration and World Tour/GH5 touch-bar support.
- Handles early disconnects and initializes calibration settings for new instruments.
- Filters DolphinBar slots that fail a status request, reducing errors from empty slots.
- Skips the Bluetooth 1+2 prompt for DolphinBar slots and cancels assignment after a failed connection.
- Keeps USB buffers and requests alive until Windows finishes each transfer, including cancellation.
- Releases transfer event handles and waits for cancelled reads before retrying.

## Download and requirements

[Download Preview 2 for Windows](https://github.com/ZaydelJmz/WiitarThing-StageTour/releases/download/stage-tour-preview.2/WiitarThing-StageTour-preview.2-windows.zip), extract the entire archive into its own folder and run `WiitarThing.exe`. The [release page](https://github.com/ZaydelJmz/WiitarThing-StageTour/releases/tag/stage-tour-preview.2) includes source and SHA-256 checksums.

Requirements are Windows, .NET Framework 4.8, [ViGEmBus](https://github.com/ViGEm/ViGEmBus/releases), a Wii Guitar Hero guitar and a compatible Wiimote with a DolphinBar or Bluetooth adapter.

Close other WiitarThing instances, including their tray icons, before starting this build. Other programs using the same Wiimote may interfere with the connection.

## Connect a guitar

### DolphinBar

1. Select **mode 4** on the bar.
2. Pair using the physical SYNC button on the bar and the red SYNC button inside the Wiimote's battery compartment.
3. Open WiitarThing. Only slots that respond to its status request should appear.
4. Use **ID** to identify a remote, then choose **Connect → Player 1**.

### Bluetooth adapter

1. Open WiitarThing and select **Sync**.
2. Press the red SYNC button on the Wiimote. If needed, try 1+2.
3. Close the scan after pairing and choose **Connect → Player 1** for that remote.

Compatibility depends on the adapter and Wiimote. Third-party remotes may behave differently.

### Stage Tour

Select **Other Guitar** in the controller settings for the XInput device. Join with the guitar's **+** button and choose **Lead** or **Groove**.

| Guitar control | Virtual controller output |
| --- | --- |
| Green / Red / Yellow / Blue / Orange | A / B / Y / X / LB |
| Strum up / down | D-pad up / down |
| + | Start |
| − / dedicated Star Power button | Back / Select |
| Whammy | Right stick X |
| Tilt | Right stick Y |

The dedicated Star Power button on GH World Tour Wii guitars sends the same signal as Minus.

For multiple players, pair each Wiimote, assign different **Player 1–4** slots and join separately in Stage Tour. Select **Other Guitar** for each profile as needed.

### Auto Connect

Open **Properties → Auto Connect** for each Wiimote and save your choice.

- **None** leaves assignment manual.
- **Controller 1–4** requests that specific WiitarThing slot. If it is occupied, the remote stays unassigned. Refresh after the slot becomes free.
- **First Available** takes the lowest free slot after fixed requests in the same scan. If all four are taken, the remote stays unassigned.

These numbers are local to WiitarThing. Windows and Stage Tour can order controllers differently.

## Guitar calibration

1. Lay the guitar flat, frets facing up and neck pointing left. Press **1 on the Wiimote**.
2. Point the neck straight up. Press **2 on the Wiimote**.
3. Move the whammy through its full travel several times.
4. Move the guitar joystick in full circles.

On World Tour/GH5 guitars, **+ on the Wiimote** enables the touch bar and **− on the Wiimote** disables it.

Stage Tour audio/video timing calibration is separate and depends on the display, audio output and controller setup.

## Tested and pending

One physical guitar worked in Stage Tour through a DolphinBar on the earlier build. Preview 2 passed automated Windows tests for calibration, controls, independent Star Power for four virtual players, slot assignment and reuse, and 100 cancelled reads through a test pipe followed by successful transfers.

The instrument stress test runs 20,000 virtual controller reports alongside 10,000 mapping changes between Wiimote and guitar.

**Physical multiplayer and long-session stability after the latest USB fix still need testing.** The USB fix follows earlier long-session crashes. Bluetooth compatibility depends on the adapter and Wiimote.

For disconnects, check batteries, pairing and DolphinBar mode. For unexpected mappings or mouse movement, review Steam Input and Steam's desktop layout. See [upstream troubleshooting](https://github.com/Meowmaritus/WiitarThing#troubleshooting) for driver compatibility.

Report the preview version, guitar/Wiimote model, connection method, player count and error text in [Issues](https://github.com/ZaydelJmz/WiitarThing-StageTour/issues). Review logs for personal information before attaching them.

## Build and test

Build on Windows with a .NET SDK and .NET Framework 4.8 targeting support.

```powershell
dotnet build WiitarThing/WiitarThing.csproj -c Release
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests/HidOverlapped.ps1
powershell -NoProfile -STA -ExecutionPolicy RemoteSigned -File tests/StageTour-XInput.ps1
powershell -NoProfile -STA -ExecutionPolicy RemoteSigned -File tests/StageTour-Connections.ps1
```

Output is in `WiitarThing/bin/Release/net48`. Close Stage Tour, WiitarThing and other controller applications before running the two Stage Tour tests. Leave all four XInput slots free.

## Credits and licenses

Original WiitarThing by Meowmaritus and contributors, based on [WiinUSoft/WiinUPro by KeyPuncher](https://github.com/KeyPuncher/WiinUPro). Original ViGEmBus support by [MWisBest](https://github.com/Meowmaritus/WiitarThing/issues/9).

Stage Tour fork changes were developed with **OpenAI Codex**. Upstream Git history and the original MIT license are retained. Bundled ViGEm.NET and Hardcodet.NotifyIcon.Wpf retain their respective licenses in `licenses/`.
