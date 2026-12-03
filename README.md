# ZeroHook

**Stop overlays and background bloat from hooking into your games.**

ZeroHook is a free, open-source PowerShell utility for Windows 10 and 11 that finds and blocks third-party overlay DLLs, Vulkan implicit layers, Xbox Game Bar capture, telemetry, and the RGB, motherboard and other vendor software that keeps running in the background while you play. It also shows you, live, which hook DLLs are actually loaded inside a running game or program, explains your PC's crashes and driver errors in plain words, and can add your games to Windows Defender's exclusions.

- **Smoother frame pacing and better 1% lows:** no overlay hooks sitting in your game's frames, and no RGB suite or motherboard app polling your sensors in the background while you play.
- **More free RAM:** about 1.5-2 GB more after boot on my old 16 GB RAM laptop. How much you get depends on what's installed (RGB suites, motherboard software, launchers, Widgets, Copilot).
- **Less background work for the CPU and GPU:** fewer programs waking up the CPU, and fewer hidden web apps (Microsoft Edge WebView2) using the GPU next to your game.
- **Overlays stay out, even the ones that are "off":** Steam, Discord, NVIDIA and other overlays that load into games while switched off in their own settings are blocked at the file level, and Auto-Run blocks again whatever an update puts back. The NVIDIA telemetry that DLSS brings along can be blocked too.
- **Easy to undo:** no file is deleted or edited, and Restore Everything puts every change back the way it was.

<details>
<summary><b>What ZeroHook's lists name</b>: 59 overlay DLLs, the Vulkan layers of 9 overlays, background software from over 40 vendors, 26 settings, 10 game launchers and more</summary>

- **59 overlay and capture DLLs from 11 apps:** Steam, Discord, Epic Games (EOS), EA (Origin), Ubisoft Connect, GOG Galaxy, Overwolf, OBS and Streamlabs, RivaTuner (RTSS), NVIDIA and AMD, plus an FPS counter and DualSense controller tools.
- **The Vulkan layers of 9 overlays:** Steam, Discord, Epic, OBS, Overwolf, RTSS, Razer, GOG Galaxy and EVGA Precision X1.
- **Steam Fossilize:** Steam's shader-recording Vulkan layer and its DLLs (on by default).
- **Xbox Game Bar and Game DVR:** background recording, the controller's Xbox button opening Game Bar over your game, and Game Bar running in the background if you tick it. Windows Game Mode is never touched.
- **NVIDIA and AMD extras, if you tick them:** the NVIDIA telemetry library that DLSS loads into games, RTX Dynamic Vibrance's AI colour filter, and AMD Software (Adrenalin) starting with Windows.
- **Background software from over 40 vendors:** RGB, peripheral and motherboard apps (MSI Center, ASUS Armoury Crate, Corsair iCUE, Gigabyte Control Center, ASRock Polychrome, Razer Synapse, Logitech G HUB, SteelSeries GG, Kingston FURY CTRL, HyperX NGENUITY, OpenRGB, SignalRGB, and NZXT CAM if you tick it), cloud storage (OneDrive, Dropbox, Google Drive), browsers, Office, Microsoft Teams and the Microsoft Start feed starting at sign-in, Samsung Magician, HP's helper apps, Adobe Creative Cloud and BlueStacks, AI apps (Microsoft Copilot, Gemini, Claude, ChatGPT), telemetry from NVIDIA, Office, Firefox, Autodesk, HP, AMD and Windows itself, and background updaters (Edge, Chrome, Firefox, Brave, NVIDIA App, AMD, Office, Zoom and more) when you tick that option.
- **26 Windows and browser settings:** Widgets and the news feed, Phone Link, Windows tips and suggested apps, the welcome screens after updates, apps your motherboard's BIOS installs at every start (WPBT), Edge running in the background, diagnostic data, the advertising ID, activity history, Chrome's and Edge's AI model downloads and more.
- **10 game launchers that start with Windows:** Discord, EA app, Epic Games Launcher, GOG Galaxy, Ubisoft Connect, Riot Client, Battle.net, Rockstar Games Launcher, the Xbox app and Playnite. You choose which ones.

</details>

Every one of them is listed in [What ZeroHook Blocks](#what-zerohook-blocks), with what Block Everything blocks and what each option adds.

**Documentation:** how every block works, every option, tool, file and log, in one PDF: [ZeroHook-Documentation.pdf](docs/ZeroHook-Documentation.pdf).

> [!NOTE]
> **No tray icon, no background service. Everything is reversible with one click.**

---

## Quick Start

Open **PowerShell as Administrator** and run:

```powershell
$p = "$env:TEMP\ZeroHook.ps1"; irm "https://github.com/GS-ZeroHook/ZeroHook/releases/latest/download/ZeroHook.ps1" -OutFile $p; powershell -NoProfile -ExecutionPolicy Bypass -File $p
```

Run this way, ZeroHook has its own taskbar button, so **Pin to taskbar** pins ZeroHook, not PowerShell. Tick **Start menu shortcut** at the bottom of the window to add it to the Start menu too. Both start ZeroHook's own copy in `C:\ProgramData\ZeroHook`, so they keep working after the file in Temp is gone, and both ask for administrator rights straight away: one UAC prompt, no second PowerShell window.

Prefer a portable app? Download **`ZeroHook.exe`** from the [Releases](../../releases) page.

---

![ZeroHook Main Interface](assets/preview.png)

<details>
<summary><b>Live DLL Hooks</b> (click to show the screenshot)</summary>

![ZeroHook Live DLL Hooks](assets/preview2.png)

</details>

<details>
<summary><b>Defender Exclusions</b> (click to show the screenshot)</summary>

![ZeroHook Defender Exclusions](assets/preview3.png)

</details>

---

## First Run

1. Tick every option in the **Block** row under the buttons, then click **Block Everything** *(recommended)*. It blocks overlay hooks, vendor services, startup apps and background tasks in one go, plus everything the options cover. On the very first launch, ZeroHook suggests this in a short welcome window. If you use the NVIDIA app, leave **NVIDIA telemetry** unticked: the NVIDIA app doesn't open while it's on.
2. **Auto-Run** turns on with it, so your blocks are re-applied automatically after every sign-in (Steam re-enables its Vulkan layers every time it starts). **Block Everything** and **Block Overlay Hooks Only** turn it on, unless you've turned it off yourself with the **Auto-Run** button.
3. **Restart Windows** and check that everything still works: RGB lighting, mouse and keyboard software, controllers.
4. Something stopped working? Open **Restore Selected...** to bring back just that item, and add it to the **Exclusions List** so it stays unblocked. Or click **Restore Everything** to undo it all. Nothing is deleted, so trying costs you nothing.

Prefer a lighter touch? **Block Overlay Hooks Only** blocks just overlays, Vulkan layers and Game Bar, and leaves services, startup apps and tasks alone. The options under the buttons (Steam Fossilize, AI assistant services, telemetry, Windows extras, background updaters, browser AI models, privacy, Game Bar background) are explained in the **Guide** and under [Options](#options) below, and unticking one puts back what it changed. Worth knowing before you tick them all: with **Updaters** ticked, Chrome and Edge no longer update in the background; open their About page to update them.

---

## Why ZeroHook?

### "Disabled" overlays can still load into your game
Turning off an overlay in Steam, Discord or another launcher often only hides its interface. The overlay DLL (`GameOverlayRenderer64.dll`, `DiscordHook64.dll`, ...) can still be injected into the game, where it hooks DirectX or Vulkan, sits in the path of every frame, and can add frame-time spikes or input latency. Steam, for one, keeps injecting `GameOverlayRenderer64.dll` into games with its overlay switched off, because the same DLL also carries other Steam features.

GPU software does the same. With the **NVIDIA App** or **GeForce Experience** installed, NVIDIA's capture DLL (`nvspcap64.dll`, or `nvspcap.dll` in 32-bit games) is loaded into your games from the Windows system folder **even when the in-game overlay is turned off** in the app. AMD Software injects its capture DLL (`amddvr64.dll`) in a similar way, and its overlay hook (`amdihk64.dll`) is loaded into games while AMD Software runs, even with AMD's In-Game Overlay switched off. You can see this for yourself in ZeroHook's **Live DLL Hooks** tab.

ZeroHook blocks those files at the Windows permission level, so they **can't be loaded** at all.

> Blocking NVIDIA's or AMD's capture DLL also turns off their in-game overlay, Instant Replay and in-game recording. Your driver, game settings and performance features (DLSS, Reflex, G-Sync / FreeSync) are not affected.

### DLSS brings NVIDIA's telemetry along
When a game uses DLSS, NVIDIA's DLSS runtime, which also runs Ray Reconstruction and Frame Generation, loads NVIDIA's telemetry library (`NvTelemetryAPI64.dll` and its bridge) into the game. Games that use NVIDIA Streamline also load the RTX Dynamic Vibrance plugin (`sl.deepdvc.dll`), NVIDIA's AI colour filter, together with DLSS, even with the effect turned off. Neither is needed to play. The **NVIDIA telemetry** and **RTX Dynamic Vibrance** options block them, and in my tests games keep running normally with DLSS, Frame Generation and Reflex on. Live DLL Hooks shows both when a game has them loaded.

### Steam Fossilize can cost you every frame
Steam's Fossilize Vulkan layer records the shaders a game builds. Normally that is cheap, but in some launches Steam turns on an extra recording mode that runs on every frame and hurts 1% lows. ZeroHook blocks it by default, and the Live DLL Hooks tab shows whether Steam turned that mode on for a running game.

### RGB, fan and monitoring apps hurt your 1% lows
Apps like Corsair iCUE, ASUS Armoury Crate, SignalRGB, MSI Center and NZXT CAM keep running while you play. To animate your lighting and show temperatures, they read sensors and talk to your RAM, motherboard, fans and GPU many times a second. Those reads often go over slow shared connections (the SMBus and the motherboard's embedded controller) or through the GPU driver, and a single read can take milliseconds and briefly hold up the driver or the CPU core your game is using.

Your average FPS barely changes, which is why this is easy to miss. The short stalls show up as **frame-time spikes**: uneven frame pacing, worse 1% and 0.1% lows and microstutter. Testers and vendors have traced stutter to exactly this, from sensor monitoring in iCUE to ASUS's lighting service and RGB sync apps. In How-To Geek's tests, SignalRGB running in the background gave worse 1% and 0.2% lows and less even frame times in several games.

ZeroHook sets these services to Manual and stops the apps starting with Windows, so nothing polls in the background unless you open the app yourself. If your lighting resets without them, the **RGB protector** applies it at sign-in and closes the app again.

> Use an on-screen monitor like MSI Afterburner or HWiNFO? Turning off the sensors you don't need (especially GPU power and embedded controller sensors) helps in the same way.

### Hidden web apps and background suites cost RAM, CPU and GPU time
Windows Widgets, Windows Search, the Microsoft Copilot app and the Xbox app keep Microsoft Edge WebView2 (`msedgewebview2.exe`) running in the background, and Microsoft Edge stays loaded after you close it (startup boost and background mode). Each WebView2 app runs its own set of browser processes, including a GPU process, so web pages you never look at keep holding memory and doing GPU work while you play. Add an RGB suite, motherboard software, a few launchers and Windows AI Components Host, which can keep gigabytes of AI models in memory for Recall and Click to Do, and a good part of your PC is busy before the game even starts.

On my old laptop, blocking them left **about 1.5-2 GB more RAM free** after boot; how much you get depends on what's installed. It also takes that background work off your CPU and GPU. Edge's startup boost and background mode, Windows AI Components Host and the Copilot app are blocked by default. The **Windows extras** option covers Widgets and Search's WebView2 processes, and the **Game launchers** button the Xbox app and nine more launchers.

### Set it once, forget it
- **Nothing left running:** ZeroHook doesn't sit in the tray using CPU or RAM while you play.
- **Survives updates:** launcher updates can replace overlay files, and Steam re-enables its Vulkan layers every time it starts. The **Auto-Run** task (turned on by Block Everything and Block Overlay Hooks Only) re-applies your blocks 60 seconds after each sign-in and skips everything on your Exclusions List. To turn the Vulkan layers off again right away (for example after restarting Steam), click **Reapply** on the Vulkan Layers card.

---

## Features

### Bloat & Overlay Blocker
| What | How it's blocked | Restored to |
|---|---|---|
| **Overlay & hook DLLs**: Steam, Discord, Epic (EOS), EA, Ubisoft, GOG, Overwolf, OBS/Streamlabs, RTSS, NVIDIA and AMD capture, and more | Adds a *Deny Read & Execute* permission. No file is deleted or edited. | Permission removed |
| **Vulkan implicit layers** (machine-wide and per-user) | Layer marked as disabled in the registry | Enabled |
| **Xbox Game Bar / Game DVR** background capture | Capture settings turned off, and the controller's Xbox button no longer opens Game Bar over the game. **Windows Game Mode is never touched.** | The values from before |
| **Vendor services**: MSI, ASUS, Corsair, Razer, Logitech, SteelSeries, Gigabyte, SignalRGB, HP, Samsung, OneDrive, Dropbox, Adobe... (NZXT CAM only if you tick it, since it also runs fan and pump curves) | Set to *Manual* and stopped | The start type it had before |
| **Startup entries & shortcuts** (RGB and peripheral apps, Logitech Download Assistant, LG Monitor App Installer, XboxStat from the old Xbox 360 Accessories, Overwolf, Adobe, OneDrive, Google Drive, Edge, Chrome and Opera GX auto-launch, Send to OneNote, Office Startup Boost...) | Disabled the same way Task Manager does; shortcuts moved to a backup folder | Enabled / moved back |
| **Vendor scheduled tasks** | Disabled | Enabled |
| **Microsoft Edge in the background**: background mode (keeps running after you close it) and startup boost (starts at sign-in) | Turned off with Microsoft's *Recommended* Edge policies, so you can still turn them back on in Edge's settings. Any policy makes Edge count as managed, which would turn off its Secure DNS, so ZeroHook keeps Secure DNS on automatic, Edge's default | Policies removed |

Restore puts each item back the way it was right before ZeroHook first blocked it, and leaves alone what was already off: see [Undo Everything](#undo-everything).

### Options
Each option applies straight away when you tick or untick it, and Block Everything and Auto-Run follow your choices. Unticking puts back only what ZeroHook changed.

| Option | Default | What it does |
|---|---|---|
| **Block Steam Fossilize** | On | Blocks Steam's shader-recording Vulkan layer. Steam still downloads its shader pre-caches. |
| **Block AI assistant services** | On | Sets the Claude and ChatGPT desktop apps' background services and Windows AI Components Host (Recall, Click to Do) to Manual, stops Claude, Gemini and the Microsoft Copilot app (when its *Auto start on login* setting is on) starting with Windows, and turns off Office Actions Server, which Office starts at every sign-in. Chat and Office keep working. |
| **Block telemetry** | On | Turns off tasks that only send usage data: Firefox's Default Browser Agent, Chrome's usage metrics helper, Office and NVIDIA telemetry, HP Insights Analytics, Autodesk's crash reporter, Lenovo's Universal Device Client (set to Manual), the AMD User Experience Program, AppsFlyer tracking IDs, and Windows' own feedback, Customer Experience Improvement Program and tips/promotions tasks. For your account it also stops Windows installing suggested Store apps by itself and turns off the *Let's finish setting up your device* and welcome screens after updates. |
| **Block Windows extras** | On | Turns off the Windows telemetry service (DiagTrack), the Compatibility Appraiser and disk data tasks, Widgets / news feed, Downloaded Maps Manager starting by itself (set to Manual), Phone Link in the background, Microsoft Teams and the Microsoft Start feed app starting with Windows, and Windows Search's WebView2 background processes (Windows 11). |
| **Block background updaters** | Off | Turns off Edge, Google, Brave, Opera, Vivaldi, Firefox, Zen Browser, Ubisoft, NVIDIA App, AMD, Zoom, Overwolf, Foxit, K-Lite, Ryzen Master, Microsoft Office, OneDrive, Plex, MEGA, Autodesk Access, Java, HidHide, FxSound, Gyazo, Cloudflare WARP, GIGABYTE's OnFly X3D installer and other background updaters. Office still updates from File > Account. Also stops the motherboard's BIOS installing apps at every start (WPBT), such as GIGABYTE Update Service or Armoury Crate, and stops Windows installing companion apps by itself when you plug in a device (such as LG's monitor app with its McAfee ads). Drivers still install. |
| **Block browser AI models** | Off | Stops Chrome downloading Google's on-device AI model (Gemini Nano, about 4 GB) and Microsoft Edge its own, and removes a model already downloaded. Chrome's writing help and on-device scam detection need the model, and both browsers show they are managed by your organization while it's on (ZeroHook keeps their Secure DNS on automatic, the browsers' default). |
| **Privacy** | Off | Turns off data Windows and Microsoft Edge send about you: optional diagnostic data (Windows keeps sending only the required data, which also stops inking and typing samples), the advertising ID, tailored experiences, feedback requests, activity history, and Edge's optional diagnostic data and ad personalization. Set as policies, so unticking gives back your own choices. It doesn't make games faster; Windows Settings and Edge show these as managed by your organization, and Windows Insiders should leave it off. |
| **Block Game Bar in the background** | Off | Keeps Xbox Game Bar from running in the background when you're not using it, so it doesn't start on its own and stay in memory. Win+G still opens it; pinned widgets, party chat and Xbox notifications stop while it's closed. Set as a policy, so Windows Settings shows Game Bar's background setting as managed by your organization. Takes effect after you sign out or restart. Game Bar's recording and the controller's Xbox button are already off with Block Everything, so this saves memory, not frames. **Overlay status**, and the activity log when you click the overlay hooks card, show whether it's blocked. |
| **Block NVIDIA telemetry** *(NVIDIA only)* | Off | Blocks NVIDIA's telemetry library (`NvTelemetryAPI64.dll` and its bridge), which DLSS loads into your games, the same way as NVIDIA's capture DLL. DLSS keeps working. Blocked only for programs you start (games); NVIDIA's own services can still load it, because its LocalSystem Container service crashes without it. The NVIDIA app and GeForce Experience need the library and don't open while it's blocked, so ZeroHook asks first when one of them is installed; to use them again, untick it: ZeroHook restarts NVIDIA's background service, so they open right away. |
| **Block RTX Dynamic Vibrance** *(NVIDIA only)* | Off | Blocks NVIDIA's AI colour filter plugin (DeepDVC), which your driver downloads to `ProgramData\NVIDIA\NGX\models\sl_deepdvc_0` and games load together with DLSS even when the effect is off. DLSS, Frame Generation and Reflex keep working; RTX Dynamic Vibrance stops working in games. It also helps when Windows Errors shows games crashing in the plugin: a broken NVIDIA update of it can crash games that never use the effect. |
| **Block AMD overlay** *(AMD graphics only, not tested yet)* | Off (on for some PCs, see the next column) | Blocks AMD's overlay hook (`amdihk64.dll` / `amdihk32.dll`) the same way as NVIDIA's capture DLL, so it can't load into your games. AMD Software keeps running; its in-game overlay, metrics overlay and recording stop working. Shown when ZeroHook finds AMD Software or the hook itself, which AMD's display driver also keeps in its own folder: games can load it from there too. While it's off, Live DLL Hooks shows a loaded AMD hook as `KEPT`, with **[Turn on]** to turn this on from there. On by default on a PC whose only AMD graphics is the one built into the CPU, next to an NVIDIA or Intel card, also without AMD Software, after an update too unless you ticked or unticked it yourself or unticked AMD Software. |
| **Block AMD Software** *(AMD Software only, not tested yet)* | Off (on for some PCs, see the next column) | Stops AMD Software (Adrenalin) starting with Windows, so its background programs (RadeonSoftware, AMDRSServ, AMDRSSrcExt, amdow) don't run. The graphics driver keeps working; open AMD Software yourself for its metrics, recording or per-game controls. Leave it off if you undervolt or overclock your graphics card in AMD Software. On by default on a PC whose only AMD graphics is the one built into the CPU, next to an NVIDIA or Intel card, after an update too unless you ticked or unticked it yourself: your games run on that card, so AMD Software would only put its overlay hook into them. AMD overlay is ticked with it. |
| **Block AMD External Events** *(desktops with built-in AMD graphics, not tested yet)* | Off (on where it's shown, see the next column) | Sets AMD External Events Utility, a service of AMD's display driver, to Manual and stops it, with the client it starts in your account (`atieclxx.exe`), which reads your mouse input in the background. Shown only on a desktop whose only AMD graphics is the one built into the CPU, next to an NVIDIA or Intel card, while no screen is connected to the AMD graphics: your screens' FreeSync or G-SYNC is then run by that card. ZeroHook looks at your screens at every launch and sign-in, and sets the service back to Automatic as soon as one is connected to the AMD graphics, where FreeSync in borderless windowed games needs it. A screen on the motherboard that's switched off or unplugged when ZeroHook looks is only seen at the next launch or sign-in. Never on laptops, handhelds or all-in-ones, whose own screen can be switched between the two graphics while they run. Restart Windows afterwards. On by default where it's shown, after an update too unless you ticked or unticked it yourself. |
| **Game launchers** *(button)* | None | Choose which launchers may not start with Windows: Discord, EA app, Epic Games Launcher, GOG Galaxy, Ubisoft Connect, Riot Client, Battle.net, Rockstar Games Launcher, Xbox app, Playnite. Each shows whether it starts with Windows now, and if it doesn't, whether it has no startup entry or one that is switched off. **Save** also switches off a ticked launcher that started with Windows again. Games still open their launcher when needed. Steam is never listed, because Auto-Run relies on it to keep Steam's Vulkan layers blocked. |
| **Game Mode list** *(button)* | Nothing added | Windows turns Game Mode on only for the games on its own list, so a game it doesn't recognise never gets it. The window shows which of your detected games are on Windows' list, and **Add** puts one on it the same way as *Remember this is a game* in Game Bar: it takes the game's program that is running, otherwise its most likely .exe (a launcher only when the game's folder has nothing else), and shows it before anything is added. **Add all** does the same for every game that isn't listed, and shows all the programs first. **Add a program (.exe)...** is for any other game, **Remove** takes a game off again, and **Remove all added** every game ZeroHook added. A game Windows knows gets on the list by itself the first time you play it, so adding matters for the games it doesn't recognise; adding the others too gives them Game Mode the same way. **When it helps:** worth it most on a Ryzen 9 with two CCDs (7900X3D, 7950X3D, 9900X, 9950X, 9900X3D, 9950X3D, 9950X3D2, 7945HX3D): AMD's driver keeps a game on one CCD only while Game Mode is on for it, so add all your games. On other CPUs the gain is small: steadier 1% lows when Discord or a browser runs beside the game, and no driver installs or restart prompts mid-game. A few CPU-heavy games lose a little with it, so remove one that feels slower. Add games only, not tools or launchers: Game Mode follows the window in front. Windows keeps this list per account, and ZeroHook changes the one of the account that is signed in. Game Mode's own switch in Windows Settings isn't changed. |
| **RGB protector** *(experimental)* | Off | Your RGB apps stay blocked, but Auto-Run starts the ones you choose at sign-in, lets them set your lighting, then closes them again. Works with SignalRGB and MSI Mystic Light (both tested), plus Corsair iCUE, ASUS Armoury Crate / Aura, OpenRGB and Gigabyte RGB Fusion / Control Center, with a **Test now** button. The window also explains why other RGB apps aren't started: ASRock Polychrome Sync, Logitech G HUB (On-Board Memory Mode), Kingston FURY CTRL and G.SKILL Trident Z Lighting Control don't need it, Razer Synapse and SteelSeries GG devices only show custom lighting while their app runs, and Lian Li L-Connect 3 and NZXT CAM also control fans (ZeroHook leaves both running; tick **Block NZXT CAM** in the RGB protector window if you only use CAM for lighting). The apps start without admin rights, as they would at a normal sign-in; only a program installed in Program Files (such as OpenRGB, which needs it for RAM and motherboard lighting) starts as admin. MSI's LEDKeeper2 is handled the same way: Block Everything turns off its sign-in task, and RGB protector starts and closes it. |

- **Exclusions List:** items you tick are never blocked. Keeping an app's startup entry also keeps that app's services, so it doesn't ask for admin permission at every start. Quick selects for RGB & peripherals, controllers, Steam and Discord overlays, recording & streaming, FPS counters, cloud storage, AI assistants and background updaters, each showing how many items it covers.
- **Block Selected:** block only the items you tick, out of the ones that are still active, with the same quick selects. Items on your Exclusions List and the items of options you haven't ticked aren't listed, and it doesn't turn Auto-Run on.
- **Restore Selected / Restore Everything:** put single items or everything ZeroHook blocked back the way it was before, with the same quick selects. What was already off before ZeroHook is left alone.
- **Total line:** above the status cards, everything ZeroHook blocks on your PC as one number (for example **125 / 125 BLOCKED**), with how much of it is hooks, Vulkan layers, services, startup apps and tasks, and Windows and browser settings. Items on your Exclusions List and options you haven't ticked aren't counted.
- **Overlay status:** shows, per app, which overlay DLLs were found, blocked or excluded, and an Xbox Game Bar card: whether its recording is off, whether it may run in the background, and whether it's running now.
- **Running in Background:** lists overlay, RGB and cloud programs that are running right now (Steam, Discord, NVIDIA Overlay, NZXT CAM, SteelSeries GG, AMD Ryzen Master, the Xbox app, HP's ad notifications ...), with a tip on how to stop each one. ZeroHook never closes these programs itself. When two or more copies of Snipping Tool are left running in the background, it says so, with a link that closes them.
- **Game library detection:** finds Steam libraries on any drive, plus Epic, GOG, EA, Ubisoft, Battle.net, Rockstar and Xbox games. Steam tools that aren't games, such as 3DMark, Borderless Gaming, Lossless Scaling and Wallpaper Engine, are left out. The list is remembered between launches, so ZeroHook opens about twice as fast.

### Live DLL Hooks
Reads the actual list of DLLs loaded inside a running game or program, so you can confirm a block really worked.

- **A plain verdict first:** "Nothing to worry about", or which overlays are loaded and not blocked, with **[Block all]** to block them in one click.
- **Choose a process, use *Pick game window (3s)*, or tick *Auto-attach to games*** to start watching automatically when a game opens. **32-bit and 64-bit** are both supported.
- **Disk state for every hook:** `NOT BLOCKED` (with **[Block]** and **[Exclude]** links), `BLOCKED ON DISK` (loaded before the block, so restart the game), `EXCLUDED`, or `KEPT` when the option that blocks it (**Steam Fossilize** or **AMD overlay**) is off. AMD's has **[Turn on]**, which turns **AMD overlay** on after asking.
- **Colour-coded groups:** red for overlays and capture, yellow for mods and third-party DLLs, grey for the game's own components (DLSS, FSR, XeSS, DirectX 12 runtime) and NVIDIA's DLSS updates from your driver, which start collapsed.
- **Start watching** catches hooks that load mid-game, even ones that load and unload quickly, and keeps a timestamped **While watching** timeline.
- **Game Mode:** a card and a `[GAME MODE]` line say whether the program is on Windows' game list, with **[Add]** if it isn't. While **Start watching** runs and you are in the game, they also say whether Windows really turned Game Mode on: `ON` with the time it was last seen, or `NOT ON` after the game was in front for 10 seconds without it. Windows turns Game Mode on only while the game is the window in front, so **Scan once** can't see that part. It also works for games whose DLL list anti-cheat hides.
- **Mods recognised:** ReShade, ReLimiter, OptiScaler, DXVK, ASI Loader (with its plugin count), Luma and more. These are shown for information only and never blocked.
- **Other Third-Party DLLs:** flags DLLs from outside the program's own folder and Windows that aren't signed by Microsoft or the program's publisher, such as antivirus or recording tools.
- **Anti-cheat aware:** games protected by Easy Anti-Cheat, BattlEye, Vanguard and similar usually hide their DLL list. ZeroHook detects this and tells you, instead of showing an error.
- **Defender Exclude...** adds the selected game's folder or executable to Windows Defender's exclusions (see below), with a warning when the selected program isn't one of your detected games.

### Defender Exclusions
Adds your games to Windows Defender's exclusions, so Defender doesn't scan game files and shader caches while you play, which can cause stutter.

- **Detected games and libraries:** exclude a whole game library (a Steam library's `steamapps\common`, for example), a single game's folder, or a game's executables, picked from a list of the `.exe` files in its folder. **Exclude Game Executables...** lists every game with its most likely `.exe` (a launcher only when the game's folder has nothing else), for you to tick the ones to exclude.
- **Folder and executables at once:** **Excluding a folder also excludes its game executables** is on by default, so **+ Exclude Folder** on a library, **Exclude All Libraries** and **+ Folder** on a game also exclude every `.exe` of each detected game in that folder, the files the game's **Executables** window lists. While it is ticked, removing a folder's exclusion also removes the `.exe` exclusions ZeroHook added for the games in that folder. Untick it to exclude only folders; **+ Add Folder...** always adds only the folder.
- **Running games:** **+ Pick Running Game...** lists the detected games that are running now.
- **Anything else:** **+ Add Folder...** and **+ Add Executable (.exe)...** cover games ZeroHook didn't detect.
- **Folder or executable:** a folder exclusion skips every file in that folder. An executable (process) exclusion skips the files that game opens while it runs, wherever they are. Excluding both covers the most, and the tab says so at the top: with the folder excluded, the executable adds what the game opens outside it, such as shader caches and DLSS files the NVIDIA driver keeps elsewhere. The Executables window says so too when a game's folder is already excluded.
- **Every exclusion Windows Defender has** is listed, with a **Remove** button, and **Remove Selected...** removes the ones you tick. The ones added through ZeroHook get a **ZeroHook** badge, the tab's title shows how many there are (**Defender Exclusions (3)**), and **Remove ZeroHook Exclusions** removes only those. A bar in the tab's message bar shows how far it has got when many exclusions are added or removed at once. Tick **Restore Everything also removes the exclusions ZeroHook added** if Restore Everything should remove them too.
- **Nothing is excluded by itself:** every exclusion needs your click. Whole drives, Windows folders and broad folders such as Program Files, Downloads or your user folder can't be excluded.
- **Know the cost:** Defender doesn't check files in an excluded folder, so a virus there isn't caught. That includes mods and anything else you download into it. For security, only exclude games you trust and play now, and remove a game's exclusion when you stop playing it. The tab says so at the top.

### Windows Errors
Crashes, freezes, graphics driver resets, blue screens, bad shutdowns, hardware errors, low memory, drive errors (bad blocks, retried reads, file system damage), CPU slowdowns from power or heat limits, and Windows services that crashed or stopped with an error, recorded by Windows and explained in plain words.

- Repeats of the same problem are grouped, with how many times it happened, so a service that keeps crashing and restarting stands out.
- Each crash shows how long the program had been running, so a crash at launch is easy to tell apart from one after hours of play.
- Click a type (crashes, freezes ...) to show only that type.
- **Hide this app** for programs you don't care about; **NEW** marks problems since you last looked.
- **Mod logs:** when a modded game crashes or freezes, ZeroHook reads the **ReLimiter**, **UE4SS** and **ReShade** logs in the game's folder (Xbox app / Game Pass games included) and shows the warnings and errors from the session that crashed, the mods and add-ons that were loaded, and the crash dump UE4SS saved, if any.
- **Snipping Tool:** its crashes and freezes are explained, and its card can close the copies Snipping Tool leaves running in the background. A Snipping Tool window you have open is left alone.
- **NVIDIA's RTX Dynamic Vibrance plugin:** a crash in it, in the copy NVIDIA's driver downloads or in a game's own `sl.deepdvc.dll`, is named and points to the **Block: RTX Dynamic Vibrance** option.
- **The NVIDIA driver's own DLSS:** a crash in `160_E658700.bin`, the copy of DLSS the NVIDIA driver downloads to `ProgramData\NVIDIA\NGX\models`, is named. Games run it in place of their own DLSS, mostly when the NVIDIA app's DLSS override is on for them; turning the override off for that game, or a driver update, is what helps.
- **Microsoft GameInput and Xbox Service:** their crashes and service errors get a note saying what they are, which versions are installed, and what helps (a newer version, not uninstalling). Crashes of **XBoxStat.exe**, old Xbox 360 controller software, are explained too.
- Read-only: ZeroHook never clears or changes Windows' logs or the games' logs.

### Help, updates & troubleshooting
- **Guide:** an in-app explanation of every option, tool and everything ZeroHook can block, plus common questions and tips, such as which Steam settings to turn off and why to unplug controllers you don't use when you play with mouse and keyboard.
- **Technical documentation:** how every block works, every option, tool, file and log, and the full block list, in one PDF: [ZeroHook-Documentation.pdf](docs/ZeroHook-Documentation.pdf).
- **Updates:** checks this repository's Releases when it opens (can be turned off) and installs a new version after you agree, or automatically if you tick **Install updates automatically**. With that ticked, Auto-Run also keeps its own copy up to date at sign-in (checked at most every 12 hours) and applies the new version's blocks straight away, so new blocks reach PCs where ZeroHook is rarely opened. **Patch notes** show what changed.
- **Taskbar and Start menu (script):** run as `ZeroHook.ps1`, ZeroHook has its own taskbar button and icon instead of Windows PowerShell's, so you can pin it. **Start menu shortcut** (bottom of the window) adds it to the Start menu. Both start ZeroHook's own copy in `C:\ProgramData\ZeroHook`, the one Auto-Run uses, which only admins can change and which ZeroHook brings up to date whenever you run a newer version. Both ask for administrator rights straight away, with one UAC prompt, the PowerShell console stays hidden, and the button's right-click menu has no PowerShell entries.
- **Share System Scan:** saves an anonymized zip with your services, background programs and their CPU use, tasks, startup entries, Store apps' startup tasks, Vulkan layers, installed apps, drivers that didn't come with Windows, the problems Windows recorded in the last 30 days, your PC's main parts, whether Windows Defender is on and how many exclusions it has (numbers only, no folder names) and your ZeroHook options, so you can send it to me and help add new bloat and hooks. Your user and PC name are masked in every file, also inside error texts that come from other programs. A bar shows the progress, and a random PC ID tells GS which scans came from the same PC.
- **Diagnostics menu:** **Save Report** and **Copy Log for Dev** (user and computer names masked), **Open Logs**, and **Debug Mode** (detailed logging for 24 hours, including the next Auto-Run).
- **Your user name:** on screen, ZeroHook shows `%USERNAME%` in place of your Windows user name, so a screenshot doesn't give it away. Click `%USERNAME%` in the activity log, the Live DLL Hooks log or a list on the Defender Exclusions tab to see the real name and paths, and click again to hide them. It is hidden again every time ZeroHook starts, and the log file, reports and scans always hide it. If ZeroHook runs as an admin account whose password you typed (see [Requirements](#requirements)), your own account's name is hidden too, as `%SIGNEDINUSER%`.

---

## What ZeroHook Blocks

Everything below comes straight from the lists in `ZeroHook.ps1`. **Block Everything** blocks the first group. The options under the buttons add the rest, only while they're ticked, and unticking one puts back what it changed. Items on your Exclusions List are always left alone. Click a heading to open it.

### Blocked by Block Everything

<details>
<summary><b>Overlay and capture DLLs</b>: 59 files from 11 apps and a few tools</summary>

| App | Files |
|---|---|
| Steam | `GameOverlayRenderer.dll`, `GameOverlayRenderer64.dll`, `SteamOverlayVulkanLayer.dll`, `SteamOverlayVulkanLayer64.dll`, `SteamFossilizeVulkanLayer.dll`, `SteamFossilizeVulkanLayer64.dll` |
| Discord | `DiscordHook.dll`, `DiscordHook32.dll`, `DiscordHook64.dll`, `DiscordOverlay.dll` |
| Epic / EOS | `EOSOVH-Win32-Shipping.dll`, `EOSOVH-Win64-Shipping.dll` |
| EA / Origin | `IGO32.dll`, `IGO64.dll` |
| Ubisoft Connect | `overlay.dll`, `overlay32.dll`, `overlay64.dll` |
| GOG Galaxy | `GalaxyOverlay.dll`, `OverlayInjector.dll`, `overlay_mediator_x64_Release.dll`, `overlay_mediator_Win32_Release.dll`, `overlay_mediator_x64_ReleaseWithLogging.dll`, `overlay_mediator_Win32_ReleaseWithLogging.dll`, `swhx_injection_helper_x64_Release.dll`, `swhx_injection_helper_Win32_Release.dll`, `swhx_injection_helper_x64_ReleaseWithLogging.dll`, `swhx_injection_helper_Win32_ReleaseWithLogging.dll`, `proxyvulkan_x64_Release.dll`, `proxyvulkan_Win32_Release.dll`, `proxyvulkan_x64_ReleaseWithLogging.dll`, `proxyvulkan_Win32_ReleaseWithLogging.dll` |
| Overwolf | `OWClient.dll`, `OWExplorer.dll`, `OWUtils.dll`, `ow-graphics-hook.dll`, `ow-graphics-hook32.dll`, `ow-graphics-hook64.dll`, `ow-graphics-vulkan.dll`, `ow-vulkan-overlay32.dll`, `ow-vulkan-overlay64.dll`, `ow-obs-vulkan32.dll`, `ow-obs-vulkan64.dll` |
| OBS / Streamlabs | `graphics-hook32.dll`, `graphics-hook64.dll`, `obs-vulkan32.dll`, `obs-vulkan64.dll` |
| RTSS / RivaTuner | `RTSSHooks.dll`, `RTSSHooks64.dll`, `RTSSVkLayer32.dll`, `RTSSVkLayer64.dll` |
| NVIDIA | `nvspcap.dll`, `nvspcap64.dll` |
| AMD | `amddvr64.dll`, `amdihk64.dll`, `amdihk32.dll` |
| FPS counter, DualSense controller tools | `k_fps.dll`, `k_fps64.dll`, `DualSenseWirelessController.dll`, `PS5Controller.dll` |

Blocked with a *Deny Read & Execute* permission for Everyone, so no program can load them. No file is deleted or edited. Steam's Fossilize files follow the **Steam Fossilize** option (on by default), and AMD's overlay hook (`amdihk64.dll`, `amdihk32.dll`) the **AMD overlay** option. ZeroHook also finds these apps in custom install folders (from their uninstall entries, running launchers and Vulkan manifests).

</details>

<details>
<summary><b>Vulkan implicit layers</b>: the overlay layers of Steam, Discord, Epic, OBS, Overwolf, RTSS, Razer, GOG Galaxy and EVGA Precision X1</summary>

Layers whose manifest file name contains `steam`, `discord`, `epic`, `eos`, `obs`, `rtss`, `rivatuner`, `razer` or `galaxy_overlay`, and Overwolf's and EVGA Precision X1's layers, found by their folder (`overwolf`, `precision x1`). A layer that is only kept in such a folder, such as a game's own layer in a Steam library, is left alone. Registered for the whole PC or for your account:

- `HKLM:\SOFTWARE\Khronos\Vulkan\ImplicitLayers`
- `HKLM:\SOFTWARE\WOW6432Node\Khronos\Vulkan\ImplicitLayers`
- `HKCU:\SOFTWARE\Khronos\Vulkan\ImplicitLayers`
- `HKCU:\SOFTWARE\WOW6432Node\Khronos\Vulkan\ImplicitLayers`

Each layer is marked as disabled in its registry entry; the manifest file stays where it is. Steam turns its layers back on every time it starts, so Auto-Run turns them off again after every sign-in, and **Reapply** on the Vulkan Layers card does it right away.

</details>

<details>
<summary><b>Xbox Game Bar and Game DVR</b>: background capture and the Xbox button</summary>

- Background recording (`AppCaptureEnabled`, `GameDVR_Enabled`), so Windows doesn't record your gameplay in the background.
- The controller's Xbox button opening Game Bar over your game (`UseNexusForGameBarEnabled`). Steam can use the button instead.
- Game Bar itself stays: Win+G still opens it, but it doesn't record while the block is on. The **Game Bar background** option (off by default) also keeps it from running in the background.
- **Windows Game Mode is never touched.**

</details>

<details>
<summary><b>Vendor background services</b>: 51 names and patterns from 15 vendors, set to Manual</summary>

| Vendor | Service names (`*` matches anything) |
|---|---|
| MSI (MSI Center, Mystic Light) | `MSI_*`, `MSICenter*`, `MysticLight*`, `Mystic_Light*`, `LightKeeper*`, `VoiceControlService` |
| ASUS (Armoury Crate, Aura, ROG) | `ArmouryCrate*`, `AsusCertService`, `ASUS*`, `LightingService*`, `ROGLiveService*`, `ROG Live Service*`, `Aac3572MbHal*` |
| Corsair (iCUE) | `Corsair*`, `iCUE*` |
| Gigabyte (Control Center, RGB Fusion, EasyTune) | `Gigabyte*`, `GBT_*`, `RGBFusion*`, `SelLed*`, `EasyTuneEngineService`, `GBTECService` |
| ASRock (Polychrome) | `ASRock*`, `AsrPolychrome*` |
| Kingston (FURY CTRL) | `Kingston*`, `FuryCtrl*`, `FURYcontroller*`, `FURY_controller*`, `KCCService*` |
| Samsung (Magician, Data Migration) | `SamsungMagician*`, `Samsung Magician*`, `CMigrationService` |
| Logitech (G HUB) | `LGHUB*`, `logi_lamparray*` |
| Razer (Synapse, Cortex) | `Razer*`, `CortexLauncherService` |
| SteelSeries | `SteelSeries*` |
| OpenRGB, SignalRGB | `OpenRGB*`, `SignalRgb*` |
| ATK HUB | `AtkHub*` |
| HP (myHP / HP Support helpers, Print and Scan Doctor) | `HPAppHelperCap`, `HPDiagsCap`, `HPNetworkCap`, `HPSysInfoCap`, `HP Comm Recover`, `HPPrintScanDoctorService`, `HPAppPrintScanDoctorService` |
| Cloud storage | `OneDrive`, `Dropbox` |
| Adobe updaters | `Adobe*Update*`, `Adobe*Updater*`, `ARMservice` |

Set to *Manual* and stopped, so they no longer start with Windows; the app can still start them when you open it. NZXT CAM's services (`NZXT*`, `CAMHelper*`, `CAMService`) are only blocked with **Block NZXT CAM**, because CAM also runs fan and pump curves. MSI OLED Care (burn-in protection for OLED screens) is never blocked. On a ROG Ally (where Armoury Crate SE is installed, which ASUS supports only on the ROG Ally series), Armoury Crate SE's service (`ArmouryCrateSEService`), `ArmouryCrateControlInterface`, ROG Live Service and its Aura lighting service (`LightingService`) are kept, and ROG Screen Manager keeps starting with Windows: the Command Center and Armoury Crate buttons, Desktop Mode and the joystick lights need them.

</details>

<details>
<summary><b>Startup apps, startup shortcuts and vendor scheduled tasks</b>: 70 names from 23 vendors and apps</summary>

Startup entries, Startup-folder shortcuts and non-Microsoft scheduled tasks whose name or program contains one of these words:

| Vendor or app | Words |
|---|---|
| MSI | `msi center`, `msicenter`, `mystic light`, `mysticlight`, `mystic_light`, `dragon center`, `lightkeeper`, `ledkeeper2` |
| ASUS | `armoury crate`, `armourycrate`, `aura`, `asus`, `rog live` |
| Corsair | `corsair`, `icue` |
| Gigabyte | `gigabyte`, `gcc`, `rgb fusion`, `rgbfusion`, `easytune` |
| ASRock | `asrock`, `polychrome` |
| Kingston | `kingston`, `fury ctrl`, `furyctrl`, `furycontroller` |
| G.SKILL (Trident Z Lighting Control) | `trident z lighting` |
| Samsung | `samsung magician`, `samsungmagician` |
| Logitech (G HUB, Logitech Download Assistant) | `lghub`, `logitech g hub`, `logitech download assistant`, `logi download assistant`, `logilda`, `logi_download_assistant`, `logidownloadassistant` |
| Razer | `razer`, `synapse`, `cortex` |
| SteelSeries | `steelseries` |
| HyperX (NGENUITY) | `ngenuity` |
| OpenRGB, SignalRGB | `openrgb`, `signalrgb` |
| ATK HUB, VGN HUB | `vgn hub`, `vgnhub`, `atk hub`, `atkhub` |
| Cloud storage (OneDrive, Dropbox, Google Drive) and Adobe | `onedrive`, `dropbox`, `googledrivefs`, `drive file stream`, `adobe`, `creative cloud` |
| Browsers starting at sign-in (Edge, Chrome, Opera GX) | `microsoftedgeautolaunch`, `googlechromeautolaunch`, `opera gx stable`, `opera gx browser assistant`, `browser_assistant.exe` |
| Microsoft Office (Send to OneNote, Office Startup Boost) | `send to onenote`, `onenotem.exe`, `office startup boost` |
| Overwolf | `overwolf` |
| BlueStacks | `bluestacks services`, `bluestacksservices` |
| HP Support Assistant, HP Print and Scan Doctor, McAfee upgrade prompt | `hp support assistant`, `hp print scan doctor`, `mcafeetsk\oobeupgrader` |
| AMD (StartDVR recording task) | `startdvr` |
| LG Monitor App Installer | `lg monitor app installer` |
| XboxStat (Xbox 360 Accessories, 2009) | `xboxstat` |

Short words (`cam`, `gcc`, `aura`) only match as whole words, so *cam* doesn't catch *Camera*, and `asus` only at the start of a word (*AsusUpdateCheck*, not *AtlasUserUpgrade*). Startup entries are switched off the way Task Manager does it, shortcuts are moved to a backup folder, and tasks are disabled. NZXT CAM's entries (`nzxt`, `cam`) follow **Block NZXT CAM**. A OneDrive or Dropbox folder in a program's path doesn't count, so a program kept in your OneDrive Documents isn't taken for OneDrive. The Microsoft Store version of MSI Center is stopped from starting with Windows too (its Store startup task, matched by its name).

</details>

<details>
<summary><b>Microsoft Edge in the background</b>: 2 settings</summary>

- Microsoft Edge running after you close it
- Microsoft Edge startup boost (starts Edge at sign-in)

Set as Microsoft's *Recommended* Edge policies, so you can still turn them back on in Edge's settings. Any policy makes Edge count as managed, which would turn off its Secure DNS, so ZeroHook keeps Secure DNS on automatic, Edge's default.

</details>

### Options that are on by default

<details>
<summary><b>Steam Fossilize</b> (on): Steam's shader-recording Vulkan layer</summary>

- **Files:** `SteamFossilizeVulkanLayer.dll`, `SteamFossilizeVulkanLayer64.dll`
- **Vulkan layer:** Steam's Fossilize layer

In some launches Steam makes Fossilize run thousands of times every frame, which hurts 1% lows. Steam still downloads its shader pre-caches.

</details>

<details>
<summary><b>AI assistant services</b> (on): AI apps and services that run in the background</summary>

- **Services (Manual):** `CoworkVMService*`, `CodexSandboxService*`, `WSAIFabricSvc` (Claude, ChatGPT, Windows AI Components Host)
- **Startup:** `Gemini`, `*\Google\Gemini\GeminiAppLauncher.exe*`, `Microsoft.Copilot_*`, `Claude`, `*\AnthropicClaude\*`, `Claude_*`, `AnthropicPBC.Claude_*` (Gemini app, Microsoft Copilot app, Claude app and its Microsoft Store versions)
- **Scheduled tasks:** `\Microsoft\Office\Office Actions Server`, `\Microsoft\Office\Office Startup Maintenance`

Chat and Office keep working. The Claude and ChatGPT apps' local agent workspace or sandbox may need this unticked.

</details>

<details>
<summary><b>Telemetry</b> (on): things that only send usage data</summary>

- **Services:** `HpTouchpointAnalyticsService`, `Autodesk CER Service`, `AUEPLauncher`, `UDCService` (Lenovo's Universal Device Client, set to Manual)
- **Startup:** `AF_counter_*`, `AF_uuid_*` (AppsFlyer tracking IDs), `StartAUEP` (AMD User Experience Program)
- **Scheduled tasks:** `\Mozilla\*Default Browser Agent*`, `\GoogleUserPEH\*`, `\Microsoft\Office\OfficeTelemetryAgent*`, `\Microsoft\Office\Office Performance Monitor`, `\NvTmRep*`, `\HP\Consent Manager Launcher*`, `\Microsoft\Office\Office ClickToRun Service Monitor`, `\StartAUEP`, `\AMDInstallUEP`, `\Microsoft\Windows\Customer Experience Improvement Program\*`, `\Microsoft\Windows\Feedback\Siuf\*`, `\SoftLanding\*`, `\Lenovo\UDC\*`
- **Windows settings:** Windows tips and suggestions (SoftLanding); Windows tips for your account (SoftLanding); Get tips and suggestions when using Windows; Suggested apps Windows installs by itself; 'Finish setting up your device' screen after updates; Windows welcome screen after updates

</details>

<details>
<summary><b>Windows extras</b> (on): Windows telemetry, Widgets, Phone Link, Teams and the Microsoft Start feed at startup, Search's WebView2 processes</summary>

- **Services:** `DiagTrack`, `MapsBroker` (DiagTrack is set to Disabled, Downloaded Maps Manager to Manual)
- **Startup:** `MSTeams_*`, `Microsoft.StartExperiencesApp_*` (the startup tasks of Microsoft Teams and the Microsoft Start feed app)
- **Scheduled tasks:** `\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser*`, `\Microsoft\Windows\Application Experience\ProgramDataUpdater`, `\Microsoft\Windows\Autochk\Proxy`, `\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector`
- **Windows settings:** Widgets board and news feed (Windows 11); News and interests on the taskbar (Windows 10); Phone Link (phone-PC linking); Phone Link running in the background; Cross Device service running in the background; Windows Search's WebView2 background processes (Windows 11)

</details>

### Options that are off by default

<details>
<summary><b>Background updaters</b> (off): browser, driver and app updaters</summary>

- **Services:** `edgeupdate`, `edgeupdatem`, `GoogleUpdaterService*`, `GoogleUpdaterInternalService*`, `gupdate`, `gupdatem`, `MozillaMaintenance`, `brave`, `bravem`, `NordUpdaterService`, `OverwolfUpdater`, `FoxitReaderUpdateService*`, `FoxitPDFReaderUpdateService*`, `PlexUpdateService`, `OneDrive Updater Service`, `IntuitUpdateService*`, `CloudflareWARPUpdater`
- **Startup:** `GoogleUpdaterTaskUser*`, `*\GoogleUpdater\*\updater.exe*`, `BrotherSoftwareUpdateNotification`, `*\Brother\SoftwareUpdateNotification\*`, `CometUpdaterTaskUser*`, `BraveSoftware Update`, `*\BraveSoftware\Update\*\BraveUpdateCore.exe*`, `Autodesk Access`, `*\AdODIS\V1\Access\AdskAccessCore.exe*`, `SunJavaUpdateSched`, `*\Java\Java Update\jusched.exe*`, `nefarius_*_Updater`, `*\Nefarius Software Solutions\*_Updater.exe*`
- **Scheduled tasks:** `\MicrosoftEdgeUpdate*`, `\GoogleSystem\GoogleUpdater\*`, `\GoogleUser\GoogleUpdater\*`, `\GoogleUpdateTask*`, `\Mozilla\Firefox Background Update*`, `\Opera GX scheduled*`, `\Opera scheduled*`, `\BraveSoftwareUpdateTask*`, `\AMD Install Manager*`, `\Ubisoft\Ubisoft Connect Background Update*`, `\AMDInstallLauncher`, `\AMDLinkUpdate`, `\ModifyLinkUpdate`, `\AMDScoSupportTypeUpdate`, `\NvDriverUpdateCheckDaily*`, `\NVIDIA App SelfUpdate*`, `\PerplexityUser\CometUpdater\*`, `\ZoomUpdateTaskUser*`, `\Microsoft\VisualStudio\Updates\BackgroundDownload`, `\Microsoft\VisualStudio\VSIX Auto Update`, `\Overwolf Updater Task*`, `\klcp_update*`, `\AMDAutoUpdate`, `\MEGA\MEGAsync Update Task*`, `\EqualizerAPOUpdateChecker`, `\AmdX3DInstaller`, `\Microsoft\Office\Office Feature Updates*`, `\Microsoft\Office\Office Automatic Updates*`, `\Microsoft\Office\Office Serviceability Manager`, `\Microsoft\VisualStudio\Updates\*`, `\nefarius_*_Updater*`, `\HidHide_Updater*`, `\Mozilla\Zen Background Update*`, `\VivaldiUpdateCheck-*`, `\FxSound\Update`, `\GyazoUpdateTask*`
- **Windows settings:** Apps installed by the motherboard's BIOS at every start (WPBT); Apps Windows installs by itself when you plug in a device (monitors, mice ...)

Firefox and Opera still update when opened. Chrome and Edge stop checking in the background: open their About page to update. Office updates from File > Account > Update Options.

</details>

<details>
<summary><b>Browser AI models</b> (off): the AI models Chrome and Edge download by themselves</summary>

- **Browser settings:** Chrome downloading its on-device AI model (Gemini Nano, about 4 GB); Microsoft Edge downloading its on-device AI model

A model that was already downloaded is removed by the browser.

</details>

<details>
<summary><b>Privacy</b> (off): data Windows and Edge send about you</summary>

- **Settings:** Optional diagnostic data (Windows sends only the required data); Advertising ID for personalized ads in apps; Tailored experiences (tips, ads and offers based on your diagnostic data); Windows asking for your feedback; Activity history; Microsoft Edge optional diagnostic data (sites you visit, how you use it); Microsoft Edge sending your browsing data to personalize ads and Microsoft services

About data sharing, not speed. Set as policies, so unticking gives back your own choices.

</details>

<details>
<summary><b>Game Bar background</b> (off): Xbox Game Bar running in the background</summary>

- **Windows setting:** Game Bar running in the background (`Microsoft.XboxGamingOverlay_8wekyb3d8bbwe` is added to the `LetAppsRunInBackground_ForceDenyTheseApps` policy list, the same list ZeroHook uses for Phone Link)

Win+G still opens Game Bar; pinned widgets, party chat and Xbox notifications stop while it's closed. Takes effect after you sign out or restart. About memory, not frames: Game Bar's recording and the Xbox button are already off with Block Everything. **Overlay status**, and the activity log when you click the overlay hooks card on the Blocker tab (under XBOX, next to Game DVR), show whether it's blocked.

</details>

<details>
<summary><b>NVIDIA telemetry</b> (off, NVIDIA only): the telemetry library DLSS loads into games</summary>

- **Files:** `NvTelemetryAPI64.dll`, `NvTelemetryAPI32.dll`, `NvTelemetryBridge64.dll`, `NvTelemetryBridge32.dll` in `Program Files\NVIDIA Corporation\NvTelemetry`

Blocked only for programs you start, such as games and launchers: NVIDIA's own LocalSystem Container service crashes without it. The NVIDIA app and GeForce Experience need the library too: while it's blocked, the NVIDIA app shows "There was a problem with NVIDIA App" and won't open until you untick the option. Ticking or unticking it restarts NVIDIA's LocalSystem Container (`NvContainerLocalSystem`), so the change applies right away instead of at the next sign-in.

</details>

<details>
<summary><b>RTX Dynamic Vibrance</b> (off, NVIDIA only): NVIDIA's AI colour filter plugin</summary>

- **Files:** `sl.deepdvc.dll` in game folders, and the copy your driver downloads to `ProgramData\NVIDIA\NGX\models\sl_deepdvc_*`

Games load it together with DLSS even when the effect is off. DLSS, Frame Generation and Reflex keep working. A broken NVIDIA update of the plugin can crash games that never use the effect; Windows Errors names the plugin when that happens.

</details>

<details>
<summary><b>AMD overlay</b> (off, AMD only; on where the only AMD graphics is built into the CPU): AMD's overlay hook</summary>

- **Files:** `amdihk64.dll`, `amdihk32.dll` (System32, SysWOW64 and the driver folder)

AMD Software keeps running; its in-game overlay, metrics overlay and recording stop working. On by default on a PC whose only AMD graphics is the one built into the CPU, next to an NVIDIA or Intel card, also without AMD Software, after an update too unless you ticked or unticked it yourself or unticked AMD Software; the activity log says so when it happens.

</details>

<details>
<summary><b>AMD Software</b> (off, AMD only; on where the only AMD graphics is built into the CPU): AMD Software (Adrenalin) starting with Windows</summary>

- **Startup:** `*AMDRadeonSoftware*`, `AMDNoiseSuppression`, `*\AMD\ANR\AMDNoiseSuppression.exe*`
- **Scheduled tasks:** `\StartCN`, `\StartCNBM`, `\AMDRyzenMasterSDKTask`

Your graphics driver keeps working. Leave it off if you tune your graphics card in AMD Software. On by default on a PC whose only AMD graphics is the one built into the CPU, next to an NVIDIA or Intel card, where your games run on that card, after an update too unless you ticked or unticked it yourself, and AMD overlay with it; the activity log says so when it happens.

</details>

<details>
<summary><b>AMD External Events</b> (off; on for desktops whose only AMD graphics is built into the CPU and has no screen on it): AMD's External Events Utility</summary>

- **Service:** `AMD External Events Utility` (set to Manual)

Shown only on a desktop whose only AMD graphics is the one built into the CPU, next to an NVIDIA or Intel card, while no screen is connected to the AMD graphics; never on laptops, handhelds or all-in-ones. ZeroHook looks at your screens at every launch, sign-in and Block Everything, and sets the service back to Automatic and starts it as soon as a screen is connected to the AMD graphics; with no screen found, nothing changes. On by default where it's shown, after an update too unless you ticked or unticked it yourself; the activity log says so when it happens.

</details>

<details>
<summary><b>NZXT CAM</b> (off, in the RGB protector window): NZXT CAM, only if you use it just for lighting</summary>

- **Services:** `NZXT*`, `CAMHelper*`, `CAMService`
- **Startup:** `NZXT.CAM`, `*\NZXT CAM\*`
- **Scheduled tasks:** `\NZXT*`

CAM also runs fan and pump curves, so it is only blocked when you tick it.

</details>

<details>
<summary><b>Game launchers</b> (none by default, <b>Game launchers</b> button): 10 launchers starting with Windows</summary>

| Launcher | Startup entry (name or program) |
|---|---|
| Discord | `Discord`, `DiscordPTB`, `DiscordCanary`, `*\SquirrelMachineInstalls\Discord.exe*` |
| EA app | `EADM`, `*\EA Desktop\EALauncher.exe*` |
| Epic Games Launcher | `Epic Games Launcher`, `*\EpicGamesLauncher.exe*` |
| GOG Galaxy | `GalaxyClient`, `*\GOG Galaxy\GalaxyClient.exe*` |
| Ubisoft Connect | `Ubisoft Game Launcher`, `*\UbisoftConnect.exe*` |
| Riot Client | `RiotClient`, `*\RiotClientServices.exe*` |
| Battle.net | `Battle.net`, `*\Battle.net Launcher.exe*`, `*\Battle.net\Battle.net.exe*` |
| Rockstar Games Launcher | `RockstarGamesLauncher`, `*\Rockstar Games\Launcher\*` |
| Xbox app | `Microsoft.GamingApp_*` (the Xbox app's startup task) |
| Playnite | `Playnite.lnk` in the Startup folder |

Games still open their launcher when you start them. Steam is never listed: Auto-Run needs it to start with Windows to keep its Vulkan layers blocked.

</details>

### Never touched

- Windows Game Mode's switch, and your graphics driver's settings and performance features (DLSS, Reflex, G-Sync / FreeSync). The **Game Mode list** window puts a game on Windows' own list of games only when you click **Add**.
- Files: nothing is deleted or edited. DLLs are blocked with a permission, and startup shortcuts are moved to `%ProgramData%\ZeroHook_StartupBackup`.
- Running programs: ZeroHook doesn't close them, apart from the RGB apps that RGB protector starts itself and Snipping Tool copies when you click Close. Blocked services are asked to stop; everything else just doesn't start again.
- MSI OLED Care, Steam starting with Windows, and anything on your Exclusions List.


---

## Undo Everything

Every change is reversible, and ZeroHook puts things back the way they were:

1. Open ZeroHook as Administrator.
2. Click **Restore Everything** (red button, right side). Its window says how many items go back.
3. Everything ZeroHook blocked goes back to how it was before (DLLs, Vulkan layers, Game Bar/DVR, services, startup items, tasks, and Windows and browser settings), and the `ZeroHook_AutoBlock` task is removed.

**How ZeroHook knows:** right before it blocks an item for the first time, it notes how the item was: a service's start type and whether it was running, the Game DVR and Game Bar values, a Windows or browser setting's earlier value. Restore puts the item back like that, so a service that was *Manual* goes back to *Manual*, not to *Automatic*. This covers what Block Everything, the options and Auto-Run block, also for apps you install later and for items a newer ZeroHook adds.

**What was already off stays off.** An item that was off before ZeroHook first saw it was never changed by ZeroHook, so Restore Everything leaves it alone. Tick **Also switch on ... items that were already off before ZeroHook** in the Restore Everything window if you want those switched on as well.

> **Note:** items that a version before 1.2.1 blocked were never noted. They are switched on, as before: services go back to *Automatic*, and startup entries and tasks are enabled. Restore Everything says how many there are.

Games you put on Windows' game list in the **Game Mode list** window are taken off it again by **Restore Everything**. Games that Windows listed itself, or that you added with Game Bar, stay.

**Restore Everything** leaves the Start menu shortcut; untick **Start menu shortcut** to remove it.

Windows Defender exclusions are separate: **Restore Everything** leaves them alone, unless you tick **Restore Everything also removes the exclusions ZeroHook added** on the **Defender Exclusions** tab. **Remove ZeroHook Exclusions** on that tab removes the ones added through ZeroHook at any time.

To undo just a few items, use **Restore Selected...** instead. It marks items that were already off before ZeroHook as **Was off**: the quick selects skip them, and ticking one yourself switches it on. If Auto-Run is on, also add restored items to the Exclusions List, or they'll be blocked again at the next sign-in. Unticking an option puts back what that option changed.

---

## Requirements

- **Windows 10 or 11**
- **Windows PowerShell 5.1** (built into Windows)
- **Administrator rights.** ZeroHook asks for them automatically. They are needed to change file permissions, services, scheduled tasks, registry keys and Windows Defender exclusions.
- **Your own account doesn't have to be an administrator.** If it isn't, Windows asks for an admin account's password and runs ZeroHook as that admin account. ZeroHook notices and works for your account, the one that is signed in: your own startup apps, Store apps' startup tasks, Game DVR, the settings Windows keeps per account and the overlays in your own user folder (Discord's, for example) are the ones blocked and restored, and Auto-Run starts when you sign in (as a task that runs as SYSTEM, because your account can't own one with admin rights). **RGB protector** starts your RGB apps as your account, so an app whose program needs admin rights, such as MSI Mystic Light, is skipped and its lighting isn't set. Nothing is changed that belongs to the admin account alone, and the activity log says so when ZeroHook opens. ZeroHook's options, Exclusions List and logs are kept in the admin account's folder, which your account can't open, so **Share System Scan** and **Save Report** put their files on your Desktop (or ask where to save them). Versions before 1.2.1 changed the admin account's own startup apps and Game DVR instead; to undo that, sign in as that account, open ZeroHook and use Restore.
- **More than one Windows account on the PC is fine.** Services, scheduled tasks, overlays in Program Files and Windows' policies are the same for every account: blocked once, they are blocked for everyone. Startup apps, Game DVR, the settings Windows keeps per account and the overlays in a user folder belong to one account, and ZeroHook blocks them in the account you use it in. **Auto-Run** is per account as well: each account that uses ZeroHook has its own, which starts when that account signs in, and turning it on or off in one account leaves the others' as they are. If another account has Auto-Run on and yours hasn't, the activity log says so when ZeroHook opens. When two accounts sign in close together, their Auto-Runs take turns. Each administrator account keeps its own options and Exclusions List; for what every account shares, set them the same way in each account, because a service that one account keeps and another doesn't is set to Manual again when the other account signs in. **Restore Everything** turns Auto-Run off for every account.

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
| `%LOCALAPPDATA%\ZeroHook\settings.json` | Your options and settings, and which Windows Defender exclusions and Game Mode list entries were added through ZeroHook |
| `%LOCALAPPDATA%\ZeroHook\store-games.json` | Remembered game library, for a faster launch |
| `%LOCALAPPDATA%\ZeroHook\Logs\zerohook-current.log` | App log |
| `%LOCALAPPDATA%\ZeroHook\Logs\zerohook-autoblock.log` | Auto-Run log |
| `%LOCALAPPDATA%\ZeroHook\Logs\zerohook-changes.log` | Every change ZeroHook made (items blocked or restored, options, Exclusions List, Defender exclusions, Auto-Run, updates), kept for 90 days |
| `%LOCALAPPDATA%\ZeroHook\Logs\zerohook-report-*.txt` | Saved bug reports |
| `%ProgramData%\ZeroHook\` | The copy of ZeroHook that Auto-Run starts (only admins can change it). Run as a script, a pinned taskbar button and the Start menu shortcut start it too, with `ZeroHook.ico` as their icon |
| `%ProgramData%\ZeroHook\autorun.lock` | An empty file that an Auto-Run keeps open while it works, so two accounts' Auto-Runs take turns |
| `%ProgramData%\ZeroHook\undo-record.txt` | The undo record: how each item was right before ZeroHook first blocked it. Restore uses it |
| `%ProgramData%\ZeroHook_StartupBackup\` | Startup shortcuts moved out by ZeroHook |
| `%APPDATA%\Microsoft\Windows\Start Menu\Programs\ZeroHook.lnk` | The Start menu shortcut, if you ticked **Start menu shortcut** |

---

## Reporting a Bug

1. *(Optional)* Open **Diagnostics > Debug Mode**, then reproduce the problem.
2. Click **Diagnostics > Save Report**. Explorer opens on the report file.
3. Attach the file to a [GitHub issue](../../issues) or send it on Discord.

Besides the log, a report shows your options, your PC's CPU, GPU and driver, RAM, motherboard and antivirus, Windows Defender's status and the exclusions added through ZeroHook, the changes ZeroHook made, and the errors from recent sessions. User and computer names are masked in reports. Please check the file yourself before sharing it publicly.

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

---

## License

ZeroHook is free software, licensed under the [GNU General Public License v3.0](LICENSE). You can use it, change it and pass it on; anyone who passes on a changed version has to make its source available under the same terms. It comes with no warranty.

`ZeroHook.exe` is `ZeroHook.ps1` packaged with [PS2EXE](https://github.com/MScholtes/PS2EXE). The launcher code PS2EXE adds to the exe is not part of ZeroHook and stays under PS2EXE's own licence, the Microsoft Limited Public License. As an additional permission under section 7 of the GPL, ZeroHook may be combined with PS2EXE and passed on that way, provided the source that comes with it also covers the parts of PS2EXE used. The exact wording is at the top of `ZeroHook.ps1`.

Copyright (C) 2026 GS-ZeroHook and contributors.

---

## Forks

ZeroHook is free software ([GPL v3.0](#license)), so anyone may fork it. If you publish your fork, please:

- **Pick a different name and icon**, and state clearly that it's an unofficial version built on ZeroHook.
- **Keep the notices.** ZeroHook's copyright and licence notices stay in, and your version is marked as changed. The GPL requires both.
- **Point the update check at your own repository** (`$UpdateRepo` in the script). Left as it is, your fork replaces itself with the official ZeroHook at the next update.
- **Take your own screenshots.** The ones in this README show the official ZeroHook.

The only official builds are the ones on this repository's [Releases](../../releases) page, and what this README says about privacy, updates and Windows Defender exclusions is about them. A fork runs as administrator too and can change any of that. Whoever publishes it answers for what it does and for its bugs; I haven't checked it and can't stand behind it.

Improved something? Send it back as a pull request, or describe it in an [issue](../../issues). Fixes and newly found bloat and hooks that land here reach every ZeroHook user.
