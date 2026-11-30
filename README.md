# ZeroHook

**Stop overlays and background bloat from hooking into your games.**

ZeroHook is a free Windows utility (PowerShell + WPF) that finds and blocks third-party overlay DLLs, Vulkan implicit layers, Xbox Game Bar capture, and vendor background bloat. It also shows you, live, which hook DLLs are actually loaded inside a running game or program, and explains your PC's crashes and driver errors in plain words.

No tray icon, no background service. Everything is reversible with one click.

---

## Quick Start

Open **PowerShell as Administrator** and run:

```powershell
$p = "$env:TEMP\ZeroHook.ps1"; irm "https://github.com/GS-ZeroHook/ZeroHook/releases/latest/download/ZeroHook.ps1" -OutFile $p; powershell -NoProfile -ExecutionPolicy Bypass -File $p
```

Prefer a portable app? Download **`ZeroHook.exe`** from the [Releases](../../releases) page.

---

![ZeroHook Main Interface](assets/preview.png)

![ZeroHook Live DLL Hooks](assets/preview2.png)

---

## First Run

1. Click **Block Everything** *(recommended)*. It blocks overlay hooks, vendor services, startup apps and background tasks in one go. On the very first launch, ZeroHook suggests this in a short welcome window.
2. **Auto-Run** turns on with it, so your blocks are re-applied automatically after every logon (Steam re-enables its Vulkan layers every time it starts). Both Block buttons turn it on, unless you've turned it off yourself with the **Auto-Run** button.
3. **Restart Windows** and check that everything still works: RGB lighting, mouse and keyboard software, controllers.
4. Something stopped working? Open **Restore Selected...** to bring back just that item, and add it to the **Exclusions List** so it stays unblocked. Or click **Restore Everything** to undo it all. Nothing is deleted, so trying costs you nothing.

Prefer a lighter touch? **Block Overlay Hooks Only** blocks just overlays, Vulkan layers and Game Bar, and leaves services, startup apps and tasks alone. The options under the buttons (Steam Fossilize, AI assistant services, telemetry, Windows extras, background updaters) are explained in the **Guide**.

---

## Why ZeroHook?

### "Disabled" overlays can still load into your game
Turning off an overlay in Steam, Discord or another launcher often only hides its interface. The overlay DLL (`GameOverlayRenderer64.dll`, `DiscordHook64.dll`, ...) can still be injected into the game, where it hooks DirectX or Vulkan and can add frame-time spikes or input latency.

GPU software does the same. With the **NVIDIA App** or **GeForce Experience** installed, NVIDIA's capture DLL (`nvspcap64.dll`, or `nvspcap.dll` in 32-bit games) is loaded into your games from the Windows system folder **even when the in-game overlay is turned off** in the app. AMD Software injects its capture DLL (`amddvr64.dll`) in a similar way, and its overlay hook (`amdihk64.dll`) is loaded into games while AMD Software runs, even with AMD's In-Game Overlay switched off. You can see this for yourself in ZeroHook's **Live DLL Hooks** tab.

ZeroHook blocks those files at the Windows permission level, so they **can't be loaded** at all.

> Blocking NVIDIA's or AMD's capture DLL also turns off their in-game overlay, Instant Replay and in-game recording. Your driver, game settings and performance features (DLSS, Reflex, G-Sync / FreeSync) are not affected.

### Steam Fossilize can cost you every frame
Steam's Fossilize Vulkan layer records the shaders a game builds. Normally that is cheap, but in some launches Steam turns on an extra recording mode that runs on every frame and hurts 1% lows. ZeroHook blocks it by default, and the Live DLL Hooks tab shows whether Steam turned that mode on for a running game.

### RGB, fan and monitoring apps hurt your 1% lows
Apps like Corsair iCUE, ASUS Armoury Crate, SignalRGB, MSI Center and NZXT CAM keep running while you play. To animate your lighting and show temperatures, they read sensors and talk to your RAM, motherboard, fans and GPU many times a second. Those reads often go over slow shared connections (the SMBus and the motherboard's embedded controller) or through the GPU driver, and a single read can take milliseconds and briefly hold up the driver or the CPU core your game is using.

Your average FPS barely changes, which is why this is easy to miss. The short stalls show up as **frame-time spikes**: worse 1% and 0.1% lows and microstutter. Testers and vendors have traced stutter to exactly this, from sensor monitoring in iCUE to ASUS's lighting service and RGB sync apps.

ZeroHook sets these services to Manual and stops the apps starting with Windows, so nothing polls in the background unless you open the app yourself. If your lighting resets without them, the **RGB protector** applies it at sign-in and closes the app again.

> Use an on-screen monitor like MSI Afterburner or HWiNFO? Turning off the sensors you don't need (especially GPU power and embedded controller sensors) helps in the same way.

### Set it once, forget it
- **Nothing left running:** ZeroHook doesn't sit in the tray using CPU or RAM while you play.
- **Survives updates:** launcher updates can replace overlay files, and Steam re-enables its Vulkan layers every time it starts. The **Auto-Run** task (turned on by the Block buttons) re-applies your blocks 60 seconds after each logon and skips everything on your Exclusions List. To turn the Vulkan layers off again right away (for example after restarting Steam), click **Reapply** on the Vulkan Layers card.

---

## Features

### Bloat & Overlay Blocker
| What | How it's blocked | Restored to |
|---|---|---|
| **Overlay & hook DLLs**: Steam, Discord, Epic (EOS), EA, Ubisoft, GOG, Overwolf, OBS/Streamlabs, RTSS, NVIDIA and AMD capture, and more | Adds a *Deny Read & Execute* permission. No file is deleted or edited. | Permission removed |
| **Vulkan implicit layers** (machine-wide and per-user) | Layer marked as disabled in the registry | Enabled |
| **Xbox Game Bar / Game DVR** background capture | Capture settings turned off, and the controller's Xbox button no longer opens Game Bar over the game. **Windows Game Mode is never touched.** | Enabled |
| **Vendor services**: MSI, ASUS, Corsair, Razer, Logitech, SteelSeries, Gigabyte, SignalRGB, HP, Samsung, OneDrive, Dropbox, Adobe... (NZXT CAM only if you tick it, since it also runs fan and pump curves) | Set to *Manual* and stopped | Automatic and started |
| **Startup entries & shortcuts** (RGB and peripheral apps, Overwolf, Adobe, OneDrive, Edge and Opera GX auto-launch, Send to OneNote, Office Startup Boost...) | Disabled the same way Task Manager does; shortcuts moved to a backup folder | Enabled / moved back |
| **Vendor scheduled tasks** | Disabled | Enabled |
| **Microsoft Edge in the background**: background mode (keeps running after you close it) and startup boost (starts at sign-in) | Turned off with Microsoft's *Recommended* Edge policies, so you can still turn them back on in Edge's settings | Policies removed |

### Options
Each option applies straight away when you tick or untick it, and Block Everything and Auto-Run follow your choices. Unticking puts back only what ZeroHook changed.

| Option | Default | What it does |
|---|---|---|
| **Block Steam Fossilize** | On | Blocks Steam's shader-recording Vulkan layer. Steam still downloads its shader pre-caches. |
| **Block AI assistant services** | On | Sets the Claude and ChatGPT desktop apps' background services and Windows AI Components Host (Recall, Click to Do) to Manual, and stops Gemini starting with Windows. Chat keeps working. |
| **Block telemetry** | On | Turns off tasks that only send usage data: Firefox's Default Browser Agent, Chrome's usage metrics helper, Office and NVIDIA telemetry, HP Insights Analytics, Autodesk's crash reporter, the AMD User Experience Program, AppsFlyer tracking IDs, and Windows' own feedback, Customer Experience Improvement Program and tips/promotions tasks. |
| **Block Windows extras** | Off | Turns off the Windows telemetry service (DiagTrack), the Compatibility Appraiser and disk data tasks, Widgets / news feed, Phone Link in the background, and Windows Search's WebView2 background processes (Windows 11). |
| **Block background updaters** | Off | Turns off Edge, Google, Brave, Opera, Firefox, Ubisoft, NVIDIA App, AMD, Zoom, Overwolf, Foxit, K-Lite, Ryzen Master, Microsoft Office, OneDrive, Plex, MEGA, Autodesk Access and other background updaters. Office still updates from File > Account. Also stops the motherboard's BIOS installing apps at every start (WPBT), such as GIGABYTE Update Service or Armoury Crate. |
| **Block NVIDIA telemetry** *(NVIDIA only, not tested yet)* | Off | Blocks NVIDIA's telemetry library (`NvTelemetryAPI64.dll` and its bridge), which DLSS loads into your games, the same way as NVIDIA's capture DLL. DLSS keeps working. Blocked only for programs you start (games); NVIDIA's own services can still load it, because its LocalSystem Container service crashes without it. |
| **Block RTX Dynamic Vibrance** *(NVIDIA only, not tested yet)* | Off | Blocks NVIDIA's AI colour filter plugin (DeepDVC), which your driver downloads to `ProgramData\NVIDIA\NGX\models\sl_deepdvc_0` and games load together with DLSS even when the effect is off. DLSS, Frame Generation and Reflex keep working; RTX Dynamic Vibrance stops working in games. |
| **Block AMD overlay** *(AMD graphics only, not tested yet)* | Off | Blocks AMD's overlay hook (`amdihk64.dll` / `amdihk32.dll`) the same way as NVIDIA's capture DLL, so it can't load into your games. AMD Software keeps running; its in-game overlay, metrics overlay and recording stop working. |
| **Block AMD Software** *(AMD Software only, not tested yet)* | Off | Stops AMD Software (Adrenalin) starting with Windows, so its background programs (RadeonSoftware, AMDRSServ, AMDRSSrcExt, amdow) don't run. The graphics driver keeps working; open AMD Software yourself for its metrics, recording or per-game controls. Leave it off if you undervolt or overclock your graphics card in AMD Software. |
| **Game launchers** *(button)* | None | Choose which launchers may not start with Windows: Discord, EA app, Epic Games Launcher, GOG Galaxy, Ubisoft Connect, Riot Client, Battle.net. Each shows whether it starts with Windows now. Games still open their launcher when needed. Steam is never listed, because Auto-Run relies on it to keep Steam's Vulkan layers blocked. |
| **RGB protector** *(experimental)* | Off | Your RGB apps stay blocked, but Auto-Run starts the ones you choose at sign-in, lets them set your lighting, then closes them again. Works with SignalRGB and MSI Mystic Light (both tested), plus Corsair iCUE, ASUS Armoury Crate / Aura, OpenRGB and Gigabyte RGB Fusion / Control Center, with a **Test now** button. The window also explains why other RGB apps aren't started: ASRock Polychrome Sync, Logitech G HUB (On-Board Memory Mode) and Kingston FURY CTRL don't need it, Razer Synapse and SteelSeries GG devices only show custom lighting while their app runs, and Lian Li L-Connect 3 and NZXT CAM also control fans (ZeroHook leaves both running; tick **Block NZXT CAM** in the RGB protector window if you only use CAM for lighting). The apps start without admin rights, as they would at a normal sign-in; only a program installed in Program Files (such as OpenRGB, which needs it for RAM and motherboard lighting) starts as admin. MSI's LEDKeeper2 is handled the same way: Block Everything turns off its sign-in task, and RGB protector starts and closes it. |

- **Exclusions List:** items you tick are never blocked. Keeping an app's startup entry also keeps that app's services, so it doesn't ask for admin permission at every start. Quick selects for RGB & peripherals, controllers, Steam and Discord overlays, recording & streaming, FPS counters, cloud storage, AI assistants and background updaters, each showing how many items it covers.
- **Restore Selected / Restore Everything:** undo single items or everything at once, with the same quick selects.
- **Overlay status:** shows, per app, which overlay DLLs were found, blocked or excluded.
- **Running in Background:** lists overlay, RGB and cloud programs that are running right now (Steam, Discord, NVIDIA Overlay, NZXT CAM, SteelSeries GG, AMD Ryzen Master, the Xbox app, HP's ad notifications ...), with a tip on how to stop each one. ZeroHook never closes programs itself.
- **Game library detection:** finds Steam libraries on any drive, plus Epic, GOG, EA, Ubisoft, Battle.net, Rockstar and Xbox games. The list is remembered between launches, so ZeroHook opens about twice as fast.

### Live DLL Hooks
Reads the actual list of DLLs loaded inside a running game or program, so you can confirm a block really worked.

- **A plain verdict first:** "Nothing to worry about", or which overlays are loaded and not blocked, with **[Block all]** to block them in one click.
- **Choose a process, use *Pick game window (3s)*, or tick *Auto-attach to games*** to start watching automatically when a game opens. **32-bit and 64-bit** are both supported.
- **Disk state for every hook:** `NOT BLOCKED` (with **[Block]** and **[Exclude]** links), `BLOCKED ON DISK` (loaded before the block, so restart the game) or `EXCLUDED`.
- **Colour-coded groups:** red for overlays and capture, yellow for mods and third-party DLLs, grey for the game's own components (DLSS, FSR, XeSS, DirectX 12 runtime) and NVIDIA's DLSS updates from your driver, which start collapsed.
- **Start watching** catches hooks that load mid-game, even ones that load and unload quickly, and keeps a timestamped **While watching** timeline.
- **Mods recognised:** ReShade, ReLimiter, OptiScaler, DXVK, ASI Loader (with its plugin count), Luma and more. These are shown for information only and never blocked.
- **Other Third-Party DLLs:** flags DLLs from outside the program's own folder and Windows that aren't signed by Microsoft or the program's publisher, such as antivirus or recording tools.
- **Anti-cheat aware:** games protected by Easy Anti-Cheat, BattlEye, Vanguard and similar usually hide their DLL list. ZeroHook detects this and tells you, instead of showing an error.

### Windows Errors
Crashes, freezes, graphics driver resets, blue screens, bad shutdowns and hardware errors recorded by Windows, explained in plain words.

- Repeats of the same problem are grouped, with how many times it happened.
- Click a type (crashes, freezes ...) to show only that type.
- **Hide this app** for programs you don't care about; **NEW** marks problems since you last looked.
- **Mod logs:** when a modded game crashes or freezes, ZeroHook reads the **ReLimiter**, **UE4SS** and **ReShade** logs in the game's folder (Xbox app / Game Pass games included) and shows the warnings and errors from the session that crashed, the mods and add-ons that were loaded, and the crash dump UE4SS saved, if any.
- Read-only: ZeroHook never clears or changes Windows' logs or the games' logs.

### Help, updates & troubleshooting
- **Guide:** an in-app explanation of every option, tool and everything ZeroHook can block, plus common questions.
- **Updates:** checks this repository's Releases when it opens (can be turned off) and installs a new version after you agree, or automatically if you tick **Install updates automatically**. With that ticked, Auto-Run also keeps its own copy up to date at sign-in (checked at most every 12 hours) and applies the new version's blocks straight away, so new blocks reach PCs where ZeroHook is rarely opened. **Patch notes** show what changed.
- **Share System Scan:** saves an anonymized list of your services, background programs, tasks and startup entries, so you can send it to GS and help add new bloat and hooks.
- **Diagnostics menu:** **Save Report** and **Copy Log for Dev** (user and computer names masked), **Open Logs**, and **Debug Mode** (detailed logging for 24 hours, including the next Auto-Run).

---

## Undo Everything

Every change is reversible:

1. Open ZeroHook as Administrator.
2. Click **Restore Everything** (red button, right side).
3. Blocked DLLs, Vulkan layers, Game Bar/DVR, services, startup items and tasks are restored, and the `ZeroHook_AutoBlock` task is removed.

> **Note:** Restore switches items **on**. Services go back to *Automatic*, and startup entries and tasks are enabled, even if some of them were already off before you used ZeroHook.

To undo just a few items, use **Restore Selected...** instead. If Auto-Run is on, also add those items to the Exclusions List, or they'll be blocked again at the next logon. Unticking an option puts back what that option changed.

---

## Requirements

- **Windows 10 or 11**
- **Windows PowerShell 5.1** (built into Windows)
- **Administrator rights.** ZeroHook asks for them automatically. They are needed to change file permissions, services, scheduled tasks and registry keys.

---

## Command Line

```powershell
# Open the app (PowerShell as Administrator)
.\ZeroHook.ps1

# Re-apply saved blocks without a window (this is what the Auto-Run task runs)
.\ZeroHook.ps1 -AutoBlock

# Open with debug logging for this session only
.\ZeroHook.ps1 -DebugLog
```

---

## Files & Logs

| Path | Contents |
|---|---|
| `%LOCALAPPDATA%\ZeroHook\exclusions.json` | Your Exclusions List |
| `%LOCALAPPDATA%\ZeroHook\settings.json` | Your options and settings |
| `%LOCALAPPDATA%\ZeroHook\store-games.json` | Remembered game library, for a faster launch |
| `%LOCALAPPDATA%\ZeroHook\Logs\zerohook-current.log` | App log |
| `%LOCALAPPDATA%\ZeroHook\Logs\zerohook-autoblock.log` | Auto-Run log |
| `%LOCALAPPDATA%\ZeroHook\Logs\zerohook-report-*.txt` | Saved bug reports |
| `%ProgramData%\ZeroHook\` | The copy of ZeroHook that Auto-Run starts (only admins can change it) |
| `%ProgramData%\ZeroHook_StartupBackup\` | Startup shortcuts moved out by ZeroHook |

---

## Reporting a Bug

1. *(Optional)* Open **Diagnostics > Debug Mode**, then reproduce the problem.
2. Click **Diagnostics > Save Report**. Explorer opens on the report file.
3. Attach the file to a [GitHub issue](../../issues) or send it on Discord.

User and computer names are masked in reports. Please check the file yourself before sharing it publicly.

---

## Important Notes

- **Anti-cheat & launchers:** changing permissions on launcher or overlay DLLs can, in rare cases, trigger launcher integrity checks, anti-cheat warnings or crashes in some online games. If a game misbehaves, restore that app's DLLs with **Restore Selected...** and add them to the Exclusions List.
- **Service side effects:** stopping vendor services can pause RGB sync, fan/pump curves, peripheral macros or cloud sync (OneDrive, Dropbox) until they're restored. Use the **RGB & peripherals** or **Controller / gamepad** quick selects in the Exclusions List to keep them running, or try **RGB protector**. For MSI Mystic Light, Block Everything also turns off MSI's `LEDKeeper2_Host`, which sets your saved lighting at sign-in and then keeps running. Turn on **RGB protector** (MSI Mystic Light is ticked by default) to keep your lighting set at sign-in; changing it still needs MSI Center.
- **Antivirus warnings:** some antivirus programs flag new or unsigned tools that change services and file permissions. Download ZeroHook only from this repository's Releases, where the full source is public.
- **Fully auditable:** everything runs from the single `ZeroHook.ps1` script in this repository. Read it before you run it.

---

## Code Signing Policy

Windows releases (`ZeroHook.exe`) are built from this repository by GitHub Actions ([release workflow](.github/workflows/release.yml)) from the tagged source, so the exe always matches the code you can read here. Each release also attaches `ZeroHook.ps1` and shows the SHA-256 of both files.

Releases are currently **not code-signed**, so Windows SmartScreen and some antivirus programs may warn about `ZeroHook.exe` the first time you run it. To check that your download is genuine, compare its SHA-256 with the one shown on the release page (`Get-FileHash .\ZeroHook.exe` in PowerShell), or run `ZeroHook.ps1` directly so you can read every line yourself. Signing will be added once a certificate is available for the project.

| Role | Who |
|---|---|
| Committers and reviewers | GS ([GS-ZeroHook](https://github.com/GS-ZeroHook)) |
| Approvers | GS ([GS-ZeroHook](https://github.com/GS-ZeroHook)) |

Every release is published by hand after its build has been reviewed.

### Privacy

ZeroHook does not collect or send personal data. When you open it, it asks GitHub (`api.github.com`) whether a newer release of this repository exists; nothing about you or your PC is sent. With **Install updates automatically** ticked, Auto-Run also asks GitHub at sign-in, at most every 12 hours. You can turn this off by unticking **Check for updates on start** (bottom right); ZeroHook then contacts GitHub only when you click **Check for updates**. Updates are downloaded only from this repository's Releases, and only after you agree (or after you tick **Install updates automatically**). Windows Errors only reads Windows' own logs and the mod logs in your game folders, on your PC. Bug reports and system scans are saved on your PC and are only shared if you send them yourself.
