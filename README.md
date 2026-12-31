<p align="center">
  <img src="boringNotch/Assets.xcassets/SelaLogo.imageset/sela-logo.png" alt="Sela app icon" width="140">
</p>

<h1 align="center">Sela</h1>

Sela is a macOS notch utility for music, files, and developer workflows. It builds on [Boring Notch](https://github.com/TheBoredTeam/boring.notch) by TheBoredTeam and contributors.

## Features

- Control music, view calendar events and reminders, use the file shelf, and display system HUDs.
- Inspect local TCP listeners, receive terminal build and test statuses, and see Codex notifications.
- Keep local snippets, run a focus timer, manage Docker or Podman containers, and move selected caches to Trash.
- View Indonesian prayer schedules with a countdown, optional macOS reminders, and a full-screen prayer break.

## Prayer Break

Open **Settings → Prayer Schedule → Preview Prayer Break** to try the overlay for 10 seconds without changing playback or reminders. You can select **Skip Break**, then **Keep Break** to return to the timer or **End Break** to close the overlay.

To start a break automatically at prayer time, select your location, enable **Show Full-Screen Prayer Break**, and set the duration. The overlay covers all connected displays. Sela pauses the active media player it controls, and you can resume playback manually after the break.

## Do Not Disturb during Focus Timer

To silence notifications during a work session, create a shortcut named **Sela Focus Timer** in the macOS Shortcuts app:

1. Add **Get Current Focus**. If it returns a value, use **Stop This Shortcut** so the active Focus keeps its existing schedule.
2. Add **Get Dates from Input** and set its input to **Shortcut Input**. Sela sends the session end time as ISO 8601 text. Get the first date from the results and continue only if it is later than **Current Date**.
3. Add **Set Focus** in that branch. Set it to turn **Do Not Disturb** on **Until Time**, and set the time to the date from step 2.
4. In **Sela → Settings → Developer**, enable **Enable Do Not Disturb During Focus**. Set a one-minute focus session, start it, and check that Do Not Disturb turns on in Control Center and ends when the rest session starts. Turn off any Focus that was already active before trying this.

Stopping the timer early leaves Do Not Disturb active until its original end time. You can also turn it off in Control Center.

## Install

Sela supports macOS 14 Sonoma or later on Apple Silicon and Intel Macs. Get published builds from [Sela Releases](https://github.com/Fr0faive/boring.notch/releases). Open the DMG and move **Sela.app** to Applications. The DMG's **Licenses** folder contains the license and attribution notices.

Open the app and hover over the notch. Open Settings from the menu bar icon to configure its features. See the [Codex hook guide](docs/codex-notifications.md) to connect a local Codex session.

## Build from source

Use macOS 15.6 or later and Xcode 26 or later.

```sh
git clone https://github.com/Fr0faive/boring.notch.git
cd boring.notch
open boringNotch.xcodeproj
```

Select the `Sela` scheme and choose **Product → Run** in Xcode. This uses a Debug build with ad hoc signing for local development. Release builds use Hardened Runtime and need the app and embedded frameworks signed with the same Apple Developer Team.

The app and XPC helper identifiers are `io.github.fr0faive.sela` and `io.github.fr0faive.sela.helper`. Terminal integrations use the `sela` URL scheme.

## License and credits

Sela is a modified fork of Boring Notch, distributed under [GNU GPL version 3](LICENSE). The [fork notice](NOTICE) documents its upstream baseline and modifications. See the [third-party licenses](THIRD_PARTY_LICENSES), [Swift package licenses](SWIFTPM_LICENSES), and [distribution guide](docs/fork-distribution.md).

Upstream credits include [MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter) for Now Playing support and [NotchDrop](https://github.com/Lakr233/NotchDrop) for the original Shelf implementation. The original Boring Notch icon and website credits go to [@maxtron95](https://github.com/maxtron95) and [@himanshhhhuv](https://github.com/himanshhhhuv).
