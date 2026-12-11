# WiitarThing Stage Tour

Community preview 1 for Windows. An unofficial fork of [Meowmaritus/WiitarThing](https://github.com/Meowmaritus/WiitarThing) for connecting Wii Guitar Hero guitars to Stage Tour.

Fork changes were developed with **OpenAI Codex**, using the original source, automated tests and feedback from a player using a Mayflash DolphinBar. Source and tests are included.

Upstream source baseline is [`a927813`](https://github.com/Meowmaritus/WiitarThing/commit/a92781337b1ae9d99e6b59925183718006c1a25e). This preview uses executable version **2.7.0.7**.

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

Download the Windows ZIP from this fork's [Releases](https://github.com/ZaydelJmz/WiitarThing-StageTour/releases), extract the entire archive and run `WiitarThing.exe`.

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

## Guitar calibration

1. Lay the guitar flat, frets facing up and neck pointing left. Press **1 on the Wiimote**.
2. Point the neck straight up. Press **2 on the Wiimote**.
3. Move the whammy through its full travel several times.
4. Move the guitar joystick in full circles.

On World Tour/GH5 guitars, **+ on the Wiimote** enables the touch bar and **− on the Wiimote** disables it.

Stage Tour audio/video timing calibration is separate and depends on the display, audio output and controller setup.

## Tested and pending

One physical guitar worked in Stage Tour through a DolphinBar. Automated checks passed for configuration, reconnection, controls, four independent virtual players, and 100 cancelled USB reads followed by successful transfers.

**Physical multiplayer and long-session stability after the latest USB fix still need testing.** The USB fix follows earlier long-session crashes. Bluetooth compatibility depends on the adapter and Wiimote.

For disconnects, check batteries, pairing and DolphinBar mode. For unexpected mappings or mouse movement, review Steam Input and Steam's desktop layout. See [upstream troubleshooting](https://github.com/Meowmaritus/WiitarThing#troubleshooting) for driver compatibility.

Report the preview version, guitar/Wiimote model, connection method, player count and error text in [Issues](https://github.com/ZaydelJmz/WiitarThing-StageTour/issues). Review logs for personal information before attaching them.

## Build and test

Build on Windows with a .NET SDK and .NET Framework 4.8 targeting support.

```powershell
dotnet build WiitarThing/WiitarThing.csproj -c Release
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests/HidOverlapped.ps1
powershell -NoProfile -STA -ExecutionPolicy RemoteSigned -File tests/StageTour-XInput.ps1
```

Output is in `WiitarThing/bin/Release/net48`. The XInput test requires Stage Tour and other controller applications to be closed, with four XInput slots free.

## Credits and licenses

Original WiitarThing by Meowmaritus and contributors, based on [WiinUSoft/WiinUPro by KeyPuncher](https://github.com/KeyPuncher/WiinUPro). Original ViGEmBus support by [MWisBest](https://github.com/Meowmaritus/WiitarThing/issues/9).

Stage Tour fork changes were developed with **OpenAI Codex**. Upstream Git history and the original MIT license are retained. Bundled ViGEm.NET and Hardcodet.NotifyIcon.Wpf retain their respective licenses in `licenses/`.
