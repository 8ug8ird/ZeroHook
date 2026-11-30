param(
    [switch]$AutoBlock,
    [switch]$DebugLog,
    # Started by 'Test now' in the RGB protector window: applies the RGB apps once, writes the result, exits
    [switch]$RgbTest,
    # Testing only: shows the first-launch welcome window even if ZeroHook was used before
    [switch]$ShowWelcome,
    # Set by Auto-Run when it has just updated its own copy: applies the new version's blocks, without the
    # RGB protector (already done by the run before) and without another update check
    [switch]$AfterUpdate
)

# Captured at script scope: inside a function $MyInvocation describes the function, not the script.
$Script:SelfPath        = $PSCommandPath
$Script:SelfScriptBlock = $MyInvocation.MyCommand.ScriptBlock

# --- CONFIGURATION ---
$TaskName = "ZeroHook_AutoBlock"
$EveryoneSID = New-Object System.Security.Principal.SecurityIdentifier("S-1-1-0")
# INTERACTIVE: programs started from the signed-in desktop (games, launchers). Windows services running as
# SYSTEM don't have it, so a deny for INTERACTIVE keeps a DLL out of games but lets services load it.
$InteractiveSID = New-Object System.Security.Principal.SecurityIdentifier("S-1-5-4")

$LauncherProcesses = @(
    "steam", "steamwebhelper", "GameOverlayUI",
    # Steam's shader compiler (Windows build names first). Listed so users can see when it runs during play.
    "fossilize-replay64", "fossilize-replay", "fossilize_replay64", "fossilize_replay",
    "Discord", "DiscordCanary", "DiscordPTB",
    "EADesktop", "EABackgroundService", "Origin",
    "EpicGamesLauncher", "EpicWebHelper",
    "upc", "UplayWebCore",
    "GalaxyClient",
    "Overwolf", "OverwolfBrowser",
    "obs64", "obs32", "Streamlabs OBS",
    "RTSS", "RTSSHooksLoader64",
    "RazerCortex", "Razer Synapse 3", "RazerCentralService",
    "SignalRgb", "SignalRgbLauncher",
    "OneDrive", "Dropbox",
    "CCXProcess", "AdobeIPCBroker", "Creative Cloud",
    # Acrobat keeps these running in the background after it closes
    "AdobeCollabSync", "acrotray",
    # AMD Software (Adrenalin) host, its recording/streaming extension and the CPU metrics server
    "RadeonSoftware", "AMDRSServ", "AMDRSSrcExt",
    # MSI Gaming Intelligence (MSI monitor app). Shown only, never blocked: its per-game monitor profiles,
    # hotkeys and other monitor features need it running at startup.
    "GamingIntelligence", "OSDPopupHandler", "WindowDetector", "WeatherDetector", "MonitorMicroKeyDetector",
    "DiscordSystemHelper",
    # NVIDIA App's overlay and ShadowPlay helper, and RGB / peripheral apps that keep running in the background
    "NVIDIA Overlay", "nvsphelper64",
    "NZXT CAM", "SteelSeriesGG", "SteelSeriesGGEZ", "SteelSeriesEngine", "SteelSeriesPrism",
    # Xbox app running in the background, and HP's ad notifications ('HP Featured Offer')
    "XboxPcAppFT", "XboxPcTray", "HPMediaNetwork",
    # AMD Ryzen Master left open: it keeps reading the CPU's sensors through its driver while it runs
    "AMD Ryzen Master",
    # Windows Widgets board and its news feed, still running when Windows doesn't let ZeroHook turn Widgets off
    "WidgetBoard", "MicrosoftStartFeedProvider"
)

$BaseSearchPaths = @(
    "${env:ProgramFiles(x86)}\Steam",
    "${env:ProgramFiles(x86)}\Steam\bin",
    "$env:ProgramFiles\Steam",
    "$env:ProgramFiles\Steam\bin",
    "$env:LOCALAPPDATA\Discord",
    "$env:LOCALAPPDATA\DiscordCanary",
    "$env:LOCALAPPDATA\DiscordPTB",
    "$env:ProgramFiles\Electronic Arts",
    "${env:ProgramFiles(x86)}\Origin",
    "${env:ProgramFiles(x86)}\Epic Games\Launcher",
    "${env:ProgramFiles(x86)}\Epic Games\Epic Online Services",
    "$env:ProgramFiles\Epic Games\Launcher",
    "$env:ProgramFiles\Epic Games\Epic Online Services",
    "${env:ProgramFiles(x86)}\Ubisoft\Ubisoft Game Launcher",
    "${env:ProgramFiles(x86)}\GOG Galaxy",
    "$env:ProgramFiles\GOG Galaxy",
    "$env:ProgramData\GOG.com\Galaxy\redists",
    "${env:ProgramFiles(x86)}\Overwolf",
    "$env:ProgramFiles\Overwolf",
    "$env:LOCALAPPDATA\Overwolf",
    "$env:ProgramFiles\obs-studio",
    "$env:ProgramFiles\Streamlabs OBS",
    "$env:ProgramData\obs-studio-hook",
    "${env:ProgramFiles(x86)}\RivaTuner Statistics Server",
    "$env:ProgramFiles\NVIDIA Corporation",
    "$env:ProgramData\NVIDIA Corporation",
    "$env:LOCALAPPDATA\NVIDIA Corporation",
    "$env:SystemRoot\System32",
    "$env:ProgramFiles\AMD",
    "$env:ProgramFiles\Razer",
    "${env:ProgramFiles(x86)}\Razer",
    "$env:ProgramData\Razer",
    "$env:ProgramFiles\Sony",
    "${env:ProgramFiles(x86)}\Sony"
)

$SearchPaths = @($BaseSearchPaths)
$ExcludedPathRegex = "\\steamapps\\|\\Epic Games\\DirectXRedist\\|\\.egstore\\|(^|[\\/])WindowsApps([\\/]|$)"

$TargetDLLs = @(
    "GameOverlayRenderer.dll", "GameOverlayRenderer64.dll",
    "SteamOverlayVulkanLayer.dll", "SteamOverlayVulkanLayer64.dll",
    "SteamFossilizeVulkanLayer.dll", "SteamFossilizeVulkanLayer64.dll",
    "DiscordHook.dll", "DiscordHook32.dll", "DiscordHook64.dll", "DiscordOverlay.dll",
    "IGO32.dll", "IGO64.dll",
    "EOSOVH-Win32-Shipping.dll", "EOSOVH-Win64-Shipping.dll",
    "overlay.dll", "overlay32.dll", "overlay64.dll",
    "OverlayInjector.dll", "GalaxyOverlay.dll",
    "OWClient.dll", "OWExplorer.dll", "OWUtils.dll",
    "ow-graphics-hook.dll", "ow-graphics-hook32.dll", "ow-graphics-hook64.dll",
    "ow-graphics-vulkan.dll", "ow-vulkan-overlay32.dll", "ow-vulkan-overlay64.dll",
    "ow-obs-vulkan32.dll", "ow-obs-vulkan64.dll",
    "graphics-hook32.dll", "graphics-hook64.dll",
    "obs-vulkan32.dll", "obs-vulkan64.dll",
    "RTSSHooks.dll", "RTSSHooks64.dll",
    "RTSSVkLayer32.dll", "RTSSVkLayer64.dll",
    "nvspcap.dll", "nvspcap64.dll", "amddvr64.dll",
    "amdihk64.dll", "amdihk32.dll",
    "k_fps.dll", "k_fps64.dll",
    "DualSenseWirelessController.dll", "PS5Controller.dll"
)

$LiveHookMap = @{
    "gameoverlayrenderer.dll"                  = "Steam"
    "gameoverlayrenderer64.dll"                = "Steam"
    "steamoverlayvulkanlayer.dll"              = "Steam"
    "steamoverlayvulkanlayer64.dll"            = "Steam"
    "steamfossilizevulkanlayer.dll"            = "Steam"
    "steamfossilizevulkanlayer64.dll"          = "Steam"

    "discordhook.dll"                          = "Discord"
    "discordhook32.dll"                        = "Discord"
    "discordhook64.dll"                        = "Discord"
    "discordoverlay.dll"                       = "Discord"

    "eosovh-win32-shipping.dll"                = "Epic"
    "eosovh-win64-shipping.dll"                = "Epic"

    "galaxyoverlay.dll"                        = "GOG"
    "overlayinjector.dll"                      = "GOG"

    "owclient.dll"                             = "Overwolf"
    "owexplorer.dll"                           = "Overwolf"
    "owutils.dll"                              = "Overwolf"
    "ow-graphics-hook.dll"                     = "Overwolf"
    "ow-graphics-hook32.dll"                   = "Overwolf"
    "ow-graphics-hook64.dll"                   = "Overwolf"
    "ow-graphics-vulkan.dll"                   = "Overwolf"
    "ow-vulkan-overlay32.dll"                  = "Overwolf"
    "ow-vulkan-overlay64.dll"                  = "Overwolf"
    "ow-obs-vulkan32.dll"                      = "Overwolf"
    "ow-obs-vulkan64.dll"                      = "Overwolf"

    "graphics-hook32.dll"                      = "OBS"
    "graphics-hook64.dll"                      = "OBS"
    "obs-vulkan32.dll"                         = "OBS"
    "obs-vulkan64.dll"                         = "OBS"

    "rtsshooks.dll"                            = "RTSS"
    "rtsshooks64.dll"                          = "RTSS"
    "rtssvklayer32.dll"                        = "RTSS"
    "rtssvklayer64.dll"                        = "RTSS"

    "nvspcap.dll"                              = "NVIDIA"
    "nvspcap64.dll"                            = "NVIDIA"
    "amddvr64.dll"                             = "AMD"
    # AMD Software's overlay hook, loaded into games by AMDRSServ.exe while AMD Software runs
    "amdihk64.dll"                             = "AMD"
    "amdihk32.dll"                             = "AMD"

    # NVIDIA's telemetry library, loaded by the game's DLSS runtime (not injected; listed with the driver components)
    "nvtelemetryapi64.dll"                     = "NvidiaTelemetry"
    "nvtelemetryapi32.dll"                     = "NvidiaTelemetry"
    "nvtelemetrybridge64.dll"                  = "NvidiaTelemetry"
    "nvtelemetrybridge32.dll"                  = "NvidiaTelemetry"

    "relimiter.addon32"                        = "ReLimiter"
    "relimiter.addon64"                        = "ReLimiter"
    "reshade32.dll"                            = "ReShade"
    "reshade64.dll"                            = "ReShade"

    "nvngx_dlss.dll"                           = "DLSSStreamline"
    "nvngx_dlssd.dll"                          = "DLSSStreamline"
    "nvngx_dlssg.dll"                          = "DLSSStreamline"
    "nvngx_dlssnr.dll"                         = "DLSSStreamline"
    "nvngx_dlssnr_real.dll"                    = "DLSSStreamline"
    "nvngx.dll_dlssnr.dll"                     = "DLSSStreamline"
    "nvngx_latewarp.dll"                       = "DLSSStreamline"
    "sl.interposer.dll"                        = "DLSSStreamline"
    "sl.common.dll"                            = "DLSSStreamline"
    "sl.dlss.dll"                              = "DLSSStreamline"
    "sl.dlss_d.dll"                            = "DLSSStreamline"
    "sl.dlss_g.dll"                            = "DLSSStreamline"
    "sl.reflex.dll"                            = "DLSSStreamline"
    "sl.pcl.dll"                               = "DLSSStreamline"
    "sl.nis.dll"                               = "DLSSStreamline"
    "sl.deepdvc.dll"                           = "DLSSStreamline"
    "sl.directsr.dll"                          = "DLSSStreamline"
    "sl.nvperf.dll"                            = "DLSSStreamline"

    "optiscaler.dll"                           = "OptiScaler"
    "fakenvapi.dll"                            = "OptiScaler"
    "dlss-enabler-headless.dll"                = "OptiScaler"
    "f5low.dll"                                = "OptiScaler"
    "params_builder.dll"                       = "OptiScaler"

    "d3d12core.dll"                            = "D3D12Runtime"

    "amd_fidelityfx_dx12.dll"                  = "FSR"
    "amd_fidelityfx_vk.dll"                    = "FSR"
    "amd_fidelityfx_loader_dx12.dll"           = "FSR"
    "amd_fidelityfx_loader_vk.dll"             = "FSR"
    "amd_fidelityfx_upscaler_dx12.dll"         = "FSR"
    "amd_fidelityfx_upscaler_vk.dll"           = "FSR"
    "amd_fidelityfx_framegeneration_dx12.dll"  = "FSR"
    "amd_fidelityfx_framegeneration_vk.dll"    = "FSR"

    "libxess.dll"                              = "XeSS"
    "libxess_dx11.dll"                         = "XeSS"
    "libxess_fg.dll"                           = "XeSS"
    "libxell.dll"                              = "XeSS"

    "dlssg_to_fsr3.dll"                        = "FGBridge"
    "dlssg_to_fsr3_amd_is_better.dll"          = "FGBridge"

    "dxgi_dxvk.dll"                            = "DXVK"
    "d3d8.dll"                                 = "ProxyHook"
    "d3d10.dll"                                = "ProxyHook"
    "d3d10core.dll"                            = "ProxyHook"
    "ddraw.dll"                                = "ProxyHook"
    "dinput.dll"                               = "ProxyHook"
    "dsound.dll"                               = "ProxyHook"
    "msacm32.dll"                              = "ProxyHook"
    "msvcp140.dll"                             = "ProxyHook"
    "msvfw32.dll"                              = "ProxyHook"
    "version.dll"                              = "ProxyHook"
    "wininet.dll"                              = "ProxyHook"
    "winhttp.dll"                              = "ProxyHook"
    "xlive.dll"                                = "ProxyHook"
    "binkw32.dll"                              = "ProxyHook"
    "binkw64.dll"                              = "ProxyHook"
    "bink2w32.dll"                             = "ProxyHook"
    "bink2w64.dll"                             = "ProxyHook"
    "vorbisfile.dll"                           = "ProxyHook"
    "xinput1_1.dll"                            = "ProxyHook"
    "xinput1_2.dll"                            = "ProxyHook"
    "xinput1_3.dll"                            = "ProxyHook"
    "xinput1_4.dll"                            = "ProxyHook"
    "xinput9_1_0.dll"                          = "ProxyHook"
    "xinputuap.dll"                            = "ProxyHook"

    "mfgunlocker.dll"                          = "MFGUnlocker"
    "rtxmfg.dll"                               = "MFGUnlocker"
    "rtx40mfgcore.dll"                         = "MFGUnlocker"

    "rtx-encore.dll"                           = "RTXEncore"
    "dxcompiler.dll"                           = "RTXEncore"
    "dxil.dll"                                 = "RTXEncore"

    "sm86_backend.dll"                         = "DLSSGMod"
    "fg_kernels.dll"                           = "DLSSGMod"
    "sr_kernels.dll"                           = "DLSSGMod"
    "xefg_kernels.dll"                         = "DLSSGMod"

    "bfipresentervk.dll"                       = "BFIMod"
    "bfipresentervk32.dll"                     = "BFIMod"

    "k_fps.dll"                                = "GenericOverlay"
    "k_fps64.dll"                              = "GenericOverlay"
    "overlay.dll"                              = "GenericOverlay"
    "dualsensewirelesscontroller.dll"          = "ControllerHook"
    "ps5controller.dll"                        = "ControllerHook"
}

$OverlayHookCategories = @(
    "Steam",
    "Discord",
    "Epic",
    "EA",
    "Ubisoft",
    "GOG",
    "Overwolf",
    "OBS",
    "RTSS",
    "NVIDIA",
    "AMD",
    "GenericOverlay",
    "ControllerHook"
)

$CollapsibleHookCategories = @(
    "ReShade",
    "ReLimiter",
    "DLSSStreamline",
    "OptiScaler",
    "D3D12Runtime",
    "FSR",
    "XeSS",
    "FGBridge",
    "DXVK",
    "ProxyHook",
    "MFGUnlocker",
    "RTXEncore",
    "DLSSGMod",
    "LumaMod",
    "BFIMod",
    "LocalProxy",
    "NvidiaNgx",
    "NvidiaTelemetry",
    "Unrecognised"
)

$LiveHookDllDescriptions = @{
    "relimiter.addon32"                        = "a ReShade addon for frame pacing and FPS limiting on NVIDIA G-Sync / VRR displays"
    "relimiter.addon64"                        = "a ReShade addon for frame pacing and FPS limiting on NVIDIA G-Sync / VRR displays"
    "reshade64.dll"                            = "ReShade (64-bit) - installed under a proxy/custom name or loaded by another component"
    "reshade32.dll"                            = "ReShade (32-bit) - installed under a proxy/custom name or loaded by another component"
    "dxgi.dll"                                 = "Shared proxy name (ReShade, OptiScaler, DXVK, ASI Loader, MFG Unlocker, DLSSG 2.0-3.0, or native/local library)"
    "d3d9.dll"                                 = "Shared proxy / Direct3D 9 name (ReShade, DXVK, ASI Loader, MFG Unlocker, or native/local library)"
    "d3d10.dll"                                = "Shared proxy / Direct3D 10 name (ReShade, ASI Loader, MFG Unlocker, or native/local library)"
    "d3d10core.dll"                            = "DXVK Direct3D 10 core DLL (32-bit or 64-bit, by game) or Direct3D runtime"
    "d3d11.dll"                                = "Shared proxy / Direct3D 11 name (ReShade, OptiScaler, DXVK, ASI Loader, MFG Unlocker, or native/local library)"
    "d3d12.dll"                                = "Shared proxy / Direct3D 12 name (ReShade, OptiScaler, DXVK, ASI Loader, MFG Unlocker, DLSSG 2.0-3.0, or native/local library)"
    "opengl32.dll"                             = "ReShade / OpenGL proxy or native OpenGL library"
    "dinput8.dll"                              = "Shared proxy name (ReShade, RE Framework, ASI Loader, MFG Unlocker, DLSSG 2.0-3.0, or native/local library)"
    "version.dll"                              = "Shared proxy name (ReShade, OptiScaler, ASI Loader, MFG Unlocker, DLSSG 2.0-3.0, or system/local library)"
    "winmm.dll"                                = "Shared proxy name (ReShade, OptiScaler, ASI Loader, MFG Unlocker, DLSSG 2.0-3.0, or system/local library)"
    "ddraw.dll"                                = "Shared proxy / DirectDraw name (ReShade, ASI Loader, or native/local library)"
    "xinput1_3.dll"                            = "Shared proxy / XInput 1.3 name (ReShade, ASI Loader, MFG Unlocker, or system/local library)"
    "msvcp140.dll"                             = "ReShade proxy target name or Visual C++ runtime library"
    "bink2w64.dll"                             = "Shared proxy name (ReShade, ASI Loader, MFG Unlocker, or game Bink video library)"
    "bink2w32.dll"                             = "Shared proxy name (32-bit ASI Loader or game Bink video library)"
    "binkw64.dll"                              = "Shared proxy name (64-bit ASI Loader or MFG Unlocker)"
    "binkw32.dll"                              = "Shared proxy name (32-bit ASI Loader)"
    "d3d8.dll"                                 = "DXVK (32/64-bit by game) or ASI Loader proxy name"
    "dinput.dll"                               = "32-bit ASI Loader proxy name"
    "dsound.dll"                               = "Shared proxy name (ASI Loader or MFG Unlocker)"
    "msacm32.dll"                              = "32-bit ASI Loader proxy name"
    "msvfw32.dll"                              = "32-bit ASI Loader proxy name"
    "wininet.dll"                              = "Shared proxy name (OptiScaler, ASI Loader, or MFG Unlocker)"
    "winhttp.dll"                              = "Shared proxy name (OptiScaler, ASI Loader, or MFG Unlocker)"
    "xlive.dll"                                = "32-bit ASI Loader proxy name"
    "vorbisfile.dll"                           = "32-bit ASI Loader proxy name"
    "xinput1_1.dll"                            = "Shared proxy name (ASI Loader or MFG Unlocker)"
    "xinput1_2.dll"                            = "Shared proxy name (ASI Loader or MFG Unlocker)"
    "xinput1_4.dll"                            = "Shared proxy name (ASI Loader or MFG Unlocker)"
    "xinput9_1_0.dll"                          = "Shared proxy name (ASI Loader or MFG Unlocker)"
    "xinputuap.dll"                            = "Shared proxy name (ASI Loader or MFG Unlocker)"
    "dbghelp.dll"                              = "Shared proxy name (OptiScaler or DLSSG 2.0-3.0)"
    "nvngx_dlss.dll"                           = "DLSS Super Resolution (or DLSSG 2.0-3.0 dlssg_sm86\sr)"
    "nvngx_dlssd.dll"                          = "DLSS Ray Reconstruction"
    "nvngx_dlssg.dll"                          = "DLSS Frame Generation (also used in OptiScaler\streamline, DLSSG 2.0-3.0 runtime, and HSF_streamline)"
    "nvngx_dlssnr.dll"                         = "DLSS Neural Rendering (or cost scaler beside nvngx_dlssnr_real.dll / RTX Encore)"
    "nvngx_dlssnr_real.dll"                    = "Real DLSS Neural Rendering runtime kept beside the cost scaler's nvngx_dlssnr.dll"
    "nvngx.dll_dlssnr.dll"                     = "OptiScaler DLSS Neural Rendering and F5 build DLL"
    "nvngx_latewarp.dll"                       = "NVIDIA Latewarp (optional DLL for FrameWarp)"
    "sl.interposer.dll"                        = "NVIDIA Streamline interposer DLL"
    "sl.common.dll"                            = "NVIDIA Streamline common DLL"
    "sl.dlss.dll"                              = "NVIDIA Streamline DLSS module"
    "sl.dlss_d.dll"                            = "NVIDIA Streamline DLSS-D / Ray Reconstruction module"
    "sl.dlss_g.dll"                            = "NVIDIA Streamline DLSS Frame Generation module"
    "sl.reflex.dll"                            = "NVIDIA Streamline Reflex module"
    "sl.pcl.dll"                               = "NVIDIA Streamline PCL (Ping / Latency) module"
    "sl.nis.dll"                               = "NVIDIA Streamline NIS module"
    "sl.deepdvc.dll"                           = "NVIDIA Streamline DeepDVC module"
    "sl.directsr.dll"                          = "NVIDIA Streamline DirectSR module"
    "sl.nvperf.dll"                            = "NVIDIA Streamline NVPerf module"
    "optiscaler.dll"                           = "OptiScaler core middleware DLL (often renamed to a proxy DLL)"
    "fakenvapi.dll"                            = "Spoofs NVIDIA NVAPI for AMD/Intel GPUs"
    "dlss-enabler-headless.dll"                = "Unlocks DLSS options on non-RTX cards (DLSS Enabler headless DLL)"
    "d3d12core.dll"                            = "Direct3D 12 Core Runtime / Agility SDK DLL (or OptiScaler D3D12_OptiScaler\D3D12Core.dll)"
    "f5low.dll"                                = "Internal helper library (OptiScaler F5 build plugin DLL)"
    "params_builder.dll"                       = "Configuration/parameter builder (OptiScaler DLSS NR build params_builder DLL)"
    "amd_fidelityfx_dx12.dll"                  = "AMD FidelityFX DirectX 12 DLL"
    "amd_fidelityfx_vk.dll"                    = "AMD FidelityFX Vulkan DLL"
    "amd_fidelityfx_loader_dx12.dll"           = "AMD FidelityFX DirectX 12 loader DLL"
    "amd_fidelityfx_loader_vk.dll"             = "AMD FidelityFX Vulkan loader DLL"
    "amd_fidelityfx_upscaler_dx12.dll"         = "AMD FidelityFX DirectX 12 upscaler DLL"
    "amd_fidelityfx_upscaler_vk.dll"           = "AMD FidelityFX Vulkan upscaler DLL"
    "amd_fidelityfx_framegeneration_dx12.dll"  = "AMD FidelityFX DirectX 12 frame generation DLL"
    "amd_fidelityfx_framegeneration_vk.dll"    = "AMD FidelityFX Vulkan frame generation DLL"
    "libxess.dll"                              = "Standard DX12/Vulkan upscaler (Intel XeSS upscaling DLL)"
    "libxess_dx11.dll"                         = "DirectX 11 upscaler (Intel XeSS DirectX 11 DLL)"
    "libxess_fg.dll"                           = "XeSS Frame Generation (Intel XeSS Frame Generation DLL)"
    "libxell.dll"                              = "Intel Xe Low Latency DLL"
    "dlssg_to_fsr3.dll"                        = "DLSSG-to-FSR3 frame generation bridge DLL"
    "dlssg_to_fsr3_amd_is_better.dll"          = "DLSSG-to-FSR3 variant frame generation bridge DLL"
    "dxgi_dxvk.dll"                            = "DXVK dxgi DLL when another file holds dxgi.dll (also Source engine games)"
    "mfgunlocker.dll"                          = "Universal MFG Unlocker DLL (kept as MFGUnlocker.dll when HSF loads it)"
    "rtxmfg.dll"                               = "Universal MFG Unlocker / RTXMFG DLL"
    "rtx40mfgcore.dll"                         = "Legacy MFG Unlocker core DLL (RTX40MFG)"
    "rtx-encore.dll"                           = "RTX Encore DLL"
    "dxcompiler.dll"                           = "DirectX Shader Compiler DLL used by RTX Encore / RTX Hair"
    "dxil.dll"                                 = "DirectX Intermediate Language DLL used by RTX Encore / RTX Hair"
    "sm86_backend.dll"                         = "DLSSG 2.0-3.0 SM86 backend DLL"
    "fg_kernels.dll"                           = "DLSSG 2.0-3.0 frame generation kernels DLL"
    "sr_kernels.dll"                           = "DLSSG 2.0-3.0 super resolution kernels DLL"
    "xefg_kernels.dll"                         = "DLSSG 2.0-3.0 XeFG kernels DLL"
    "bfipresentervk.dll"                       = "BFI Presenter 64-bit Vulkan layer DLL"
    "bfipresentervk32.dll"                     = "BFI Presenter 32-bit Vulkan layer DLL"
}

# Short descriptions for the Live DLL Hooks log. The full text above (with mod and build notes)
# still goes to the diagnostic log and the bug report.
$LiveHookDllShortDescriptions = @{
    "relimiter.addon32"                        = "Frame pacing / FPS limiter for G-Sync and VRR"
    "relimiter.addon64"                        = "Frame pacing / FPS limiter for G-Sync and VRR"
    "nvngx_dlss.dll"                           = "DLSS Super Resolution"
    "nvngx_dlssd.dll"                          = "DLSS Ray Reconstruction"
    "nvngx_dlssg.dll"                          = "DLSS Frame Generation"
    "nvngx_dlssnr.dll"                         = "DLSS Neural Rendering"
    "nvngx_dlssnr_real.dll"                    = "DLSS Neural Rendering runtime"
    "nvngx.dll_dlssnr.dll"                     = "OptiScaler DLSS Neural Rendering"
    "nvngx_latewarp.dll"                       = "NVIDIA Latewarp (FrameWarp)"
    "sl.interposer.dll"                        = "Streamline loader"
    "sl.common.dll"                            = "Streamline common"
    "sl.dlss.dll"                              = "Streamline DLSS"
    "sl.dlss_d.dll"                            = "Streamline Ray Reconstruction"
    "sl.dlss_g.dll"                            = "Streamline Frame Generation"
    "sl.reflex.dll"                            = "Streamline Reflex"
    "sl.pcl.dll"                               = "Streamline latency stats"
    "sl.nis.dll"                               = "Streamline NIS sharpening"
    "sl.deepdvc.dll"                           = "Streamline RTX Dynamic Vibrance"
    "sl.directsr.dll"                          = "Streamline DirectSR"
    "sl.nvperf.dll"                            = "Streamline profiler"
    "d3d12core.dll"                            = "DirectX 12 runtime (Agility SDK)"
    "optiscaler.dll"                           = "OptiScaler"
    "fakenvapi.dll"                            = "Fakes NVIDIA NVAPI on AMD/Intel GPUs"
    "dlss-enabler-headless.dll"                = "DLSS Enabler (DLSS on non-RTX cards)"
    "f5low.dll"                                = "OptiScaler helper"
    "params_builder.dll"                       = "OptiScaler helper"
    "amd_fidelityfx_dx12.dll"                  = "FSR (DirectX 12)"
    "amd_fidelityfx_vk.dll"                    = "FSR (Vulkan)"
    "amd_fidelityfx_loader_dx12.dll"           = "FSR loader (DirectX 12)"
    "amd_fidelityfx_loader_vk.dll"             = "FSR loader (Vulkan)"
    "amd_fidelityfx_upscaler_dx12.dll"         = "FSR upscaling (DirectX 12)"
    "amd_fidelityfx_upscaler_vk.dll"           = "FSR upscaling (Vulkan)"
    "amd_fidelityfx_framegeneration_dx12.dll"  = "FSR Frame Generation (DirectX 12)"
    "amd_fidelityfx_framegeneration_vk.dll"    = "FSR Frame Generation (Vulkan)"
    "libxess.dll"                              = "XeSS upscaling"
    "libxess_dx11.dll"                         = "XeSS upscaling (DirectX 11)"
    "libxess_fg.dll"                           = "XeSS Frame Generation"
    "libxell.dll"                              = "XeLL low latency"
    "dlssg_to_fsr3.dll"                        = "Swaps DLSS Frame Gen for FSR Frame Gen"
    "dlssg_to_fsr3_amd_is_better.dll"          = "Swaps DLSS Frame Gen for FSR Frame Gen"
    "dxgi_dxvk.dll"                            = "DXVK (DirectX to Vulkan)"
    "mfgunlocker.dll"                          = "MFG Unlocker"
    "rtxmfg.dll"                               = "MFG Unlocker"
    "rtx40mfgcore.dll"                         = "MFG Unlocker (legacy)"
    "rtx-encore.dll"                           = "RTX Encore"
    "dxcompiler.dll"                           = "DirectX shader compiler"
    "dxil.dll"                                 = "DirectX shader validator"
    "sm86_backend.dll"                         = "DLSSG mod backend"
    "fg_kernels.dll"                           = "DLSSG mod frame gen kernels"
    "sr_kernels.dll"                           = "DLSSG mod upscaling kernels"
    "xefg_kernels.dll"                         = "DLSSG mod XeFG kernels"
    "bfipresentervk.dll"                       = "Black Frame Insertion (Vulkan, 64-bit)"
    "bfipresentervk32.dll"                     = "Black Frame Insertion (Vulkan, 32-bit)"
    "nvtelemetryapi64.dll"                     = "NVIDIA Telemetry API, loaded by the game's DLSS runtime"
    "nvtelemetryapi32.dll"                     = "NVIDIA Telemetry API, loaded by the game's DLSS runtime"
    "nvtelemetrybridge64.dll"                  = "NVIDIA Telemetry Bridge, loaded with NVIDIA's telemetry API"
    "nvtelemetrybridge32.dll"                  = "NVIDIA Telemetry Bridge, loaded with NVIDIA's telemetry API"
}

# Groups whose DLLs games ship themselves (upscalers, frame generation, the DirectX 12 runtime).
# Found inside the game folder and not in a mod folder, they are listed as game components.
$GameComponentHookCategories = @("DLSSStreamline", "FSR", "XeSS", "D3D12Runtime")
# The NVIDIA driver's own DLSS / Streamline updates, loaded from %ProgramData%\NVIDIA\NGX. Shown with the
# game's components (grey) and not counted as outside hooks.
# NVIDIA's telemetry library is loaded by DLSS itself, so it is listed with them too.
$DriverComponentHookCategories = @("NvidiaNgx", "NvidiaTelemetry")
# What each NGX model folder is (sl_dlss_g_0 -> DLSS Frame Generation)
$NgxModelNames = [ordered]@{
    "sl_dlss_g" = "DLSS Frame Generation"; "sl_dlss_d" = "DLSS Ray Reconstruction"; "sl_dlss" = "DLSS Super Resolution"
    "sl_reflex" = "Reflex low latency"; "sl_pcl" = "PC Latency stats"; "sl_common" = "Streamline common"
    "sl_deepdvc" = "RTX Dynamic Vibrance"; "sl_nis" = "NVIDIA Image Scaling"; "sl_nvperf" = "Performance tools"
    "dlisp" = "DLSS model data"; "dlssg" = "DLSS Frame Generation model"; "dlssd" = "DLSS Ray Reconstruction model"; "dlss" = "DLSS model"
}
$ModFolderPattern = '(?i)[\\/]([^\\/]*(optiscaler|dlssg_sm|dlssg[-_]to[-_]fsr|dlss[-_ ]?enabler|reshade|mfgunlock|rtxmfg|hsf_|luma)[^\\/]*|mods?)[\\/]'

# Groups that are a specific mod, so a proxy file name (dxgi.dll, version.dll ...) in them is that mod
$NamedModHookCategories = @("ReShade", "ReLimiter", "OptiScaler", "DXVK", "MFGUnlocker", "DLSSGMod", "LumaMod", "FGBridge", "RTXEncore", "BFIMod")

function Get-LiveHookDllShortDescription {
    param([string]$ModuleName, [string]$FullDescription = "")
    $name = if ($ModuleName) { $ModuleName.ToLowerInvariant() } else { "" }
    if ($name -and $LiveHookDllShortDescriptions.ContainsKey($name)) { return $LiveHookDllShortDescriptions[$name] }
    if ([string]::IsNullOrWhiteSpace($FullDescription)) { return "" }
    # "Shared proxy name (ReShade, ASI Loader, or native/local library)" -> "Mod proxy or game file: ReShade, ..."
    if ($FullDescription -match '^Shared proxy(?: / [^(]+)? name \((.+)\)$') { return "Mod proxy or normal file - could be $($Matches[1])" }
    # Drop trailing build/mod notes such as "(or ...)" and "(also ...)"
    return ($FullDescription -replace '\s*\((or|also|kept|32-bit or|64-bit)\b[^)]*\)\s*$', '').Trim()
}

# Where a loaded DLL comes from: Overlay, Game (a component the game ships) or Mod (mods and other injected DLLs)
function Get-HookModuleOrigin {
    param([string]$CategoryId, [string]$Path, [string]$GameRoot)
    if ($CategoryId -eq "WindowsCapture" -or $OverlayHookCategories -contains $CategoryId) { return "Overlay" }
    if ($DriverComponentHookCategories -contains $CategoryId) { return "Game" }
    if ($GameComponentHookCategories -contains $CategoryId -and $GameRoot -and $Path -and
        $Path.StartsWith($GameRoot.TrimEnd('\') + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
        $rel = $Path.Substring($GameRoot.TrimEnd('\').Length)
        if ($rel -notmatch $ModFolderPattern) { return "Game" }
    }
    return "Mod"
}

# Long folders outside the game are shortened in the middle: C:\ProgramData\NVIDIA\...\versions\134672\files
function Compress-PathMiddle {
    param([string]$Path, [int]$MaxLength = 70)
    if ([string]::IsNullOrEmpty($Path) -or $Path.Length -le $MaxLength) { return $Path }
    $parts = $Path.Split('\')
    if ($parts.Count -le 5) { return $Path }
    return (($parts[0..2] -join '\') + '\...\' + ($parts[-3..-1] -join '\'))
}

# A path inside the game folder is shown as <game>\..., anything else with the user name hidden
function Format-HookModuleFolder {
    param([string]$Path, [string]$GameRoot)
    if ([string]::IsNullOrWhiteSpace($Path)) { return "" }
    $dir = [IO.Path]::GetDirectoryName($Path)
    if ($GameRoot -and $dir) {
        $root = $GameRoot.TrimEnd('\')
        $tag = "<$(Get-HookTargetNoun)>"
        if ($dir -ieq $root) { return $tag }
        if ($dir.StartsWith($root + '\', [System.StringComparison]::OrdinalIgnoreCase)) { return $tag + $dir.Substring($root.Length) }
    }
    return (Compress-PathMiddle (Hide-Username $dir))
}

function Test-LumaModContext {
    param(
        [string]$ModuleName,
        [string]$ModulePath
    )
    if ([string]::IsNullOrWhiteSpace($ModuleName)) { return $false }
    $name = $ModuleName.ToLowerInvariant()
    if ($name -match '^luma.*\.dll$') { return $true }

    if (-not [string]::IsNullOrWhiteSpace($ModulePath)) {
        if ($ModulePath -match '(?i)[\\/](Engine|ThirdParty|CEF3|Redist)[\\/]') {
            return $false
        }
        if ($ModulePath -match '(?i)\bluma\b') {
            return $true
        }
        try {
            $dir = [IO.Path]::GetDirectoryName($ModulePath)
            # Real-time watch asks this on every poll; list each folder only once per session
            if ($dir -and $Script:LumaDirCache.ContainsKey($dir)) { return $Script:LumaDirCache[$dir] }
            if ($dir -and (Test-Path -LiteralPath $dir)) {
                $lumaFiles = Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -match '(?i)^luma' } | Select-Object -First 1
                $Script:LumaDirCache[$dir] = [bool]$lumaFiles
                if ($lumaFiles) { return $true }
            }
        } catch { Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Luma folder check" -Target $ModulePath -ErrorRecord $_ }
    }
    return $false
}

function Get-LiveHookDllDescription {
    param(
        [string]$ModuleName,
        [string]$ModulePath = ""
    )
    if ([string]::IsNullOrWhiteSpace($ModuleName)) { return "" }
    $name = $ModuleName.ToLowerInvariant()

    if ($name -eq "d3dcompiler_47.dll") {
        if (Test-LumaModContext -ModuleName $ModuleName -ModulePath $ModulePath) {
            return "HLSL shader compiler DLL shipped with a Luma mod"
        }
        return "Direct3D HLSL shader compiler runtime DLL"
    }

    if ($LiveHookDllDescriptions.ContainsKey($name)) {
        return $LiveHookDllDescriptions[$name]
    }
    if ($name -notin @("rtsshooks.dll", "rtsshooks64.dll", "rtssvklayer32.dll", "rtssvklayer64.dll") -and (Test-IsRtssModulePath $ModulePath)) {
        return "RivaTuner Statistics Server module from the RTSS folder (a renamed RTSSHooks64.dll if RTSS is set to use another name)"
    }
    if ($name -match '^luma.*\.dll$') {
        return "Luma mod DLL (named per game by the mod)"
    }
    return ""
}

function Get-LiveHookFindingColor {
    param([string]$CategoryId)
    if ($OverlayHookCategories -contains $CategoryId) {
        return "Red"
    }
    return "Yellow"
}

$LiveHookFeatures = [ordered]@{
    Steam = @{
        Label   = "Steam Overlay / Vulkan Layer"
        Off     = "Steam Library > right-click game > Properties > General > turn off Enable the Steam Overlay while in-game (or block via Bloat & Overlay Blocker tab)."
        Cost    = "Loses Steam overlay chat, invites, screenshots, or purchase UI."
        Restart = "Restart the game for a fresh module check."
    }
    Discord = @{
        Label   = "Discord Overlay"
        Off     = "Discord > User Settings > Game Overlay > disable for this game or toggle off Enable Overlay."
        Cost    = "Loses Discord in-game controls and notifications."
        Restart = "Restart the game if its module stays loaded."
    }
    Epic = @{
        Label   = "Epic Online Services (EOS) Overlay"
        Off     = "Block EOSOVH-Win32/64-Shipping.dll in ZeroHook's Bloat & Overlay Blocker tab."
        Cost    = "Disables Shift+F3 Epic social overlay inside EOS-integrated titles."
        Restart = "Restart the game after blocking the DLL."
    }
    EA = @{
        Label   = "EA In-Game Overlay"
        Off     = "EA app > Settings > Application > In-game overlay > Off."
        Cost    = "EA in-game invites and messages may be unavailable."
        Restart = "Restart the game to verify."
    }
    Ubisoft = @{
        Label   = "Ubisoft Connect Overlay"
        Off     = "Ubisoft Connect PC > Settings > General > disable in-game overlay."
        Cost    = "Ubisoft overlay features will be unavailable across games."
        Restart = "Restart the game to verify."
    }
    GOG = @{
        Label   = "GOG Galaxy Overlay"
        Off     = "GOG Galaxy > Settings > Game features > uncheck In-game overlay."
        Cost    = "Disables GOG Galaxy overlay, achievements popups, and chat."
        Restart = "Restart the game to verify."
    }
    Overwolf = @{
        Label   = "Overwolf Overlay / Capture Hook"
        Off     = "Open Overwolf Settings > Overlay & Hotkeys > disable overlay for this game, or exit Overwolf before playing."
        Cost    = "Disables Overwolf companion apps and recording overlays."
        Restart = "Restart the game after disabling."
    }
    OBS = @{
        Label   = "OBS / Streamlabs Game Capture"
        Off     = "In OBS Studio / Streamlabs, disable the Game Capture source targeting this game."
        Cost    = "Game Capture source will go blank during capture/streaming."
        Restart = "Close OBS normally if needed, then restart the game."
    }
    RTSS = @{
        Label   = "RivaTuner Statistics Server (RTSS)"
        Off     = "Open RTSS, select/add the game executable, and set Application detection level to None."
        Cost    = "May also stop RTSS frame limiting and on-screen display for this title."
        Restart = "Restart the game after changing detection level."
    }
    NVIDIA = @{
        Label   = "NVIDIA Capture / Overlay"
        Off     = "Press Alt+Z to disable Instant Replay, or turn off NVIDIA Overlay in NVIDIA App > Settings."
        Cost    = "Disables instant replay clips and in-game overlay tools."
        Restart = "Restart the game if needed for a fresh module snapshot."
    }
    AMD = @{
        Label   = "AMD Software overlay / Instant Replay"
        Off     = "Tick Block: AMD overlay in ZeroHook, then restart Windows. AMD Software's background programs load this hook into games while they run; the In-Game Overlay switch in AMD Software only hides the overlay. To stop AMD Software's background programs too, tick Block: AMD Software."
        Cost    = "AMD's in-game overlay, metrics overlay, recording and Instant Replay stop working. AMD Software and the graphics driver keep working."
        Restart = "Restart Windows, then start the game again and check it here."
    }
    ReShade = @{
        Label   = "ReShade"
        Off     = "Open the in-game ReShade overlay and toggle Effects off using your configured key."
        Cost    = "Disables shader/color/HDR effects (DLL may remain loaded)."
        Restart = "Toggle effects back on to undo, or use the installer/mod manager to remove."
    }
    ReLimiter = @{
        Label   = "ReLimiter (ReShade add-on)"
        Off     = "Open ReLimiter in ReShade and disable the frame limiter for this title."
        Cost    = "Frame cap and pacing will change; verify game/driver limiters if needed."
        Restart = "Re-enable in ReLimiter to undo."
    }
    DLSSStreamline = @{
        Label   = "NVIDIA DLSS / Streamline"
        Off     = "Change upscaling, frame generation, or reflex/low-latency settings in-game or remove/restore mod DLLs in the game folder."
        Cost    = "Disables DLSS upscaling, frame generation, reflex, or neural rendering mods."
        Restart = "Restart the game after modifying game-folder files or settings."
    }
    OptiScaler = @{
        Label   = "OptiScaler"
        Off     = "Disable or remove OptiScaler middleware, spoofing, or helper DLLs from the game folder."
        Cost    = "Disables OptiScaler middleware, NVAPI spoofing, or helper/translation layers."
        Restart = "Restart the game after changing game-folder files."
    }
    D3D12Runtime = @{
        Label   = "DirectX 12 Runtime"
        Off     = "Check the module path; standard or Agility SDK D3D12Core.dll is part of Direct3D 12 rendering, while D3D12_OptiScaler\D3D12Core.dll belongs to OptiScaler."
        Cost    = "Removing or altering a game's expected D3D12Core.dll can prevent Direct3D 12 launch or break Agility SDK features."
        Restart = "Restart the game after changing files in the game or D3D12 subfolder."
    }
    FSR = @{
        Label   = "AMD FSR"
        Off     = "Disable or remove AMD FidelityFX upscaler / frame generation / loader DLLs from the game folder."
        Cost    = "Reverts AMD FidelityFX upscaling or frame generation back to native/other rendering."
        Restart = "Restart the game after changing game-folder files."
    }
    XeSS = @{
        Label   = "Intel XeSS"
        Off     = "Disable or remove Intel XeSS / XeLL DLLs from the game folder."
        Cost    = "Disables Intel XeSS upscaling, XeSS frame generation, or XeLL low latency."
        Restart = "Restart the game after changing game-folder files."
    }
    FGBridge = @{
        Label   = "DLSS-to-FSR Frame Gen Mod"
        Off     = "Disable or remove DLSSG-to-FSR3 bridge DLLs from the game folder."
        Cost    = "Disables DLSSG-to-FSR3 frame generation bridging."
        Restart = "Restart the game after changing game-folder files."
    }
    DXVK = @{
        Label   = "DXVK (DirectX to Vulkan)"
        Off     = "Remove or rename the DXVK DLL in the game folder to revert to native Direct3D."
        Cost    = "Changes Direct3D-to-Vulkan translation behavior and shader/performance profile."
        Restart = "Restart the game after changing game-folder files."
    }
    ProxyHook = @{
        Label   = "Mod Loader / Proxy DLL (ASI Loader etc.)"
        Off     = "Inspect the module path; if it is a mod proxy (ASI Loader, ReShade, OptiScaler, MFG Unlocker), remove/disable the mod in the game folder."
        Cost    = "May be required by mods or native game/Windows components depending on the file path."
        Restart = "Restart the game after changing game-folder files."
    }
    MFGUnlocker = @{
        Label   = "MFG Unlocker"
        Off     = "Remove or disable MFGUnlocker / RTXMFG files in the game or mod loader folder."
        Cost    = "Disables multi-frame-generation unlocker behavior."
        Restart = "Restart the game after changing files."
    }
    RTXEncore = @{
        Label   = "RTX Encore / RTX Hair"
        Off     = "Remove or disable RTX Encore files in the game or plugin folder."
        Cost    = "Disables RTX Encore or RTX Hair features."
        Restart = "Restart the game after changing files."
    }
    DLSSGMod = @{
        Label   = "DLSSG Frame Gen Mod"
        Off     = "Remove or disable the DLSSG mod folder/files in the game directory."
        Cost    = "Disables DLSSG frame generation replacement kernels."
        Restart = "Restart the game after changing files."
    }
    LumaMod = @{
        Label   = "Luma HDR / Shader Mod"
        Off     = "Remove or disable Luma mod files from the game folder."
        Cost    = "Disables Luma HDR / shader overrides."
        Restart = "Restart the game after changing files."
    }
    BFIMod = @{
        Label   = "BFI Presenter (Black Frame Insertion)"
        Off     = "Remove or disable BFIPresenterVK files or Vulkan layer entries."
        Cost    = "Disables Black Frame Insertion Vulkan presentation."
        Restart = "Restart the game after changing files."
    }
    GenericOverlay = @{
        Label   = "FPS Counter / Overlay"
        Off     = "Check the DLL path shown above and disable the overlay in its parent utility or block via ZeroHook."
        Cost    = "Disables that utility's on-screen display or overlay injection."
        Restart = "Restart the game after disabling."
    }
    ControllerHook = @{
        Label   = "Controller Software (DualSense)"
        Off     = "If unwanted, block via ZeroHook or disable controller companion software (keep allowed if using DualSense features)."
        Cost    = "Blocking may disable adaptive triggers, haptics, or controller remapping in some games."
        Restart = "Restart the game after changing."
    }
    LocalProxy = @{
        Label   = "Proxy DLL Next to Game (Mod or Game File)"
        Off     = "Check the DLL path and file details; if it is a mod proxy (ReShade, OptiScaler, DXVK, ASI Loader, MFG Unlocker, DLSSG 2.0-3.0), disable or remove it via your mod setup."
        Cost    = "Removing a native/local game DLL or a required mod proxy can prevent launch or disable mods/features."
        Restart = "Restart the game after changing game-folder files."
    }
    Unrecognised = @{
        Label   = "Other Third-Party DLLs"
        Off     = "Not on ZeroHook's list. Check the publisher and folder shown: antivirus, mouse/RGB software, screen recorders and mods often inject DLLs. Disable or uninstall the program that owns it if you do not want it in games."
        Cost    = "Depends on the program; some (antivirus, accessibility tools) are expected."
        Restart = "Restart the game after changing the owning program."
    }
    NvidiaTelemetry = @{
        Label   = "NVIDIA telemetry (loaded by DLSS)"
        Off     = "The game's DLSS runtime loads NVIDIA's telemetry library; it isn't injected by an app. To keep it out of games, tick Block: NVIDIA telemetry in ZeroHook and restart Windows (not tested yet). DLSS keeps working without it."
        Cost    = "None known: DLSS works without it. NVIDIA no longer gets usage data from your games."
        Restart = "Restart Windows, then start the game again and check it here."
    }
    NvidiaNgx = @{
        Label   = "NVIDIA DLSS model updates (from your driver)"
        Off     = "Nothing to do: the NVIDIA driver downloads these DLSS and Streamline updates and loads them on purpose."
        Cost    = "None."
        Restart = "Not needed."
    }
    WindowsCapture = @{
        Label   = "Windows Background Capture"
        Off     = "Windows Settings > Gaming > Captures > turn off Record what happened."
        Cost    = "Disables background recording of past gameplay moments."
        Restart = "Rescan to confirm HistoricalCaptureEnabled registry state."
    }
}

$IgnoredForegroundProcesses = @(
    "pwsh", "powershell", "WindowsTerminal", "OpenConsole", "conhost", "cmd",
    "explorer", "ApplicationFrameHost", "SystemSettings", "Taskmgr",
    "steam", "steamwebhelper", "EpicGamesLauncher"
)

# Implicit layers can be registered per machine (HKLM) or per user (HKCU); both are loaded into Vulkan games
$VulkanKeys = @(
    "HKLM:\SOFTWARE\Khronos\Vulkan\ImplicitLayers",
    "HKLM:\SOFTWARE\WOW6432Node\Khronos\Vulkan\ImplicitLayers",
    "HKCU:\SOFTWARE\Khronos\Vulkan\ImplicitLayers",
    # The loader reads this one instead for 32-bit games on 64-bit Windows
    "HKCU:\SOFTWARE\WOW6432Node\Khronos\Vulkan\ImplicitLayers"
)

# Filled by Update-RtssLocations: RTSS install folders and renamed RTSS hook DLLs (RTSS 7.3.7+)
$Script:RtssFolders = $null
$Script:RtssExtraHookPaths = $null
# Filled by Update-AppFolders: app folders found outside the default paths, and folders the DLL search skips
$Script:AppFolders = $null
$Script:AppFoldersTime = $null
$Script:ExcludedScanDirs = $null

$BlockedLayerKeywords = @("steam", "discord", "epic", "eos", "obs", "overwolf", "rtss", "rivatuner", "razer")

$TargetServicePatterns = @(
    "MSI_*", "MSICenter*", "MysticLight*", "Mystic_Light*", "LightKeeper*", "VoiceControlService",
    "Kingston*", "FuryCtrl*", "FURYcontroller*", "FURY_controller*", "KCCService*",
    "SamsungMagician*", "Samsung Magician*",
    "ArmouryCrate*", "AsusCertService", "ASUS*", "LightingService*", "ROGLiveService*", "Aac3572MbHal*",
    "Corsair*", "iCUE*",
    "Gigabyte*", "GBT_*", "RGBFusion*", "SelLed*",
    "ASRock*", "AsrPolychrome*",
    "NZXT*", "CAMHelper*", "CAMService",   # CAMService: NZXT CAM's background service
    "EasyTuneEngineService", "GBTECService",   # Gigabyte EasyTune / Control Center engine and its OLED / LCD display service
    "LGHUB*", "logi_lamparray*",
    "Razer*",
    "SteelSeries*",
    "OpenRGB*", "SignalRgb*",
    "OneDrive", "Dropbox",
    "Adobe*Update*", "Adobe*Updater*", "ARMservice",
    "CMigrationService",        # Samsung Data Migration engine (installed with Samsung Magician)
    "AtkHub*",                  # ATK HUB mouse/keyboard software
    # HP laptop helpers for the myHP / HP Support apps, recovery and printer doctor
    "HPAppHelperCap", "HPDiagsCap", "HPNetworkCap", "HPSysInfoCap", "HP Comm Recover", "HPPrintScanDoctorService"
)

# --- AI ASSISTANT SERVICES (OPT-IN) ---
# Background services that desktop AI apps install. They run the apps' local agent sandboxes,
# not their chat: Claude's CoworkVMService runs a Hyper-V VM for its local workspace, and ChatGPT's
# CodexSandboxService runs the Windows sandbox for its Codex agent. Set to Manual, those local
# features may stop working, so they are only blocked while 'Block AI assistant services' is ticked (the default).
$AiServicePatterns = @(
    "CoworkVMService",          # Claude (display name "Claude")
    "CodexSandboxService*",     # ChatGPT (display name "ChatGPT"), e.g. CodexSandboxService.OpenAI.Codex
    # Windows AI Components Host (Recall, Click to Do, AI search in Settings). Starts with Windows from
    # 25H2 and can hold gigabytes of RAM in its WorkloadsSessionHost processes. Manual, never Disabled:
    # Disabled has been reported to leave taskbar and tray icons missing.
    "WSAIFabricSvc"
)
# Set to Manual, not Disabled, so the apps can still start them when needed.
# Change this to $false to make it opt-in.
$DefaultBlockAiServices = $true

# --- TELEMETRY (ON BY DEFAULT) ---
# Scheduled tasks that only send usage data. Nothing stops working when they are off.
# Change this to $false to make it opt-in.
$DefaultBlockTelemetry = $true

# --- BACKGROUND UPDATERS (OPT-IN) ---
# Browser and driver updaters that run on a schedule or at logon. Firefox and Opera still update
# when opened, but Chrome and Edge stop checking in the background, so this is off by default.
# Change this to $true to block them by default.
$DefaultBlockUpdaters = $false

# --- NZXT CAM (OPT-IN) ---
# CAM also runs fan and pump curves, so it is not blocked unless the user ticks "Block NZXT CAM" in the
# RGB protector window. PCs where an earlier version already blocked it keep it blocked (see Get-BlockNzxtCam).
$DefaultBlockNzxtCam = $false

# --- AMD SOFTWARE AT STARTUP (OPT-IN) ---
# AMD Software's background programs (AMDRSServ.exe, amdow.exe) load AMD's overlay hook (amdihk64.dll) into games
# while they run, whatever the In-Game Overlay switch says. Ticking "AMD Software" stops AMD Software starting with
# Windows: the StartCN / StartCNBM tasks of the classic install, and the startup task of the Microsoft Store version.
# The graphics driver is not touched. Off by default: AMD Software's metrics, recording and per-game controls then
# need the app to be opened first.
$DefaultBlockAmdSoftware = $false

# --- AMD OVERLAY HOOK (OPT-IN) ---
# Blocks only AMD's overlay hook (amdihk64.dll / amdihk32.dll, in System32, SysWOW64 and the driver's DriverStore
# folder) the same way as NVIDIA's capture DLL, so AMD Software keeps running. Off by default until tested:
# AMD Software's own Host Service (AMDRSServ.exe) loads this file too.
$DefaultBlockAmdOverlay = $false

# --- NVIDIA TELEMETRY IN GAMES (OPT-IN) ---
# DLSS loads NVIDIA's telemetry library (NvTelemetry\NvTelemetryAPI64.dll and its bridge) into games. Blocked the
# same way as NVIDIA's capture DLL when ticked. Off by default until tested: NVIDIA's background services and the
# NVIDIA App may load these files too.
$DefaultBlockNvTelemetry = $false

# --- RTX DYNAMIC VIBRANCE (OPT-IN) ---
# The NVIDIA driver downloads Streamline's RTX Dynamic Vibrance plugin (DeepDVC, NVIDIA's AI colour filter) to
# ProgramData\NVIDIA\NGX\models\sl_deepdvc_0, and games that use Streamline load it with DLSS even when the effect
# is off. Blocked the same way as NVIDIA's capture DLL when ticked. Off by default until tested: a game that turns
# the effect on may fall back to its own copy or show an error.
$DefaultBlockDeepDvc = $false
$AmdSoftwarePackagePrefix = "AdvancedMicroDevicesInc-2.AMDRadeonSoftware_"

# --- GAME LAUNCHERS AT STARTUP (OPT-IN, PER LAUNCHER) ---
# The user picks which launchers may not start with Windows ('Game launchers' button). Games open their
# launcher when needed, so nothing breaks. Steam is never listed: ZeroHook relies on Steam starting with
# Windows to keep its Vulkan layers blocked. Keys from $GameLauncherProfiles blocked by default (none).
$DefaultBlockedGameLaunchers = @()

# --- WINDOWS EXTRAS (OPT-IN) ---
# Windows' own telemetry, tips and promotions, Widgets / news feed and Phone Link in the background.
# These change Windows itself, so they are off by default. Change this to $true to block them by default.
$DefaultBlockWindowsExtras = $false

# --- RGB PROTECTOR (EXPERIMENTAL, OPT-IN) ---
# RGB apps stay blocked, but Auto-Run starts the chosen ones at logon, waits while they send the user's
# lighting to the devices, then closes them and their services. Lighting that only lasts while the app
# runs (animated effects, many keyboards and mice) goes back to the device's own default after that.
# Change this to $true to turn it on by default.
$DefaultRgbProtector = $false
# Match:     regex for the app's services and startup entries in ZeroHook's target list
# Processes: process names closed after the wait (also anything running from the folder the app started from)
# Exes:      used when no startup entry is found; Args go with them
# NoLaunch:  the lighting comes from the app's services alone (ASUS LightingService), nothing to start
# Tested:    confirmed working on real PCs (shown as TESTED in the RGB protector window; the others as NOT TESTED YET)
$RgbProtectorProfiles = [ordered]@{
    "SIGNALRGB" = @{ Name = "SignalRGB"; Match = "signalrgb|vortxengine"; Processes = @("SignalRgb", "SignalRgbLauncher");
                     Exes = @("$env:LOCALAPPDATA\VortxEngine\SignalRgbLauncher.exe"); Args = ""; Wait = 45; NoLaunch = $false; Tested = $true }
    "ICUE"      = @{ Name = "Corsair iCUE"; Match = "corsair|icue"; Processes = @("iCUE", "iCUEDevicePluginHost");
                     Exes = @("$env:ProgramFiles\Corsair\Corsair iCUE5 Software\iCUE.exe", "$env:ProgramFiles\Corsair\CORSAIR iCUE 4 Software\iCUE.exe",
                              "${env:ProgramFiles(x86)}\Corsair\CORSAIR iCUE Software\iCUE.exe"); Args = ""; Wait = 45; NoLaunch = $false }
    "ARMOURY"   = @{ Name = "ASUS Armoury Crate / Aura"; Match = "armourycrate|armoury crate|lightingservice|aac3572|(?<![a-z])aura(?![a-z])";
                     Processes = @("ArmouryCrate"); Exes = @(); Args = ""; Wait = 30; NoLaunch = $true }
    "OPENRGB"   = @{ Name = "OpenRGB"; Match = "openrgb"; Processes = @("OpenRGB");
                     Exes = @("$env:ProgramFiles\OpenRGB\OpenRGB.exe", "${env:ProgramFiles(x86)}\OpenRGB\OpenRGB.exe", "$env:LOCALAPPDATA\Programs\OpenRGB\OpenRGB.exe");
                     Args = "--startminimized"; Wait = 20; NoLaunch = $false }
    # MSI's LEDKeeper2 is started at sign-in by MSI's own task ("MSI Task Host - LEDKeeper2_Host") and stays running.
    # Block Everything turns that task off like any other startup item. AdoptRunning: if it is already running
    # (the first sign-in before the task was blocked), it is closed instead of being skipped.
    "MSI"       = @{ Name = "MSI Mystic Light"; Match = "ledkeeper2"; Processes = @("LEDKeeper2");
                     Exes = @("${env:ProgramFiles(x86)}\MSI\MSI Center\Mystic Light\LEDKeeper2.exe", "$env:ProgramFiles\MSI\MSI Center\Mystic Light\LEDKeeper2.exe");
                     Args = ""; Wait = 30; NoLaunch = $false; AdoptRunning = $true; Tested = $true }
    # Gigabyte: RGB Fusion 2 (RGBFusion.exe, GvLedServices) or the RGB part of GIGABYTE Control Center (GCC.exe).
    # Gigabyte boards keep the lighting in the board's own controller after the app is ended, which is how
    # ZeroHook closes it (closing RGB Fusion the normal way can turn the lights off instead).
    "GIGABYTE"  = @{ Name = "Gigabyte RGB Fusion / Control Center"; Match = "rgbfusion|rgb fusion|rgb_fusion|gvledservice|easytuneengineservice|\\gigabyte\\control center\\gcc\.exe|\\controlcenter\\gcc\.exe";
                     Processes = @("RGBFusion", "RGB_Fusion", "GvLedServices", "Check_Kill", "Check_Live", "GCC");
                     Exes = @("${env:ProgramFiles(x86)}\GIGABYTE\RGBFusion\RGBFusion.exe", "$env:ProgramFiles\GIGABYTE\RGBFusion\RGBFusion.exe",
                              "$env:ProgramFiles\GIGABYTE\Control Center\GCC.exe", "$env:ProgramFiles\ControlCenter\GCC.exe");
                     Args = ""; Wait = 30; NoLaunch = $false }
}
# RGB apps that RGB protector does not start, with the reason. Listed in the RGB protector window (no tick box)
# so nobody thinks they were forgotten. Match: regex on ZeroHook's targets; Exes: install paths. Either shows "Found".
#   NOT NEEDED    the hardware keeps the lighting without the app, so blocking it is all that's needed
#   NOT POSSIBLE  the devices can't keep the lighting: it only shows while the app runs
#   NOT INCLUDED  the app does more than lighting (fans, pumps), so closing it after sign-in isn't safe
$RgbInfoOnlyApps = @(
    @{ Name = "ASRock Polychrome Sync"; Kind = "NOT NEEDED"; Match = "polychrome|asrrgbled"
       Exes = @("${env:ProgramFiles(x86)}\ASRock Utility\ASRRGBLED\Bin\AsrPolychromeRGB.exe")
       Text = "ASRock boards keep the lighting set in Polychrome Sync on their own, even with the app closed or uninstalled. Block Everything is all you need." }
    @{ Name = "Logitech G HUB"; Kind = "NOT NEEDED"; Match = "lghub|logitech g hub"; Exes = @("$env:ProgramFiles\LGHUB\lghub.exe")
       Text = "Turn on On-Board Memory Mode for your device in G HUB (gear icon on the device's page). The device then keeps its lighting and settings without G HUB running." }
    @{ Name = "Kingston FURY CTRL"; Kind = "NOT NEEDED"; Match = "fury ctrl|furyctrl|furycontroller"; Exes = @()
       Text = "Set your Kingston FURY RGB memory from your motherboard's RGB app instead (MSI Mystic Light, ASUS Aura, Gigabyte RGB Fusion or ASRock Polychrome). Kingston supports all four, and RGB protector starts the MSI, ASUS and Gigabyte ones." }
    @{ Name = "Razer Synapse"; Kind = "NOT POSSIBLE"; Match = "razer|synapse"; Exes = @()
       Text = "Razer devices don't keep custom lighting in their memory: as soon as Synapse closes they go back to their built-in effect (usually spectrum cycling). To keep your Razer lighting, add Synapse to the Exclusions List." }
    @{ Name = "SteelSeries GG"; Kind = "NOT POSSIBLE"; Match = "steelseries"; Exes = @()
       Text = "GG's Prism lighting isn't saved on the devices, so it only shows while GG runs. To keep it, add GG to the Exclusions List." }
    @{ Name = "Lian Li L-Connect 3"; Kind = "NOT INCLUDED"; Match = "l-connect|lian-li|lian_li"
       Exes = @("$env:ProgramFiles\Lian-Li\L-Connect 3\L-Connect 3.exe", "$env:ProgramFiles\L-Connect 3\L-Connect 3.exe")
       Text = "L-Connect 3 also controls your fan speeds. After it closes, the fans stay at the last speed it set, so closing it after sign-in could leave them slow while you play. ZeroHook leaves L-Connect 3 running." }
    @{ Name = "NZXT CAM"; Kind = "NOT INCLUDED"; Match = "nzxt|(?<![a-z])cam(?![a-z])"; Exes = @(); OptKey = "NZXT"
       Text = "CAM also runs your fan and pump curves, so it has to keep running, and ZeroHook doesn't block it. If you only use CAM for lighting (your cooling runs from the motherboard or BIOS), tick Block NZXT CAM." }
)
# Never blocked, whatever the patterns below match:
#   MSI OLED Care    MSI Center's burn-in protection for OLED screens (a logon task, or a service on some
#                    installs): it shifts and dims static parts of the screen, and blocking it could let
#                    an OLED panel burn in without the user noticing
$NeverBlockRegex = '(?i)MSI_OLED|\\OLED Care\\'
$RgbMsiNote = "MSI Mystic Light: MSI's LEDKeeper2 sets your saved lighting at sign-in and then keeps running in the background (about 120 MB). Block Everything turns it off like the other RGB apps; keep MSI Mystic Light ticked here so your lighting is still set at sign-in."
$RgbProtectorMinWait = 10
$RgbProtectorMaxWait = 180
$RgbTestResultFile = Join-Path $env:TEMP "ZeroHook-RgbTest.json"

# Windows policy settings used by 'Block Windows extras'. DWord items set a policy value and remove it
# again on restore; MultiAdd items add one entry to a multi-string policy list and take only that entry out.
# MinBuild / MaxBuild limit an item to the Windows versions it applies to (Windows 11 starts at build 22000).
$WindowsPolicyItems = @(
    [PSCustomObject]@{ Id = "WidgetsPolicy"; Name = "Widgets board and news feed (Windows 11)"; MinBuild = 22000
        Path = "HKLM:\SOFTWARE\Policies\Microsoft\Dsh"; ValueName = "AllowNewsAndInterests"; Type = "DWord"; Value = 0 }
    # Windows 10 only: Windows 11 locks this key, and its Widgets policy above does the same job there
    [PSCustomObject]@{ Id = "FeedsPolicy"; Name = "News and interests on the taskbar (Windows 10)"; MaxBuild = 21999
        Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds"; ValueName = "EnableFeeds"; Type = "DWord"; Value = 0 }
    [PSCustomObject]@{ Id = "PhoneLinkPolicy"; Name = "Phone Link (phone-PC linking)"
        Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System"; ValueName = "EnableMmx"; Type = "DWord"; Value = 0 }
    [PSCustomObject]@{ Id = "PhoneLinkBackground"; Name = "Phone Link running in the background"
        Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy"; ValueName = "LetAppsRunInBackground_ForceDenyTheseApps"; Type = "MultiAdd"; Value = "Microsoft.YourPhone_8wekyb3d8bbwe" }
    [PSCustomObject]@{ Id = "CrossDeviceBackground"; Name = "Cross Device service running in the background"
        Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy"; ValueName = "LetAppsRunInBackground_ForceDenyTheseApps"; Type = "MultiAdd"; Value = "MicrosoftWindows.CrossDevice_cw5n1h2txyewy" }
    # Windows tips (SoftLanding). Part of 'Block telemetry', not Windows extras: Windows turns its
    # \SoftLanding\...\SoftLandingCreativeManagementTask back on by itself, so disabling the task alone doesn't last.
    # The 'Do not show Windows tips' policy only works on Enterprise and Education, so the user's own switch
    # (Settings > System > Notifications > 'Get tips and suggestions when using Windows') is turned off too.
    # Those two are per account: they cover the account ZeroHook and Auto-Run run in.
    [PSCustomObject]@{ Id = "TipsPolicy"; Name = "Windows tips and suggestions (SoftLanding)"; Category = "TELEMETRY"
        Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent"; ValueName = "DisableSoftLanding"; Type = "DWord"; Value = 1 }
    # Windows Search's flyout (SearchHost.exe) keeps several Microsoft Edge WebView2 processes running
    # (around 100 MB or more). This Windows feature switch stops search using WebView2; local search keeps
    # working. Undocumented, so a Windows update may ignore it. Takes effect after a restart. Windows 11 only.
    [PSCustomObject]@{ Id = "SearchWebView2"; Name = "Windows Search's WebView2 background processes (Windows 11)"; MinBuild = 22000
        Path = "HKLM:\SYSTEM\CurrentControlSet\Control\FeatureManagement\Overrides\8\1694661260"; ValueName = "EnabledState"; Type = "DWord"; Value = 1 }
    # Microsoft Edge keeping its processes running after its last window is closed (background mode), and
    # starting them at sign-in so it opens faster (startup boost). Blocked by default, like Edge's startup entry.
    # Set as Microsoft's 'Recommended' policies, so they can still be turned back on in edge://settings/system.
    [PSCustomObject]@{ Id = "EdgeBackgroundMode"; Name = "Microsoft Edge running after you close it"; Core = $true; App = "MICROSOFT EDGE"
        Path = "HKLM:\SOFTWARE\Policies\Microsoft\Edge\Recommended"; ValueName = "BackgroundModeEnabled"; Type = "DWord"; Value = 0 }
    [PSCustomObject]@{ Id = "EdgeStartupBoost"; Name = "Microsoft Edge startup boost (starts Edge at sign-in)"; Core = $true; App = "MICROSOFT EDGE"
        Path = "HKLM:\SOFTWARE\Policies\Microsoft\Edge\Recommended"; ValueName = "StartupBoostEnabled"; Type = "DWord"; Value = 0 }
    # Windows Platform Binary Table: a program the motherboard's BIOS hands to Windows at every boot. Gigabyte's
    # 'APP Center Download & Install' uses it to put GigabyteUpdateService back after every restart; ASUS uses
    # it for Armoury Crate. Part of 'Block background updaters'. Takes effect from the next restart; Windows
    # does not document the value. Laptops can use it for anti-theft software.
    [PSCustomObject]@{ Id = "WpbtOff"; Name = "Apps installed by the motherboard's BIOS at every start (WPBT)"; Category = "UPDATERS"; App = "BACKGROUND UPDATERS"
        Path = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager"; ValueName = "DisableWpbtExecution"; Type = "DWord"; Value = 1 }
    [PSCustomObject]@{ Id = "TipsUser"; Name = "Windows tips for your account (SoftLanding)"; Category = "TELEMETRY"
        Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"; ValueName = "SoftLandingEnabled"; Type = "DWord"; Value = 0 }
    [PSCustomObject]@{ Id = "TipsUserSetting"; Name = "Get tips and suggestions when using Windows"; Category = "TELEMETRY"
        Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"; ValueName = "SubscribedContent-338389Enabled"; Type = "DWord"; Value = 0 }
)

# Items that are only blocked while their checkbox is ticked. Patterns use -like:
# Services match the service name, Run matches the startup entry's name or command, Tasks match the full task path.
$OptionalBlockCategories = [ordered]@{
    AI = @{
        Label    = "Block AI assistant services"
        Services = $AiServicePatterns
        Run      = @("Gemini", "*\Google\Gemini\GeminiAppLauncher.exe*")
        Tasks    = @()
    }
    TELEMETRY = @{
        Label    = "Block telemetry"
        # Autodesk CER Service sends Autodesk crash reports; the Autodesk apps and their licensing are not touched
        # AUEPLauncher is AMD's User Experience Program data uploader; \StartAUEP starts that program at logon
        Services = @("HpTouchpointAnalyticsService", "Autodesk CER Service", "AUEPLauncher")
        # AF_counter_* / AF_uuid_* are AppsFlyer tracking IDs some apps write into the Run key (they are not programs)
        Run      = @("AF_counter_*", "AF_uuid_*")
        # "*Default Browser Agent*" also covers Firefox-based browsers such as Zen and LibreWolf
        # Windows' own Customer Experience Improvement Program and Feedback tasks only collect usage data, and the
        # SoftLanding tasks only schedule tips, suggestions and promotions, so they are here (on by default) and
        # not under Windows extras: nothing stops working without them
        Tasks    = @("\Mozilla\*Default Browser Agent*", "\GoogleUserPEH\*",
                     "\Microsoft\Office\OfficeTelemetryAgent*", "\Microsoft\Office\Office Performance Monitor", "\NvTmRep*", "\HP\Consent Manager Launcher*",
                     "\StartAUEP",
                     "\Microsoft\Windows\Customer Experience Improvement Program\*",
                     "\Microsoft\Windows\Feedback\Siuf\*",
                     "\SoftLanding\*")
    }
    UPDATERS = @{
        Label    = "Block background updaters"
        Services = @("edgeupdate", "edgeupdatem", "GoogleUpdaterService*", "GoogleUpdaterInternalService*",
                     "gupdate", "gupdatem", "MozillaMaintenance", "brave", "bravem", "NordUpdaterService",
                     "OverwolfUpdater", "FoxitReaderUpdateService*", "FoxitPDFReaderUpdateService*",
                     "PlexUpdateService", "OneDrive Updater Service",
                     "IntuitUpdateService*")    # QuickBooks / TurboTax background updates (they still update when opened)
        Run      = @("GoogleUpdaterTaskUser*", "*\GoogleUpdater\*\updater.exe*",
                     "BrotherSoftwareUpdateNotification", "*\Brother\SoftwareUpdateNotification\*",
                     "CometUpdaterTaskUser*",
                     # Autodesk Access: the tray app that offers Autodesk product updates (Autodesk's component updaters are left alone)
                     "Autodesk Access", "*\AdODIS\V1\Access\AdskAccessCore.exe*")
        Tasks    = @("\MicrosoftEdgeUpdateTask*", "\GoogleSystem\GoogleUpdater\*", "\GoogleUser\GoogleUpdater\*",
                     "\GoogleUpdateTask*", "\Mozilla\Firefox Background Update*", "\Opera GX scheduled*", "\Opera scheduled*",
                     "\BraveSoftwareUpdateTask*", "\AMD Install Manager*", "\Ubisoft\Ubisoft Connect Background Update*",
                     "\AMDInstallLauncher", "\AMDLinkUpdate", "\ModifyLinkUpdate", "\AMDScoSupportTypeUpdate",
                     "\NvDriverUpdateCheckDaily*", "\NVIDIA App SelfUpdate*",
                     "\PerplexityUser\CometUpdater\*", "\ZoomUpdateTaskUser*",
                     "\Microsoft\VisualStudio\Updates\BackgroundDownload", "\Microsoft\VisualStudio\VSIX Auto Update",
                     "\Overwolf Updater Task*", "\klcp_update*",
                     "\AMDAutoUpdate", "\MEGA\MEGAsync Update Task*", "\EqualizerAPOUpdateChecker",
                     # Office: feature updates (Copilot and other connected experiences) and the main update check.
                     # Office still updates from File > Account > Update Options.
                     "\Microsoft\Office\Office Feature Updates*", "\Microsoft\Office\Office Automatic Updates*",
                     "\Microsoft\VisualStudio\Updates\*")
    }
    WINDOWS = @{
        Label    = "Block Windows extras"
        # Windows telemetry service; set to Disabled (not Manual), because other parts of Windows start it on demand
        Services = @("DiagTrack")
        Run      = @()
        # Windows telemetry tasks that other parts of Windows use (the Compatibility Appraiser is part of
        # checking a PC for big Windows updates), so they stay opt-in. Widgets / news feed and Phone Link are
        # Windows policy settings ($WindowsPolicyItems).
        Tasks    = @("\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser*",
                     "\Microsoft\Windows\Application Experience\ProgramDataUpdater",
                     "\Microsoft\Windows\Autochk\Proxy",
                     "\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector")
    }
}

# NZXT CAM: fan and pump control as well as lighting, so opt-in (ticked on the NZXT CAM row in RGB protector)
$OptionalBlockCategories["NZXT"] = @{
    Label    = "Block NZXT CAM"
    Services = @("NZXT*", "CAMHelper*", "CAMService")
    Run      = @("NZXT.CAM", "*\NZXT CAM\*")
    Tasks    = @("\NZXT*")
}
$OptionalBlockCategories["AMDSW"] = @{
    Label    = "Block AMD Software at startup"
    Services = @()
    # *AMDRadeonSoftware*: the Store version's startup task (listed as a startup entry, see Get-PackagedStartupItems).
    # AMDNoiseSuppression: AMD's microphone noise filter, started with Windows by AMD Software.
    Run      = @("*AMDRadeonSoftware*", "AMDNoiseSuppression", "*\AMD\ANR\AMDNoiseSuppression.exe*")
    # AMDRyzenMasterSDKTask: starts cpumetricsserver.exe, the CPU readings for AMD Software's metrics and overlay
    Tasks    = @("\StartCN", "\StartCNBM", "\AMDRyzenMasterSDKTask")
}

# Game launchers the user can stop from starting with Windows. Each becomes its own opt-in category
# (LAUNCHER_<key>), so it is blocked, restored and listed like the other options.
$GameLauncherProfiles = [ordered]@{
    "DISCORD"   = @{ Name = "Discord";             Run = @("Discord", "DiscordPTB", "DiscordCanary", "*\SquirrelMachineInstalls\Discord.exe*") }
    "EA"        = @{ Name = "EA app";              Run = @("EADM", "*\EA Desktop\EALauncher.exe*") }
    "EPIC"      = @{ Name = "Epic Games Launcher"; Run = @("Epic Games Launcher", "*\EpicGamesLauncher.exe*") }
    "GOG"       = @{ Name = "GOG Galaxy";          Run = @("GalaxyClient", "*\GOG Galaxy\GalaxyClient.exe*") }
    "UBISOFT"   = @{ Name = "Ubisoft Connect";     Run = @("Ubisoft Game Launcher", "*\UbisoftConnect.exe*") }
    "RIOT"      = @{ Name = "Riot Client";         Run = @("RiotClient", "*\RiotClientServices.exe*") }
    "BATTLENET" = @{ Name = "Battle.net";          Run = @("Battle.net", "*\Battle.net Launcher.exe*", "*\Battle.net\Battle.net.exe*") }
}
foreach ($glKey in $GameLauncherProfiles.Keys) {
    $OptionalBlockCategories["LAUNCHER_$glKey"] = @{
        Label = "Block $($GameLauncherProfiles[$glKey].Name) at startup"; Services = @(); Run = $GameLauncherProfiles[$glKey].Run; Tasks = @()
    }
}

$StartupUtilityKeywords = @(
    "msi center", "msicenter", "mystic light", "mysticlight", "mystic_light", "dragon center", "lightkeeper", "ledkeeper2",
    "kingston", "fury ctrl", "furyctrl", "furycontroller",
    "samsung magician", "samsungmagician",
    "armoury crate", "armourycrate", "aura", "asus", "rog live",
    "corsair", "icue",
    "gigabyte", "gcc", "rgb fusion", "rgbfusion", "easytune",
    "asrock", "polychrome",
    "nzxt", "cam",
    "lghub", "logitech g hub",
    "razer", "synapse", "cortex",
    "steelseries",
    "openrgb", "signalrgb",
    "onedrive", "dropbox", "adobe", "creative cloud",
    "vgn hub", "vgnhub", "atk hub", "atkhub",
    "bluestacks services", "bluestacksservices",
    "opera gx browser assistant", "browser_assistant.exe",
    "overwolf",
    "hp support assistant", "mcafeetsk\oobeupgrader",
    "startdvr", "microsoftedgeautolaunch",
    # Opera GX turns 'Run when my computer starts' on by default (like Edge's auto-launch above)
    "opera gx stable",
    # Office: the Send to OneNote tray clipper, and Startup Boost, which preloads Office apps after sign-in
    "send to onenote", "onenotem.exe", "office startup boost"
)

# Short keywords must stand alone, otherwise "cam" also matches "Camera", "Camtasia" or a user named "Cameron".
$WholeWordStartupKeywords = @("cam", "gcc", "aura")
$StartupKeywordRegex = (@($StartupUtilityKeywords | ForEach-Object {
    $escaped = [regex]::Escape($_)
    if ($WholeWordStartupKeywords -contains $_) { "(?<![a-z])$escaped(?![a-z])" } else { $escaped }
}) -join "|")

$StartupLocations = @(
    @{ Run = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"; Approved = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run" },
    @{ Run = "HKLM:\Software\Microsoft\Windows\CurrentVersion\Run"; Approved = "HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run" },
    @{ Run = "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run"; Approved = "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32" }
)

function Get-EffectiveStartupLocations {
    $locs = [System.Collections.Generic.List[object]]::new()
    foreach ($l in $StartupLocations) { [void]$locs.Add($l) }
    $isSys = ($env:USERNAME -eq "SYSTEM") -or ([System.Security.Principal.WindowsIdentity]::GetCurrent().IsSystem)
    if ($isSys) {
        if (-not (Get-PSDrive -Name "HKU" -ErrorAction SilentlyContinue)) {
            try { New-PSDrive -Name "HKU" -PSProvider Registry -Root "HKEY_USERS" -ErrorAction SilentlyContinue | Out-Null } catch { Write-DiagnosticSkip -Source "STARTUP" -Context "Mount HKEY_USERS drive" -Target "HKU" -ErrorRecord $_ }
        }
        if (Get-PSDrive -Name "HKU" -ErrorAction SilentlyContinue) {
            foreach ($sidKey in (Get-ChildItem -Path "HKU:\" -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^S-1-5-21-[\d-]+$' })) {
                $hive = "HKU:\$($sidKey.PSChildName)"
                [void]$locs.Add(@{
                    Run      = "$hive\Software\Microsoft\Windows\CurrentVersion\Run"
                    Approved = "$hive\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run"
                })
            }
        }
    }
    return $locs.ToArray()
}

$StartupFolderPaths = @(
    "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup",
    "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup"
)
$StartupBackupDir       = "$env:ProgramData\ZeroHook_StartupBackup"
$LocalInstallDir        = "$env:ProgramData\ZeroHook"
$LocalScriptPath        = Join-Path $LocalInstallDir "ZeroHook.ps1"
# Auto-Run starts this copy of the exe: only admins can change it, unlike Downloads or the Desktop, where any
# program could replace ZeroHook.exe and get admin rights at the next sign-in
$LocalExePath           = Join-Path $LocalInstallDir "ZeroHook.exe"
$UserConfigDir          = Join-Path $env:LOCALAPPDATA "ZeroHook"
$ExclusionsFile         = Join-Path $UserConfigDir "exclusions.json"
$SharedExclusionsFile   = Join-Path $LocalInstallDir "exclusions.json"
$RoamingExclusionsFile  = Join-Path $env:APPDATA "ZeroHook\exclusions.json"
$LegacyExclusionsFile   = Join-Path $StartupBackupDir "exclusions.json"
$SettingsFile           = Join-Path $UserConfigDir "settings.json"
$SharedSettingsFile     = Join-Path $LocalInstallDir "settings.json"
# Installed games from the last store scan. Used at launch so the window is ready sooner; refreshed
# in a quiet moment after launch when older than $StoreCacheMaxHours, and by Full Rescan.
$StoreCacheFile         = Join-Path $UserConfigDir "store-games.json"
$StoreCacheMaxHours     = 6

# --- STEAM FOSSILIZE (OPT-IN) ---
# Steam's Fossilize Vulkan layer records the pipelines a game creates so Steam can share shader data.
# It only runs inside pipeline and shader creation calls, never in the per-frame path, so blocking it is
# not expected to change frame pacing or 1% lows - unless Steam turns on pipeline-use recording
# (STEAM_FOSSILIZE_PIPELINE_USE_DUMP_PATH), which hooks every vkCmdBindPipeline and adds CPU time to every
# frame. Steam decides that per game launch, and on Windows the layer mostly benefits Steam's shared cache,
# so it is blocked by default. The Live tab shows which Steam options a running game has.
# Change this to $false to make it opt-in.
$DefaultBlockSteamFossilize = $true
# --- VERSION ---
# Single source for the version shown in the window, the log and bug reports
$AppVersion             = "1.1.7"
# Pre-release tag shown after the version, e.g. "beta1". Set to "" for a normal release.
# Build-ZeroHook.ps1 reads both lines; the exe's numeric FileVersion stays $AppVersion.
$AppPreRelease          = ""
$AppDisplayVersion      = if ($AppPreRelease) { "$AppVersion $AppPreRelease" } else { $AppVersion }
$AppBuildLabel          = "v$AppDisplayVersion"

# --- UPDATES ---
# ZeroHook checks this GitHub repository's Releases for a newer version. Stable builds only see
# stable releases; a pre-release build (beta) also sees newer pre-releases. Nothing is installed
# without the user clicking Yes. Tag releases like v1.1.2 or v1.1.2-beta1 and attach ZeroHook.exe.
$UpdateRepo             = "GS-ZeroHook/ZeroHook"
$UpdateCheckHours       = 6
# Auto-Run checks for a new version at sign-in at most this often (only with "Install updates automatically" ticked)
$AutoRunUpdateHours     = 12
# "Install updates automatically" (bottom-right checkbox). Off by default: users are asked before anything is installed.
$DefaultAutoInstallUpdates = $false
# "Check for updates on start" (bottom-right checkbox). When off, ZeroHook never contacts GitHub on its own;
# the "Check for updates" link at the top still works when clicked.
$DefaultCheckForUpdates = $true

# --- PATCH NOTES ---
# Shown by the "Patch notes" button in the bottom-right corner. Newest version first.
$PatchNotes = @(
    [PSCustomObject]@{
        Version  = "1.1.7"
        Date     = "November 2026"
        Sections = [ordered]@{
            "New" = @(
                "New option, Block: RTX Dynamic Vibrance (shown on PCs with NVIDIA's DLSS updates). Blocks NVIDIA's AI colour filter plugin, which games load together with DLSS even when the effect is off: both the copy your driver downloads and the copies games ship (sl.deepdvc.dll). DLSS, Frame Generation and Reflex keep working. Tested in Fatekeeper."
            )
            "Improved" = @(
                "Windows turns its SoftLanding tips task (SoftLandingCreativeManagementTask) back on at every sign-in, even with tips turned off. ZeroHook and Auto-Run keep turning it off, but the list now shows it in grey as WINDOWS TURNS THIS BACK ON instead of as still active, and it no longer counts against the Startup card."
            )
            "Fixed" = @(
                "Block: NVIDIA telemetry made NVIDIA's LocalSystem Container service crash and restart every few seconds (Event Viewer errors 7031 and 7023), because the service loads the same telemetry library. It is now blocked only for programs you start, such as games, so NVIDIA's services can load it again. PCs that ticked it in 1.1.6 are fixed automatically when ZeroHook or Auto-Run next runs."
            )
        }
    },
    [PSCustomObject]@{
        Version  = "1.1.6"
        Date     = "December 2026"
        Sections = [ordered]@{
            "New" = @(
                "Block background updaters now also stops your motherboard's BIOS installing apps at every start (Windows Platform Binary Table). Gigabyte boards use it to put GIGABYTE Update Service back after every restart, and ASUS boards to install Armoury Crate. Takes effect from the next restart."
            )
            "Improved" = @(
                "Microsoft Edge no longer keeps running in the background after you close it, and no longer starts at sign-in to open faster (background mode and startup boost). Both can be turned back on in Edge under Settings > System and performance.",
                "Block Windows extras now also stops Windows Search keeping Microsoft Edge WebView2 processes running in the background (Windows 11, after a restart). Searching from Start keeps working.",
                "Block AI assistant services now also sets Windows AI Components Host to Manual. Since Windows 11 25H2 it starts with Windows and keeps AI models for Recall, Click to Do and AI search in Settings in memory, sometimes gigabytes.",
                "Game Bar blocking now also turns off 'Open Xbox Game Bar using this button on a controller', so pressing the Xbox button mid-game no longer opens Game Bar over the game.",
                "Microsoft GameInput: if it's installed twice, or Windows Errors shows it crashing, ZeroHook explains the controller stutter linked to it and how to fix it. GameInput itself is never blocked, because some games (such as Minecraft Bedrock) lose controller and mouse input without it.",
                "Exclusions List and Restore Selected have new quick selects for Microsoft Edge and AMD Software, Background updaters also covers the BIOS installer, AI assistants covers Windows AI Components Host, and Restore Selected's 'Services, startup, tasks, settings' covers Windows settings too."
            )
            "Fixed" = @(
                "Block telemetry now also turns off Windows tips and suggestions for your account (Settings > System > Notifications > 'Get tips and suggestions when using Windows') and sets Windows' 'Do not show Windows tips' policy, which only Enterprise and Education editions follow. Windows kept turning its SoftLanding tips task back on after ZeroHook turned it off, so it showed as active again.",
                "Bug reports and logs called Windows 11 'Windows 10' (Windows itself still reports that name).",
                "Exclusions List and Restore Selected: the Steam overlay quick select also picked Steam Fossilize, and Recording & streaming also picked NVIDIA telemetry. Both now pick only what they say."
            )
        }
    },
    [PSCustomObject]@{
        Version  = "1.1.5"
        Date     = "November 2026"
        Sections = [ordered]@{
            "New" = @(
                "Auto-Run updates itself. With 'Install updates automatically' ticked, Auto-Run checks GitHub at sign-in (at most every 12 hours), installs the new version into its own copy and applies the new version's blocks straight away, so new blocks reach your PC even if you don't open ZeroHook. Your exclusions are kept. ZeroHook itself still updates when you open it.",
                "New option, Block: NVIDIA telemetry (shown on PCs with NVIDIA's telemetry installed). Blocks NVIDIA's telemetry library (NvTelemetryAPI64.dll and its bridge), which DLSS loads into games, the same way ZeroHook blocks NVIDIA's capture DLL. DLSS keeps working. Not tested yet."
            )
            "Improved" = @(
                "Block telemetry now also sets Windows' 'Do not show Windows tips' policy. Windows kept turning its SoftLanding tips task back on after ZeroHook turned it off, so it showed as active again.",
                "Background Launchers: Windows Widgets and its news feed are listed when they're running, with a tip on turning Widgets off in the taskbar settings.",
                "Block: AMD Software now also stops AMD Noise Suppression (microphone filter) starting with Windows and turns off AMD's CPU metrics task (AMDRyzenMasterSDKTask).",
                "Overlay status explains Discord: its in-game overlay is now a separate window on top of the game, not a DLL, so it is turned off in Discord's settings. A PC without Discord's hook DLL shows NO HOOK DLL instead of a warning.",
                "Live Hook recognises NVIDIA's telemetry library (NvTelemetryAPI64.dll), which the game's DLSS loads, and lists it with the driver components instead of under other DLLs. 64-bit DLLs such as NvTelemetryAPI64.dll are no longer called renamed."
            )
        }
    },
    [PSCustomObject]@{
        Version  = "1.1.4"
        Date     = "November 2026"
        Sections = [ordered]@{
            "New" = @(
                "RGB protector: Gigabyte RGB Fusion and the RGB part of GIGABYTE Control Center can now be started and closed like the other RGB apps. Gigabyte boards keep the lighting after the app is ended.",
                "RGB protector: a new 'Other RGB apps' list explains why ASRock Polychrome Sync, Logitech G HUB and Kingston FURY CTRL aren't needed, why Razer Synapse and SteelSeries GG can't be supported (their devices only show custom lighting while the app runs), and why Lian Li L-Connect 3 and NZXT CAM are left running (they also control fans).",
                "New option, Block: AMD overlay (shown only on PCs with AMD graphics). It blocks AMD's overlay hook (amdihk64.dll / amdihk32.dll) so it can't load into your games, the same way ZeroHook blocks NVIDIA's capture DLL. AMD Software keeps running; its in-game overlay, metrics overlay and recording stop working. Not tested yet.",
                "New option, Block: AMD Software (shown only on PCs with AMD Software). It stops AMD Software starting with Windows, so its background programs don't load AMD's overlay hook (amdihk64.dll) into your games. AMD's own In-Game Overlay switch only hides the overlay. The graphics driver keeps working, and AMD's metrics, recording and per-game controls work again once you open AMD Software yourself. Works with the classic install and the Microsoft Store version. Not tested yet."
            )
            "Improved" = @(
                "Live Hook now detects AMD's overlay hook (amdihk64.dll) in your games, and the crash analysis no longer mistakes it for part of the graphics driver.",
                "RGB protector: apps confirmed working on real PCs (SignalRGB, MSI Mystic Light) are marked TESTED, the others NOT TESTED YET.",
                "Auto-Run now applies all blocks first and starts your RGB apps after. Before, Steam's Vulkan layers and the other blocks waited until the RGB apps had finished (20 to 45 seconds), so a game started right after sign-in could still load with them on.",
                "NZXT CAM is no longer blocked by default, because it also runs fan and pump curves. If you only use it for lighting, tick Block NZXT CAM on its row in the RGB protector window. PCs where an earlier version already blocked it keep it blocked.",
                "Block telemetry now also covers Office Performance Monitor (collects Office diagnostic and performance data), and Background updaters covers Intuit Update Service (QuickBooks, TurboTax).",
                "Background Launchers: AMD Ryzen Master is listed when it's left open, with a tip to close it before playing. It keeps reading the CPU's sensors while it runs; settings applied in it stay on after it closes.",
                "Gigabyte: when GIGABYTE Update Service keeps coming back after every restart, the log explains how to turn off 'APP Center Download & Install' in the BIOS, which reinstalls it.",
                "MSI Mystic Light now works like the other RGB apps. Block Everything turns off MSI's LEDKeeper2 sign-in task, which set your lighting and then kept running in the background (about 120 MB), and it shows under MSI in the Exclusions List and Restore Selected. MSI Mystic Light is ticked by default in RGB protector, so with RGB protector on your lighting is still set at sign-in."
            )
            "Fixed" = @(
                "Block Battle.net at startup didn't find Battle.net's usual startup entry (Battle.net.exe), only the older Battle.net Launcher.exe one."
            )
        }
    },
    [PSCustomObject]@{
        Version  = "1.1.3"
        Date     = "November 2026"
        Sections = [ordered]@{
            "New" = @(
                "Security: the RGB protector starts RGB apps without admin rights, the way Windows starts them at sign-in. Before, they inherited Auto-Run's admin rights, and SignalRGB's folder and the apps' startup entries can be changed by any program, so malware could have used them to get admin. A program installed in Program Files with its usual name (needed by OpenRGB for RAM and motherboard lighting) still starts as admin.",
                "A small Reapply button on the Vulkan Layers card turns the layers off again right away. Steam turns its Vulkan layers back on every time it starts; Auto-Run already does this a minute after every sign-in.",
                "Windows Errors shows mod logs for game crashes and freezes: when the game's folder has ReLimiter, UE4SS or ReShade logs, the card shows the warnings and errors from the session that crashed, the UE4SS mods and ReShade add-ons that were loaded, and the crash dump UE4SS saved, if any. ReLimiter's log is matched to the crash by process id. Xbox app and Game Pass games are found in XboxGames. The same lines go into Copy and Save Report. The logs are only read, never changed.",
                "RGB protector: MSI Mystic Light can now be ticked (off by default). MSI's LEDKeeper2 applies your saved lighting at sign-in and then keeps running in the background (about 120 MB). When ticked, its sign-in task is turned off, and Auto-Run starts it, lets it set your lighting, and closes it. Untick it, or turn RGB protector or Auto-Run off, and the task is turned back on."
            )
            "Improved" = @(
                "A progress bar above the activity log shows what ZeroHook is doing during Block Everything, Block Overlay Hooks Only, Restore Everything, Restore Selected, the scan at launch and Full Rescan. The log fills in as each item is done, and the window no longer freezes or shows 'Not responding' while it works.",
                "While an action runs, the buttons that change things are greyed out, so it cannot be started twice.",
                "MSI OLED Care (MSI Center's burn-in protection for OLED screens) is never blocked, so a future list change can't turn it off by accident.",
                "RGB protector: ticking or unticking an app is saved right away (before, it was lost if you closed the window without Save). A yellow note warns when SignalRGB is ticked with Corsair iCUE or OpenRGB, which fight over the same devices. When only the Corsair service is left on the PC, without the iCUE app, it is no longer started next to SignalRGB, which closed it at once with a 'Conflicting Process Closed' message.",
                "Block telemetry (on by default) now also turns off Windows' own feedback and Customer Experience Improvement Program tasks and the tasks that schedule tips and promotions. They used to be under Windows extras, which is off by default; nothing stops working without them. Windows extras keeps DiagTrack, the Compatibility Appraiser, Widgets and Phone Link."
            )
        }
    },
    [PSCustomObject]@{
        Version  = "1.1.2"
        Date     = "November 2026"
        Sections = [ordered]@{
            "New" = @(
                "Game launchers: a new button in the options row lets you choose which launchers (Discord, EA app, Epic Games Launcher, GOG Galaxy, Ubisoft Connect, Riot Client, Battle.net) may not start with Windows. None are blocked by default, and Steam is never included.",
                "ZeroHook remembers its window size and position. On first launch it opens larger on big screens, so the activity log has more room, and it always fits smaller laptop screens.",
                "The status cards no longer turn yellow for items you keep on purpose: they count only what ZeroHook should block, and note how many items your Exclusions List keeps.",
                "Windows game capture (Game DVR) is now shown with the overlay and capture hooks (where NVIDIA and AMD recording already were), and the Vulkan card shows only Vulkan layers.",
                "Block Everything and Block Overlay Hooks Only now turn Auto-Run on, because Steam and app updates turn some blocks back on without it (Steam re-enables its Vulkan layers at every start). If you turned Auto-Run off yourself, it stays off and the button turns yellow as a reminder.",
                "First launch: a short welcome recommends Block Everything (which also turns Auto-Run on), then a restart to check that RGB and peripherals still work. Everything can be undone with Restore Selected or Restore Everything."
            )
            "Improved" = @(
                "New items: Opera GX starting with Windows (on by default in Opera), the Send to OneNote tray tool and Office Startup Boost. Background updaters now also covers Office feature updates and update checks, OneDrive's updater service and Autodesk Access.",
                "Running in Background (renamed from Background Launchers, so it is not confused with the new Game launchers button): the Xbox app and HP's ad notifications (HP Media Network) are listed, with a tip on how to stop each.",
                "New items: telemetry now covers the AMD User Experience Program; background updaters now also covers Ryzen Master's auto-update, Plex Media Server, MEGA and Equalizer APO's update checker.",
                "Confirmations, update prompts and error messages now use ZeroHook's own dark dialog instead of the light Windows message box.",
                "Exclusions List and Restore Selected are easier to read: one line per item with its name and a short plain description (full paths in the tooltip), only still-active items are highlighted, and Check all / Uncheck all moved next to the count.",
                "Clearer names: Overlay status, Pick game window (3s), Start watching, Scan once and DLLs loaded. The Xbox group in the log is now just XBOX, and launchers that start with Windows say they are not selected under Game launchers.",
                "Smaller polish: tooltips and the Diagnostics menu stay inside the window, long lines in the activity log wrap under their text, and items you keep are shown in yellow on the cards and in the log.",
                "Live DLL Hooks no longer preselects a random program: it picks a running game when there is one, otherwise it waits for you to choose. It also remembers the interval you pick.",
                "RGB protector, Guide and activity log now explain why MSI is not in the RGB protector list: ZeroHook never blocks MSI's LEDKeeper2_Host, which re-applies your saved Mystic Light lighting at startup, so MSI lighting keeps working without it."
            )
            "Fixed" = @(
                "Auto-Run kept starting the old ZeroHook after a manual update (or nothing, once the old file was deleted). ZeroHook now points Auto-Run at the new copy when you open it.",
                "Apps you keep starting with Windows (for example NZXT CAM) no longer ask for admin permission at every start: keeping an app's startup entry on the Exclusions List now also keeps that app's services.",
                "RGB protector did nothing: Test now and the run at sign-in stopped with an error before starting any app.",
                "Auto-Run stopped with an error and blocked nothing when 'Block Steam Fossilize' was unticked.",
                "Auto-Run now starts a protected copy of ZeroHook.exe in ProgramData, which only admins can change. Before, it started ZeroHook.exe from wherever you ran it (often Downloads or the Desktop), where any program could replace it and get admin rights at the next sign-in. Existing Auto-Run tasks are moved over the next time you open ZeroHook.",
                "Block Everything right after Restore Everything could freeze the window for about 20 seconds while a slow service finished starting. Restore Everything also waits less for services to start."
            )
        }
    },
    [PSCustomObject]@{
        Version  = "1.1.1"
        Date     = "November 2026"
        Sections = [ordered]@{
            "New" = @(
                "Check for updates: a link at the top checks GitHub and installs new versions with one click. Tick 'Install updates automatically' (bottom right) to skip the question, or untick 'Check for updates on start' to never contact GitHub on its own.",
                "Windows Errors: recent crashes, freezes and graphics driver errors from Windows, explained in plain words.",
                "Share System Scan: saves an anonymized list of your services, programs and startup items to send to GS, so new bloat can be added.",
                "Option: Block Steam Fossilize (on by default). Click ? next to it to see what it does to your frame times.",
                "Option: Block AI assistant services (on by default): Claude and ChatGPT background services, Gemini at startup.",
                "Option: Block telemetry (on by default): Firefox, Chrome, Office, NVIDIA and HP usage data.",
                "Option: Block Windows extras (off by default): Windows telemetry, tips and suggestions, Widgets and news feed, and Phone Link in the background.",
                "Option: Block background updaters (off by default): Edge, Google, Brave, Opera, Firefox, Ubisoft Connect, Brother, NordVPN, NVIDIA App, Zoom, Perplexity Comet, Visual Studio and AMD updaters.",
                "Live DLL Hooks shows which Steam Fossilize options Steam turned on for a running game.",
                "Patch notes: this window.",
                "Experimental: RGB protector. Your RGB apps stay blocked, but Auto-Run starts the ones you choose at sign-in, lets them set your lighting, then closes them again. Click its button in the options row to turn it on, choose apps and test it."
            )
            "Improved" = @(
                "RTSS: renamed RTSS hook DLLs and RTSS Vulkan layers are now caught, including 32-bit per-user layers.",
                "Apps installed in custom folders or on other drives are found more reliably.",
                "New items: Samsung Data Migration service, ATK HUB, VGN HUB, BlueStacks Services, Opera GX Browser Assistant. Acrobat's background helpers are shown under Background Launchers.",
                "HP laptops: HP Support Assistant tasks and the myHP helper, recovery and Print Scan Doctor services.",
                "AMD: the task that starts AMD's recording service at logon (StartDVR). AMD Software's background processes are shown under Background Launchers.",
                "Also: McAfee's upgrade reminder task and Microsoft Edge starting with Windows.",
                "Also: NZXT CAM's service, Gigabyte EasyTune and its OLED display service, and Overwolf starting with Windows. Background updaters now also covers Overwolf, Foxit PDF Reader and K-Lite Codec Pack; telemetry covers Autodesk's crash reporter.",
                "Background Launchers: NVIDIA's overlay, NZXT CAM and SteelSeries GG are listed, with a tip on how to stop each running program (ZeroHook never closes programs itself).",
                "MSI Gaming Intelligence (MSI monitor app): its background processes are shown under Background Launchers. It is not blocked, because its per-game monitor profiles and hotkeys need it.",
                "Services that Windows protects (from Store apps) can now be set to Manual.",
                "Steam's shader compiler (fossilize-replay) is listed under Background Launchers while it runs.",
                "The option checkboxes have their own line, so nothing is cut off in a smaller window.",
                "Tidier header: Save Report, Copy Log for Dev, Open Logs and Debug Mode are in the Diagnostics menu. Guide is next to Patch notes, and Full Rescan is next to Reset View.",
                "Guide: new Options, Tools and Questions tabs, covering every option and tool.",
                "Exclusions List and Restore Selected: more quick selects (Steam overlay, Discord overlay, recording & streaming, FPS counter, cloud storage, AI assistants, background updaters), each showing how many items it checks. Only the ones that match something on your PC are shown.",
                "Windows Errors: click a type (crashes, freezes, ...) to show only that, hide apps you don't care about, and see which problems are new since you last looked.",
                "Live DLL Hooks: a plain verdict at the top with [Block all], [Exclude] next to each overlay, a colour legend, and a WHILE WATCHING timeline that keeps its events. Programs such as Discord are no longer called games, and their own files are no longer flagged as third-party. DLSS updates downloaded by the NVIDIA driver, ASI Loader plugins and unknown DLLs are described in plain words, and game components start collapsed.",
                "Faster launch: ZeroHook is ready about 50% sooner (3.9 s down to 2.0 s on a test PC). The window fills in card by card and stays responsive, installed games are remembered between launches, and the Live DLL Hooks list loads when you open that tab."
            )
            "Fixed" = @(
                "'Drive not found' warnings when a drive was removed or a game library was on a missing drive.",
                "Windows settings that a Windows build does not allow changing (such as Widgets on some Windows 11 builds) are now shown as 'not available' instead of as an error.",
                "ZeroHook sometimes opened behind other windows; it now comes to the front when it starts."
            )
        }
    }
)

# --- DIAGNOSTIC LOGGING ---
$LogDir                 = Join-Path $env:LOCALAPPDATA "ZeroHook\Logs"
$GuiLogFile             = Join-Path $LogDir "zerohook-current.log"
# The scheduled run writes to its own file, so a later GUI session cannot push it out of the log
$AutoBlockLogFile       = Join-Path $LogDir "zerohook-autoblock.log"
$DiagLogFile            = if ($AutoBlock) { $AutoBlockLogFile } else { $GuiLogFile }
$DebugFlagFile          = Join-Path $UserConfigDir "debug.json"
$DebugModeHours         = 24
$MaxLogLinesNormal      = 2500
$MaxLogLinesDebug       = 10000
$Script:SessionId       = ([guid]::NewGuid().ToString("N").Substring(0, 8))
$Script:DiagWriteCount  = 0
$Script:SessionErrorCount = 0
$Script:SessionWarnCount  = 0
$Script:LogMutex        = $null
$Script:ExclusionsLoggedOnce = $false
$Script:DetectedStoreGames = @()
$Script:StoreScanCompleted = $false
$Script:StorePrefixEntries = @()
$Script:StorePathCache = @{}
$Script:ScanSkippedDirs = 0
$Script:LastModuleListKey = ""
$Script:LastSkippedDirsReported = -1
$Script:LastSnapshotErrorKey = ""
$Script:LumaDirCache = @{}
$Script:ModuleInfoCache = @{}
$Script:DiskStateCache = @{}
$Script:AntiCheatCache = @{}
$Script:BitnessCache = @{}
$Script:HookBaseline = $null
$Script:LastLiveHookSummary = $null
$Script:LiveExclusionsCache = $null

function Hide-Username {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return "" }
    $out = $Text
    if ($env:USERPROFILE) {
        $out = $out -ireplace [regex]::Escape($env:USERPROFILE), "C:\Users\%USERNAME%"
    }
    if ($env:USERNAME) {
        $userEsc = [regex]::Escape($env:USERNAME)
        $out = $out -ireplace ("(?i)(\\Users\\)" + $userEsc + "(\\|$)"), "`$1%USERNAME%`$2"
        # Account names such as DESKTOP-ABC\John or AzureAD\John
        $out = $out -ireplace ("(?i)(?<![\w%\\/:.-])[\w.-]+\\" + $userEsc + "(?![\w%])"), "%COMPUTERNAME%\%USERNAME%"
        # The bare name anywhere else (whole word only, so short names do not damage other words)
        if ($env:USERNAME.Length -ge 3) {
            $out = $out -ireplace ("(?i)(?<![\w%])" + $userEsc + "(?![\w%])"), "%USERNAME%"
        }
    }
    if ($env:COMPUTERNAME -and $env:COMPUTERNAME.Length -ge 3) {
        $out = $out -ireplace ("(?i)(?<![\w%])" + [regex]::Escape($env:COMPUTERNAME) + "(?![\w%])"), "%COMPUTERNAME%"
    }
    # Account SIDs identify the machine; keep only the well-known prefix and the RID
    $out = $out -replace 'S-1-5-21-\d+-\d+-\d+-(\d+)', 'S-1-5-21-x-x-x-$1'
    return $out
}

function Format-DiagnosticLine {
    param([string]$Text)
    $clean = Hide-Username ([string]$Text)
    return ($clean -replace "`r?`n", " | ")
}

# The GUI and the scheduled run can write at the same moment; a named mutex keeps lines from being lost
# while the file is trimmed. Returns $true when the lock is held.
function Enter-LogLock {
    try {
        if (-not $Script:LogMutex) {
            $Script:LogMutex = New-Object System.Threading.Mutex($false, "Local\ZeroHook_DiagnosticLog")
        }
        return $Script:LogMutex.WaitOne(1500)
    } catch [System.Threading.AbandonedMutexException] {
        # The previous holder exited without releasing it; the lock now belongs to this thread
        return $true
    } catch {
        return $false
    }
}

function Exit-LogLock {
    try { if ($Script:LogMutex) { $Script:LogMutex.ReleaseMutex() } } catch {}
}

function Get-MaxLogLines {
    if ($Script:DebugEnabled) { return $MaxLogLinesDebug }
    return $MaxLogLinesNormal
}

function Trim-DiagnosticLogFile {
    param([string]$Path = $DiagLogFile)
    $locked = Enter-LogLock
    try {
        if (Test-Path -LiteralPath $Path) {
            $max = Get-MaxLogLines
            $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8 -ErrorAction Stop)
            if ($lines.Count -gt $max) {
                $lines | Select-Object -Last $max | Set-Content -LiteralPath $Path -Encoding UTF8 -Force -ErrorAction Stop
            }
        }
    } catch {
        # Cannot log a failure of the log itself; the next trim will try again
    } finally {
        if ($locked) { Exit-LogLock }
    }
}

function Write-DiagnosticLog {
    param(
        [ValidateSet("DEBUG", "INFO", "WARN", "ERROR")]
        [string]$Level = "INFO",
        [string]$Source = "APP",
        [string]$Message = "",
        [switch]$ForceTrim
    )
    if ($Level -eq "DEBUG" -and -not $Script:DebugEnabled) { return }
    if ($Level -eq "ERROR") { $Script:SessionErrorCount++ } elseif ($Level -eq "WARN") { $Script:SessionWarnCount++ }
    $locked = $false
    try {
        $logFolder = if ($LogDir) { $LogDir } else { Join-Path $env:LOCALAPPDATA "ZeroHook\Logs" }
        $logPath = if ($DiagLogFile) { $DiagLogFile } else { Join-Path $logFolder "zerohook-current.log" }
        if (-not (Test-Path -LiteralPath $logFolder)) {
            New-Item -Path $logFolder -ItemType Directory -Force | Out-Null
        }
        # The UTC offset makes reports from different time zones comparable
        $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss.fffzzz")
        $safeMsg = Format-DiagnosticLine -Text $Message
        $entry = "[$ts] [$Script:SessionId] [$Level] [$Source] $safeMsg"

        $locked = Enter-LogLock
        Add-Content -LiteralPath $logPath -Value $entry -Encoding UTF8 -ErrorAction SilentlyContinue

        $Script:DiagWriteCount++
        if ($ForceTrim -or (($Script:DiagWriteCount % 50) -eq 0)) {
            Trim-DiagnosticLogFile -Path $logPath
        }
    } catch {
    } finally {
        if ($locked) { Exit-LogLock }
    }
}

# --- DEBUG MODE ---
# Debug mode is stored in a small file with an expiry time, so it also reaches the scheduled
# Auto-Run task and later sessions, and switches itself off after $DebugModeHours hours.
function Get-DebugFlagState {
    $state = [PSCustomObject]@{ Enabled = $false; ExpiresUtc = $null; Expired = $false; Error = "" }
    if (-not (Test-Path -LiteralPath $DebugFlagFile)) { return $state }
    try {
        $obj = [System.IO.File]::ReadAllText($DebugFlagFile) | ConvertFrom-Json
        $exp = [DateTime]::new([int64]$obj.ExpiresUtcTicks, [DateTimeKind]::Utc)
        $state.ExpiresUtc = $exp
        if ($exp -gt [DateTime]::UtcNow) { $state.Enabled = $true } else { $state.Expired = $true }
    } catch {
        $state.Error = $_.Exception.Message
    }
    return $state
}

function Set-DebugFlag {
    param([switch]$Enable)
    if ($Enable) {
        $exp = [DateTime]::UtcNow.AddHours($DebugModeHours)
        if (-not (Test-Path -LiteralPath $UserConfigDir)) { [void][System.IO.Directory]::CreateDirectory($UserConfigDir) }
        $json = [PSCustomObject]@{
            ExpiresUtcTicks = $exp.Ticks
            ExpiresUtc      = $exp.ToString("yyyy-MM-dd HH:mm:ss") + "Z"
            EnabledUtc      = [DateTime]::UtcNow.ToString("yyyy-MM-dd HH:mm:ss") + "Z"
        } | ConvertTo-Json -Compress
        [System.IO.File]::WriteAllText($DebugFlagFile, $json, (New-Object System.Text.UTF8Encoding($false)))
        $Script:DebugEnabled = $true
        $Script:DebugExpiresUtc = $exp
        $Script:DebugSource = "flag"
    } else {
        if (Test-Path -LiteralPath $DebugFlagFile) { Remove-Item -LiteralPath $DebugFlagFile -Force -ErrorAction Stop }
        $Script:DebugExpiresUtc = $null
        # The -DebugLog switch keeps this session in debug mode even after the saved flag is removed
        $Script:DebugEnabled = [bool]$DebugLog
        $Script:DebugSource = if ($DebugLog) { "switch" } else { "off" }
    }
}

$Script:DebugFlagAtStart = Get-DebugFlagState
$Script:DebugEnabled     = [bool]$DebugLog -or $Script:DebugFlagAtStart.Enabled
$Script:DebugExpiresUtc  = if ($Script:DebugFlagAtStart.Enabled) { $Script:DebugFlagAtStart.ExpiresUtc } else { $null }
$Script:DebugSource      = if ($DebugLog) { "switch" } elseif ($Script:DebugFlagAtStart.Enabled) { "flag" } else { "off" }
if ($Script:DebugFlagAtStart.Expired) {
    try { Remove-Item -LiteralPath $DebugFlagFile -Force -ErrorAction Stop } catch {}
}

function Get-DebugStateText {
    if (-not $Script:DebugEnabled) { return "Off" }
    if ($Script:DebugSource -eq "switch") { return "On (-DebugLog switch)" }
    if ($Script:DebugExpiresUtc) { return "On (until $($Script:DebugExpiresUtc.ToLocalTime().ToString('yyyy-MM-dd HH:mm')))" }
    return "On"
}

function Format-ErrorRecordDetail {
    param(
        [System.Management.Automation.ErrorRecord]$ErrorRecord,
        [string]$Context = "",
        [string]$Target = ""
    )
    if (-not $ErrorRecord) { return "Unknown error" }
    $baseEx = $ErrorRecord.Exception.GetBaseException()
    $exType = if ($baseEx) { $baseEx.GetType().FullName } else { $ErrorRecord.Exception.GetType().FullName }
    $exMsg  = if ($baseEx -and $baseEx.Message) { $baseEx.Message } else { [string]$ErrorRecord }

    $parts = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($Context)) { [void]$parts.Add("op=$Context") }
    if (-not [string]::IsNullOrWhiteSpace($Target))  { [void]$parts.Add("target=$(Hide-Username $Target)") }
    [void]$parts.Add("err=$exMsg")
    [void]$parts.Add("type=$exType")

    $inv = $ErrorRecord.InvocationInfo
    if ($inv -and $inv.ScriptLineNumber -gt 0) {
        $loc = "line=$($inv.ScriptLineNumber),col=$($inv.OffsetInLine)"
        if ($inv.MyCommand -and $inv.MyCommand.Name) { $loc += ",fn=$($inv.MyCommand.Name)" }
        [void]$parts.Add($loc)
    }

    return ($parts -join " | ")
}

function Write-DiagnosticError {
    param(
        [string]$Source = "APP",
        [string]$Context = "",
        [string]$Target = "",
        [System.Management.Automation.ErrorRecord]$ErrorRecord,
        [switch]$ForceTrim
    )
    $detail = Format-ErrorRecordDetail -ErrorRecord $ErrorRecord -Context $Context -Target $Target
    Write-DiagnosticLog -Level "ERROR" -Source $Source -Message $detail -ForceTrim:$ForceTrim
    return $detail
}

# Records an error the code recovers from on purpose (a missing key, an unreadable folder, a bad
# manifest). Only written in debug mode, so normal logs stay short.
function Write-DiagnosticSkip {
    param(
        [string]$Source = "APP",
        [string]$Context = "",
        [string]$Target = "",
        [System.Management.Automation.ErrorRecord]$ErrorRecord
    )
    if (-not $Script:DebugEnabled) { return }
    $detail = Format-ErrorRecordDetail -ErrorRecord $ErrorRecord -Context $Context -Target $Target
    Write-DiagnosticLog -Level "DEBUG" -Source $Source -Message "Handled: $detail"
}

function Get-ScheduledTaskDiagInfo {
    try {
        $t = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        if (-not $t) {
            return [PSCustomObject]@{
                State          = "NotRegistered"
                LastRunTime    = "N/A"
                LastTaskResult = "N/A"
                Execute        = "N/A"
                Arguments      = "N/A"
                WorkingDir     = "N/A"
            }
        }
        $info = Get-ScheduledTaskInfo -TaskName $TaskName -ErrorAction SilentlyContinue
        $act = $t.Actions | Select-Object -First 1
        return [PSCustomObject]@{
            State          = "$($t.State)"
            LastRunTime    = if ($info -and $info.LastRunTime) { "$($info.LastRunTime)" } else { "N/A" }
            LastTaskResult = if ($info) { "$($info.LastTaskResult)" } else { "N/A" }
            Execute        = if ($act) { Hide-Username ([string]$act.Execute) } else { "N/A" }
            Arguments      = if ($act) { Hide-Username ([string]$act.Arguments) } else { "N/A" }
            WorkingDir     = if ($act -and $act.WorkingDirectory) { Hide-Username ([string]$act.WorkingDirectory) } else { "N/A" }
        }
    } catch {
        Write-DiagnosticSkip -Source "TASK" -Context "Query scheduled task" -Target $TaskName -ErrorRecord $_
        return [PSCustomObject]@{
            State          = "QueryFailed ($($_.Exception.GetBaseException().Message))"
            LastRunTime    = "N/A"
            LastTaskResult = "N/A"
            Execute        = "N/A"
            Arguments      = "N/A"
            WorkingDir     = "N/A"
        }
    }
}

function Get-EnvironmentSummary {
    $cv = Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction SilentlyContinue
    $osInfo = if ($cv -and $cv.ProductName) {
        $verStr = if ($cv.DisplayVersion) { "$($cv.DisplayVersion)" } else { "" }
        $bldStr = if ($cv.CurrentBuild) { "build $($cv.CurrentBuild).$($cv.UBR)" } else { "" }
        $meta = (@($verStr, $bldStr) | Where-Object { $_ -ne "" }) -join ", "
        # Windows 11 still says "Windows 10" in ProductName; build 22000 and later is Windows 11
        $product = [string]$cv.ProductName
        if ([int]"0$($cv.CurrentBuild)" -ge 22000) { $product = $product -replace 'Windows 10', 'Windows 11' }
        if ($meta) { "$product ($meta)" } else { $product }
    } else {
        [System.Environment]::OSVersion.VersionString
    }

    $psVer = "$($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition))"
    $isAdmin = try {
        ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { $false }

    $proc = $null
    $exePath = "Unknown"
    $wsMb = "N/A"
    try {
        $proc = [System.Diagnostics.Process]::GetCurrentProcess()
        if ($proc.MainModule -and $proc.MainModule.FileName) {
            $exePath = Hide-Username $proc.MainModule.FileName
        }
        $wsMb = "{0:N1} MB" -f ($proc.WorkingSet64 / 1MB)
    } catch {
        Write-DiagnosticSkip -Source "ENV" -Context "Read current process info" -ErrorRecord $_
    } finally {
        if ($proc) { $proc.Dispose() }
    }

    $mode = if ($AutoBlock) { "-AutoBlock" } elseif ($RgbTest) { "-RgbTest" } else { "GUI" }
    if ($Script:DebugEnabled) { $mode += " + Debug" }

    return [PSCustomObject]@{
        OsInfo       = $osInfo
        PsVer        = $psVer
        IsAdmin      = $isAdmin
        ExePath      = $exePath
        WorkingSet   = $wsMb
        Mode         = $mode
        ScriptPath   = if ($PSCommandPath) { Hide-Username $PSCommandPath } else { "Inline/Hosted" }
        Arch         = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
        Culture      = [System.Globalization.CultureInfo]::CurrentCulture.Name
        DebugState   = Get-DebugStateText
    }
}

Write-DiagnosticLog -Level "INFO" -Source "SESSION" -Message "Session started | Version=$AppDisplayVersion | SessionId=$Script:SessionId | PID=$PID | Mode=$(if ($AutoBlock) { '-AutoBlock' } elseif ($RgbTest) { '-RgbTest' } else { 'GUI' }) | Debug=$(Get-DebugStateText)" -ForceTrim
if ($Script:DebugFlagAtStart.Expired) {
    Write-DiagnosticLog -Level "INFO" -Source "SESSION" -Message "Saved debug mode expired at $($Script:DebugFlagAtStart.ExpiresUtc.ToString('yyyy-MM-dd HH:mm'))Z and was switched off."
} elseif ($Script:DebugFlagAtStart.Error) {
    Write-DiagnosticLog -Level "WARN" -Source "SESSION" -Message "Could not read debug flag file $DebugFlagFile : $($Script:DebugFlagAtStart.Error)"
}
$initEnv = Get-EnvironmentSummary
Write-DiagnosticLog -Level "INFO" -Source "ENV" -Message "OS=$($initEnv.OsInfo) ($($initEnv.Arch)) | PS=$($initEnv.PsVer) | Culture=$($initEnv.Culture) | Admin=$($initEnv.IsAdmin) | Exe=$($initEnv.ExePath) | Script=$($initEnv.ScriptPath)" -ForceTrim

# --- ELEVATION CHECK ---
# Every block/restore action needs Administrator rights; without them most of them fail.
if (-not $initEnv.IsAdmin) {
    Write-DiagnosticLog -Level "WARN" -Source "APP" -Message "Not running as Administrator." -ForceTrim
    if ($RgbTest) { exit 1 }
    if ($AutoBlock) {
        Write-DiagnosticLog -Level "ERROR" -Source "AUTOBLOCK" -Message "Scheduled run stopped: it needs Administrator rights. Turn Auto-Run off and on again to re-create the task with highest privileges." -ForceTrim
        exit 1
    }
    try {
        $selfExe = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $extraArgs = @()
        if ($DebugLog) { $extraArgs += "-DebugLog" }
        if ($ShowWelcome) { $extraArgs += "-ShowWelcome" }
        if ($selfExe -notmatch '(?i)\\(powershell|pwsh|powershell_ise)\.exe$') {
            if ($extraArgs.Count -gt 0) { Start-Process -FilePath $selfExe -ArgumentList $extraArgs -Verb RunAs }
            else { Start-Process -FilePath $selfExe -Verb RunAs }
            return
        }
        if ($Script:SelfPath) {
            $argList = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$($Script:SelfPath)`"") + $extraArgs
            Start-Process -FilePath $selfExe -ArgumentList $argList -Verb RunAs
            return
        }
    } catch {
        [void](Write-DiagnosticError -Source "APP" -Context "Relaunch elevated" -Target "ZeroHook" -ErrorRecord $_)
    }
    Add-Type -AssemblyName PresentationFramework
    [System.Windows.MessageBox]::Show("ZeroHook needs to be run as Administrator.", "ZeroHook") | Out-Null
    return
}

# Folders under ProgramData are writable by standard users by default. The auto-run task executes a
# script from there with elevated rights, so only Administrators and SYSTEM may write to it.
function Protect-AdminDirectory {
    param([string]$Path, [switch]$Recurse)
    try {
        if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -ItemType Directory -Force -ErrorAction Stop | Out-Null }
        $icacls = Join-Path $env:SystemRoot "System32\icacls.exe"
        if ($Recurse) {
            & $icacls $Path /setowner "*S-1-5-32-544" /T /C /L /Q | Out-Null
            & $icacls $Path /reset /T /C /L /Q | Out-Null
        } else {
            & $icacls $Path /setowner "*S-1-5-32-544" /C /L /Q | Out-Null
        }
        & $icacls $Path /inheritance:r /grant:r "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-18:(OI)(CI)F" "*S-1-5-32-545:(OI)(CI)RX" /C /L /Q | Out-Null
        if ($LASTEXITCODE -ne 0) {
            Write-DiagnosticLog -Level "WARN" -Source "SECURITY" -Message "icacls returned $LASTEXITCODE for $Path"
        }
    } catch {
        [void](Write-DiagnosticError -Source "SECURITY" -Context "Protect directory" -Target $Path -ErrorRecord $_)
    }
}

# --- STORE DETECTION HELPERS ---
# True when the drive letter at the start of a path exists (paths without one, such as UNC paths, count as
# available). Checked with .NET on purpose: asking PowerShell (Test-Path, Join-Path, Get-ChildItem) about a
# drive that isn't there writes a "Could not find the drive" warning (event 300) to the Windows PowerShell
# event log. Launchers often still list libraries on old or unplugged drives. Cached for 10 seconds per letter.
function Test-DriveLetterAvailable {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or $Path -notmatch '^([A-Za-z]):') { return $true }
    $letter = $Matches[1].ToUpperInvariant()
    if ($null -eq $Script:DriveAvailableCache) { $Script:DriveAvailableCache = @{} }
    $cached = $Script:DriveAvailableCache[$letter]
    if ($cached -and ([DateTime]::UtcNow - $cached.Time).TotalSeconds -lt 10) { return $cached.Value }
    $available = $false
    try { $available = [System.IO.Directory]::Exists("${letter}:\") } catch { $available = $false }
    $Script:DriveAvailableCache[$letter] = [PSCustomObject]@{ Value = $available; Time = [DateTime]::UtcNow }
    if (-not $available) {
        Write-DiagnosticLog -Level "DEBUG" -Source "STORE" -Message "Skipping paths on drive ${letter}: (not present)"
    }
    return $available
}

# Cleans up a path from a launcher's config or the registry. Returns "" for paths on a drive that isn't
# present, so callers skip them instead of asking PowerShell about a missing drive.
function Normalize-StorePath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return "" }
    $p = $Path.Trim().Trim('"') -replace '/', '\'
    if ($p -match '^\\\\\?\\') { $p = $p.Substring(4) }
    while ($p.Length -gt 3 -and $p.EndsWith('\')) {
        $p = $p.Substring(0, $p.Length - 1)
    }
    if (-not (Test-DriveLetterAvailable $p)) { return "" }
    return $p
}

function Ensure-StoreNativeWin32 {
    if (-not ("ZeroHook.StoreNative" -as [type])) {
        Add-Type -ErrorAction Stop -TypeDefinition @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

namespace ZeroHook {
    public static class StoreNative {
        public const uint GENERIC_READ = 0x80000000;
        public const uint FILE_SHARE_READ = 0x00000001;
        public const uint FILE_SHARE_WRITE = 0x00000002;
        public const uint FILE_SHARE_DELETE = 0x00000004;
        public const uint OPEN_EXISTING = 3;
        public const uint FILE_FLAG_BACKUP_SEMANTICS = 0x02000000;
        public const uint FILE_FLAG_OPEN_REPARSE_POINT = 0x00200000;

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern SafeFileHandle CreateFileW(
            string lpFileName,
            uint dwDesiredAccess,
            uint dwShareMode,
            IntPtr lpSecurityAttributes,
            uint dwCreationDisposition,
            uint dwFlagsAndAttributes,
            IntPtr hTemplateFile
        );

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern uint GetFinalPathNameByHandleW(
            SafeFileHandle hFile,
            StringBuilder lpszFilePath,
            uint cchFilePath,
            uint dwFlags
        );

        public static string ResolveFinalPath(string path) {
            if (string.IsNullOrWhiteSpace(path)) return path;
            try {
                using (SafeFileHandle h = CreateFileW(
                    path,
                    GENERIC_READ,
                    FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                    IntPtr.Zero,
                    OPEN_EXISTING,
                    FILE_FLAG_BACKUP_SEMANTICS,
                    IntPtr.Zero)) {
                    if (h.IsInvalid) return path;
                    StringBuilder sb = new StringBuilder(1024);
                    uint len = GetFinalPathNameByHandleW(h, sb, (uint)sb.Capacity, 0);
                    if (len == 0) return path;
                    if (len >= sb.Capacity) {
                        sb.EnsureCapacity((int)len + 2);
                        len = GetFinalPathNameByHandleW(h, sb, (uint)sb.Capacity, 0);
                        if (len == 0) return path;
                    }
                    string resolved = sb.ToString();
                    if (resolved.StartsWith(@"\\?\")) {
                        resolved = resolved.Substring(4);
                    }
                    return string.IsNullOrWhiteSpace(resolved) ? path : resolved;
                }
            } catch {
                return path;
            }
        }
    }
}
"@
    }
}

function Resolve-JunctionTargetPath {
    param([string]$Path)
    $clean = Normalize-StorePath $Path
    if ([string]::IsNullOrWhiteSpace($clean)) { return "" }
    try {
        Ensure-StoreNativeWin32
        $resolved = Normalize-StorePath ([ZeroHook.StoreNative]::ResolveFinalPath($clean))
        if (-not [string]::IsNullOrWhiteSpace($resolved)) {
            return $resolved
        }
    } catch { Write-DiagnosticSkip -Source "STORE" -Context "Resolve junction target" -Target $clean -ErrorRecord $_ }
    return $clean
}

function Get-RegistryStringValue {
    param(
        [string]$Path,
        [string[]]$Names
    )
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    try {
        $props = Get-ItemProperty -LiteralPath $Path -ErrorAction Stop
        foreach ($n in $Names) {
            $val = $props.$n
            if ($null -ne $val -and -not [string]::IsNullOrWhiteSpace([string]$val)) {
                return [string]$val
            }
        }
    } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read registry value" -Target "$Path ($($Names -join ','))" -ErrorRecord $_ }
    return $null
}

function Parse-VdfKeyValues {
    param([string]$Content)
    $result = @{}
    if ([string]::IsNullOrWhiteSpace($Content)) { return $result }
    $lines = $Content -split "`r?`n"
    foreach ($line in $lines) {
        $m = [regex]::Match($line.Trim(), '^"([^"]+)"\s+"([^"]*)"')
        if ($m.Success) {
            $k = $m.Groups[1].Value.ToLowerInvariant()
            if (-not $result.ContainsKey($k)) {
                $result[$k] = $m.Groups[2].Value
            }
        }
    }
    return $result
}

function Get-VdfLibraryPaths {
    param([string]$VdfFilePath)
    $paths = [System.Collections.Generic.List[string]]::new()
    if (-not (Test-Path -LiteralPath $VdfFilePath)) { return @() }
    try {
        $lines = Get-Content -LiteralPath $VdfFilePath -Encoding UTF8 -ErrorAction Stop
        foreach ($line in $lines) {
            $m = [regex]::Match($line.Trim(), '^"path"\s+"([^"]+)"', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            if ($m.Success) {
                $p = Normalize-StorePath $m.Groups[1].Value
                if (-not [string]::IsNullOrWhiteSpace($p) -and -not $paths.Contains($p)) {
                    [void]$paths.Add($p)
                }
            }
        }
    } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read Steam libraryfolders.vdf" -Target $VdfFilePath -ErrorRecord $_ }
    return $paths.ToArray()
}

function Get-SteamAppNameFromAppInfo {
    param(
        [string]$SteamRoot,
        [string]$AppId
    )
    if ([string]::IsNullOrWhiteSpace($SteamRoot) -or [string]::IsNullOrWhiteSpace($AppId)) { return $null }
    $appInfoPath = Join-Path $SteamRoot "appcache\appinfo.vdf"
    if (-not (Test-Path -LiteralPath $appInfoPath)) { return $null }
    try {
        $bytes = [System.IO.File]::ReadAllBytes($appInfoPath)
        $enc = [System.Text.Encoding]::UTF8
        $idBytes = [System.BitConverter]::GetBytes([UInt32]$AppId)
        $pos = -1
        # Let .NET find candidate positions; a PowerShell loop over every byte of this file takes minutes.
        while (($pos = [Array]::IndexOf($bytes, $idBytes[0], $pos + 1)) -ge 0 -and $pos -lt ($bytes.Length - 4)) {
            if ($bytes[$pos+1] -eq $idBytes[1] -and $bytes[$pos+2] -eq $idBytes[2] -and $bytes[$pos+3] -eq $idBytes[3]) {
                $windowStart = [Math]::Max(0, $pos - 64)
                $windowLen = [Math]::Min($bytes.Length - $windowStart, 8192)
                $winText = $enc.GetString($bytes, $windowStart, $windowLen)
                $m = [regex]::Match($winText, 'name\x00([^\x00\r\n]{2,120})\x00')
                if ($m.Success) {
                    $candidate = $m.Groups[1].Value.Trim()
                    if ($candidate -and $candidate -notmatch '^appid_\d+$') {
                        return $candidate
                    }
                }
            }
        }
    } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read Steam appinfo.vdf" -Target $appInfoPath -ErrorRecord $_ }
    return $null
}

function Get-SteamGames {
    $games = [System.Collections.Generic.List[object]]::new()
    $steamPath = Get-RegistryStringValue -Path "HKLM:\SOFTWARE\Valve\Steam" -Names @("SteamPath", "InstallPath")
    if (-not $steamPath) {
        $steamPath = Get-RegistryStringValue -Path "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam" -Names @("SteamPath", "InstallPath")
    }
    if (-not $steamPath) { return @() }
    $steamRoot = Normalize-StorePath $steamPath
    if (-not (Test-Path -LiteralPath $steamRoot)) { return @() }

    $libraries = [System.Collections.Generic.List[string]]::new()
    [void]$libraries.Add($steamRoot)
    $libVdf = Join-Path $steamRoot "steamapps\libraryfolders.vdf"
    foreach ($lib in (Get-VdfLibraryPaths -VdfFilePath $libVdf)) {
        if (-not $libraries.Contains($lib)) {
            [void]$libraries.Add($lib)
        }
    }

    foreach ($lib in $libraries) {
        $steamAppsDir = Join-Path $lib "steamapps"
        if (-not (Test-Path -LiteralPath $steamAppsDir)) { continue }
        $manifests = Get-ChildItem -Path $steamAppsDir -Filter "appmanifest_*.acf" -File -ErrorAction SilentlyContinue
        foreach ($mf in $manifests) {
            try {
                $raw = Get-Content -LiteralPath $mf.FullName -Raw -Encoding UTF8 -ErrorAction Stop
                $kv = Parse-VdfKeyValues -Content $raw
                $installDir = if ($kv.ContainsKey("installdir")) { $kv["installdir"] } else { "" }
                if ([string]::IsNullOrWhiteSpace($installDir)) { continue }
                $gamePath = Normalize-StorePath (Join-Path $steamAppsDir "common\$installDir")
                $appId = if ($kv.ContainsKey("appid")) { $kv["appid"] } elseif ($mf.BaseName -match 'appmanifest_(\d+)') { $matches[1] } else { "" }
                $name = if ($kv.ContainsKey("name")) { $kv["name"] } else { $installDir }
                if ($name -match '^appid_\d+$') {
                    $resolvedName = Get-SteamAppNameFromAppInfo -SteamRoot $steamRoot -AppId $appId
                    if ($resolvedName) { $name = $resolvedName }
                }
                [void]$games.Add([PSCustomObject]@{
                    Store       = "Steam"
                    Name        = $name
                    InstallPath = $gamePath
                    LaunchUri   = if ($appId) { "steam://rungameid/$appId" } else { "" }
                    Id          = $appId
                })
            } catch { Write-DiagnosticSkip -Source "STORE" -Context "Parse Steam app manifest" -Target $mf.FullName -ErrorRecord $_ }
        }
    }
    return $games.ToArray()
}

function Get-EpicGames {
    $games = [System.Collections.Generic.List[object]]::new()

    $manifestDir = Join-Path $env:ProgramData "Epic\EpicGamesLauncher\Data\Manifests"
    if (Test-Path -LiteralPath $manifestDir) {
        $items = Get-ChildItem -Path $manifestDir -Filter "*.item" -File -ErrorAction SilentlyContinue
        foreach ($it in $items) {
            try {
                $json = Get-Content -LiteralPath $it.FullName -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
                $loc = Normalize-StorePath ([string]$json.InstallLocation)
                if ([string]::IsNullOrWhiteSpace($loc)) { continue }
                $ns = [string]$json.CatalogNamespace
                $catId = [string]$json.CatalogItemId
                $appName = [string]$json.AppName
                $uri = if ($ns -and $catId -and $appName) {
                    "com.epicgames.launcher://apps/${ns}%3A${catId}%3A${appName}?action=launch&silent=true"
                } else { "" }
                $title = if ($json.DisplayName) { [string]$json.DisplayName } else { Split-Path -Leaf $loc }
                [void]$games.Add([PSCustomObject]@{
                    Store       = "Epic"
                    Name        = $title
                    InstallPath = $loc
                    LaunchUri   = $uri
                    Id          = $appName
                })
            } catch { Write-DiagnosticSkip -Source "STORE" -Context "Parse Epic manifest" -Target $it.FullName -ErrorRecord $_ }
        }
    }

    $eglv2Jsonl = Join-Path $env:LOCALAPPDATA "com.epicgames.eglv2\installations.jsonl"
    if (Test-Path -LiteralPath $eglv2Jsonl) {
        $catalogCachePath = Join-Path $env:LOCALAPPDATA "com.epicgames.eglv2\cache\prod\catalog-cache.json"
        $catalogItems = $null
        if (Test-Path -LiteralPath $catalogCachePath) {
            try {
                $catObj = Get-Content -LiteralPath $catalogCachePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
                if ($catObj -and $catObj.items) { $catalogItems = $catObj.items }
            } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read Epic catalog cache" -Target $catalogCachePath -ErrorRecord $_ }
        }

        try {
            $lines = @(Get-Content -LiteralPath $eglv2Jsonl -Encoding UTF8 -ErrorAction Stop)
            $latestByInstallId = @{}
            for ($i = 1; $i -lt $lines.Count; $i++) {
                $line = $lines[$i].Trim()
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                try {
                    $ev = $line | ConvertFrom-Json
                    if ($ev.installationId) {
                        $latestByInstallId[[string]$ev.installationId] = $ev
                    }
                } catch { Write-DiagnosticSkip -Source "STORE" -Context "Parse Epic installations.jsonl line" -Target "$eglv2Jsonl (line $i)" -ErrorRecord $_ }
            }

            foreach ($kvp in $latestByInstallId.GetEnumerator()) {
                $ev = $kvp.Value
                if (-not [bool]$ev.complete) { continue }
                $loc = Normalize-StorePath ([string]$ev.installLocation)
                if ([string]::IsNullOrWhiteSpace($loc)) { continue }

                $artifactId = [string]$ev.artifactId
                $itemId = [string]$ev.itemId
                $name = ""

                if ($artifactId) {
                    $uninstKey = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EpicGames-$artifactId"
                    $name = Get-RegistryStringValue -Path $uninstKey -Names @("DisplayName")
                }

                if ([string]::IsNullOrWhiteSpace($name) -and $catalogItems -and $itemId) {
                    $entry = $catalogItems.PSObject.Properties[$itemId].Value
                    if ($entry -and $entry.item) {
                        $mainGameId = if ($entry.item.mainGameItem -and $entry.item.mainGameItem.id) { [string]$entry.item.mainGameItem.id } else { "" }
                        if ($mainGameId) {
                            $parentEntry = $catalogItems.PSObject.Properties[$mainGameId].Value
                            if ($parentEntry -and $parentEntry.item -and $parentEntry.item.title) {
                                $name = [string]$parentEntry.item.title
                            }
                        }
                        if ([string]::IsNullOrWhiteSpace($name) -and $entry.item.title) {
                            $name = [string]$entry.item.title
                        }
                    }
                }

                if ([string]::IsNullOrWhiteSpace($name)) {
                    $name = Split-Path -Leaf $loc
                }

                [void]$games.Add([PSCustomObject]@{
                    Store       = "Epic"
                    Name        = $name
                    InstallPath = $loc
                    LaunchUri   = ""
                    Id          = if ($artifactId) { $artifactId } else { $itemId }
                })
            }
        } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read Epic installations.jsonl" -Target $eglv2Jsonl -ErrorRecord $_ }
    }

    return $games.ToArray()
}

function Get-GogGames {
    $games = [System.Collections.Generic.List[object]]::new()
    $regRoots = @(
        "HKLM:\SOFTWARE\GOG.com\Games",
        "HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games"
    )
    foreach ($root in $regRoots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        $subKeys = Get-ChildItem -Path $root -ErrorAction SilentlyContinue
        foreach ($sk in $subKeys) {
            $pathVal = Get-RegistryStringValue -Path $sk.PSPath -Names @("PATH", "path")
            $loc = Normalize-StorePath $pathVal
            if ([string]::IsNullOrWhiteSpace($loc)) { continue }
            $nameVal = Get-RegistryStringValue -Path $sk.PSPath -Names @("GAMENAME", "GameName")
            if ([string]::IsNullOrWhiteSpace($nameVal)) { $nameVal = Split-Path -Leaf $loc }
            [void]$games.Add([PSCustomObject]@{
                Store       = "GOG"
                Name        = $nameVal
                InstallPath = $loc
                LaunchUri   = ""
                Id          = $sk.PSChildName
            })
        }
    }
    return $games.ToArray()
}

function Get-EaGames {
    $games = [System.Collections.Generic.List[object]]::new()

    $eaContentDir = Join-Path $env:ProgramData "EA\content"
    if (Test-Path -LiteralPath $eaContentDir) {
        $xmls = Get-ChildItem -Path $eaContentDir -Filter "installerdata.xml" -Recurse -File -ErrorAction SilentlyContinue
        foreach ($xf in $xmls) {
            try {
                [xml]$doc = Get-Content -LiteralPath $xf.FullName -Raw -ErrorAction Stop
                $gameName = [string]$doc.SelectSingleNode("//gameName").'#text'
                $installPath = Normalize-StorePath ([string]$doc.SelectSingleNode("//defaultInstallPath").'#text')
                if (-not [string]::IsNullOrWhiteSpace($installPath)) {
                    [void]$games.Add([PSCustomObject]@{
                        Store       = "EA"
                        Name        = if ($gameName) { $gameName } else { Split-Path -Leaf $installPath }
                        InstallPath = $installPath
                        LaunchUri   = ""
                        Id          = $xf.Directory.Parent.Name
                    })
                }
            } catch { Write-DiagnosticSkip -Source "STORE" -Context "Parse EA installerdata.xml" -Target $xf.FullName -ErrorRecord $_ }
        }
    }

    $originRoot = "HKLM:\SOFTWARE\Wow6432Node\Origin Games"
    if (Test-Path -LiteralPath $originRoot) {
        foreach ($sk in (Get-ChildItem -Path $originRoot -ErrorAction SilentlyContinue)) {
            $loc = Normalize-StorePath (Get-RegistryStringValue -Path $sk.PSPath -Names @("InstallDir", "Install Dir"))
            if (-not [string]::IsNullOrWhiteSpace($loc)) {
                $disp = Get-RegistryStringValue -Path $sk.PSPath -Names @("DisplayName")
                [void]$games.Add([PSCustomObject]@{
                    Store       = "EA"
                    Name        = if ($disp) { $disp } else { Split-Path -Leaf $loc }
                    InstallPath = $loc
                    LaunchUri   = ""
                    Id          = $sk.PSChildName
                })
            }
        }
    }

    $studioNames = @("EA Games", "Electronic Arts", "BioWare", "DICE", "Respawn", "Criterion Games", "Ghost Games", "PopCap")
    $regPrefixes = @("HKLM:\SOFTWARE", "HKLM:\SOFTWARE\Wow6432Node")
    foreach ($pref in $regPrefixes) {
        foreach ($st in $studioNames) {
            $stPath = Join-Path $pref $st
            if (-not (Test-Path -LiteralPath $stPath)) { continue }
            $directLoc = Normalize-StorePath (Get-RegistryStringValue -Path $stPath -Names @("Install Dir", "InstallDir", "Install Directory"))
            if (-not [string]::IsNullOrWhiteSpace($directLoc)) {
                [void]$games.Add([PSCustomObject]@{
                    Store       = "EA"
                    Name        = Split-Path -Leaf $directLoc
                    InstallPath = $directLoc
                    LaunchUri   = ""
                    Id          = $st
                })
            }
            foreach ($sub in (Get-ChildItem -Path $stPath -Recurse -ErrorAction SilentlyContinue)) {
                $subLoc = Normalize-StorePath (Get-RegistryStringValue -Path $sub.PSPath -Names @("Install Dir", "InstallDir", "Install Directory"))
                if (-not [string]::IsNullOrWhiteSpace($subLoc)) {
                    $subName = Get-RegistryStringValue -Path $sub.PSPath -Names @("DisplayName")
                    if ([string]::IsNullOrWhiteSpace($subName)) { $subName = Split-Path -Leaf $subLoc }
                    [void]$games.Add([PSCustomObject]@{
                        Store       = "EA"
                        Name        = $subName
                        InstallPath = $subLoc
                        LaunchUri   = ""
                        Id          = $sub.PSChildName
                    })
                }
            }
        }
    }

    $eaFolders = @("${env:ProgramFiles}\EA Games", "${env:ProgramFiles(x86)}\EA Games") | Select-Object -Unique
    foreach ($ef in $eaFolders) {
        if (-not (Test-Path -LiteralPath $ef)) { continue }
        foreach ($dir in (Get-ChildItem -Path $ef -Directory -ErrorAction SilentlyContinue)) {
            $topExe = Get-ChildItem -Path $dir.FullName -Filter "*.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($topExe) {
                $loc = Normalize-StorePath $dir.FullName
                [void]$games.Add([PSCustomObject]@{
                    Store       = "EA"
                    Name        = $dir.Name
                    InstallPath = $loc
                    LaunchUri   = ""
                    Id          = $dir.Name
                })
            }
        }
    }

    $eaAppData = Join-Path $env:LOCALAPPDATA "Electronic Arts\EA Desktop"
    if (Test-Path -LiteralPath $eaAppData) {
        $cfgFiles = Get-ChildItem -Path $eaAppData -Include "*.ini", "*.json" -Recurse -File -ErrorAction SilentlyContinue
        foreach ($cf in $cfgFiles) {
            try {
                $txt = Get-Content -LiteralPath $cf.FullName -Raw -ErrorAction Stop
                $pathHits = [regex]::Matches($txt, '[A-Za-z]:[\\/][^\r\n"\'']+')
                foreach ($m in $pathHits) {
                    $cand = Normalize-StorePath $m.Value
                    if ($cand -and (Test-Path -LiteralPath $cand)) {
                        $xmlCand = Join-Path $cand "__Installer\installerdata.xml"
                        if (Test-Path -LiteralPath $xmlCand) {
                            [xml]$doc = Get-Content -LiteralPath $xmlCand -Raw -ErrorAction Stop
                            $gName = [string]$doc.SelectSingleNode("//gameName").'#text'
                            $gPath = Normalize-StorePath ([string]$doc.SelectSingleNode("//defaultInstallPath").'#text')
                            if ([string]::IsNullOrWhiteSpace($gPath)) { $gPath = $cand }
                            [void]$games.Add([PSCustomObject]@{
                                Store       = "EA"
                                Name        = if ($gName) { $gName } else { Split-Path -Leaf $gPath }
                                InstallPath = $gPath
                                LaunchUri   = ""
                                Id          = Split-Path -Leaf $gPath
                            })
                        }
                    }
                }
            } catch { Write-DiagnosticSkip -Source "STORE" -Context "Scan EA Desktop config file" -Target $cf.FullName -ErrorRecord $_ }
        }
    }

    return $games.ToArray()
}

function Get-UbisoftGames {
    $games = [System.Collections.Generic.List[object]]::new()

    $ubiRegPaths = @(
        "HKLM:\SOFTWARE\Ubisoft\Launcher\Installs",
        "HKLM:\SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs"
    )
    foreach ($rp in $ubiRegPaths) {
        if (-not (Test-Path -LiteralPath $rp)) { continue }
        foreach ($sk in (Get-ChildItem -Path $rp -ErrorAction SilentlyContinue)) {
            $loc = Normalize-StorePath (Get-RegistryStringValue -Path $sk.PSPath -Names @("InstallDir"))
            if (-not [string]::IsNullOrWhiteSpace($loc)) {
                $folderName = Split-Path -Leaf $loc
                [void]$games.Add([PSCustomObject]@{
                    Store       = "Ubisoft"
                    Name        = $folderName
                    InstallPath = $loc
                    LaunchUri   = if ($sk.PSChildName -match '^\d+$') { "uplay://launch/$($sk.PSChildName)/0" } else { "" }
                    Id          = $sk.PSChildName
                })
            }
        }
    }

    $settingsYml = Join-Path $env:LOCALAPPDATA "Ubisoft Game Launcher\settings.yml"
    if (Test-Path -LiteralPath $settingsYml) {
        try {
            $lines = Get-Content -LiteralPath $settingsYml -Encoding UTF8 -ErrorAction Stop
            foreach ($line in $lines) {
                if ($line -match '^\s*game_installation_path\s*:\s*(.+)$') {
                    $rootDir = Normalize-StorePath $matches[1]
                    if ($rootDir -and (Test-Path -LiteralPath $rootDir)) {
                        foreach ($sub in (Get-ChildItem -Path $rootDir -Directory -ErrorAction SilentlyContinue)) {
                            $loc = Normalize-StorePath $sub.FullName
                            [void]$games.Add([PSCustomObject]@{
                                Store       = "Ubisoft"
                                Name        = $sub.Name
                                InstallPath = $loc
                                LaunchUri   = ""
                                Id          = $sub.Name
                            })
                        }
                    }
                }
            }
        } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read Ubisoft settings.yml" -Target $settingsYml -ErrorRecord $_ }
    }

    $ubiDefaults = @(
        "${env:ProgramFiles(x86)}\Ubisoft\Ubisoft Game Launcher\games",
        "${env:ProgramFiles}\Ubisoft\Ubisoft Game Launcher\games"
    ) | Select-Object -Unique
    foreach ($ud in $ubiDefaults) {
        if (-not (Test-Path -LiteralPath $ud)) { continue }
        foreach ($sub in (Get-ChildItem -Path $ud -Directory -ErrorAction SilentlyContinue)) {
            $loc = Normalize-StorePath $sub.FullName
            [void]$games.Add([PSCustomObject]@{
                Store       = "Ubisoft"
                Name        = $sub.Name
                InstallPath = $loc
                LaunchUri   = ""
                Id          = $sub.Name
            })
        }
    }

    return $games.ToArray()
}

function Get-BattleNetGames {
    $games = [System.Collections.Generic.List[object]]::new()
    $targetPublishers = @("Blizzard Entertainment", "Activision", "Activision Blizzard")

    $uninstRoots = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
    )
    foreach ($ur in $uninstRoots) {
        if (-not (Test-Path -LiteralPath $ur)) { continue }
        foreach ($sk in (Get-ChildItem -Path $ur -ErrorAction SilentlyContinue)) {
            $pub = Get-RegistryStringValue -Path $sk.PSPath -Names @("Publisher")
            if (-not $pub -or ($pub -notin $targetPublishers)) { continue }
            $disp = Get-RegistryStringValue -Path $sk.PSPath -Names @("DisplayName")
            if ($disp -and ($disp -match '(?i)Battle\.net') -and ($disp -notmatch '(?i)\bgame\b')) { continue }
            $loc = Normalize-StorePath (Get-RegistryStringValue -Path $sk.PSPath -Names @("InstallLocation"))
            if (-not [string]::IsNullOrWhiteSpace($loc)) {
                [void]$games.Add([PSCustomObject]@{
                    Store       = "Battle.net"
                    Name        = if ($disp) { $disp } else { Split-Path -Leaf $loc }
                    InstallPath = $loc
                    LaunchUri   = ""
                    Id          = $sk.PSChildName
                })
            }
        }
    }

    $bnetCfg = Join-Path $env:APPDATA "Battle.net\Battle.net.config"
    if (Test-Path -LiteralPath $bnetCfg) {
        try {
            $cfgObj = Get-Content -LiteralPath $bnetCfg -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
            $defPath = $null
            if ($cfgObj.Client -and $cfgObj.Client.Install -and $cfgObj.Client.Install.DefaultInstallPath) {
                $defPath = Normalize-StorePath ([string]$cfgObj.Client.Install.DefaultInstallPath)
            }
            if ($defPath -and (Test-Path -LiteralPath $defPath)) {
                foreach ($sub in (Get-ChildItem -Path $defPath -Directory -ErrorAction SilentlyContinue)) {
                    $hasExe = Get-ChildItem -Path $sub.FullName -Filter "*.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($hasExe) {
                        [void]$games.Add([PSCustomObject]@{
                            Store       = "Battle.net"
                            Name        = $sub.Name
                            InstallPath = (Normalize-StorePath $sub.FullName)
                            LaunchUri   = ""
                            Id          = $sub.Name
                        })
                    }
                }
            }
        } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read Battle.net config" -Target $bnetCfg -ErrorRecord $_ }
    }

    $bnetDefaults = @(
        "${env:ProgramFiles(x86)}\Battle.net",
        "${env:ProgramFiles}\Battle.net",
        "${env:ProgramFiles(x86)}\Blizzard Entertainment",
        "${env:ProgramFiles}\Blizzard Entertainment"
    ) | Select-Object -Unique
    foreach ($bd in $bnetDefaults) {
        if (-not (Test-Path -LiteralPath $bd)) { continue }
        foreach ($sub in (Get-ChildItem -Path $bd -Directory -ErrorAction SilentlyContinue)) {
            if ($sub.Name -match '^(Battle\.net|Blizzard Battle\.net)$') { continue }
            $hasExe = Get-ChildItem -Path $sub.FullName -Filter "*.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($hasExe) {
                [void]$games.Add([PSCustomObject]@{
                    Store       = "Battle.net"
                    Name        = $sub.Name
                    InstallPath = (Normalize-StorePath $sub.FullName)
                    LaunchUri   = ""
                    Id          = $sub.Name
                })
            }
        }
    }

    return $games.ToArray()
}

function Get-RockstarGames {
    $games = [System.Collections.Generic.List[object]]::new()

    $uninstRoots = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
    )
    foreach ($ur in $uninstRoots) {
        if (-not (Test-Path -LiteralPath $ur)) { continue }
        foreach ($sk in (Get-ChildItem -Path $ur -ErrorAction SilentlyContinue)) {
            $pub = Get-RegistryStringValue -Path $sk.PSPath -Names @("Publisher")
            if (-not $pub -or ($pub -notmatch '(?i)Rockstar')) { continue }
            $disp = Get-RegistryStringValue -Path $sk.PSPath -Names @("DisplayName")
            if ($disp -and ($disp -match '(?i)Launcher') -and ($disp -match '(?i)Rockstar') -and ($disp -notmatch '(?i)Grand')) { continue }
            $loc = Normalize-StorePath (Get-RegistryStringValue -Path $sk.PSPath -Names @("InstallLocation"))
            if (-not [string]::IsNullOrWhiteSpace($loc)) {
                [void]$games.Add([PSCustomObject]@{
                    Store       = "Rockstar"
                    Name        = if ($disp) { $disp } else { Split-Path -Leaf $loc }
                    InstallPath = $loc
                    LaunchUri   = ""
                    Id          = $sk.PSChildName
                })
            }
        }
    }

    $rstarRegPaths = @(
        "HKLM:\SOFTWARE\Rockstar Games\Launcher",
        "HKLM:\SOFTWARE\WOW6432Node\Rockstar Games\Launcher",
        "HKLM:\SOFTWARE\Rockstar Games\Rockstar Games Launcher",
        "HKLM:\SOFTWARE\WOW6432Node\Rockstar Games\Rockstar Games Launcher"
    )
    foreach ($rr in $rstarRegPaths) {
        $launcherFolder = Normalize-StorePath (Get-RegistryStringValue -Path $rr -Names @("InstallFolder", "InstallDir"))
        if ($launcherFolder) {
            $titlesDat = Join-Path $launcherFolder "titles.dat"
            if (Test-Path -LiteralPath $titlesDat) {
                try {
                    $raw = Get-Content -LiteralPath $titlesDat -Raw -Encoding UTF8 -ErrorAction Stop
                    $pathMatches = [regex]::Matches($raw, '"InstallFolder"\s*:\s*"([^"]+)"')
                    foreach ($pm in $pathMatches) {
                        $tLoc = Normalize-StorePath $pm.Groups[1].Value
                        if (-not [string]::IsNullOrWhiteSpace($tLoc)) {
                            [void]$games.Add([PSCustomObject]@{
                                Store       = "Rockstar"
                                Name        = Split-Path -Leaf $tLoc
                                InstallPath = $tLoc
                                LaunchUri   = ""
                                Id          = Split-Path -Leaf $tLoc
                            })
                        }
                    }
                } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read Rockstar titles.dat" -Target $titlesDat -ErrorRecord $_ }
            }
        }
    }

    $rstarDefaults = @("${env:ProgramFiles}\Rockstar Games", "${env:ProgramFiles(x86)}\Rockstar Games") | Select-Object -Unique
    foreach ($rd in $rstarDefaults) {
        if (-not (Test-Path -LiteralPath $rd)) { continue }
        foreach ($sub in (Get-ChildItem -Path $rd -Directory -ErrorAction SilentlyContinue)) {
            if ($sub.Name -match '(?i)^Rockstar Games Launcher$') { continue }
            [void]$games.Add([PSCustomObject]@{
                Store       = "Rockstar"
                Name        = $sub.Name
                InstallPath = (Normalize-StorePath $sub.FullName)
                LaunchUri   = ""
                Id          = $sub.Name
            })
        }
    }

    return $games.ToArray()
}

function Get-XboxGames {
    $games = [System.Collections.Generic.List[object]]::new()

    $registeredFullNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $repoRoot = "HKLM:\SOFTWARE\Microsoft\GamingServices\PackageRepository\Root"
    if (Test-Path -LiteralPath $repoRoot) {
        try {
            $props = Get-ItemProperty -LiteralPath $repoRoot -ErrorAction SilentlyContinue
            if ($props) {
                foreach ($p in $props.PSObject.Properties) {
                    if ($p.Name -notin @("PSPath", "PSParentPath", "PSChildName", "PSDrive", "PSProvider")) {
                        [void]$registeredFullNames.Add([string]$p.Name)
                    }
                }
            }
            foreach ($sk in (Get-ChildItem -Path $repoRoot -Recurse -ErrorAction SilentlyContinue)) {
                $pkgFull = Get-RegistryStringValue -Path $sk.PSPath -Names @("PackageFullName")
                if ($pkgFull) { [void]$registeredFullNames.Add($pkgFull) }
                if ($sk.PSChildName -match '_') { [void]$registeredFullNames.Add($sk.PSChildName) }
            }
        } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read Xbox GamingServices repository" -Target $repoRoot -ErrorRecord $_ }
    }

    try {
        $null = [Windows.Management.Deployment.PackageManager, Windows.Management.Deployment, ContentType = WindowsRuntime]
        $pm = New-Object Windows.Management.Deployment.PackageManager
        $pkgs = $pm.FindPackagesForUser("")

        foreach ($pkg in $pkgs) {
            try {
                if ($pkg.IsFramework -or $pkg.IsResourcePackage -or $pkg.IsBundle) { continue }
                $sigKind = [string]$pkg.SignatureKind
                if ($sigKind -and ($sigKind -notmatch 'Store')) { continue }

                $fullName = [string]$pkg.Id.FullName
                $rawPath = ""
                try { $rawPath = Normalize-StorePath ([string]$pkg.InstalledLocation.Path) } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read Xbox package install location" -Target $fullName -ErrorRecord $_ }
                if ([string]::IsNullOrWhiteSpace($rawPath)) { continue }

                $resolvedPath = Resolve-JunctionTargetPath -Path $rawPath
                $finalPath = if ($resolvedPath -and ($resolvedPath -notmatch '(?i)[\\/]WindowsApps([\\/]|$)')) {
                    $resolvedPath
                } else {
                    $rawPath
                }

                $hasGameConfig = $false
                if ($finalPath -and ($finalPath -notmatch '(?i)[\\/]WindowsApps([\\/]|$)') -and (Test-Path -LiteralPath $finalPath)) {
                    $hasGameConfig = Test-Path -LiteralPath (Join-Path $finalPath "MicrosoftGame.config") -ErrorAction SilentlyContinue
                }

                if (-not ($registeredFullNames.Contains($fullName) -or $hasGameConfig)) { continue }

                $dispName = [string]$pkg.DisplayName
                if ([string]::IsNullOrWhiteSpace($dispName)) { $dispName = [string]$pkg.Id.Name }

                $aumid = ""
                try {
                    $appListEntries = $pkg.GetAppListEntries()
                    if ($appListEntries -and $appListEntries.Count -gt 0) {
                        $aumid = [string]$appListEntries[0].AppUserModelId
                    }
                } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read Xbox app list entries" -Target $fullName -ErrorRecord $_ }

                [void]$games.Add([PSCustomObject]@{
                    Store       = "Xbox"
                    Name        = $dispName
                    InstallPath = $finalPath
                    LaunchUri   = if ($aumid) { "shell:AppsFolder\$aumid" } else { "" }
                    Id          = $fullName
                })
            } catch { Write-DiagnosticSkip -Source "STORE" -Context "Read Xbox package" -Target $(try { [string]$pkg.Id.FullName } catch { "unknown package" }) -ErrorRecord $_ }
        }
    } catch {
        [void](Write-DiagnosticError -Source "STORE" -Context "Xbox PackageManager scan" -Target "Windows.Management.Deployment.PackageManager" -ErrorRecord $_)
    }

    return $games.ToArray()
}

function Rebuild-StorePathIndex {
    $Script:StorePathCache = @{}
    $entries = [System.Collections.Generic.List[object]]::new()
    foreach ($g in $Script:DetectedStoreGames) {
        if ($g -and -not [string]::IsNullOrWhiteSpace($g.InstallPath)) {
            $norm = Normalize-StorePath $g.InstallPath
            if (-not [string]::IsNullOrWhiteSpace($norm)) {
                [void]$entries.Add([PSCustomObject]@{
                    Store  = [string]$g.Store
                    Exact  = $norm
                    Prefix = ($norm.TrimEnd('\') + '\')
                    Length = $norm.Length
                })
            }
        }
    }
    $Script:StorePrefixEntries = @($entries | Sort-Object Length -Descending)
}

function Save-StoreGamesCache {
    try {
        if (-not (Test-Path -LiteralPath $UserConfigDir)) { [void][System.IO.Directory]::CreateDirectory($UserConfigDir) }
        $rows = @($Script:DetectedStoreGames | ForEach-Object { [PSCustomObject]@{ Store = $_.Store; Name = $_.Name; InstallPath = $_.InstallPath; LaunchUri = $_.LaunchUri; Id = $_.Id } })
        $json = ConvertTo-Json -InputObject ([PSCustomObject]@{ SavedUtc = [DateTime]::UtcNow.ToString("o"); Version = $AppDisplayVersion; Games = $rows }) -Depth 4 -Compress
        [System.IO.File]::WriteAllText($StoreCacheFile, $json, (New-Object System.Text.UTF8Encoding($false)))
    } catch { Write-DiagnosticSkip -Source "STORE" -Context "Save store games cache" -Target $StoreCacheFile -ErrorRecord $_ }
}

# Loads the saved store games. Returns their age in hours, or -1 when there is no usable cache.
function Import-StoreGamesCache {
    if (-not (Test-Path -LiteralPath $StoreCacheFile)) { return -1 }
    try {
        $c = [System.IO.File]::ReadAllText($StoreCacheFile) | ConvertFrom-Json -ErrorAction Stop
        # A different ZeroHook version may detect games differently, so it scans again
        if ("$($c.Version)" -ne $AppDisplayVersion -or -not $c.SavedUtc) { return -1 }
        $saved = if ($c.SavedUtc -is [DateTime]) { $c.SavedUtc.ToUniversalTime() } else { [DateTime]::Parse("$($c.SavedUtc)", [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime() }
        $games = @($c.Games | Where-Object { $_ -and $_.InstallPath })
        $Script:DetectedStoreGames = @($games | ForEach-Object {
            [PSCustomObject]@{ Store = "$($_.Store)"; Name = "$($_.Name)"; InstallPath = "$($_.InstallPath)"; LaunchUri = "$($_.LaunchUri)"; Id = $_.Id }
        })
        Rebuild-StorePathIndex
        $Script:StoreScanCompleted = $true
        $Script:StoreCacheSavedUtc = $saved
        $age = ([DateTime]::UtcNow - $saved).TotalHours
        Write-DiagnosticLog -Level "INFO" -Source "STORE" -Message "Store games loaded from cache: $($Script:DetectedStoreGames.Count), saved $([Math]::Round($age, 1)) h ago."
        return $age
    } catch {
        Write-DiagnosticSkip -Source "STORE" -Context "Read store games cache" -Target $StoreCacheFile -ErrorRecord $_
        return -1
    }
}

function Get-InstalledStoreGames {
    param([switch]$Refresh)
    if (-not $Refresh -and $Script:StoreScanCompleted) {
        return $Script:DetectedStoreGames
    }

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $allRaw = [System.Collections.Generic.List[object]]::new()

    $detectors = @(
        @{ Name = "Steam";      Fn = { Get-SteamGames } },
        @{ Name = "Epic";       Fn = { Get-EpicGames } },
        @{ Name = "GOG";        Fn = { Get-GogGames } },
        @{ Name = "EA";         Fn = { Get-EaGames } },
        @{ Name = "Ubisoft";    Fn = { Get-UbisoftGames } },
        @{ Name = "Battle.net"; Fn = { Get-BattleNetGames } },
        @{ Name = "Rockstar";   Fn = { Get-RockstarGames } },
        @{ Name = "Xbox";       Fn = { Get-XboxGames } }
    )
    $perStoreCounts = @()

    foreach ($det in $detectors) {
        try {
            $res = @(& $det.Fn)
            $perStoreCounts += "$($det.Name)=$($res.Count)"
            if ($res) {
                foreach ($item in $res) {
                    if ($item -and -not [string]::IsNullOrWhiteSpace($item.InstallPath)) {
                        $item.InstallPath = Normalize-StorePath $item.InstallPath
                        [void]$allRaw.Add($item)
                    }
                }
            }
        } catch {
            $perStoreCounts += "$($det.Name)=ERR"
            [void](Write-DiagnosticError -Source "STORE" -Context "Store detector ($($det.Name))" -Target $det.Name -ErrorRecord $_)
        }
    }

    $seenPaths = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $deduped = [System.Collections.Generic.List[object]]::new()
    foreach ($g in $allRaw) {
        $key = "$($g.Store)|$($g.InstallPath)"
        if ($seenPaths.Add($key)) {
            [void]$deduped.Add($g)
        }
    }

    $Script:DetectedStoreGames = @($deduped | Sort-Object Store, Name, InstallPath)
    Rebuild-StorePathIndex

    $Script:StoreScanCompleted = $true
    $Script:StoreCacheSavedUtc = [DateTime]::UtcNow
    $sw.Stop()
    Save-StoreGamesCache

    Write-DiagnosticLog -Level "INFO" -Source "STORE" -Message "Store scan finished in $($sw.ElapsedMilliseconds)ms | TotalDeduped=$($Script:DetectedStoreGames.Count) | Breakdown: $($perStoreCounts -join ', ')"
    if ($Script:DebugEnabled) {
        foreach ($g in $Script:DetectedStoreGames) {
            Write-DiagnosticLog -Level "DEBUG" -Source "STORE" -Message "Game [$($g.Store)] $($g.Name) | Id=$($g.Id) | Path=$($g.InstallPath) | Exists=$(Test-Path -LiteralPath $g.InstallPath)"
        }
    }

    return $Script:DetectedStoreGames
}

# --- CUSTOM INSTALL FOLDERS ---
# Launchers and overlay tools can be installed outside their default folders. Each source below is
# matched against uninstall entries (DisplayName), running processes (with how many folders to go up
# from the exe), registered Vulkan layer manifests and a few known registry values.
#   SubFolders        - if the found folder has any of these, they are searched instead of the whole folder
#   ExcludeSubFolders - never searched below the found folder (game libraries, caches)
#   LayerRootMarker   - a layer manifest in a subfolder is moved up to the folder holding this file
$AppFolderSources = @(
    @{ Group = "DISCORD"; Uninstall = '^Discord( PTB| Canary)?$'
       Processes = @{ "Discord" = 1; "DiscordCanary" = 1; "DiscordPTB" = 1 } },
    @{ Group = "EPIC / EOS"; Uninstall = '^Epic Games Launcher$|^Epic Online Services$'; Layer = 'epic games|epic online services|eosoverlay'
       SubFolders = @("Launcher", "Epic Online Services") },
    @{ Group = "EA / ORIGIN"; Uninstall = '^EA app$|^EA Desktop$|^Origin$'
       Processes = @{ "EADesktop" = 0; "EABackgroundService" = 0; "Origin" = 0 }
       Registry = @(@{ Path = "HKLM:\SOFTWARE\WOW6432Node\Origin"; Names = @("ClientPath") }) },
    @{ Group = "UBISOFT"; Uninstall = '^Ubisoft Connect$|^Uplay$'
       Processes = @{ "upc" = 0; "UplayWebCore" = 0 }
       Registry = @(@{ Path = "HKLM:\SOFTWARE\WOW6432Node\Ubisoft\Launcher"; Names = @("InstallDir") })
       ExcludeSubFolders = @("games", "cache", "logs") },
    @{ Group = "OVERWOLF"; Uninstall = '^Overwolf$'; Layer = 'overwolf'
       Processes = @{ "Overwolf" = 0 } },
    @{ Group = "OBS / STREAMLABS"; Uninstall = '^OBS Studio$|^Streamlabs (OBS|Desktop)'; Layer = '(?<![a-z])obs(?![a-z])'
       Processes = @{ "obs64" = 2; "obs32" = 2; "Streamlabs OBS" = 0 }
       Registry = @(@{ Path = "HKLM:\SOFTWARE\OBS Studio"; Names = @("(default)") }) },
    @{ Group = "RTSS / RIVATUNER"; Uninstall = 'RivaTuner Statistics Server'; Layer = 'rtss|rivatuner'; LayerRootMarker = "RTSS.exe"
       Processes = @{ "RTSS" = 0; "RTSSHooksLoader64" = 0 } }
)

# How long the uninstall, process and layer lookups are reused before being read again
$AppFolderCacheSeconds = 60

# False for folders that must never become a search root: drive roots, Windows, the top of Program Files,
# ProgramData or the user profile, installer caches, and game libraries.
function Test-IsUsableAppFolder {
    param([string]$Path)
    $p = Normalize-StorePath $Path
    if (-not $p -or $p.Length -le 3 -or -not [IO.Path]::IsPathRooted($p)) { return $false }
    if (-not (Test-Path -LiteralPath $p -PathType Container)) { return $false }
    if (($p + "\") -match $ExcludedPathRegex) { return $false }
    if ($p -match '(?i)\\(Package Cache|Installer|Temp)(\\|$)') { return $false }
    if (Test-Path -LiteralPath (Join-Path $p "steamapps")) { return $false }
    $sysRoot = Normalize-StorePath $env:SystemRoot
    if ($sysRoot -and ($p -ieq $sysRoot -or $p.StartsWith($sysRoot + "\", [System.StringComparison]::OrdinalIgnoreCase))) { return $false }
    $broad = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, $env:USERPROFILE, $env:LOCALAPPDATA,
        $env:APPDATA, "$env:LOCALAPPDATA\Programs", $env:PUBLIC, $(if ($env:USERPROFILE) { Split-Path $env:USERPROFILE -Parent }))
    foreach ($b in $broad) {
        $nb = Normalize-StorePath $b
        if (-not $nb) { continue }
        # The folder itself, or a folder above it, is too broad to search
        if ($p -ieq $nb -or $nb.StartsWith($p + "\", [System.StringComparison]::OrdinalIgnoreCase)) { return $false }
    }
    return $true
}

# Install folders from uninstall entries (both registry views, machine and user) whose name matches one of
# the sources. Values are read straight from the keys, so the hundreds of other entries cost little.
function Get-UninstallFolderEntries {
    $entries = [System.Collections.Generic.List[object]]::new()
    $namePattern = (@($AppFolderSources | Where-Object { $_.Uninstall } | ForEach-Object { "(?:$($_.Uninstall))" }) -join "|")
    if (-not $namePattern) { return @() }
    $roots = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKCU:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
    )
    foreach ($root in $roots) {
        foreach ($sub in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            try {
                $display = [string]$sub.GetValue("DisplayName")
                if ([string]::IsNullOrWhiteSpace($display) -or $display -notmatch "(?i)$namePattern") { continue }
                $folder = [string]$sub.GetValue("InstallLocation")
                if ([string]::IsNullOrWhiteSpace($folder)) {
                    $folder = $null
                    foreach ($v in @($sub.GetValue("DisplayIcon"), $sub.GetValue("UninstallString"))) {
                        if ([string]::IsNullOrWhiteSpace([string]$v)) { continue }
                        $exe = (([string]$v -split ',')[0]).Trim().Trim('"')
                        if ($exe -match '(?i)^([a-z]:\\.+?\.exe)') { $folder = [IO.Path]::GetDirectoryName($Matches[1]); break }
                    }
                }
                if ($folder) { [void]$entries.Add([PSCustomObject]@{ DisplayName = $display; Folder = $folder }) }
            } catch { Write-DiagnosticSkip -Source "SCAN" -Context "Read uninstall entry" -Target $sub.Name -ErrorRecord $_ }
        }
    }
    return $entries.ToArray()
}

# Fills $Script:AppFolders (Group, Path, Source) with app folders found outside the default paths,
# and $Script:ExcludedScanDirs with subfolders the DLL search must not enter.
function Update-AppFolders {
    param([switch]$Force)
    if (-not $Force -and $Script:AppFoldersTime -and ([DateTime]::UtcNow - $Script:AppFoldersTime).TotalSeconds -lt $AppFolderCacheSeconds) { return }

    $found = [System.Collections.Generic.List[object]]::new()
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $excluded = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $uninstall = @(Get-UninstallFolderEntries)

    $layerFiles = [System.Collections.Generic.List[string]]::new()
    foreach ($key in $VulkanKeys) {
        if (-not (Test-Path -LiteralPath $key)) { continue }
        try {
            foreach ($valueName in (Get-Item -LiteralPath $key -ErrorAction Stop).GetValueNames()) {
                if ($valueName -match '(?i)\.json$') { [void]$layerFiles.Add($valueName) }
            }
        } catch { Write-DiagnosticSkip -Source "SCAN" -Context "Read Vulkan layers for app folders" -Target $key -ErrorRecord $_ }
    }

    foreach ($src in $AppFolderSources) {
        $candidates = [System.Collections.Generic.List[object]]::new()

        if ($src.Uninstall) {
            foreach ($u in $uninstall) {
                if ($u.DisplayName -match "(?i)$($src.Uninstall)") { [void]$candidates.Add(@($u.Folder, "uninstall entry '$($u.DisplayName)'")) }
            }
        }
        if ($src.Processes) {
            foreach ($procName in $src.Processes.Keys) {
                foreach ($proc in @(Get-Process -Name $procName -ErrorAction SilentlyContinue)) {
                    $exePath = try { [string]$proc.Path } catch { "" }
                    if (-not $exePath) { continue }
                    $dir = [IO.Path]::GetDirectoryName($exePath)
                    for ($i = 0; $i -lt [int]$src.Processes[$procName] -and $dir; $i++) { $dir = [IO.Path]::GetDirectoryName($dir) }
                    if ($dir) { [void]$candidates.Add(@($dir, "running process $procName")) }
                }
            }
        }
        if ($src.Layer) {
            foreach ($lf in $layerFiles) {
                if ($lf -notmatch "(?i)$($src.Layer)") { continue }
                $dir = [IO.Path]::GetDirectoryName($lf)
                if ($src.LayerRootMarker -and $dir) {
                    $parent = [IO.Path]::GetDirectoryName($dir)
                    if ($parent -and -not (Test-Path -LiteralPath (Join-Path $dir $src.LayerRootMarker)) -and (Test-Path -LiteralPath (Join-Path $parent $src.LayerRootMarker))) { $dir = $parent }
                }
                if ($dir) { [void]$candidates.Add(@($dir, "Vulkan layer manifest")) }
            }
        }
        foreach ($reg in @($src.Registry)) {
            if (-not $reg) { continue }
            $val = Get-RegistryStringValue -Path $reg.Path -Names $reg.Names
            if (-not $val) { continue }
            $val = $val.Trim().Trim('"')
            # Some values hold the exe path rather than the folder
            if ($val -match '(?i)\.exe$') { $val = [IO.Path]::GetDirectoryName($val) }
            [void]$candidates.Add(@($val, "registry $($reg.Path)"))
        }

        foreach ($c in $candidates) {
            $root = Normalize-StorePath $c[0]
            if (-not (Test-IsUsableAppFolder $root)) { continue }
            $paths = @($root)
            if ($src.SubFolders) {
                $subs = @($src.SubFolders | ForEach-Object { Join-Path $root $_ } | Where-Object { Test-Path -LiteralPath $_ -PathType Container })
                if ($subs.Count -gt 0) { $paths = $subs }
            }
            foreach ($p in $paths) {
                if ($seen.Add($p)) { [void]$found.Add([PSCustomObject]@{ Group = $src.Group; Path = $p; Source = $c[1] }) }
                foreach ($ex in @($src.ExcludeSubFolders)) { if ($ex) { [void]$excluded.Add((Join-Path $p $ex)) } }
            }
        }
    }

    # Default folders of apps with excluded subfolders get the same exclusions
    foreach ($src in @($AppFolderSources | Where-Object { $_.ExcludeSubFolders })) {
        foreach ($bp in $BaseSearchPaths) {
            if ((Get-AppGroupName $bp) -eq $src.Group) {
                foreach ($ex in $src.ExcludeSubFolders) { [void]$excluded.Add((Join-Path (Normalize-StorePath $bp) $ex)) }
            }
        }
    }

    # Longest path first, so the most specific folder decides the app group
    $Script:AppFolders = @($found | Sort-Object { $_.Path.Length } -Descending)
    $Script:ExcludedScanDirs = $excluded
    $Script:AppFoldersTime = [DateTime]::UtcNow
    if ($Script:DebugEnabled) {
        foreach ($af in $Script:AppFolders) { Write-DiagnosticLog -Level "DEBUG" -Source "SCAN" -Message "App folder $($af.Group): $($af.Path) (from $($af.Source))" }
    }
}

# App group of a path inside a found app folder, or $null
function Get-AppGroupForPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    if ($null -eq $Script:AppFolders) { Update-AppFolders }
    foreach ($af in @($Script:AppFolders)) {
        if ($af -and $Path.StartsWith($af.Path + "\", [System.StringComparison]::OrdinalIgnoreCase)) { return $af.Group }
    }
    return $null
}

# RTSS folders: the default paths plus any found by Update-AppFolders
function Get-RtssInstallFolders {
    Update-AppFolders
    $folders = [System.Collections.Generic.List[string]]::new()
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $all = @("${env:ProgramFiles(x86)}\RivaTuner Statistics Server", "$env:ProgramFiles\RivaTuner Statistics Server") +
        @($Script:AppFolders | Where-Object { $_.Group -eq "RTSS / RIVATUNER" } | ForEach-Object { $_.Path })
    foreach ($p in $all) {
        $n = Normalize-StorePath $p
        if ($n -and (Test-Path -LiteralPath $n -PathType Container) -and $seen.Add($n)) { [void]$folders.Add($n) }
    }
    return $folders.ToArray()
}

# True for a PE file built for x64. Returns $null when the file cannot be read (for example, already blocked).
function Test-IsPe64File {
    param([string]$Path)
    try {
        $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        try {
            $br = New-Object IO.BinaryReader($fs)
            if ($fs.Length -lt 0x40 -or $br.ReadUInt16() -ne 0x5A4D) { return $false }
            $fs.Position = 0x3C
            $peOffset = $br.ReadInt32()
            if ($peOffset -le 0 -or ($peOffset + 6) -gt $fs.Length) { return $false }
            $fs.Position = $peOffset
            if ($br.ReadUInt32() -ne 0x00004550) { return $false }
            return ($br.ReadUInt16() -eq 0x8664)
        } finally { $fs.Dispose() }
    } catch { return $null }
}

# RTSS 7.3.7+ can load RTSSHooks64.dll under another name set in its configuration file.
# A renamed hook is a DLL in the RTSS folder that is named RTSSHooks*.dll, or is named in an RTSS
# configuration file and is a 64-bit DLL.
function Get-RtssRenamedHookFiles {
    param([string[]]$Folders)
    $result = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $known = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($td in $TargetDLLs) { [void]$known.Add($td) }
    foreach ($folder in @($Folders)) {
        if ([string]::IsNullOrWhiteSpace($folder)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $folder -Filter "RTSSHooks*.dll" -File -ErrorAction SilentlyContinue)) {
            if (-not $known.Contains($f.Name)) { [void]$result.Add($f.FullName) }
        }
        $cfgFiles = foreach ($dir in @($folder, (Join-Path $folder "Config"), (Join-Path $folder "Profiles"))) {
            Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue |
                Where-Object { ($_.Extension -ieq ".cfg" -or $_.Name -ieq "Global") -and $_.Length -lt 1MB }
        }
        foreach ($cfg in @($cfgFiles)) {
            try {
                foreach ($line in [IO.File]::ReadAllLines($cfg.FullName)) {
                    if ($line -notmatch '^\s*[^;=\[]+=\s*(.+?)\s*$') { continue }
                    foreach ($token in ($Matches[1] -split '[,;]')) {
                        $leaf = [IO.Path]::GetFileName($token.Trim().Trim('"'))
                        if ($leaf -notmatch '(?i)\.dll$' -or $known.Contains($leaf)) { continue }
                        $candidate = Join-Path $folder $leaf
                        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
                        # A blocked file cannot be read; keep it so it can still be listed and restored
                        if ((Test-IsPe64File $candidate) -ne $false) { [void]$result.Add($candidate) }
                    }
                }
            } catch { Write-DiagnosticSkip -Source "SCAN" -Context "Read RTSS configuration" -Target $cfg.FullName -ErrorRecord $_ }
        }
    }
    return @($result)
}

# Refreshes the RTSS folders and renamed hooks. Called by Update-SearchPaths, and once on first use by the Live tab.
function Update-RtssLocations {
    $Script:RtssFolders = @(Get-RtssInstallFolders)
    $Script:RtssExtraHookPaths = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($p in @(Get-RtssRenamedHookFiles -Folders $Script:RtssFolders)) { [void]$Script:RtssExtraHookPaths.Add($p) }
    if ($Script:DebugEnabled) {
        Write-DiagnosticLog -Level "DEBUG" -Source "SCAN" -Message "RTSS folders: $(if ($Script:RtssFolders.Count) { $Script:RtssFolders -join '; ' } else { 'none' }) | Renamed hooks: $($Script:RtssExtraHookPaths.Count)"
    }
}

# True for a DLL directly inside an RTSS install folder, or a renamed RTSS hook
function Test-IsRtssModulePath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if ($null -eq $Script:RtssFolders) { Update-RtssLocations }
    if ($Script:RtssExtraHookPaths -and $Script:RtssExtraHookPaths.Contains($Path)) { return $true }
    $dir = [IO.Path]::GetDirectoryName($Path)
    foreach ($folder in $Script:RtssFolders) { if ($dir -ieq $folder) { return $true } }
    return $false
}

function Update-SearchPaths {
    $paths = [System.Collections.Generic.List[string]]::new()
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $add = {
        param($p)
        $n = Normalize-StorePath $p
        if ($n -and $seen.Add($n)) { [void]$paths.Add($n) }
    }
    foreach ($p in $BaseSearchPaths) { & $add $p }

    # Custom Steam install and library folders
    $steamPath = Get-RegistryStringValue -Path "HKLM:\SOFTWARE\Valve\Steam" -Names @("SteamPath", "InstallPath")
    if (-not $steamPath) {
        $steamPath = Get-RegistryStringValue -Path "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam" -Names @("SteamPath", "InstallPath")
    }
    $steamRoot = Normalize-StorePath $steamPath
    if ($steamRoot -and (Test-Path -LiteralPath $steamRoot)) {
        $roots = @($steamRoot) + @(Get-VdfLibraryPaths -VdfFilePath (Join-Path $steamRoot "steamapps\libraryfolders.vdf"))
        foreach ($root in $roots) {
            & $add $root
            $bin = Join-Path $root "bin"
            if (Test-Path -LiteralPath $bin) { & $add $bin }
        }
    }
    # GOG Galaxy installed in a custom folder
    foreach ($key in @("HKLM:\SOFTWARE\WOW6432Node\GOG.com\GalaxyClient\paths", "HKLM:\SOFTWARE\GOG.com\GalaxyClient\paths")) {
        $galaxy = Get-RegistryStringValue -Path $key -Names @("client")
        if ($galaxy) { & $add $galaxy }
    }
    # Launchers and overlay tools installed in custom folders (RTSS included)
    Update-RtssLocations
    foreach ($rtss in $Script:RtssFolders) { & $add $rtss }
    foreach ($af in @($Script:AppFolders)) {
        if (-not $af) { continue }
        # Skip a folder that an existing search path already covers
        $covered = $false
        foreach ($existing in $paths) {
            if ((Test-Path -LiteralPath $existing) -and $af.Path.StartsWith($existing + "\", [System.StringComparison]::OrdinalIgnoreCase)) { $covered = $true; break }
        }
        if (-not $covered) { & $add $af.Path }
    }
    $Script:SearchPaths = $paths.ToArray()
    if ($Script:DebugEnabled) {
        $existing = @($Script:SearchPaths | Where-Object { Test-Path -LiteralPath $_ })
        Write-DiagnosticLog -Level "DEBUG" -Source "SCAN" -Message "Search paths: $($existing.Count) of $($Script:SearchPaths.Count) exist | SteamRoot=$(if ($steamRoot) { $steamRoot } else { 'not found' })"
    }
}

# Recursive search that never descends into excluded folders (game libraries hold hundreds of thousands of files).
function Find-TargetFiles {
    param(
        [string]$Root,
        [System.Collections.Generic.HashSet[string]]$Names,
        [int]$MaxDepth = 16
    )
    $stack = New-Object System.Collections.Stack
    $stack.Push(@((New-Object System.IO.DirectoryInfo($Root)), 0))
    while ($stack.Count -gt 0) {
        $dir, $depth = $stack.Pop()
        try {
            foreach ($file in $dir.EnumerateFiles()) {
                if ($Names.Contains($file.Name) -and ($file.FullName -notmatch $ExcludedPathRegex)) { $file }
            }
            if ($depth -ge $MaxDepth) {
                Write-DiagnosticLog -Level "DEBUG" -Source "SCAN" -Message "Depth limit ($MaxDepth) reached, not searching below: $($dir.FullName)"
                continue
            }
            foreach ($sub in $dir.EnumerateDirectories()) {
                # Do not follow junctions/symlinks: EA's "EA Desktop\EA Desktop" link points at the versioned
                # folder, which would list (and block/restore) the same DLL twice.
                if (($sub.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
                if ($Script:ExcludedScanDirs -and $Script:ExcludedScanDirs.Contains($sub.FullName)) { continue }
                if (($sub.FullName + "\") -notmatch $ExcludedPathRegex) { $stack.Push(@($sub, ($depth + 1))) }
            }
        } catch {
            # Access denied or folder removed during the scan: skip it, but count it, because a skipped
            # folder is a common reason for "app folder exists but no DLL found"
            $Script:ScanSkippedDirs++
            Write-DiagnosticSkip -Source "SCAN" -Context "Enumerate folder (skipped)" -Target $dir.FullName -ErrorRecord $_
        }
    }
}

# True when any parent folder of the file is a junction or symlink
function Test-PathThroughLink {
    param([string]$Path)
    try {
        $dir = [System.IO.Path]::GetDirectoryName($Path)
        while ($dir -and [System.IO.Path]::GetDirectoryName($dir)) {
            if ([System.IO.Directory]::Exists($dir) -and
                (([System.IO.File]::GetAttributes($dir) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)) { return $true }
            $dir = [System.IO.Path]::GetDirectoryName($dir)
        }
    } catch { Write-DiagnosticSkip -Source "SCAN" -Context "Check folder links" -Target $Path -ErrorRecord $_ }
    return $false
}

function Get-StoreForPath {
    param([string]$FilePath)
    $normFile = Normalize-StorePath $FilePath
    if ([string]::IsNullOrWhiteSpace($normFile)) { return $null }
    if ($Script:StorePathCache.ContainsKey($normFile)) {
        return $Script:StorePathCache[$normFile]
    }
    if (-not $Script:StoreScanCompleted) {
        $null = Get-InstalledStoreGames
    }
    $matchedStore = $null
    foreach ($entry in $Script:StorePrefixEntries) {
        if ($normFile.StartsWith($entry.Prefix, [System.StringComparison]::OrdinalIgnoreCase) -or
            $normFile.Equals($entry.Exact, [System.StringComparison]::OrdinalIgnoreCase)) {
            $matchedStore = $entry.Store
            break
        }
    }
    $Script:StorePathCache[$normFile] = $matchedStore
    return $matchedStore
}

function Get-AppGroupName {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return "OTHER" }
    $s = $Text.ToLowerInvariant()
    # RTX Dynamic Vibrance copies (driver and game folders) get one group of their own, so the log shows them together
    if ($s -match '\\ngx\\models\\sl_deepdvc_|(^|[\\ ])sl\.deepdvc\.dll') { return "RTX DYNAMIC VIBRANCE" }
    if ($s -match "diagtrack|(?<![a-z])widgetboard|microsoftstartfeedprovider|compatibility appraiser|programdataupdater|customer experience improvement|\\feedback\\siuf|\\autochk\\proxy|diskdiagnosticdatacollector|\\softlanding\\") { return "WINDOWS" }
    if ($s -match "googleuserpeh|platform_experience_helper|default browser agent|officetelemetryagent|office performance monitor|operfmon|(?<![a-z])nvtmrep|hptouchpointanalytics|autodesk cer|cer_service|consent manager launcher|(?<![a-z])af_(counter|uuid)_|(?<![a-z])auep|startauep") { return "TELEMETRY" }
    if ($s -match "edgeupdate|googleupdater|googleupdatetask|(?<![a-z])gupdatem?(?![a-z])|firefox background update|mozillamaintenance|opera( gx)? scheduled|opera_autoupdate|bravesoftwareupdate|amd install manager|amdinstallmanager|softwareupdatenotification|ubisoft connect background update|amdinstalllauncher|amdlinkupdate|modifylinkupdate|amdscosupporttypeupdate|nordupdater|nvdriverupdatecheck|nvidia app selfupdate|cometupdater|zoomupdatetask|visualstudio\\updates|vsix auto update|overwolfupdater|overwolf updater|foxit(pdf)?readerupdateservice|foxit pdf reader update|klcp_update|amdautoupdate|plexupdateservice|plex update service|megasync update task|equalizerapoupdatechecker|office feature updates|office automatic updates|onedrive updater service|adskaccesscore") { return "BACKGROUND UPDATERS" }
    if ($s -match "(?<![a-z])gemini(?![a-z])") { return "GEMINI" }
    if ($s -match "send to onenote|onenotem\.exe|office startup boost") { return "MICROSOFT OFFICE" }
    if ($s -match "riotclient") { return "RIOT CLIENT" }
    if ($s -match "battle\.net launcher") { return "BATTLE.NET" }
    # Apps in custom folders whose path does not name the app (longest folder first)
    foreach ($af in @($Script:AppFolders)) {
        if ($af -and $s.Contains($af.Path.ToLowerInvariant() + "\")) { return $af.Group }
    }
    foreach ($rtssFolder in @($Script:RtssFolders)) {
        if ($rtssFolder -and $s.Contains($rtssFolder.ToLowerInvariant() + "\")) { return "RTSS / RIVATUNER" }
    }
    if ($s -match "steam|steaminput|fossilize") { return "STEAM" }
    if ($s -match "discord") { return "DISCORD" }
    if ($s -match "epic|eosovh|\\eos\\") { return "EPIC / EOS" }
    if ($s -match "electronic arts|\bea\b|\\ea\\|eadesktop|eabackgroundservice|(?<![a-z])origin(?![a-z])|originwebhelper|originclient|igo32\.dll|igo64\.dll") { return "EA / ORIGIN" }
    if ($s -match "ubisoft|uplay|(?<![a-z])upc(?![a-z])") { return "UBISOFT" }
    if ($s -match "(?<![a-z])gog(?![a-z])|galaxy") { return "GOG GALAXY" }
    if ($s -match "overwolf|(?<![a-z])ow(client|explorer|utils|-)[a-z0-9_-]*\.dll") { return "OVERWOLF" }
    if ($s -match "(?<![a-z])obs(?![a-z])|streamlabs|graphics-hook") { return "OBS / STREAMLABS" }
    if ($s -match "rtss|rivatuner") { return "RTSS / RIVATUNER" }
    if ($s -match "nvidia|nvspcap") { return "NVIDIA" }
    if ($s -match "\\amd\\|amddvr|startdvr|(?<![a-z])startcn|amdihk|ryzen ?master|rsservcmd|radeonsoftware|amdrsserv|amdrssrcext") { return "AMD" }
    if ($s -match "hewlett-packard|hp support assistant|hpapphelpercap|hpdiagscap|hpnetworkcap|hpsysinfocap|hp comm recover|hpprintscandoctor|hpmedianetwork") { return "HP" }
    if ($s -match "mcafee") { return "MCAFEE" }
    if ($s -match "microsoftedgeautolaunch") { return "MICROSOFT EDGE" }
    if ($s -match "razer|synapse|cortex") { return "RAZER" }
    if ($s -match "sony|dualsense|ps5controller") { return "SONY / DUALSENSE" }
    if ($s -match "(?<![a-z])msi(?![a-z])|msicenter|mystic|dragon center|lightkeeper|voicecontrolservice|gamingintelligence|monitormicrokey|weatherdetector|osdappautostartup|osdpopuphandler|windowdetector") { return "MSI" }
    if ($s -match "asus|armoury|aura|rog live|asuscert|lightingservice|aac3572") { return "ASUS" }
    if ($s -match "corsair|icue") { return "CORSAIR" }
    if ($s -match "gigabyte|gbt_|rgbfusion|easytune|selled|gbtecservice|oleddisplayservice") { return "GIGABYTE" }
    if ($s -match "asrock|polychrome") { return "ASROCK" }
    if ($s -match "nzxt|camhelper|\bcam\b") { return "NZXT" }
    if ($s -match "lghub|logitech|lamparray") { return "LOGITECH" }
    if ($s -match "kingston|fury|kccservice") { return "KINGSTON" }
    if ($s -match "samsung|magician|cmigrationservice") { return "SAMSUNG" }
    if ($s -match "atkhub|atk hub|atk-hub|vgn hub|vgnhub") { return "ATK / VGN" }
    if ($s -match "bluestacks") { return "BLUESTACKS" }
    if ($s -match "opera gx|browser_assistant") { return "OPERA GX" }
    if ($s -match "steelseries") { return "STEELSERIES" }
    if ($s -match "openrgb|signalrgb") { return "OPENRGB / SIGNALRGB" }
    if ($s -match "onedrive") { return "ONEDRIVE" }
    if ($s -match "dropbox") { return "DROPBOX" }
    if ($s -match "coworkvmservice|cowork-svc") { return "CLAUDE" }
    if ($s -match "wsaifabricsvc|windows ai components host") { return "WINDOWS AI" }
    if ($s -match "codexsandboxservice|openai\.codex|chatgpt") { return "CHATGPT" }
    if ($s -match "adobe|acrobat|acrotray|elements|creative cloud|ccxprocess|adobeipcbroker|armservice") { return "ADOBE" }
    if ($s -match "k_fps") { return "FPS / OVERLAY HOOKS" }
    if ($s -match "xbox|gamedvr|gamebar") { return "XBOX" }
    return "OTHER"
}

function Get-ExclusionsDiagnosticSummary {
    param([string[]]$ExcludedIds = $null)
    $ids = if ($null -ne $ExcludedIds) { @($ExcludedIds) } else { @(Get-SavedExclusions) }
    if ($ids.Count -eq 0) {
        return [PSCustomObject]@{
            Count   = 0
            Summary = "None (0)"
            IdsText = "None"
        }
    }

    $sanitizedIds = @($ids | ForEach-Object { Hide-Username ([string]$_) })
    $byApp = @($sanitizedIds | ForEach-Object {
        [PSCustomObject]@{
            App = (Get-AppGroupName $_)
            Id  = $_
        }
    } | Group-Object App | Sort-Object Name)

    $catParts = @($byApp | ForEach-Object {
        $sampleIds = @($_.Group | Select-Object -First 4 -ExpandProperty Id)
        $extra = $_.Group.Count - $sampleIds.Count
        $idListStr = ($sampleIds -join "; ")
        if ($extra -gt 0) { $idListStr += " (+$extra more)" }
        "$($_.Name) [$($_.Count): $idListStr]"
    })

    return [PSCustomObject]@{
        Count   = $ids.Count
        Summary = "$($ids.Count) -> " + ($catParts -join " | ")
        IdsText = ($sanitizedIds -join " ; ")
    }
}

function Log-ExclusionsOnce {
    param([string[]]$ExcludedIds = $null)
    if ($Script:ExclusionsLoggedOnce) { return }
    $Script:ExclusionsLoggedOnce = $true
    $exInfo = Get-ExclusionsDiagnosticSummary -ExcludedIds $ExcludedIds
    Write-DiagnosticLog -Level "INFO" -Source "EXCLUSIONS" -Message "One-time exclusions snapshot: $($exInfo.Summary)" -ForceTrim
}

# Returns the last scheduled run as { Summary; Lines } from the Auto-Run log file
function Get-LastAutoBlockRun {
    param([int]$MaxLines = 200)
    $result = [PSCustomObject]@{ Summary = "No run recorded in $([IO.Path]::GetFileName($AutoBlockLogFile))"; Lines = @() }
    if (-not (Test-Path -LiteralPath $AutoBlockLogFile)) { return $result }
    try {
        $all = @(Get-Content -LiteralPath $AutoBlockLogFile -Encoding UTF8 -ErrorAction Stop)
        $startLine = $all | Where-Object { $_ -match 'Starting scheduled AutoBlock run' } | Select-Object -Last 1
        if (-not $startLine -or $startLine -notmatch '^\[[^\]]+\] \[([0-9a-f]{8})\]') { return $result }
        $sid = $matches[1]
        $runLines = @($all | Where-Object { $_.Contains("] [$sid] ") })
        $result.Lines = @($runLines | Select-Object -Last $MaxLines)
        $doneLine = $runLines | Where-Object { $_ -match 'Completed scheduled AutoBlock run' } | Select-Object -Last 1
        if ($doneLine -and $doneLine -match '^\[([^\]]+)\].*?(Completed scheduled AutoBlock run.*)$') {
            $result.Summary = "$($matches[1])  $($matches[2])"
        } elseif ($startLine -match '^\[([^\]]+)\]') {
            $result.Summary = "$($matches[1])  Started but no completion line (the run was interrupted or is still running)"
        }
    } catch {
        Write-DiagnosticSkip -Source "REPORT" -Context "Read Auto-Run log" -Target $AutoBlockLogFile -ErrorRecord $_
    }
    return $result
}

# Builds the full bug report text. Everything in it is masked with Hide-Username.
function Get-BugReportText {
    param(
        [string]$FallbackTitle = "ZeroHook Diagnostic Log",
        [int]$RecentLineCount = 600
    )
    Trim-DiagnosticLogFile -Path $GuiLogFile
    $envInfo = Get-EnvironmentSummary

    $exclList = try { @(Get-SavedExclusions) } catch { @() }
    $exclInfo = Get-ExclusionsDiagnosticSummary -ExcludedIds $exclList
    $exclCount = $exclInfo.Count
    $taskDiag = Get-ScheduledTaskDiagInfo
    $taskState = $taskDiag.State
    $lastRun = Get-LastAutoBlockRun

    $storeSummary = if ($Script:DetectedStoreGames -and $Script:DetectedStoreGames.Count -gt 0) {
        $grpParts = @($Script:DetectedStoreGames | Group-Object Store | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Count)" })
        "$($Script:DetectedStoreGames.Count) ($($grpParts -join ', '))"
    } else {
        "0"
    }

    $scanSummary = "No scan yet"
    if ($Script:ScanData -and $Script:ScanData.Count -gt 0) {
        $d = @($Script:ScanData.Dlls)
        $existingPaths = @($Script:SearchPaths | Where-Object { Test-Path -LiteralPath $_ }).Count
        $scanSummary = "DLLs=$(@($d | Where-Object { $_.IsBlocked }).Count)/$($d.Count) blocked | Vulkan layers=$(@($Script:ScanData.VulkanLayers).Count) | Services=$(@($Script:ScanData.Services).Count) | GameBarOff=$($Script:ScanData.GameBarOff) | UnreadableFolders=$($Script:ScanSkippedDirs) | SearchPaths=$existingPaths/$(@($Script:SearchPaths).Count) exist | ScannedAt=$($Script:ScanData.Time.ToString('HH:mm:ss'))Z"
    }

    $liveTargetInfo = if ($Script:LiveHookTarget) {
        "$($Script:LiveHookTarget.Name) (PID $($Script:LiveHookTarget.Id))"
    } elseif ($Script:LastHookTargetInfo) {
        "Last: $($Script:LastHookTargetInfo.Name) (PID $($Script:LastHookTargetInfo.Id))"
    } else {
        "None"
    }
    $appFilterVal = if ($CmbAppFilter -and $CmbAppFilter.SelectedItem) { [string]$CmbAppFilter.SelectedItem } else { "N/A" }
    $pollVal = if ($CmbPollInterval -and $CmbPollInterval.SelectedItem) { [string]$CmbPollInterval.SelectedItem } else { "N/A" }
    $watchEnabled = if ($HookTimer) { [bool]$HookTimer.IsEnabled } else { $false }

    $allLines = if (Test-Path -LiteralPath $GuiLogFile) {
        @(Get-Content -LiteralPath $GuiLogFile -Encoding UTF8 -ErrorAction SilentlyContinue)
    } else {
        @()
    }
    $recentLines = @($allLines | Select-Object -Last $RecentLineCount)
    $sessionIssues = @($allLines | Where-Object { $_.Contains("] [$Script:SessionId] [ERROR]") -or $_.Contains("] [$Script:SessionId] [WARN]") } | Select-Object -Last 25)

    if ($recentLines.Count -eq 0 -and $LogBox) {
        $uiText = (New-Object System.Windows.Documents.TextRange($LogBox.Document.ContentStart, $LogBox.Document.ContentEnd)).Text
        $recentLines = @($uiText -split "`r?`n" | Where-Object { $_.Trim() -ne "" } | ForEach-Object { Format-DiagnosticLine $_ })
    }

    $now = Get-Date
    $report = @(
        "=== ZeroHook Bug Report ==="
        "App: ZeroHook (Made by: GS | Build: $AppBuildLabel)"
        "SessionId: $Script:SessionId | RunMode: $($envInfo.Mode) | Debug: $(Get-DebugStateText)"
        "Section: $FallbackTitle"
        "Timestamp: $($now.ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss'))Z (local $($now.ToString('yyyy-MM-dd HH:mm:ss zzz')))"
        "OS: $($envInfo.OsInfo) ($($envInfo.Arch)) | Culture: $($envInfo.Culture)"
        "PowerShell: $($envInfo.PsVer) | Admin: $($envInfo.IsAdmin) | WorkingSet: $($envInfo.WorkingSet)"
        "Executable: $($envInfo.ExePath)"
        "Script: $($envInfo.ScriptPath)"
        "StartupTask: State=$($taskDiag.State) | LastRun=$($taskDiag.LastRunTime) | LastResult=$($taskDiag.LastTaskResult) | Exec=$($taskDiag.Execute) | Args=$($taskDiag.Arguments) | WorkDir=$($taskDiag.WorkingDir)"
        "LastAutoBlock: $($lastRun.Summary)"
        "ExclusionsSummary: $($exclInfo.Summary)"
        "ExclusionsIDs: $($exclInfo.IdsText)"
        "Scan: $scanSummary"
        "State: Task=$taskState | Exclusions=$exclCount | StoreGames=$storeSummary | CategoryFilter=$Script:CurrentCategoryFilter | AppFilter=$appFilterVal | LiveTarget=$liveTargetInfo | WatchActive=$watchEnabled | Poll=$pollVal"
        "SessionIssues: Errors=$Script:SessionErrorCount | Warnings=$Script:SessionWarnCount"
        "--- Live DLL Hooks ---"
        ((Get-LiveHookReportLines) -join "`r`n")
        "--- Windows Errors (crashes, freezes, driver errors; last 3 days) ---"
        ((Get-ProblemEventsReportLines) -join "`r`n")
        "--- Errors & Warnings This Session ($($sessionIssues.Count) lines) ---"
        ($sessionIssues -join "`r`n")
        "--- Last Auto-Run ($($lastRun.Lines.Count) lines) ---"
        ($lastRun.Lines -join "`r`n")
        "--- Recent Log ($($recentLines.Count) lines) ---"
        ($recentLines -join "`r`n")
        "=== End Report ==="
    ) -join "`r`n"

    # Older log lines may predate the current masking rules; mask the whole report once more
    return (Hide-Username $report)
}

function Copy-BugReportToClipboard {
    param([string]$FallbackTitle = "ZeroHook Diagnostic Log")
    $report = Get-BugReportText -FallbackTitle $FallbackTitle
    # SetDataObject retries when another program is holding the clipboard
    [System.Windows.Clipboard]::SetDataObject($report, $true)
    Write-DiagnosticLog -Level "INFO" -Source "REPORT" -Message "Copied bug report to clipboard ($($report.Length) chars, section='$FallbackTitle')." -ForceTrim
    return $report.Length
}

# Chat apps cut long pastes (Discord allows about 2,000 characters), so the report can also be saved
# as a file the user attaches instead. Keeps the 10 newest reports.
function Save-BugReportToFile {
    param([string]$FallbackTitle = "ZeroHook Diagnostic Log")
    $report = Get-BugReportText -FallbackTitle $FallbackTitle
    if (-not (Test-Path -LiteralPath $LogDir)) { [void][System.IO.Directory]::CreateDirectory($LogDir) }
    $path = Join-Path $LogDir ("zerohook-report-{0}.txt" -f (Get-Date -Format "yyyyMMdd-HHmmss"))
    [System.IO.File]::WriteAllText($path, $report, (New-Object System.Text.UTF8Encoding($true)))
    Get-ChildItem -LiteralPath $LogDir -Filter "zerohook-report-*.txt" -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -Skip 10 |
        ForEach-Object {
            $oldReport = $_.FullName
            try { Remove-Item -LiteralPath $oldReport -Force -ErrorAction Stop }
            catch { Write-DiagnosticSkip -Source "REPORT" -Context "Remove old report" -Target $oldReport -ErrorRecord $_ }
        }
    Write-DiagnosticLog -Level "INFO" -Source "REPORT" -Message "Saved bug report to $path ($($report.Length) chars)." -ForceTrim
    try {
        Start-Process -FilePath "explorer.exe" -ArgumentList "/select,`"$path`"" | Out-Null
    } catch {
        Write-DiagnosticSkip -Source "REPORT" -Context "Open Explorer at report" -Target $path -ErrorRecord $_
    }
    return $path
}

function Open-LogsFolder {
    if (-not (Test-Path -LiteralPath $LogDir)) { [void][System.IO.Directory]::CreateDirectory($LogDir) }
    Start-Process -FilePath "explorer.exe" -ArgumentList "`"$LogDir`"" | Out-Null
    Write-DiagnosticLog -Level "DEBUG" -Source "UI" -Message "Opened logs folder."
}

function Get-HostRuntimeInfo {
    $exePath = ""
    try {
        $exePath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    } catch { Write-DiagnosticSkip -Source "APP" -Context "Read host executable path" -Target "CurrentProcess" -ErrorRecord $_ }

    $isHostShell = [string]::IsNullOrWhiteSpace($exePath) -or ($exePath -match '(?i)\\(powershell|pwsh|powershell_ise)\.exe$')
    $sourceScriptPath = $null

    if ($Script:SelfPath -and (Test-Path -LiteralPath $Script:SelfPath)) {
        $sourceScriptPath = $Script:SelfPath
    }

    return [PSCustomObject]@{
        ExePath          = $exePath
        IsPortableExe    = (-not $isHostShell)
        SourceScriptPath = $sourceScriptPath
    }
}

# ZeroHook's own message dialog, dark like the rest of the app, instead of the light Windows message box.
# Returns $true when the main button is clicked. Danger: red main button, and Enter does not confirm.
# Falls back to the Windows message box if the dialog cannot be shown.
function Show-ZeroHookMessage {
    param(
        [string]$Heading,
        [string]$Text = "",
        [string]$Title = "ZeroHook",
        [string]$OkText = "OK",
        [string]$CancelText = "",
        [ValidateSet("Info", "Question", "Warning", "Error", "Danger")][string]$Kind = "Info"
    )
    try {
        [xml]$msgXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="520" SizeToContent="Height" ResizeMode="NoResize" ShowInTaskbar="False"
        WindowStartupLocation="CenterOwner"
        Background="#131316" Foreground="#E4E4E7"
        FontFamily="Segoe UI" UseLayoutRounding="True">
    <Window.Resources>
$ThemeResources
    </Window.Resources>
    <StackPanel Margin="22,18,22,18">
        <TextBlock x:Name="MsgHeading" FontSize="17" FontWeight="Bold" TextWrapping="Wrap"/>
        <ScrollViewer x:Name="MsgScroll" MaxHeight="380" VerticalScrollBarVisibility="Auto" Margin="0,10,0,0">
            <TextBlock x:Name="MsgText" FontSize="13.5" LineHeight="20" TextWrapping="Wrap" Foreground="#D4D4D8"/>
        </ScrollViewer>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,18,0,0">
            <Button x:Name="BtnMsgOk" Height="34" MinWidth="96" Padding="16,0" FontWeight="SemiBold"/>
            <Button x:Name="BtnMsgCancel" Height="34" MinWidth="96" Padding="16,0" Margin="8,0,0,0" FontWeight="SemiBold"/>
        </StackPanel>
    </StackPanel>
</Window>
"@
        $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $msgXaml))
        $win.Title = "$Title"
        # Owned by the window in front (the main window, or a dialog opened from it)
        $owner = $null
        if ($Window -and $Window.IsVisible) {
            $owner = $Window
            foreach ($w in @($Window.OwnedWindows)) { if ($w.IsVisible -and $w.IsActive) { $owner = $w } }
        }
        if ($owner) { $win.Owner = $owner } else { $win.WindowStartupLocation = [System.Windows.WindowStartupLocation]::CenterScreen }
        Enable-DarkTitleBar $win
        if ($ZeroHookLogo) { $win.Icon = $ZeroHookLogo }
        $bc = New-Object System.Windows.Media.BrushConverter
        $headColor = switch ($Kind) { "Warning" { "#FBBF24" } "Error" { "#F87171" } "Danger" { "#F87171" } default { "#FFFFFF" } }
        $headBox = $win.FindName("MsgHeading")
        $headBox.Text = $Heading
        $headBox.Foreground = $bc.ConvertFromString($headColor)
        $win.FindName("MsgText").Text = $Text
        if ([string]::IsNullOrWhiteSpace($Text)) { $win.FindName("MsgScroll").Visibility = [System.Windows.Visibility]::Collapsed }

        $ok = $win.FindName("BtnMsgOk"); $cancel = $win.FindName("BtnMsgCancel")
        $ok.Content = $OkText
        switch ($Kind) {
            "Danger"   { $ok.Background = $bc.ConvertFromString("#2A1215"); $ok.BorderBrush = $bc.ConvertFromString("#DC2626"); $ok.Foreground = $bc.ConvertFromString("#F87171") }
            "Question" { $ok.Background = $bc.ConvertFromString("#1D4ED8"); $ok.BorderBrush = $bc.ConvertFromString("#2563EB"); $ok.Foreground = $bc.ConvertFromString("#FFFFFF") }
        }
        if ($CancelText) {
            $cancel.Content = $CancelText
            $cancel.IsCancel = $true
            if ($Kind -eq "Danger") { $cancel.IsDefault = $true } else { $ok.IsDefault = $true }
        } else {
            $cancel.Visibility = [System.Windows.Visibility]::Collapsed
            $ok.IsDefault = $true; $ok.IsCancel = $true
        }
        $state = [PSCustomObject]@{ Ok = $false }
        $ok.Add_Click({ $state.Ok = $true; $win.Close() })
        $cancel.Add_Click({ $win.Close() })
        [void]$win.ShowDialog()
        return [bool]$state.Ok
    } catch {
        Write-DiagnosticSkip -Source "UI" -Context "Show ZeroHook dialog" -Target $Title -ErrorRecord $_
        $body = if ($Text) { "$Heading`n`n$Text" } else { $Heading }
        $buttons = if ($CancelText) { [System.Windows.MessageBoxButton]::OKCancel } else { [System.Windows.MessageBoxButton]::OK }
        $icon = switch ($Kind) { "Question" { "Question" } "Warning" { "Warning" } "Error" { "Error" } "Danger" { "Warning" } default { "Information" } }
        return ([System.Windows.MessageBox]::Show($body, $Title, $buttons, [System.Windows.MessageBoxImage]$icon) -eq [System.Windows.MessageBoxResult]::OK)
    }
}

# Switches debug mode on (for $DebugModeHours hours) or off without restarting ZeroHook
function Invoke-ToggleDebugMode {
    try {
        if ($Script:DebugEnabled -and $Script:DebugSource -ne "switch") {
            Write-DiagnosticLog -Level "INFO" -Source "DEBUG" -Message "Debug mode switched off by user." -ForceTrim
            Set-DebugFlag
        } elseif ($Script:DebugEnabled) {
            [void](Show-ZeroHookMessage -Title "Debug Mode" -Heading "Debug Mode stays on" -Text "This session was started with -DebugLog, so debug logging stays on until ZeroHook is closed.")
            return
        } else {
            Set-DebugFlag -Enable
            $envNow = Get-EnvironmentSummary
            Write-DiagnosticLog -Level "INFO" -Source "DEBUG" -Message "Debug mode switched on by user: $(Get-DebugStateText). Applies to this session, new sessions and the Auto-Run task." -ForceTrim
            Write-DiagnosticLog -Level "DEBUG" -Source "ENV" -Message "OS=$($envNow.OsInfo) ($($envNow.Arch)) | PS=$($envNow.PsVer) | Culture=$($envNow.Culture) | Admin=$($envNow.IsAdmin) | Exe=$($envNow.ExePath) | Script=$($envNow.ScriptPath) | WorkingSet=$($envNow.WorkingSet)"
            # Collect the detailed scan output right away, so a report copied now already contains it
            Update-Dashboard -Filter "NONE" -RefreshStore
            Add-Log -Badge "[DEBUG MODE ON] " -Message "Detailed logging is on until $($Script:DebugExpiresUtc.ToLocalTime().ToString('yyyy-MM-dd HH:mm')). Reproduce the problem, then click Save Report." -BadgeColor "Yellow" -NoDiag
        }
        Update-DebugModeButton
    } catch {
        $errCtx = Write-DiagnosticError -Source "DEBUG" -Context "Toggle debug mode" -Target $DebugFlagFile -ErrorRecord $_ -ForceTrim
        [void](Show-ZeroHookMessage -Title "ZeroHook error" -Kind Error -Heading "Could not change Debug Mode" -Text $errCtx)
    }
}

function Update-DebugModeButton {
    if (-not $BtnDebugMode) { return }
    $conv = [System.Windows.Media.BrushConverter]::new()
    if ($Script:DebugEnabled) {
        $BtnDebugMode.Content = if ($Script:DebugSource -eq "switch") { "Debug: ON (-DebugLog)" } else { "Debug: ON until $($Script:DebugExpiresUtc.ToLocalTime().ToString('HH:mm'))" }
        $BtnDebugMode.Background = $conv.ConvertFromString("#2A2410")
        $BtnDebugMode.ToolTip = "Detailed logging is on for this session, new sessions and the Auto-Run task. Click to switch it off."
    } else {
        $BtnDebugMode.Content = "Debug Mode"
        $BtnDebugMode.Background = $conv.ConvertFromString("#202024")
        $BtnDebugMode.ToolTip = "Turn on detailed logging for $DebugModeHours hours (also used by the Auto-Run task). No restart needed."
    }
    # The menu is closed most of the time, so the Diagnostics button shows when debug mode is on
    if ($BtnDiagnostics) {
        $arrow = [string][char]0x25BE
        $BtnDiagnostics.Content = if ($Script:DebugEnabled) { "Diagnostics (debug on) $arrow" } else { "Diagnostics $arrow" }
        $BtnDiagnostics.Foreground = $conv.ConvertFromString($(if ($Script:DebugEnabled) { "#FACC15" } else { "#E4E4E7" }))
        $BtnDiagnostics.Background = $conv.ConvertFromString($(if ($Script:DebugEnabled) { "#2A2410" } else { "#202024" }))
    }
}

function Get-SavedExclusions {
    $targetDir = if ($UserConfigDir) { $UserConfigDir } else { Join-Path $env:LOCALAPPDATA "ZeroHook" }
    $targetPath = if ($ExclusionsFile) { $ExclusionsFile } else { Join-Path $targetDir "exclusions.json" }
    $sharedPath = if ($SharedExclusionsFile) { $SharedExclusionsFile } else { Join-Path "$env:ProgramData\ZeroHook" "exclusions.json" }
    $isSystemContext = ($env:USERNAME -eq "SYSTEM") -or ([System.Security.Principal.WindowsIdentity]::GetCurrent().IsSystem)

    $candidatePaths = [System.Collections.Generic.List[string]]::new()
    if ($AutoBlock -or $isSystemContext) {
        if ($sharedPath) { [void]$candidatePaths.Add($sharedPath) }
        if ($targetPath -and ($targetPath -ne $sharedPath)) { [void]$candidatePaths.Add($targetPath) }
    } else {
        if ($targetPath) { [void]$candidatePaths.Add($targetPath) }
        if ($sharedPath -and ($sharedPath -ne $targetPath)) { [void]$candidatePaths.Add($sharedPath) }
    }
    foreach ($legacyPath in @($RoamingExclusionsFile, $LegacyExclusionsFile)) {
        if ($legacyPath -and -not $candidatePaths.Contains($legacyPath)) {
            [void]$candidatePaths.Add($legacyPath)
        }
    }

    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    foreach ($candPath in $candidatePaths) {
        if (-not (Test-Path -LiteralPath $candPath)) { continue }
        try {
            $rawText = [System.IO.File]::ReadAllText($candPath, $utf8NoBom)
            if (-not [string]::IsNullOrWhiteSpace($rawText)) {
                $parsed = ConvertFrom-Json -InputObject $rawText
                $ids = @($parsed | ForEach-Object { [string]$_ } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                if (-not $isSystemContext) {
                    if ($candPath -ne $targetPath -and -not (Test-Path -LiteralPath $targetPath)) {
                        try {
                            if (-not (Test-Path -LiteralPath $targetDir)) { [System.IO.Directory]::CreateDirectory($targetDir) | Out-Null }
                            [System.IO.File]::WriteAllText($targetPath, $rawText, $utf8NoBom)
                        } catch { Write-DiagnosticSkip -Source "EXCLUSIONS" -Context "Copy exclusions to user folder" -Target $targetPath -ErrorRecord $_ }
                    }
                    if ($sharedPath -and -not (Test-Path -LiteralPath $sharedPath)) {
                        try {
                            $sharedDir = Split-Path -Parent $sharedPath
                            if (-not (Test-Path -LiteralPath $sharedDir)) { [System.IO.Directory]::CreateDirectory($sharedDir) | Out-Null }
                            [System.IO.File]::WriteAllText($sharedPath, $rawText, $utf8NoBom)
                        } catch { Write-DiagnosticSkip -Source "EXCLUSIONS" -Context "Mirror exclusions to ProgramData" -Target $sharedPath -ErrorRecord $_ }
                    }
                }
                Write-DiagnosticLog -Level "DEBUG" -Source "EXCLUSIONS" -Message "Loaded $($ids.Count) exclusion(s) from $(Hide-Username $candPath)."
                Log-ExclusionsOnce -ExcludedIds $ids
                return $ids
            }
        } catch {
            [void](Write-DiagnosticError -Source "EXCLUSIONS" -Context "Read exclusions.json" -Target $candPath -ErrorRecord $_ -ForceTrim)
        }
    }
    Log-ExclusionsOnce -ExcludedIds @()
    return @()
}

function Save-Exclusions {
    param([string[]]$Ids)
    $targetDir = if ($UserConfigDir) { $UserConfigDir } else { Join-Path $env:LOCALAPPDATA "ZeroHook" }
    $targetFile = if ($ExclusionsFile) { $ExclusionsFile } else { Join-Path $targetDir "exclusions.json" }
    $sharedFile = if ($SharedExclusionsFile) { $SharedExclusionsFile } else { Join-Path "$env:ProgramData\ZeroHook" "exclusions.json" }

    try {
        if (-not (Test-Path -LiteralPath $targetDir)) {
            [System.IO.Directory]::CreateDirectory($targetDir) | Out-Null
        }

        $cleanIds = @(
            $Ids |
                ForEach-Object { [string]$_ } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                Select-Object -Unique
        )

        if ($cleanIds.Count -eq 0) {
            $json = "[]"
        } else {
            $json = ConvertTo-Json -InputObject @($cleanIds) -Compress
            if (-not $json.StartsWith("[")) {
                $json = "[$json]"
            }
        }

        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($targetFile, $json, $utf8NoBom)

        $sharedSynced = $false
        try {
            $sharedDir = Split-Path -Parent $sharedFile
            Protect-AdminDirectory -Path $sharedDir -Recurse
            [System.IO.File]::WriteAllText($sharedFile, $json, $utf8NoBom)
            $sharedSynced = $true
        } catch {
            [void](Write-DiagnosticError -Source "EXCLUSIONS" -Context "Mirror exclusions.json to ProgramData" -Target $sharedFile -ErrorRecord $_ -ForceTrim)
        }

        $exSummary = Get-ExclusionsDiagnosticSummary -ExcludedIds $cleanIds
        Write-DiagnosticLog -Level "INFO" -Source "EXCLUSIONS" -Message "Saved $($cleanIds.Count) exclusion(s) to $(Hide-Username $targetFile) (SharedSynced=$sharedSynced) | $($exSummary.Summary)." -ForceTrim
    } catch {
        [void](Write-DiagnosticError -Source "EXCLUSIONS" -Context "Save exclusions.json" -Target $targetFile -ErrorRecord $_ -ForceTrim)
        try {
            [void](Show-ZeroHookMessage -Title "ZeroHook error" -Kind Error -Heading "Could not save your Exclusions List" `
                -Text "ZeroHook could not write to:`n$targetFile`n`n$($_.Exception.Message)")
        } catch { Write-DiagnosticSkip -Source "EXCLUSIONS" -Context "Show save error dialog" -Target "MessageBox" -ErrorRecord $_ }
    }
}

# Exclusion IDs contain full paths, and several apps put their version number in the folder name.
# Comparing with those segments wildcarded keeps an exclusion valid after the app updates.
function Get-ExclusionKey {
    param([string]$Id)
    if ([string]::IsNullOrWhiteSpace($Id)) { return "" }
    $key = ($Id.Trim() -replace '/', '\').ToLowerInvariant()
    if ($key.StartsWith("dll|")) {
        $key = $key -replace '\\app-\d+(\.\d+)+\\', '\app-*\'
        $key = $key -replace '\\\d+(\.\d+){2,}(-\d+)?\\', '\*\'
        $key = $key -replace '\\discord_hook\\[0-9a-f]{8,}\\', '\discord_hook\*\'
    }
    return $key
}

function Test-ItemExcluded {
    param(
        [string]$Id,
        [string[]]$ExcludedIds
    )
    if ([string]::IsNullOrWhiteSpace($Id) -or -not $ExcludedIds) { return $false }
    $key = Get-ExclusionKey $Id
    foreach ($ex in $ExcludedIds) {
        if ((Get-ExclusionKey $ex) -eq $key) { return $true }
    }
    return $false
}

# A ZeroHook block: a deny for Everyone, or for INTERACTIVE (used for NVIDIA's telemetry library, see below)
function Test-IsEveryoneDenyRule {
    param($Rule, [switch]$EveryoneOnly)
    if ($Rule.AccessControlType -ne "Deny") { return $false }
    try {
        $Sid = $Rule.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier])
        if ($EveryoneOnly) { return ($Sid.Value -eq "S-1-1-0") }
        return ($Sid.Value -in @("S-1-1-0", "S-1-5-4"))
    } catch { return $false }
}

# NVIDIA's LocalSystem Container service loads the telemetry library too, and crash-loops (events 7031/7023 every
# few seconds) when it can't. So the telemetry library is denied only to INTERACTIVE: games can't load it,
# NVIDIA's services still can. Sets that block, replacing an Everyone block from 1.1.6.
function Set-InteractiveOnlyBlock {
    param([string]$Path)
    $acl = Get-Acl -LiteralPath $Path
    foreach ($rule in @($acl.Access)) {
        if (Test-IsEveryoneDenyRule $rule -EveryoneOnly) { [void]$acl.RemoveAccessRule($rule) }
    }
    $acl.SetAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($InteractiveSID, "ReadAndExecute", "Deny")))
    Set-Acl -LiteralPath $Path -AclObject $acl
}

# 1.1.6 blocked NVIDIA's telemetry library for Everyone, which crashes NVIDIA's container service. Run at
# launch and at the start of Auto-Run: turns such blocks into INTERACTIVE-only blocks.
function Repair-NvTelemetryBlocks {
    $fixed = 0
    $dir = "$env:ProgramFiles\NVIDIA Corporation\NvTelemetry"
    foreach ($n in @("NvTelemetryAPI64.dll", "NvTelemetryAPI32.dll", "NvTelemetryBridge64.dll", "NvTelemetryBridge32.dll")) {
        $p = Join-Path $dir $n
        if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { continue }
        try {
            $acl = Get-Acl -LiteralPath $p -ErrorAction Stop
            if (@($acl.Access | Where-Object { Test-IsEveryoneDenyRule $_ -EveryoneOnly }).Count) {
                Set-InteractiveOnlyBlock -Path $p
                $fixed++
                Write-DiagnosticLog -Level "INFO" -Source "NVIDIA" -Message "NVIDIA telemetry block changed to games only (NVIDIA's services can load it again): $p" -ForceTrim
            }
        } catch { [void](Write-DiagnosticError -Source "NVIDIA" -Context "Change NVIDIA telemetry block" -Target $p -ErrorRecord $_) }
    }
    return $fixed
}

function Get-RunningLaunchers {
    return @(Get-Process -Name $LauncherProcesses -ErrorAction SilentlyContinue)
}

function Get-OverlayDLLs {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    Update-SearchPaths
    $Found = [System.Collections.Generic.List[object]]::new()
    $seenFull = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $sys32Path = Normalize-StorePath "$env:SystemRoot\System32"
    $sysWow64Path = Normalize-StorePath "$env:SystemRoot\SysWOW64"
    $targetNameSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($td in $TargetDLLs) { [void]$targetNameSet.Add($td) }

    $addFile = {
        param($fileObj)
        if ($fileObj -and $seenFull.Add($fileObj.FullName)) {
            [void]$Found.Add($fileObj)
        }
    }

    $Script:ScanSkippedDirs = 0
    foreach ($BasePath in $Script:SearchPaths) {
        $normBase = Normalize-StorePath $BasePath
        if (-not $normBase -or ($normBase -match '(?i)[\\/]WindowsApps([\\/]|$)')) { continue }
        if (-not (Test-Path -LiteralPath $normBase)) {
            Write-DiagnosticLog -Level "DEBUG" -Source "SCAN" -Message "Search path not present: $normBase"
            continue
        }
        $foundBefore = $Found.Count
        $skippedBefore = $Script:ScanSkippedDirs

        # System32 / SysWOW64 are never searched recursively: only check the known NVIDIA and AMD files
        if (($normBase -ieq $sys32Path) -or ($normBase -ieq $sysWow64Path)) {
            foreach ($name in @("nvspcap64.dll", "amddvr64.dll")) {
                $candidate = Join-Path $sys32Path $name
                if (Test-Path -LiteralPath $candidate) {
                    & $addFile (Get-Item -LiteralPath $candidate -ErrorAction SilentlyContinue)
                }
            }
            if (Test-Path -LiteralPath $sysWow64Path) {
                $nv32 = Join-Path $sysWow64Path "nvspcap.dll"
                if (Test-Path -LiteralPath $nv32) {
                    & $addFile (Get-Item -LiteralPath $nv32 -ErrorAction SilentlyContinue)
                }
            }
        } elseif ((Split-Path -Leaf $normBase) -ieq "Steam" -or $normBase -like "*\Steam") {
            foreach ($f in (Get-ChildItem -LiteralPath $normBase -File -ErrorAction SilentlyContinue)) {
                if ($targetNameSet.Contains($f.Name)) { & $addFile $f }
            }
            $steamBin = Join-Path $normBase "bin"
            if (Test-Path -LiteralPath $steamBin) {
                foreach ($f in (Find-TargetFiles -Root $steamBin -Names $targetNameSet)) { & $addFile $f }
            }
        } else {
            foreach ($f in (Find-TargetFiles -Root $normBase -Names $targetNameSet)) { & $addFile $f }
        }
        Write-DiagnosticLog -Level "DEBUG" -Source "SCAN" -Message "Searched $normBase | NewDLLs=$($Found.Count - $foundBefore) | UnreadableFolders=$($Script:ScanSkippedDirs - $skippedBefore)"
    }

    # Renamed RTSS hook libraries (RTSS 7.3.7+), found by Update-SearchPaths
    foreach ($extra in @($Script:RtssExtraHookPaths)) {
        if ($extra -and (Test-Path -LiteralPath $extra -PathType Leaf)) {
            & $addFile (Get-Item -LiteralPath $extra -ErrorAction SilentlyContinue)
            Write-DiagnosticLog -Level "DEBUG" -Source "SCAN" -Message "Renamed RTSS hook: $extra"
        }
    }

    # AMD's overlay hook: System32 / SysWOW64 copies and the copies in the AMD display driver's DriverStore folders.
    # Only looked for once 'AMD overlay' has been ticked (to block them, or to find copies to put back after unticking).
    $amdOvlOn = [bool](Get-BlockAmdOverlay)
    if ($amdOvlOn -or (Test-AmdOverlayEverSet)) {
    foreach ($amdHook in @("$sys32Path\amdihk64.dll", "$sysWow64Path\amdihk32.dll")) {
        if ($amdHook -and (Test-Path -LiteralPath $amdHook -PathType Leaf)) { & $addFile (Get-Item -LiteralPath $amdHook -ErrorAction SilentlyContinue) }
    }
    $repo = "$env:SystemRoot\System32\DriverStore\FileRepository"
    foreach ($drvDir in @(Get-ChildItem -LiteralPath $repo -Directory -Filter "u*.inf_amd64_*" -ErrorAction SilentlyContinue)) {
        foreach ($f in @(Get-ChildItem -LiteralPath $drvDir.FullName -Recurse -Depth 1 -File -Filter "amdihk*.dll" -ErrorAction SilentlyContinue)) {
            if ($f.Name -in @("amdihk64.dll", "amdihk32.dll")) { & $addFile $f }
        }
    }
    }
    # NVIDIA's telemetry library, only looked for once 'NVIDIA telemetry' has been ticked
    $nvTelOn = [bool](Get-BlockNvTelemetry)
    if ($nvTelOn -or (Test-NvTelemetryEverSet)) {
        $nvTelDir = "$env:ProgramFiles\NVIDIA Corporation\NvTelemetry"
        foreach ($n in @("NvTelemetryAPI64.dll", "NvTelemetryAPI32.dll", "NvTelemetryBridge64.dll", "NvTelemetryBridge32.dll")) {
            $cand = Join-Path $nvTelDir $n
            if (Test-Path -LiteralPath $cand -PathType Leaf) { & $addFile (Get-Item -LiteralPath $cand -ErrorAction SilentlyContinue) }
        }
    }

    # RTX Dynamic Vibrance plugins from the driver's NGX updates, only looked for once its option has been ticked
    $deepDvcOn = [bool](Get-BlockDeepDvc)
    if ($deepDvcOn -or (Test-DeepDvcEverSet)) {
        $ngxModels = Join-Path $env:ProgramData "NVIDIA\NGX\models"
        foreach ($dvcDir in @(Get-ChildItem -LiteralPath $ngxModels -Directory -Filter "sl_deepdvc_*" -ErrorAction SilentlyContinue)) {
            foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $dvcDir.FullName "versions") -Recurse -Depth 2 -File -Filter "*.dll" -ErrorAction SilentlyContinue)) { & $addFile $f }
        }
        # ... and the copies games ship, found when the option was ticked or on Full Rescan
        foreach ($gp in @(Get-DeepDvcGameFiles)) { & $addFile (Get-Item -LiteralPath $gp -ErrorAction SilentlyContinue) }
    }

    $Results = [System.Collections.Generic.List[object]]::new()
    foreach ($F in $Found) {
        $IsBlocked = $false
        try {
            $Acl = Get-Acl -LiteralPath $F.FullName -ErrorAction Stop
            if ($Acl) {
                foreach ($R in $Acl.Access) {
                    if (Test-IsEveryoneDenyRule $R) { $IsBlocked = $true; break }
                }
            }
        } catch {
            [void](Write-DiagnosticError -Source "SCAN" -Context "Read DLL ACL" -Target $F.FullName -ErrorRecord $_)
        }
        # With 'AMD overlay' unticked, only blocked copies are listed (so they can be put back); others are not counted
        if (-not $IsBlocked -and -not $amdOvlOn -and (Test-IsAmdOverlayItem $F.Name)) { continue }
        if (-not $IsBlocked -and -not $nvTelOn -and (Test-IsNvTelemetryItem $F.Name)) { continue }
        if (-not $IsBlocked -and -not $deepDvcOn -and (Test-IsDeepDvcItem $F.FullName)) { continue }
        [void]$Results.Add([PSCustomObject]@{ Name = $F.Name; FullName = $F.FullName; IsBlocked = $IsBlocked })
        Write-DiagnosticLog -Level "DEBUG" -Source "SCAN" -Message "DLL $($F.Name) | Blocked=$IsBlocked | Size=$($F.Length) | Modified=$($F.LastWriteTime.ToString('yyyy-MM-dd')) | $($F.FullName)"
    }
    $sw.Stop()
    Write-DiagnosticLog -Level "DEBUG" -Source "SCAN" -Message "Get-OverlayDLLs completed in $($sw.ElapsedMilliseconds)ms | Found=$($Results.Count) | UnreadableFolders=$($Script:ScanSkippedDirs)"
    # Reported once per change, not on every dashboard refresh
    if ($Script:ScanSkippedDirs -gt 0 -and $Script:ScanSkippedDirs -ne $Script:LastSkippedDirsReported) {
        $Script:LastSkippedDirsReported = $Script:ScanSkippedDirs
        Write-DiagnosticLog -Level "INFO" -Source "SCAN" -Message "$($Script:ScanSkippedDirs) folder(s) could not be read during the DLL search; overlay DLLs inside them would be missed. Turn on Debug Mode to log which folders."
    }
    return $Results.ToArray()
}

function Read-ZeroHookSettings {
    foreach ($path in @($SettingsFile, $SharedSettingsFile)) {
        if (-not $path -or -not (Test-Path -LiteralPath $path)) { continue }
        try {
            $obj = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop
            if ($obj) { return $obj }
        } catch { Write-DiagnosticSkip -Source "SETTINGS" -Context "Read settings" -Target $path -ErrorRecord $_ }
    }
    return $null
}

# Whether Steam Fossilize DLLs and Vulkan layers are blocked. Read at most every 10 seconds (the Live tab asks often).
function Get-BlockSteamFossilize {
    if ($Script:FossilizeSettingCache -and ([DateTime]::UtcNow - $Script:FossilizeSettingCache.Time).TotalSeconds -lt 10) {
        return $Script:FossilizeSettingCache.Value
    }
    $value = [bool]$DefaultBlockSteamFossilize
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['BlockSteamFossilize']) { $value = [bool]$s.BlockSteamFossilize }
    $Script:FossilizeSettingCache = [PSCustomObject]@{ Value = $value; Time = [DateTime]::UtcNow }
    return $value
}

# Writes one value into settings.json, keeping the others
function Save-ZeroHookSetting {
    param([string]$Name, $Value)
    $h = [ordered]@{}
    $s = Read-ZeroHookSettings
    if ($s) { foreach ($prop in $s.PSObject.Properties) { $h[$prop.Name] = $prop.Value } }
    $h[$Name] = $Value
    $json = [PSCustomObject]$h | ConvertTo-Json -Compress
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $dir = Split-Path $SettingsFile -Parent
    if (-not (Test-Path -LiteralPath $dir)) { [void][System.IO.Directory]::CreateDirectory($dir) }
    [System.IO.File]::WriteAllText($SettingsFile, $json, $utf8NoBom)
    # Copy next to the installed script, as with exclusions; not fatal if ProgramData is not writable
    try {
        if (Test-Path -LiteralPath (Split-Path $SharedSettingsFile -Parent)) { [System.IO.File]::WriteAllText($SharedSettingsFile, $json, $utf8NoBom) }
    } catch { Write-DiagnosticSkip -Source "SETTINGS" -Context "Write shared settings" -Target $SharedSettingsFile -ErrorRecord $_ }
}

function Set-BlockSteamFossilize {
    param([bool]$Enabled)
    Save-ZeroHookSetting -Name 'BlockSteamFossilize' -Value $Enabled
    $Script:FossilizeSettingCache = [PSCustomObject]@{ Value = $Enabled; Time = [DateTime]::UtcNow }
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Block Steam Fossilize set to $Enabled." -ForceTrim
}

# Whether Claude's and ChatGPT's background services are set to Manual. Cached for 10 seconds.
function Get-BlockAiServices {
    if ($Script:AiServicesSettingCache -and ([DateTime]::UtcNow - $Script:AiServicesSettingCache.Time).TotalSeconds -lt 10) {
        return $Script:AiServicesSettingCache.Value
    }
    $value = [bool]$DefaultBlockAiServices
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['BlockAiServices']) { $value = [bool]$s.BlockAiServices }
    $Script:AiServicesSettingCache = [PSCustomObject]@{ Value = $value; Time = [DateTime]::UtcNow }
    return $value
}

function Set-BlockAiServices {
    param([bool]$Enabled)
    Save-ZeroHookSetting -Name 'BlockAiServices' -Value $Enabled
    $Script:AiServicesSettingCache = [PSCustomObject]@{ Value = $Enabled; Time = [DateTime]::UtcNow }
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Block AI assistant services set to $Enabled." -ForceTrim
}

function Test-IsAiService {
    param($Service)
    return ((Get-OptionalCategoryKey -Kind "SVC" -Item $Service) -eq "AI")
}

# Whether background updaters are blocked. Cached for 10 seconds.
function Get-BlockUpdaters {
    if ($Script:UpdatersSettingCache -and ([DateTime]::UtcNow - $Script:UpdatersSettingCache.Time).TotalSeconds -lt 10) {
        return $Script:UpdatersSettingCache.Value
    }
    $value = [bool]$DefaultBlockUpdaters
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['BlockUpdaters']) { $value = [bool]$s.BlockUpdaters }
    $Script:UpdatersSettingCache = [PSCustomObject]@{ Value = $value; Time = [DateTime]::UtcNow }
    return $value
}

function Set-BlockUpdaters {
    param([bool]$Enabled)
    Save-ZeroHookSetting -Name 'BlockUpdaters' -Value $Enabled
    $Script:UpdatersSettingCache = [PSCustomObject]@{ Value = $Enabled; Time = [DateTime]::UtcNow }
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Block background updaters set to $Enabled." -ForceTrim
}

# Block NZXT CAM (opt-in). The first time, the setting follows what earlier versions did on this PC:
# if CAM Service is already set to Manual or Disabled, CAM stays blocked; otherwise it is left running.
function Get-BlockNzxtCam {
    if ($Script:NzxtSettingCache -and ([DateTime]::UtcNow - $Script:NzxtSettingCache.Time).TotalSeconds -lt 10) {
        return $Script:NzxtSettingCache.Value
    }
    $value = [bool]$DefaultBlockNzxtCam
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['BlockNzxtCam']) {
        $value = [bool]$s.BlockNzxtCam
    } else {
        $cam = Get-Service -Name "CAMService" -ErrorAction SilentlyContinue
        if ($cam) {
            $value = ("$($cam.StartType)" -in @("Manual", "Disabled"))
            try { Save-ZeroHookSetting -Name 'BlockNzxtCam' -Value $value } catch { }
            Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Block NZXT CAM set to $value (CAM Service was $($cam.StartType))." -ForceTrim
        }
    }
    $Script:NzxtSettingCache = [PSCustomObject]@{ Value = $value; Time = [DateTime]::UtcNow }
    return $value
}

function Set-BlockNzxtCam {
    param([bool]$Enabled)
    Save-ZeroHookSetting -Name 'BlockNzxtCam' -Value $Enabled
    $Script:NzxtSettingCache = [PSCustomObject]@{ Value = $Enabled; Time = [DateTime]::UtcNow }
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Block NZXT CAM set to $Enabled." -ForceTrim
}

# Block AMD's overlay hook DLLs (opt-in). Cached for 10 seconds.
function Get-BlockAmdOverlay {
    if ($Script:AmdOvlSettingCache -and ([DateTime]::UtcNow - $Script:AmdOvlSettingCache.Time).TotalSeconds -lt 10) {
        return $Script:AmdOvlSettingCache.Value
    }
    $value = [bool]$DefaultBlockAmdOverlay
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['BlockAmdOverlay']) { $value = [bool]$s.BlockAmdOverlay }
    $Script:AmdOvlSettingCache = [PSCustomObject]@{ Value = $value; Time = [DateTime]::UtcNow }
    return $value
}

function Set-BlockAmdOverlay {
    param([bool]$Enabled)
    Save-ZeroHookSetting -Name 'BlockAmdOverlay' -Value $Enabled
    $Script:AmdOvlSettingCache = [PSCustomObject]@{ Value = $Enabled; Time = [DateTime]::UtcNow }
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Block AMD overlay set to $Enabled." -ForceTrim
}

# Block NVIDIA's telemetry DLLs in games (opt-in). Cached for 10 seconds.
function Get-BlockNvTelemetry {
    if ($Script:NvTelSettingCache -and ([DateTime]::UtcNow - $Script:NvTelSettingCache.Time).TotalSeconds -lt 10) {
        return $Script:NvTelSettingCache.Value
    }
    $value = [bool]$DefaultBlockNvTelemetry
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['BlockNvTelemetry']) { $value = [bool]$s.BlockNvTelemetry }
    $Script:NvTelSettingCache = [PSCustomObject]@{ Value = $value; Time = [DateTime]::UtcNow }
    return $value
}

function Set-BlockNvTelemetry {
    param([bool]$Enabled)
    Save-ZeroHookSetting -Name 'BlockNvTelemetry' -Value $Enabled
    $Script:NvTelSettingCache = [PSCustomObject]@{ Value = $Enabled; Time = [DateTime]::UtcNow }
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Block NVIDIA telemetry set to $Enabled." -ForceTrim
}

function Test-NvTelemetryEverSet {
    $s = Read-ZeroHookSettings
    return [bool]($s -and $s.PSObject.Properties['BlockNvTelemetry'])
}

# Block RTX Dynamic Vibrance (opt-in). Cached for 10 seconds.
function Get-BlockDeepDvc {
    if ($Script:DeepDvcSettingCache -and ([DateTime]::UtcNow - $Script:DeepDvcSettingCache.Time).TotalSeconds -lt 10) {
        return $Script:DeepDvcSettingCache.Value
    }
    $value = [bool]$DefaultBlockDeepDvc
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['BlockDeepDvc']) { $value = [bool]$s.BlockDeepDvc }
    $Script:DeepDvcSettingCache = [PSCustomObject]@{ Value = $value; Time = [DateTime]::UtcNow }
    return $value
}

function Set-BlockDeepDvc {
    param([bool]$Enabled)
    Save-ZeroHookSetting -Name 'BlockDeepDvc' -Value $Enabled
    $Script:DeepDvcSettingCache = [PSCustomObject]@{ Value = $Enabled; Time = [DateTime]::UtcNow }
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Block RTX Dynamic Vibrance set to $Enabled." -ForceTrim
}

function Test-DeepDvcEverSet {
    $s = Read-ZeroHookSettings
    return [bool]($s -and $s.PSObject.Properties['BlockDeepDvc'])
}

# The driver's copies have generic names (1B0_E658703.dll), so they are recognised by their folder; games that
# use Streamline also ship their own sl.deepdvc.dll, which Streamline loads when the driver's copy is blocked
function Test-IsDeepDvcItem {
    param([string]$Text)
    return (-not [string]::IsNullOrWhiteSpace($Text)) -and ($Text -match '(?i)\\NGX\\models\\sl_deepdvc_[^\\]*\\|(^|\\)sl\.deepdvc\.dll$')
}

# Finds the sl.deepdvc.dll copies in installed games' folders (slow on big libraries, so only when the option is
# ticked or on Full Rescan) and remembers them, so scans and Auto-Run don't search the games again.
function Update-DeepDvcGameFiles {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    if (-not $Script:StoreScanCompleted) { if ((Import-StoreGamesCache) -lt 0) { [void](Get-InstalledStoreGames) } }
    $found = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $games = @($Script:DetectedStoreGames | Where-Object { $_ -and $_.InstallPath -and (Test-Path -LiteralPath $_.InstallPath -PathType Container) })
    # Find-TargetFiles skips steamapps (where Steam games live), so this walks the game folders itself
    Set-UiProgressTotal $games.Count
    $gi = 0
    foreach ($g in $games) {
        Step-UiProgress "Looking for RTX Dynamic Vibrance in $(if ($g.Name) { $g.Name } else { Split-Path $g.InstallPath -Leaf })" -Done $gi
        $gi++
        $stack = New-Object System.Collections.Stack
        $stack.Push(@((New-Object System.IO.DirectoryInfo($g.InstallPath)), 0))
        while ($stack.Count -gt 0) {
            $dir, $depth = $stack.Pop()
            try {
                foreach ($file in $dir.EnumerateFiles("sl.deepdvc.dll")) { [void]$found.Add($file.FullName) }
                if ($depth -ge 16) { continue }
                foreach ($sub in $dir.EnumerateDirectories()) {
                    if (($sub.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
                    $stack.Push(@($sub, ($depth + 1)))
                }
            } catch { }
        }
    }
    $list = @($found | Sort-Object)
    Save-ZeroHookSetting -Name 'DeepDvcGameFiles' -Value $list
    Write-DiagnosticLog -Level "INFO" -Source "NVIDIA" -Message "Searched $($games.Count) installed game(s) for sl.deepdvc.dll in $($sw.ElapsedMilliseconds)ms: $($list.Count) found." -ForceTrim
    return $list
}

function Get-DeepDvcGameFiles {
    $s = Read-ZeroHookSettings
    if (-not ($s -and $s.PSObject.Properties['DeepDvcGameFiles'])) { return @() }
    return @(@($s.DeepDvcGameFiles) | Where-Object { $_ -and (Test-Path -LiteralPath "$_" -PathType Leaf) } | ForEach-Object { "$_" })
}

function Test-DeepDvcInstalled {
    return [bool](@(Get-ChildItem -LiteralPath (Join-Path $env:ProgramData "NVIDIA\NGX\models") -Directory -Filter "sl_deepdvc_*" -ErrorAction SilentlyContinue).Count)
}

function Test-IsNvTelemetryItem {
    param([string]$Text)
    return (-not [string]::IsNullOrWhiteSpace($Text)) -and ($Text -match '(?i)nvtelemetry(api|bridge)(32|64)\.dll')
}

# True once the 'AMD overlay' checkbox has been used on this PC
function Test-AmdOverlayEverSet {
    $s = Read-ZeroHookSettings
    return [bool]($s -and $s.PSObject.Properties['BlockAmdOverlay'])
}

function Test-IsAmdOverlayItem {
    param([string]$Text)
    return (-not [string]::IsNullOrWhiteSpace($Text)) -and ($Text -match '(?i)amdihk(32|64)\.dll')
}

# Block AMD Software at startup (opt-in). Cached for 10 seconds.
function Get-BlockAmdSoftware {
    if ($Script:AmdSwSettingCache -and ([DateTime]::UtcNow - $Script:AmdSwSettingCache.Time).TotalSeconds -lt 10) {
        return $Script:AmdSwSettingCache.Value
    }
    $value = [bool]$DefaultBlockAmdSoftware
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['BlockAmdSoftware']) { $value = [bool]$s.BlockAmdSoftware }
    $Script:AmdSwSettingCache = [PSCustomObject]@{ Value = $value; Time = [DateTime]::UtcNow }
    return $value
}

function Set-BlockAmdSoftware {
    param([bool]$Enabled)
    Save-ZeroHookSetting -Name 'BlockAmdSoftware' -Value $Enabled
    $Script:AmdSwSettingCache = [PSCustomObject]@{ Value = $Enabled; Time = [DateTime]::UtcNow }
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Block AMD Software at startup set to $Enabled." -ForceTrim
}

# AMD Software installed: the classic install (Program Files\AMD\CNext) or the Microsoft Store version
function Test-AmdSoftwareInstalled {
    if (Test-Path -LiteralPath "$env:ProgramFiles\AMD\CNext\CNext\RadeonSoftware.exe") { return $true }
    foreach ($root in @(Get-PackagedStartupRoots)) {
        if (@(Get-ChildItem -Path $root -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -like "$AmdSoftwarePackagePrefix*" }).Count) { return $true }
    }
    return [bool](Get-ChildItem -Path "$env:ProgramFiles\WindowsApps" -Directory -Filter "AdvancedMicroDevicesInc-2.AMDRadeonSoftware_*" -ErrorAction SilentlyContinue | Select-Object -First 1)
}

# Which game launchers (keys of $GameLauncherProfiles) may not start with Windows. Cached for 10 seconds.
function Get-BlockedGameLaunchers {
    if ($Script:LaunchersSettingCache -and ([DateTime]::UtcNow - $Script:LaunchersSettingCache.Time).TotalSeconds -lt 10) {
        return @($Script:LaunchersSettingCache.Value)
    }
    $value = @($DefaultBlockedGameLaunchers)
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['BlockedGameLaunchers']) { $value = @($s.BlockedGameLaunchers) }
    elseif ($s -and $s.PSObject.Properties['BlockGameLaunchers'] -and [bool]$s.BlockGameLaunchers) { $value = @($GameLauncherProfiles.Keys) }
    $value = @($value | Where-Object { $GameLauncherProfiles.Contains("$_") })
    $Script:LaunchersSettingCache = [PSCustomObject]@{ Value = $value; Time = [DateTime]::UtcNow }
    return @($value)
}

function Set-BlockedGameLaunchers {
    param([string[]]$Keys)
    $Keys = @($Keys | Where-Object { $GameLauncherProfiles.Contains("$_") })
    Save-ZeroHookSetting -Name 'BlockedGameLaunchers' -Value @($Keys)
    $Script:LaunchersSettingCache = [PSCustomObject]@{ Value = $Keys; Time = [DateTime]::UtcNow }
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Game launchers kept from starting with Windows: $(if ($Keys.Count) { $Keys -join ', ' } else { 'none' })." -ForceTrim
}

# Whether telemetry tasks are blocked. Cached for 10 seconds.
function Get-BlockTelemetry {
    if ($Script:TelemetrySettingCache -and ([DateTime]::UtcNow - $Script:TelemetrySettingCache.Time).TotalSeconds -lt 10) {
        return $Script:TelemetrySettingCache.Value
    }
    $value = [bool]$DefaultBlockTelemetry
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['BlockTelemetry']) { $value = [bool]$s.BlockTelemetry }
    $Script:TelemetrySettingCache = [PSCustomObject]@{ Value = $value; Time = [DateTime]::UtcNow }
    return $value
}

function Set-BlockTelemetry {
    param([bool]$Enabled)
    Save-ZeroHookSetting -Name 'BlockTelemetry' -Value $Enabled
    $Script:TelemetrySettingCache = [PSCustomObject]@{ Value = $Enabled; Time = [DateTime]::UtcNow }
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Block telemetry set to $Enabled." -ForceTrim
}

# Whether Windows extras are blocked. Cached for 10 seconds.
function Get-BlockWindowsExtras {
    if ($Script:WindowsSettingCache -and ([DateTime]::UtcNow - $Script:WindowsSettingCache.Time).TotalSeconds -lt 10) {
        return $Script:WindowsSettingCache.Value
    }
    $value = [bool]$DefaultBlockWindowsExtras
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['BlockWindowsExtras']) { $value = [bool]$s.BlockWindowsExtras }
    $Script:WindowsSettingCache = [PSCustomObject]@{ Value = $value; Time = [DateTime]::UtcNow }
    return $value
}

function Set-BlockWindowsExtras {
    param([bool]$Enabled)
    Save-ZeroHookSetting -Name 'BlockWindowsExtras' -Value $Enabled
    $Script:WindowsSettingCache = [PSCustomObject]@{ Value = $Enabled; Time = [DateTime]::UtcNow }
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Block Windows extras set to $Enabled." -ForceTrim
}

# --- RGB PROTECTOR ---
function Get-RgbProtectorEnabled {
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['RgbProtector']) { return [bool]$s.RgbProtector }
    return [bool]$DefaultRgbProtector
}

function Set-RgbProtectorEnabled {
    param([bool]$Enabled)
    Save-ZeroHookSetting -Name 'RgbProtector' -Value $Enabled
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "RGB protector set to $Enabled." -ForceTrim
}

# Apps ticked in the RGB protector window. Until the user saves a choice, every app is ticked.
function Get-RgbProtectorSelectedKeys {
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['RgbProtectorApps']) { return @($s.RgbProtectorApps | Where-Object { $RgbProtectorProfiles.Contains("$_") }) }
    return @($RgbProtectorProfiles.Keys | Where-Object { -not $RgbProtectorProfiles[$_].DefaultOff })
}


function Get-RgbProtectorWait {
    param([string]$Key)
    $wait = [int]$RgbProtectorProfiles[$Key].Wait
    $s = Read-ZeroHookSettings
    $name = "RgbWait_$Key"
    if ($s -and $s.PSObject.Properties[$name]) { try { $wait = [int]$s.$name } catch { } }
    return [Math]::Max($RgbProtectorMinWait, [Math]::Min($RgbProtectorMaxWait, $wait))
}

# Program path from a service ImagePath or startup command, quoted or not ("C:\Program Files\x\a.exe -arg")
function Get-CommandExePath {
    param([string]$Command)
    if ([string]::IsNullOrWhiteSpace($Command)) { return "" }
    $c = $Command.Trim()
    if ($c -match '^"([^"]+)"') { $c = $Matches[1] }
    elseif ($c -match '^(.+?\.(exe|com|bat|cmd|lnk))(\s|$)') { $c = $Matches[1] }
    else { $c = ($c -split '\s+')[0] }
    if ($c.StartsWith('\\?\')) { $c = $c.Substring(4) }
    return [Environment]::ExpandEnvironmentVariables($c)
}

# Splits a startup command into the program and its arguments
function Split-StartupCommand {
    param([string]$Command)
    $c = "$Command".Trim()
    $exe = Get-CommandExePath $c
    $argText = ""
    if ($c -match '^"[^"]+"\s*(.*)$') { $argText = $Matches[1] }
    elseif ($c -match '^.+?\.(exe|com)(\s+(.*))?$') { $argText = "$($Matches[3])" }
    return [PSCustomObject]@{ Exe = $exe; Args = $argText.Trim() }
}

# The RGB apps ZeroHook knows, with what it found for each: its services, how to start it, and whether it can be used
# Text an RGB app's Match regex is checked against: the target's name, details, command, file and (for tasks) program
function Get-RgbTargetText {
    param($Target)
    $taskExe = if ($Target.Kind -eq "TASK") { @($Target.RawObject.Actions | ForEach-Object { "$($_.Execute)" }) -join " " } else { "" }
    return "$($Target.Id) $($Target.DetailText) $($Target.RawObject.Command) $($Target.RawObject.FullPath) $taskExe"
}

function Get-RgbProtectorApps {
    param($Targets = $null)
    if ($null -eq $Targets) { $Targets = @(Get-BlockTargets -Kinds @("SVC", "RUN", "SHORTCUT", "TASK") -ExcludedIds @(Get-SavedExclusions)) }
    $selected = @(Get-RgbProtectorSelectedKeys)
    foreach ($key in $RgbProtectorProfiles.Keys) {
        $p = $RgbProtectorProfiles[$key]
        $mine = @($Targets | Where-Object { $_.Kind -in @("SVC", "RUN", "SHORTCUT", "TASK") -and ((Get-RgbTargetText $_) -match $p.Match) })
        $services = @($mine | Where-Object { $_.Kind -eq "SVC" -and -not $_.IsExcluded })
        $launch = $null
        if (-not $p.NoLaunch) {
            foreach ($t in @($mine | Where-Object { $_.Kind -eq "RUN" })) {
                $cmd = Split-StartupCommand $t.RawObject.Command
                if ($cmd.Exe -and (Test-Path -LiteralPath $cmd.Exe -PathType Leaf)) { $launch = [PSCustomObject]@{ Exe = $cmd.Exe; Args = $cmd.Args; From = "startup entry" }; break }
            }
            if (-not $launch) {
                foreach ($t in @($mine | Where-Object { $_.Kind -eq "SHORTCUT" -and $_.RawObject.FullPath -like "*.lnk" })) {
                    try {
                        $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut($t.RawObject.FullPath)
                        if ($lnk.TargetPath -and (Test-Path -LiteralPath $lnk.TargetPath -PathType Leaf)) {
                            $launch = [PSCustomObject]@{ Exe = $lnk.TargetPath; Args = "$($lnk.Arguments)"; From = "startup shortcut" }; break
                        }
                    } catch { Write-DiagnosticSkip -Source "RGB" -Context "Read startup shortcut" -Target $t.RawObject.FullPath -ErrorRecord $_ }
                }
            }
            if (-not $launch) {
                # Apps started by a scheduled task (MSI LEDKeeper2, GIGABYTE Control Center): the task's own program and arguments
                foreach ($t in @($mine | Where-Object { $_.Kind -eq "TASK" })) {
                    foreach ($act in @($t.RawObject.Actions)) {
                        $exe = [Environment]::ExpandEnvironmentVariables("$($act.Execute)").Trim('"')
                        if ($exe -and $exe -match '(?i)\.exe$' -and (Test-Path -LiteralPath $exe -PathType Leaf)) {
                            $launch = [PSCustomObject]@{ Exe = $exe; Args = "$($act.Arguments)"; From = "scheduled task" }; break
                        }
                    }
                    if ($launch) { break }
                }
            }
            if (-not $launch) {
                foreach ($exe in @($p.Exes)) {
                    if ($exe -and (Test-Path -LiteralPath $exe -PathType Leaf)) { $launch = [PSCustomObject]@{ Exe = $exe; Args = $p.Args; From = "install folder" }; break }
                }
            }
        }
        $installed = ($services.Count -gt 0) -or ($null -ne $launch)
        [PSCustomObject]@{
            Key = $key; Name = $p.Name; Installed = $installed; Selected = ($selected -contains $key)
            Excluded = [bool](@($mine | Where-Object { $_.IsExcluded }).Count)
            Services = $services; Launch = $launch; Wait = (Get-RgbProtectorWait $key); Profile = $p
        }
    }
}

# iCUE with only CorsairDeviceControlService left (often after uninstalling iCUE) and no iCUE app.
# When SignalRGB is also used, starting that service does nothing for the lighting: SignalRGB controls the
# Corsair devices itself and closes the service right away ("Conflicting Process Closed").
function Test-RgbIcueServiceOnly {
    param($App)
    return ($App -and $App.Key -eq "ICUE" -and -not $App.Launch -and @($App.Services).Count -gt 0)
}
$RgbIcueSkipDetail = "left out: only the Corsair service is installed, not the iCUE app, and SignalRGB (also ticked) controls Corsair devices and closes that service"

# Short status shown next to each app in the RGB protector window
function Get-RgbProtectorAppStatus {
    param($App)
    if (-not $App.Installed) { return "Not found on this PC" }
    if ($App.Excluded) { return "On your Exclusions List, so it already starts with Windows" }
    if (Test-RgbIcueServiceOnly $App) { return "Found: only the Corsair service (CorsairDeviceControlService), not the iCUE app" }
    $parts = @()
    if ($App.Launch) { $parts += "starts $([IO.Path]::GetFileName($App.Launch.Exe))" }
    if ($App.Services.Count) { $parts += "$($App.Services.Count) service(s)" }
    return "Found: " + ($parts -join " + ")
}

# --- STARTING RGB APPS SAFELY ---
# Auto-Run runs as admin, and a program it starts would be admin too. The RGB app's program often comes from
# places any program the user runs can change (the startup entry under HKCU, SignalRGB in LOCALAPPDATA), so
# starting it as admin would let malware get admin at the next sign-in. RGB apps normally start without admin
# (Windows starts them from the startup entry that way), and their services, started by ZeroHook from
# protected locations, do the hardware work. So a program keeps admin rights only when it is installed in
# Program Files (only admins can change it), has the file name ZeroHook expects for that app, and gets only
# plain switches like --startminimized. OpenRGB needs this for RAM and motherboard lighting.
function Test-RgbAppMayRunAsAdmin {
    param($App)
    try {
        $exe = [IO.Path]::GetFullPath("$($App.Launch.Exe)")
        $inProgramFiles = $false
        foreach ($root in @($env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ }) {
            if ($exe.StartsWith($root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { $inProgramFiles = $true }
        }
        $known = @(@($App.Profile.Exes | Where-Object { $_ } | ForEach-Object { [IO.Path]::GetFileName($_) }) + @($App.Profile.Processes | ForEach-Object { "$_.exe" }))
        $plainArgs = $true
        foreach ($token in @("$($App.Launch.Args)" -split '\s+' | Where-Object { $_ })) {
            if ($token -notmatch '^--?[A-Za-z][A-Za-z0-9_-]*$') { $plainArgs = $false }
        }
        return ($inProgramFiles -and ($known -contains [IO.Path]::GetFileName($exe)) -and $plainArgs)
    } catch { return $false }
}

# Starts a program as the signed-in user without admin rights, through a short-lived scheduled task (the
# usual way for an admin process to start something as the normal user). The task is removed once the
# program is running; removing it does not close the program.
function Start-ProcessWithoutAdmin {
    param([string]$FilePath, [string]$Arguments, [string]$WorkingDirectory)
    $taskName = "ZeroHook_StartApp_" + [guid]::NewGuid().ToString("N").Substring(0, 8)
    $actionArgs = @{ Execute = $FilePath }
    if ($Arguments) { $actionArgs.Argument = $Arguments }
    if ($WorkingDirectory) { $actionArgs.WorkingDirectory = $WorkingDirectory }
    $action = New-ScheduledTaskAction @actionArgs
    $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero)
    Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null
    try {
        Start-ScheduledTask -TaskName $taskName -ErrorAction Stop
        # Wait until the task has started the program (up to 5 s)
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        while ($sw.ElapsedMilliseconds -lt 5000) {
            Start-Sleep -Milliseconds 200
            $info = Get-ScheduledTaskInfo -TaskName $taskName -ErrorAction SilentlyContinue
            if ($info -and $info.LastRunTime -and $info.LastRunTime.Year -gt 2000) { break }
        }
        if ($info -and $info.LastTaskResult -notin @(0, 267009, 267011)) {
            throw "Windows could not start $([IO.Path]::GetFileName($FilePath)) without admin rights (task result $($info.LastTaskResult))."
        }
    } finally {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
    }
}

# Starts one RGB app's program the safe way (see above). Returns how it was started, for the log.
function Start-RgbAppProgram {
    param($App, [string]$WorkingDirectory)
    if (Test-RgbAppMayRunAsAdmin $App) {
        $sp = @{ FilePath = $App.Launch.Exe; WorkingDirectory = $WorkingDirectory; WindowStyle = "Minimized"; ErrorAction = "Stop" }
        if ($App.Launch.Args) { $sp.ArgumentList = $App.Launch.Args }
        Start-Process @sp
        return "as admin (installed in Program Files)"
    }
    Start-ProcessWithoutAdmin -FilePath $App.Launch.Exe -Arguments $App.Launch.Args -WorkingDirectory $WorkingDirectory
    return "without admin rights"
}

# Starts the chosen RGB apps, waits while they set the lighting, then closes them and stops their services.
# Runs from Auto-Run (before it blocks) and from 'Test now'. Returns one result per app.
function Invoke-RgbProtectorApply {
    param([string[]]$Keys)
    $results = [System.Collections.Generic.List[object]]::new()
    $apps = @(Get-RgbProtectorApps | Where-Object { $Keys -contains $_.Key -and $_.Installed })
    $withSignalRgb = [bool](@($apps | Where-Object { $_.Key -eq "SIGNALRGB" }).Count)
    $running = @()
    foreach ($app in $apps) {
        if ($withSignalRgb -and (Test-RgbIcueServiceOnly $app)) {
            Write-DiagnosticLog -Level "INFO" -Source "RGB" -Message "$($app.Name): $RgbIcueSkipDetail."
            [void]$results.Add([PSCustomObject]@{ Key = $app.Key; Name = $app.Name; Status = "SKIPPED"; Detail = $RgbIcueSkipDetail })
            continue
        }
        if ($app.Excluded) {
            [void]$results.Add([PSCustomObject]@{ Key = $app.Key; Name = $app.Name; Status = "SKIPPED"; Detail = "it is on the Exclusions List, so it already starts with Windows" })
            continue
        }
        $already = @(Get-Process -Name $app.Profile.Processes -ErrorAction SilentlyContinue)
        if ($already.Count -and $app.Profile.AdoptRunning) {
            # Started by the app's own sign-in task (the first sign-in after ticking it): it has set the lighting, so close it soon
            Write-DiagnosticLog -Level "INFO" -Source "RGB" -Message "$($app.Name) was already running; closing it in 5s."
            $running += [PSCustomObject]@{ App = $app; Services = @(); Folder = $null; Deadline = [DateTime]::UtcNow.AddSeconds(5); Note = "it was already running (started by its own sign-in task), so it was closed" }
            continue
        }
        if ($already.Count) {
            [void]$results.Add([PSCustomObject]@{ Key = $app.Key; Name = $app.Name; Status = "SKIPPED"; Detail = "it is already running, so it was left open" })
            continue
        }
        $started = [System.Collections.Generic.List[string]]::new()
        $folder = $null
        try {
            foreach ($t in $app.Services) {
                $svc = Get-Service -Name $t.RawObject.Name -ErrorAction SilentlyContinue
                if (-not $svc -or "$($svc.Status)" -eq "Running") { continue }
                if ((Get-ServiceStartTypeEffective $t.RawObject) -eq "Disabled") { continue }
                Start-Service -Name $svc.Name -ErrorAction Stop -WarningAction SilentlyContinue
                [void]$started.Add($svc.Name)
            }
            if ($app.Launch) {
                $folder = [IO.Path]::GetDirectoryName($app.Launch.Exe)
                $workDir = $folder
                # Anything else running from this folder is closed later, so never use a shared one (Windows, Program Files, a drive root)
                $shared = @("$env:SystemRoot", "$env:ProgramFiles", "${env:ProgramFiles(x86)}", "$env:LOCALAPPDATA", "$env:LOCALAPPDATA\Programs", "$env:APPDATA") | Where-Object { $_ }
                if ($folder.Length -le 3 -or $folder.StartsWith("$env:SystemRoot", [StringComparison]::OrdinalIgnoreCase) -or (@($shared | Where-Object { $folder.TrimEnd('\') -eq $_.TrimEnd('\') }).Count)) { $folder = $null }
                $how = Start-RgbAppProgram -App $app -WorkingDirectory $workDir
            }
            Write-DiagnosticLog -Level "INFO" -Source "RGB" -Message "Started $($app.Name) (program: $(if ($app.Launch) { Hide-Username ("$($app.Launch.Exe) $($app.Launch.Args)".Trim()) + ", $how" } else { 'none' }); services: $(if ($started.Count) { $started -join ', ' } else { 'none' })). Closing it in $($app.Wait)s."
            $running += [PSCustomObject]@{ App = $app; Services = $started; Folder = $folder; Deadline = [DateTime]::UtcNow.AddSeconds($app.Wait) }
        } catch {
            $errCtx = Write-DiagnosticError -Source "RGB" -Context "Start $($app.Name)" -Target $app.Key -ErrorRecord $_
            [void]$results.Add([PSCustomObject]@{ Key = $app.Key; Name = $app.Name; Status = "FAILED"; Detail = $errCtx })
            # Put back whatever had started
            $running += [PSCustomObject]@{ App = $app; Services = $started; Folder = $folder; Deadline = [DateTime]::UtcNow; Failed = $true }
        }
    }
    foreach ($r in @($running | Sort-Object Deadline)) {
        $left = ($r.Deadline - [DateTime]::UtcNow).TotalMilliseconds
        if ($left -gt 0) { Start-Sleep -Milliseconds ([int]$left) }
        $closed = 0
        # Services first: their recovery settings could restart a helper that was killed while they still ran
        foreach ($name in $r.Services) {
            try { Stop-Service -Name $name -Force -ErrorAction Stop -WarningAction SilentlyContinue }
            catch { [void](Write-DiagnosticError -Source "RGB" -Context "Stop service after applying lighting" -Target $name -ErrorRecord $_) }
        }
        $procs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
            ($r.App.Profile.Processes -contains $_.ProcessName) -or
            ($r.Folder -and $_.Path -and $_.Path.StartsWith($r.Folder + "\", [StringComparison]::OrdinalIgnoreCase))
        })
        foreach ($proc in $procs) {
            try { Stop-Process -Id $proc.Id -Force -ErrorAction Stop; $closed++ }
            catch { Write-DiagnosticSkip -Source "RGB" -Context "Close process after applying lighting" -Target "$($proc.ProcessName) ($($proc.Id))" -ErrorRecord $_ }
        }
        if ($r.PSObject.Properties['Failed']) { continue }
        $detail = if ($r.PSObject.Properties['Note']) { "$($r.Note) ($closed process(es))" } else { "lighting applied, then closed after $($r.App.Wait)s ($closed process(es), $($r.Services.Count) service(s))" }
        Write-DiagnosticLog -Level "INFO" -Source "RGB" -Message "$($r.App.Name): $detail."
        [void]$results.Add([PSCustomObject]@{ Key = $r.App.Key; Name = $r.App.Name; Status = "APPLIED"; Detail = $detail })
    }
    return $results.ToArray()
}

# Windows policy items with their current state
# Real Windows build number. [Environment]::OSVersion can't be trusted here: inside the exe built by PS2EXE
# Windows reports itself as Windows 8 (build 9200), because the exe does not declare Windows 10/11 support.
function Get-WindowsBuildNumber {
    try {
        $b = (Get-ItemProperty -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -Name CurrentBuildNumber -ErrorAction Stop).CurrentBuildNumber
        return [int]$b
    } catch {
        try { return [int](Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).BuildNumber } catch { return [Environment]::OSVersion.Version.Build }
    }
}

function Get-WindowsPolicyItems {
    $build = Get-WindowsBuildNumber
    $protected = @(Get-ProtectedWindowsPolicies)
    foreach ($item in $WindowsPolicyItems) {
        if ($item.PSObject.Properties['MinBuild'] -and $build -lt [int]$item.MinBuild) { continue }
        if ($item.PSObject.Properties['MaxBuild'] -and $build -gt [int]$item.MaxBuild) { continue }
        $cur = $null
        try { $cur = (Get-ItemProperty -LiteralPath $item.Path -Name $item.ValueName -ErrorAction Stop).($item.ValueName) } catch { }
        $blocked = if ($item.Type -eq "MultiAdd") { @($cur) -contains $item.Value } else { ($null -ne $cur) -and ([int]$cur -eq [int]$item.Value) }
        [PSCustomObject]@{
            Id = $item.Id; Name = $item.Name; Path = $item.Path; ValueName = $item.ValueName
            Type = $item.Type; Value = $item.Value; IsBlocked = [bool]$blocked
            # Core items (blocked by Block Everything, no checkbox) have no category
            Category = $(if ($item.PSObject.Properties['Core'] -and $item.Core) { "" } elseif ($item.PSObject.Properties['Category'] -and $item.Category) { [string]$item.Category } else { "WINDOWS" })
            App = $(if ($item.PSObject.Properties['App'] -and $item.App) { [string]$item.App } else { "WINDOWS" })
            IsProtected = (@($protected) -contains "$($item.Id)@$build")
            # Turned off by the user in Windows Settings (the taskbar switch), which works even when the policy can't be set
            OffInSettings = (Test-WindowsSettingUserOff -Id $item.Id)
        }
    }
}

# Some Windows builds refuse writes to a policy key even for administrators (seen with the Widgets
# policy, HKLM\SOFTWARE\Policies\Microsoft\Dsh, on build 26300). Such items are remembered per Windows
# build in the settings file, skipped from then on, and tried again after a Windows update.
$ProtectedSettingPrefix = "PROTECTED_BY_WINDOWS: "

# The user's own switch for the same feature: Settings > Personalisation > Taskbar > Widgets (TaskbarDa = 0),
# or News and interests set to Turn off on Windows 10 (ShellFeedsTaskbarViewMode = 2)
function Test-WindowsSettingUserOff {
    param([string]$Id)
    try {
        switch ($Id) {
            "WidgetsPolicy" {
                $v = (Get-ItemProperty -LiteralPath "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "TaskbarDa" -ErrorAction Stop).TaskbarDa
                return ([int]$v -eq 0)
            }
            "FeedsPolicy" {
                $v = (Get-ItemProperty -LiteralPath "HKCU:\Software\Microsoft\Windows\CurrentVersion\Feeds" -Name "ShellFeedsTaskbarViewMode" -ErrorAction Stop).ShellFeedsTaskbarViewMode
                return ([int]$v -eq 2)
            }
        }
    } catch { }
    return $false
}

function Get-ProtectedWindowsPolicies {
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['ProtectedWindowsPolicies']) { return @($s.ProtectedWindowsPolicies | Where-Object { $_ }) }
    return @()
}

function Add-ProtectedWindowsPolicy {
    param([string]$Id)
    $key = "$Id@$(Get-WindowsBuildNumber)"
    $list = @(Get-ProtectedWindowsPolicies)
    if ($list -contains $key) { return }
    try { Save-ZeroHookSetting -Name "ProtectedWindowsPolicies" -Value @($list + $key) }
    catch { Write-DiagnosticSkip -Source "SETTINGS" -Context "Remember protected Windows setting" -Target $key -ErrorRecord $_ }
}

# True when an error came from a Windows setting that this build does not let anyone change
function Test-ProtectedSettingError {
    param($ErrorRecord)
    return "$($ErrorRecord.Exception.Message)".StartsWith($ProtectedSettingPrefix)
}

function Get-ProtectedSettingMessage {
    param($ErrorRecord)
    return "$($ErrorRecord.Exception.Message)".Substring($ProtectedSettingPrefix.Length)
}

function Set-WindowsPolicyBlocked {
    param($Item)
    try {
        Set-WindowsPolicyValue -Item $Item
    } catch {
        $ex = $_.Exception
        if ($ex -is [System.UnauthorizedAccessException] -or $ex -is [System.Security.SecurityException] -or "$($ex.Message)" -match '(?i)unauthori[sz]ed|access is denied') {
            Add-ProtectedWindowsPolicy -Id $Item.Id
            $where = if ($Item.Id -in @("WidgetsPolicy", "FeedsPolicy")) { "Settings > Personalisation > Taskbar" } else { "Windows Settings" }
            throw "$($ProtectedSettingPrefix)Windows blocks this setting on this build. Turn it off in $where."
        }
        throw
    }
}

function Set-WindowsPolicyValue {
    param($Item)
    # Create the key only when missing: New-Item -Force on an existing registry key wipes its contents
    if (-not (Test-Path -LiteralPath $Item.Path)) { New-Item -Path $Item.Path -Force -ErrorAction Stop | Out-Null }
    if ($Item.Type -eq "MultiAdd") {
        $cur = @()
        try { $cur = @((Get-ItemProperty -LiteralPath $Item.Path -Name $Item.ValueName -ErrorAction Stop).($Item.ValueName)) } catch { }
        if ($cur -contains $Item.Value) { return }
        Set-ItemProperty -LiteralPath $Item.Path -Name $Item.ValueName -Value ([string[]](@($cur | Where-Object { $_ }) + $Item.Value)) -Type MultiString -ErrorAction Stop
    } else {
        Set-ItemProperty -LiteralPath $Item.Path -Name $Item.ValueName -Value ([int]$Item.Value) -Type DWord -ErrorAction Stop
    }
}

# Removes only what ZeroHook added. Returns $true if something changed.
function Restore-WindowsPolicy {
    param($Item)
    if (-not (Test-Path -LiteralPath $Item.Path)) { return $false }
    $cur = $null
    try { $cur = (Get-ItemProperty -LiteralPath $Item.Path -Name $Item.ValueName -ErrorAction Stop).($Item.ValueName) } catch { return $false }
    if ($Item.Type -eq "MultiAdd") {
        $rest = @(@($cur) | Where-Object { $_ -and $_ -ne $Item.Value })
        if ($rest.Count -eq @($cur).Count) { return $false }
        if ($rest.Count -eq 0) { Remove-ItemProperty -LiteralPath $Item.Path -Name $Item.ValueName }
        else { Set-ItemProperty -LiteralPath $Item.Path -Name $Item.ValueName -Value ([string[]]$rest) -Type MultiString }
        return $true
    }
    if ([int]$cur -ne [int]$Item.Value) { return $false }
    Remove-ItemProperty -LiteralPath $Item.Path -Name $Item.ValueName
    return $true
}

# Opt-in services are set to Manual, except Windows extras, which are set to Disabled
function Get-ServiceTargetMode {
    param($Service)
    if ((Get-OptionalCategoryKey -Kind "SVC" -Item $Service) -eq "WINDOWS") { return "Disabled" }
    return "Manual"
}

function Test-ServiceBlocked {
    param($Service)
    $start = Get-ServiceStartTypeEffective $Service
    if ((Get-ServiceTargetMode $Service) -eq "Disabled") { return ($start -eq "Disabled") }
    return ($start -in @("Manual", "Disabled"))
}

function Get-OptionalCategoryEnabled {
    param([string]$Key)
    if ($Key -eq "AI") { return [bool](Get-BlockAiServices) }
    if ($Key -eq "WINDOWS") { return [bool](Get-BlockWindowsExtras) }
    if ($Key -eq "TELEMETRY") { return [bool](Get-BlockTelemetry) }
    if ($Key -eq "UPDATERS") { return [bool](Get-BlockUpdaters) }
    if ($Key -eq "NZXT") { return [bool](Get-BlockNzxtCam) }
    if ($Key -eq "AMDSW") { return [bool](Get-BlockAmdSoftware) }
    if ($Key -like "LAUNCHER_*") { return (@(Get-BlockedGameLaunchers) -contains $Key.Substring(9)) }
    return $false
}

# Which opt-in category (AI, TELEMETRY, UPDATERS, WINDOWS, LAUNCHER_<launcher>) a service, startup entry or task belongs to, or $null.
# Kind is SVC (service object), RUN (startup item with Name and Command), TASK (scheduled task) or REG (Windows policy item).
function Get-OptionalCategoryKey {
    param([string]$Kind, $Item)
    if ($null -eq $Item) { return $null }
    if ($Kind -eq "REG") { return [string]$Item.Category }
    foreach ($key in $OptionalBlockCategories.Keys) {
        $cat = $OptionalBlockCategories[$key]
        if ($Kind -eq "SVC") {
            foreach ($p in $cat.Services) { if ("$($Item.Name)" -like $p) { return $key } }
        } elseif ($Kind -eq "RUN") {
            foreach ($p in $cat.Run) { if ("$($Item.Name)" -like $p -or "$($Item.Command)" -like $p) { return $key } }
        } elseif ($Kind -eq "TASK") {
            $full = "$($Item.TaskPath)$($Item.TaskName)"
            foreach ($p in $cat.Tasks) { if ($full -like $p) { return $key } }
        }
    }
    return $null
}

# True for an opt-in item whose checkbox is unticked (listed, but not blocked or counted)
# Tasks Windows turns back on by itself at every sign-in, even with the setting behind them off: ZeroHook keeps
# turning them off, but shows them in grey ("Windows turns this back on") and doesn't count them as still active.
$WindowsRecurringTaskRegex = '(?i)\\SoftLanding\\[^\\]+\\SoftLandingCreativeManagementTask$'
function Test-WindowsRecurringTask {
    param($Task)
    if ($null -eq $Task) { return $false }
    return ("$($Task.TaskPath)$($Task.TaskName)" -match $WindowsRecurringTaskRegex)
}

function Test-OptionalItemOff {
    param([string]$Kind, $Item)
    $key = Get-OptionalCategoryKey -Kind $Kind -Item $Item
    return ($null -ne $key) -and -not (Get-OptionalCategoryEnabled $key)
}

# SteamFossilizeVulkanLayer(64).dll and its layer manifest
function Test-IsSteamFossilizeItem {
    param([string]$Text)
    return (-not [string]::IsNullOrWhiteSpace($Text)) -and ($Text -match '(?i)steam_?fossilize')
}

function Get-VulkanLayersList {
    $Layers = @()
    foreach ($Key in $VulkanKeys) {
        if (Test-Path $Key) {
            $Properties = Get-ItemProperty -Path $Key
            $Properties.PSObject.Properties | ForEach-Object {
                $Name = $_.Name
                $Val = $_.Value
                if ($Name -notin @("PSPath", "PSParentPath", "PSChildName", "PSDrive", "PSProvider")) {
                    foreach ($Keyword in $BlockedLayerKeywords) {
                        if ($Name -match $Keyword) {
                            $Layers += [PSCustomObject]@{
                                Key        = $Key
                                Name       = $Name
                                App        = (Get-AppGroupName $Name)
                                IsDisabled = ($Val -eq 1)
                            }
                            break
                        }
                    }
                }
            }
        }
    }
    return @($Layers | Sort-Object App, Name)
}

function Get-GameBarStatus {
    $AppCapture = (Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" -Name "AppCaptureEnabled" -ErrorAction SilentlyContinue).AppCaptureEnabled
    $GameDVR = (Get-ItemProperty -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_Enabled" -ErrorAction SilentlyContinue).GameDVR_Enabled
    # Settings > Gaming > Xbox Game Bar > 'Open Xbox Game Bar using this button on a controller' (on when missing)
    $Nexus = (Get-ItemProperty -Path "HKCU:\Software\Microsoft\GameBar" -Name "UseNexusForGameBarEnabled" -ErrorAction SilentlyContinue).UseNexusForGameBarEnabled
    return ($AppCapture -eq 0 -and $GameDVR -eq 0 -and $Nexus -eq 0)
}

function Get-UtilityServices {
    # -IncludeOptional also lists opt-in services (AI assistants, updaters) while their setting is off
    param($AllServices = $null, [switch]$IncludeOptional)
    if ($null -eq $AllServices) { $AllServices = Get-Service -ErrorAction SilentlyContinue }
    $Matched = @()
    foreach ($Svc in $AllServices) {
        if ($Svc.Name -match $NeverBlockRegex -or $Svc.DisplayName -match $NeverBlockRegex) { continue }
        $optKey = Get-OptionalCategoryKey -Kind "SVC" -Item $Svc
        if ($optKey) {
            if ($IncludeOptional -or (Get-OptionalCategoryEnabled $optKey)) { $Matched += $Svc }
            continue
        }
        foreach ($Pattern in $TargetServicePatterns) {
            if ($Svc.Name -like $Pattern -or $Svc.DisplayName -like $Pattern) {
                $Matched += $Svc
                break
            }
        }
    }
    return ($Matched | Sort-Object Name -Unique)
}

function Get-UtilityStartupItems {
    # -IncludeOptional also lists opt-in entries (AI assistants, updaters) while their setting is off
    param([switch]$IncludeOptional)
    $Items = @()
    foreach ($Loc in (Get-EffectiveStartupLocations)) {
        if (Test-Path $Loc.Run) {
            $Props = Get-ItemProperty -Path $Loc.Run
            foreach ($Prop in $Props.PSObject.Properties) {
                if ($Prop.Name -in @("PSPath", "PSParentPath", "PSChildName", "PSDrive", "PSProvider")) { continue }
                $EntryName = [string]$Prop.Name
                $EntryCmd = [string]$Prop.Value
                if ($EntryName -match $NeverBlockRegex -or $EntryCmd -match $NeverBlockRegex) { continue }
                $optKey = Get-OptionalCategoryKey -Kind "RUN" -Item ([PSCustomObject]@{ Name = $EntryName; Command = $EntryCmd })
                $wanted = if ($optKey) { $IncludeOptional -or (Get-OptionalCategoryEnabled $optKey) } else { ($EntryName -match $StartupKeywordRegex -or $EntryCmd -match $StartupKeywordRegex) }
                if ($wanted) {
                    $IsDisabled = $false
                    if (Test-Path $Loc.Approved) {
                        $AppVal = (Get-ItemProperty -Path $Loc.Approved -Name $EntryName -ErrorAction SilentlyContinue).$EntryName
                        if ($AppVal -is [byte[]] -and $AppVal.Length -ge 1 -and (($AppVal[0] -band 1) -eq 1)) { $IsDisabled = $true }
                    }
                    $Items += [PSCustomObject]@{
                        Name = $EntryName; Command = $EntryCmd; RunPath = $Loc.Run; ApprovedPath = $Loc.Approved; IsDisabled = $IsDisabled
                    }
                }
            }
        }
    }
    foreach ($pkg in @(Get-PackagedStartupItems)) {
        $optKey = Get-OptionalCategoryKey -Kind "RUN" -Item $pkg
        if ($optKey -and ($IncludeOptional -or (Get-OptionalCategoryEnabled $optKey))) { $Items += $pkg }
    }
    return $Items
}

# Where Windows keeps the on/off state of Microsoft Store apps' startup tasks (Task Manager > Startup apps).
# Under SYSTEM, each signed-in user's classes hive (HKU\<SID>_Classes).
function Get-PackagedStartupRoots {
    $tail = "Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData"
    $roots = @(Get-UserHiveRoots)
    if ($roots.Count -eq 1 -and $roots[0] -eq "HKCU:") { return @("HKCU:\Software\Classes\$tail") }
    return @($roots | ForEach-Object { "$($_)_Classes\$tail" })
}

# Startup tasks of the Store apps ZeroHook knows (only AMD Software for now), listed as startup entries.
# State: 0 off, 1 turned off by the user, 2 on, 3 off by policy, 4 on by policy. Policy states are left alone.
function Get-PackagedStartupItems {
    $found = @()
    foreach ($root in @(Get-PackagedStartupRoots)) {
        foreach ($pkg in @(Get-ChildItem -Path $root -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -like "$AmdSoftwarePackagePrefix*" })) {
            foreach ($task in @(Get-ChildItem -LiteralPath $pkg.PSPath -ErrorAction SilentlyContinue)) {
                $state = (Get-ItemProperty -LiteralPath $task.PSPath -Name "State" -ErrorAction SilentlyContinue).State
                if ($null -eq $state -or [int]$state -in @(3, 4)) { continue }
                $statePath = "$root\$($pkg.PSChildName)\$($task.PSChildName)"
                $found += [PSCustomObject]@{
                    Name = "AMD Software (Store app startup task $($task.PSChildName))"; Command = "$($pkg.PSChildName)\$($task.PSChildName)"
                    RunPath = $root; ApprovedPath = $statePath; AppxStatePath = $statePath; IsDisabled = ([int]$state -ne 2)
                }
            }
        }
    }
    return $found
}

function Get-UtilityStartupShortcuts {
    $Found = @()
    foreach ($Dir in $StartupFolderPaths) {
        if (Test-Path $Dir) {
            $Files = Get-ChildItem -Path $Dir -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne "desktop.ini" }
            foreach ($File in $Files) {
                if ($File.Name -match $NeverBlockRegex) { continue }
                if ($File.Name -match $StartupKeywordRegex) {
                    $Found += [PSCustomObject]@{ Name = $File.Name; FullPath = $File.FullName; OrigFolder = $Dir; IsDisabled = $false }
                }
            }
        }
    }
    foreach ($Sub in @("User", "Common")) {
        $BDir = Join-Path $StartupBackupDir $Sub
        if (Test-Path $BDir) {
            $OrigDir = if ($Sub -eq "User") { $StartupFolderPaths[0] } else { $StartupFolderPaths[1] }
            $Files = Get-ChildItem -Path $BDir -File -ErrorAction SilentlyContinue
            foreach ($File in $Files) {
                $Found += [PSCustomObject]@{ Name = $File.Name; FullPath = $File.FullName; OrigFolder = $OrigDir; IsDisabled = $true }
            }
        }
    }
    return $Found
}

function Get-UtilityScheduledTasks {
    # -IncludeOptional also lists opt-in tasks (updaters) while their setting is off
    param($AllTasks = $null, [switch]$IncludeOptional)
    if ($null -eq $AllTasks) { $AllTasks = Get-ScheduledTask -ErrorAction SilentlyContinue }
    $Matched = @()
    foreach ($Task in $AllTasks) {
        if ($Task.TaskName -eq $TaskName) { continue }
        if ($Task.TaskName -match $NeverBlockRegex) { continue }
        if (@($Task.Actions | Where-Object { "$($_.Execute)" -match $NeverBlockRegex }).Count) { continue }
        # Opt-in tasks first: 'Block Windows extras' includes a few of Windows' own tasks
        $optKey = Get-OptionalCategoryKey -Kind "TASK" -Item $Task
        if ($optKey) {
            if ($IncludeOptional -or (Get-OptionalCategoryEnabled $optKey)) { $Matched += $Task }
            continue
        }
        if ($Task.TaskPath -like "\Microsoft\Windows\*") { continue }
        if ("$($Task.TaskPath)$($Task.TaskName)" -match $StartupKeywordRegex) { $Matched += $Task }
    }
    return $Matched
}

function Ensure-ForegroundWin32 {
    if (-not ("ZeroHook.Win32Foreground" -as [type])) {
        Add-Type -ErrorAction Stop -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace ZeroHook {
    public static class Win32Foreground {
        [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out int lpdwProcessId);
        public static int GetForegroundPid() {
            int pid = 0;
            IntPtr hwnd = GetForegroundWindow();
            if (hwnd == IntPtr.Zero) return 0;
            uint tid = GetWindowThreadProcessId(hwnd, out pid);
            return tid != 0 ? pid : 0;
        }
    }
}
"@
    }
}

# Lists the modules of another process. Process.Modules (EnumProcessModules) only returns the 64-bit
# modules of a 32-bit process when called from 64-bit PowerShell, so 32-bit games would look clean.
# A Toolhelp snapshot with TH32CS_SNAPMODULE32 returns both the 32-bit and the 64-bit modules.
function Ensure-ModuleNativeWin32 {
    if (-not ("ZeroHook.ModuleNative" -as [type])) {
        Add-Type -ErrorAction Stop -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

namespace ZeroHook {
    public class ModuleEntry {
        public string Name;
        public string Path;
    }

    public static class ModuleNative {
        const uint TH32CS_SNAPMODULE = 0x00000008;
        const uint TH32CS_SNAPMODULE32 = 0x00000010;
        const uint PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;
        const int ERROR_BAD_LENGTH = 24;
        static readonly IntPtr INVALID_HANDLE_VALUE = new IntPtr(-1);
        static Dictionary<string, string> driveMap;

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct MODULEENTRY32W {
            public uint dwSize;
            public uint th32ModuleID;
            public uint th32ProcessID;
            public uint GlblcntUsage;
            public uint ProccntUsage;
            public IntPtr modBaseAddr;
            public uint modBaseSize;
            public IntPtr hModule;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string szModule;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string szExePath;
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern IntPtr CreateToolhelp32Snapshot(uint dwFlags, uint th32ProcessID);
        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        static extern bool Module32FirstW(IntPtr hSnapshot, ref MODULEENTRY32W lpme);
        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        static extern bool Module32NextW(IntPtr hSnapshot, ref MODULEENTRY32W lpme);
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool CloseHandle(IntPtr hObject);
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, uint dwProcessId);
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool IsWow64Process(IntPtr hProcess, out bool wow64Process);
        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        static extern uint QueryDosDeviceW(string lpDeviceName, StringBuilder lpTargetPath, uint ucchMax);

        public static List<ModuleEntry> GetModules(int pid) {
            IntPtr snap = INVALID_HANDLE_VALUE;
            int err = 0;
            // ERROR_BAD_LENGTH means the module list changed while it was being read; try again
            for (int i = 0; i < 5; i++) {
                snap = CreateToolhelp32Snapshot(TH32CS_SNAPMODULE | TH32CS_SNAPMODULE32, (uint)pid);
                if (snap != INVALID_HANDLE_VALUE) break;
                err = Marshal.GetLastWin32Error();
                if (err != ERROR_BAD_LENGTH) break;
                System.Threading.Thread.Sleep(25);
            }
            if (snap == INVALID_HANDLE_VALUE) throw new Win32Exception(err);

            List<ModuleEntry> list = new List<ModuleEntry>();
            HashSet<string> seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            try {
                MODULEENTRY32W entry = new MODULEENTRY32W();
                entry.dwSize = (uint)Marshal.SizeOf(typeof(MODULEENTRY32W));
                if (!Module32FirstW(snap, ref entry)) throw new Win32Exception(Marshal.GetLastWin32Error());
                do {
                    string path = entry.szExePath ?? "";
                    string key = path.Length > 0 ? path : (entry.szModule ?? "");
                    if (seen.Add(key)) {
                        ModuleEntry m = new ModuleEntry();
                        m.Name = entry.szModule ?? "";
                        m.Path = path;
                        list.Add(m);
                    }
                } while (Module32NextW(snap, ref entry));
            } finally {
                CloseHandle(snap);
            }
            return list;
        }

        // 32 = 32-bit process on 64-bit Windows, 64 = 64-bit process, 0 = could not tell
        public static int GetBitness(int pid) {
            if (!Environment.Is64BitOperatingSystem) return 32;
            IntPtr h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, (uint)pid);
            if (h == IntPtr.Zero) return 0;
            try {
                bool wow64;
                if (!IsWow64Process(h, out wow64)) return 0;
                return wow64 ? 32 : 64;
            } finally {
                CloseHandle(h);
            }
        }

        public static void RefreshDriveMap() {
            Dictionary<string, string> map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (string drive in Environment.GetLogicalDrives()) {
                string letter = drive.Substring(0, 2);
                StringBuilder sb = new StringBuilder(1024);
                if (QueryDosDeviceW(letter, sb, (uint)sb.Capacity) > 0) map[sb.ToString()] = letter;
            }
            driveMap = map;
        }

        // Kernel events report \Device\HarddiskVolume3\... paths; turn them into C:\... paths
        public static string DevicePathToDosPath(string devicePath) {
            if (string.IsNullOrEmpty(devicePath)) return devicePath;
            if (devicePath.StartsWith(@"\SystemRoot\", StringComparison.OrdinalIgnoreCase)) {
                return Environment.GetEnvironmentVariable("SystemRoot") + devicePath.Substring(11);
            }
            if (!devicePath.StartsWith(@"\Device\", StringComparison.OrdinalIgnoreCase)) return devicePath;
            if (driveMap == null) RefreshDriveMap();
            foreach (KeyValuePair<string, string> kv in driveMap) {
                if (devicePath.StartsWith(kv.Key + @"\", StringComparison.OrdinalIgnoreCase)) {
                    return kv.Value + devicePath.Substring(kv.Key.Length);
                }
            }
            return devicePath;
        }
    }
}
"@
    }
}

# Reads another process's environment variables (Steam passes its Fossilize options to games this way).
# Works from 64-bit PowerShell for both 64-bit and 32-bit games; returns $null for protected processes.
function Ensure-ProcessEnvNative {
    if (-not ("ZeroHook.ProcessEnvNative" -as [type])) {
        Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

namespace ZeroHook {
    public static class ProcessEnvNative {
        const uint PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;
        const uint PROCESS_VM_READ = 0x0010;
        const int ProcessBasicInformation = 0;
        const int ProcessWow64Information = 26;
        const long MaxEnvBytes = 4L * 1024 * 1024;

        [StructLayout(LayoutKind.Sequential)]
        struct PROCESS_BASIC_INFORMATION {
            public IntPtr ExitStatus;
            public IntPtr PebBaseAddress;
            public IntPtr AffinityMask;
            public IntPtr BasePriority;
            public IntPtr UniqueProcessId;
            public IntPtr InheritedFromUniqueProcessId;
        }

        [DllImport("ntdll.dll")]
        static extern int NtQueryInformationProcess(IntPtr hProcess, int infoClass, ref PROCESS_BASIC_INFORMATION info, int length, out int returnLength);
        [DllImport("ntdll.dll")]
        static extern int NtQueryInformationProcess(IntPtr hProcess, int infoClass, out IntPtr info, int length, out int returnLength);
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, uint dwProcessId);
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool CloseHandle(IntPtr hObject);
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool ReadProcessMemory(IntPtr hProcess, IntPtr lpBaseAddress, [Out] byte[] lpBuffer, IntPtr nSize, out IntPtr lpNumberOfBytesRead);

        static byte[] Read(IntPtr h, long address, int size) {
            if (address == 0 || size <= 0) return null;
            byte[] buffer = new byte[size];
            IntPtr read;
            if (!ReadProcessMemory(h, new IntPtr(address), buffer, new IntPtr(size), out read)) return null;
            return read.ToInt64() == size ? buffer : null;
        }

        static long ReadPointer(IntPtr h, long address, bool is32) {
            byte[] b = Read(h, address, is32 ? 4 : 8);
            if (b == null) return 0;
            return is32 ? (long)BitConverter.ToUInt32(b, 0) : BitConverter.ToInt64(b, 0);
        }

        // "NAME=value" strings, or null when the process cannot be opened or read
        public static string[] GetEnvironment(int pid) {
            if (IntPtr.Size != 8) return null;
            IntPtr h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_VM_READ, false, (uint)pid);
            if (h == IntPtr.Zero) return null;
            try {
                int returnLength;
                IntPtr peb32;
                bool is32 = false;
                long peb;
                if (NtQueryInformationProcess(h, ProcessWow64Information, out peb32, IntPtr.Size, out returnLength) == 0 && peb32 != IntPtr.Zero) {
                    is32 = true;
                    peb = peb32.ToInt64();
                } else {
                    PROCESS_BASIC_INFORMATION pbi = new PROCESS_BASIC_INFORMATION();
                    if (NtQueryInformationProcess(h, ProcessBasicInformation, ref pbi, Marshal.SizeOf(typeof(PROCESS_BASIC_INFORMATION)), out returnLength) != 0) return null;
                    peb = pbi.PebBaseAddress.ToInt64();
                }
                // PEB.ProcessParameters, then RTL_USER_PROCESS_PARAMETERS.Environment and .EnvironmentSize (Windows 8 and later)
                long parameters = ReadPointer(h, peb + (is32 ? 0x10 : 0x20), is32);
                if (parameters == 0) return null;
                long env = ReadPointer(h, parameters + (is32 ? 0x48 : 0x80), is32);
                long size = ReadPointer(h, parameters + (is32 ? 0x290 : 0x3F0), is32);
                if (env == 0) return null;
                if (size <= 0 || size > MaxEnvBytes) size = 32 * 1024;
                byte[] block = Read(h, env, (int)size);
                // If the size field was not usable, the read can run past the block: retry smaller
                while (block == null && size > 4096) {
                    size /= 2;
                    block = Read(h, env, (int)size);
                }
                if (block == null) return null;
                List<string> vars = new List<string>();
                foreach (string part in Encoding.Unicode.GetString(block).Split('\0')) {
                    if (part.Length == 0) break; // an empty string ends the block
                    vars.Add(part);
                }
                return vars.ToArray();
            } finally {
                CloseHandle(h);
            }
        }
    }
}
'@
    }
}

# Steam's Fossilize options for one game process, read from its environment. Cached per process start.
#   PipelineUse  - STEAM_FOSSILIZE_PIPELINE_USE_DUMP_PATH: the layer records every vkCmdBindPipeline (per-frame cost)
#   PrecompileQA - STEAM_FOSSILIZE_PRECOMPILE_QA: pipeline creation is tried twice on cache misses
function Get-SteamFossilizeEnvState {
    param([int]$TargetPid, [string]$CacheKey = "")
    if ($null -eq $Script:FossilizeEnvCache) { $Script:FossilizeEnvCache = @{} }
    $key = "$TargetPid|$CacheKey"
    if ($Script:FossilizeEnvCache.ContainsKey($key)) { return $Script:FossilizeEnvCache[$key] }

    $vars = $null
    try {
        Ensure-ProcessEnvNative
        $vars = [ZeroHook.ProcessEnvNative]::GetEnvironment($TargetPid)
    } catch { Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Read game environment" -Target "PID=$TargetPid" -ErrorRecord $_ }

    $state = [PSCustomObject]@{ Readable = ($null -ne $vars); PipelineUse = $false; PrecompileQA = $false; Names = @() }
    if ($vars) {
        $names = [System.Collections.Generic.List[string]]::new()
        foreach ($v in $vars) {
            $eq = $v.IndexOf('=')
            if ($eq -le 0) { continue }
            $varName = $v.Substring(0, $eq)
            $varValue = $v.Substring($eq + 1)
            if ($varName -notmatch '(?i)fossilize') { continue }
            [void]$names.Add($varName)
            if ($varName -ieq "STEAM_FOSSILIZE_PIPELINE_USE_DUMP_PATH" -and -not [string]::IsNullOrWhiteSpace($varValue)) { $state.PipelineUse = $true }
            if ($varName -ieq "STEAM_FOSSILIZE_PRECOMPILE_QA" -and $varValue -match '^\s*(0x[0-9a-f]*[1-9a-f][0-9a-f]*|0*[1-9]\d*)') { $state.PrecompileQA = $true }
        }
        $state.Names = $names.ToArray()
    }
    $Script:FossilizeEnvCache[$key] = $state
    return $state
}

# One line on the Live tab about Steam Fossilize in the selected game
# Whether Steam Fossilize is blocked on disk right now: its Vulkan layer entries and its DLLs.
# State: Blocked (all of them), Partly, NotBlocked, or NotFound. Reuses the dashboard scan when it is
# recent; otherwise reads the layers and DLLs once and keeps the answer for 30 seconds.
function Get-FossilizeBlockState {
    $c = $Script:FossilizeBlockCache
    if ($c -and ([DateTime]::UtcNow - $c.Time).TotalSeconds -lt 30) { return $c.Value }
    $d = $Script:ScanData
    $fresh = ($d -and $d.Time -and ([DateTime]::UtcNow - $d.Time).TotalSeconds -lt 60)
    $layers = @($(if ($fresh) { $d.VulkanLayers } else { Get-VulkanLayersList }) | Where-Object { $_ -and (Test-IsSteamFossilizeItem $_.Name) })
    $dlls = @($(if ($fresh) { $d.Dlls } else { Get-OverlayDLLs }) | Where-Object { $_ -and (Test-IsSteamFossilizeItem $_.Name) })
    $total = $layers.Count + $dlls.Count
    $done = @($layers | Where-Object { $_.IsDisabled }).Count + @($dlls | Where-Object { $_.IsBlocked }).Count
    $state = if ($total -eq 0) { "NotFound" } elseif ($done -eq $total) { "Blocked" } elseif ($done -gt 0) { "Partly" } else { "NotBlocked" }
    $parts = @()
    if ($layers.Count) { $parts += "$(@($layers | Where-Object { $_.IsDisabled }).Count)/$($layers.Count) layer$(if ($layers.Count -ne 1) { 's' }) off" }
    if ($dlls.Count) { $parts += "$(@($dlls | Where-Object { $_.IsBlocked }).Count)/$($dlls.Count) DLL$(if ($dlls.Count -ne 1) { 's' }) blocked" }
    $value = [PSCustomObject]@{ State = $state; Detail = ($parts -join ", ") }
    $Script:FossilizeBlockCache = [PSCustomObject]@{ Time = [DateTime]::UtcNow; Value = $value }
    return $value
}

function Write-SteamFossilizeEnvHookLog {
    param($Snapshot, $Target, [string]$Prefix = "  ")
    if (-not $Snapshot -or -not $Target -or -not $Target.Id) { return }
    $loaded = @(@($Snapshot.Findings) | ForEach-Object { @($_.Modules) } | Where-Object { $_ -and (Test-IsSteamFossilizeItem $_.Name) })
    $st = Get-SteamFossilizeEnvState -TargetPid ([int]$Target.Id) -CacheKey ([string]$Target.StartedUtc)
    if ($loaded.Count -eq 0 -and $st.Names.Count -eq 0) { return }
    # Fossilize is a Vulkan layer: it can only load where Vulkan is used (vulkan-1.dll, also loaded by DXVK
    # and VKD3D). Steam sets its variables for every game, so in a DirectX or OpenGL game a missing layer
    # says nothing about ZeroHook's block, and there is nothing to show.
    $usesVulkan = [bool](@($Snapshot.ModuleKeys) | Where-Object { "$_" -match '^(?i)vulkan-1\.dll\|' } | Select-Object -First 1)
    if ($loaded.Count -eq 0 -and -not $usesVulkan) { return }

    $badge = "$Prefix[STEAM FOSSILIZE] "
    $fix = if (Get-BlockSteamFossilize) { "It loaded before ZeroHook blocked it: restart the game." } else { "Tick 'Block Steam Fossilize', run a Block action, then restart the game." }
    if ($loaded.Count -eq 0) {
        # Say "blocked" only when the block is actually in place on disk, not because the layer is missing
        $block = Get-FossilizeBlockState
        if ($block.State -eq "Blocked") {
            Add-HookLog -Badge $badge -Message "$([char]0x2713) Blocked: Steam Fossilize is blocked on disk ($($block.Detail)), so it can't load in this game." -BadgeColor "Green" -MsgColor "Green" -SkipDiagLog -NoScroll
        } elseif ($block.State -eq "Partly") {
            Add-HookLog -Badge $badge -Message "Not loaded in this game right now, but it is only partly blocked on disk ($($block.Detail)). Run Block Overlay Hooks Only to block the rest." -BadgeColor "Yellow" -MsgColor "Yellow" -SkipDiagLog -NoScroll
        } elseif ($block.State -eq "NotBlocked") {
            # Red when the option says it should be blocked; grey when the user chose to allow it
            if (Get-BlockSteamFossilize) {
                Add-HookLog -Badge $badge -Message "Not loaded in this game right now, but NOT BLOCKED on disk, so it can load in a later launch. Run Block Overlay Hooks Only to block it." -BadgeColor "Red" -MsgColor "Red" -SkipDiagLog -NoScroll
            } else {
                Add-HookLog -Badge $badge -Message "Not loaded in this game right now. It is not blocked on disk (Block Steam Fossilize is off), so it can load in a later launch." -BadgeColor "Gray" -MsgColor "Muted" -SkipDiagLog -NoScroll
            }
        } else {
            Add-HookLog -Badge $badge -Message "Not loaded in this game." -BadgeColor "Gray" -MsgColor "Muted" -SkipDiagLog -NoScroll
        }
    } elseif (-not $st.Readable) {
        Add-HookLog -Badge $badge -Message "Layer loaded. Could not read the game's environment to see which Steam options are on (protected process)." -BadgeColor "Yellow" -MsgColor "Muted" -SkipDiagLog -NoScroll
    } else {
        if ($st.PipelineUse) {
            Add-HookLog -Badge $badge -Message "Pipeline-use recording is ON: the layer records every pipeline bind, which adds CPU time to every frame. $fix" -BadgeColor "Red" -MsgColor "Red" -SkipDiagLog -NoScroll
        }
        if ($st.PrecompileQA) {
            Add-HookLog -Badge $badge -Message "Precompile QA mode is ON: pipeline creation is tried twice when the cache misses (more hitching while shaders compile). $fix" -BadgeColor "Yellow" -MsgColor "Yellow" -SkipDiagLog -NoScroll
        }
        if (-not $st.PipelineUse -and -not $st.PrecompileQA) {
            Add-HookLog -Badge $badge -Message "Layer loaded, recording new shaders and pipelines only. No per-frame cost expected." -BadgeColor "Gray" -MsgColor "Muted" -SkipDiagLog -NoScroll
        }
    }
    $logKey = "$($Target.Id)|$($Target.StartedUtc)"
    if ($Script:FossilizeEnvLogged -ne $logKey) {
        $Script:FossilizeEnvLogged = $logKey
        Write-DiagnosticLog -Level "INFO" -Source "LIVEHOOK" -Message "Steam Fossilize | Loaded=$($loaded.Count -gt 0) | EnvReadable=$($st.Readable) | PipelineUse=$($st.PipelineUse) | PrecompileQA=$($st.PrecompileQA) | Vars=$($st.Names -join ',')"
    }
}

# Returns @{ Modules = list of { Name; Path }; Method = "Toolhelp32" or ".NET" }
function Get-ProcessModuleList {
    param([int]$TargetPid)
    $nativeError = $null
    try {
        Ensure-ModuleNativeWin32
        $mods = @([ZeroHook.ModuleNative]::GetModules($TargetPid) | ForEach-Object { [PSCustomObject]@{ Name = [string]$_.Name; Path = [string]$_.Path } })
        if ($mods.Count -gt 0) { return [PSCustomObject]@{ Modules = $mods; Method = "Toolhelp32" } }
    } catch {
        $nativeError = $_
        Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Toolhelp32 module list (falling back to Process.Modules)" -Target "PID=$TargetPid" -ErrorRecord $_
    }
    $proc = $null
    try {
        $proc = Get-Process -Id $TargetPid -ErrorAction Stop
        $mods = @($proc.Modules | ForEach-Object { [PSCustomObject]@{ Name = [string]$_.ModuleName; Path = [string]$_.FileName } })
        if ($mods.Count -gt 0) { return [PSCustomObject]@{ Modules = $mods; Method = ".NET" } }
    } catch {
        # The first error is the more useful one (usually "Access is denied" from a protected game)
        if ($nativeError) { throw $nativeError.Exception }
        throw
    } finally {
        if ($proc) { $proc.Dispose() }
    }
    if ($nativeError) { throw $nativeError.Exception }
    throw "Windows returned an empty or inaccessible module list."
}

function Get-ProcessBitnessText {
    param([int]$TargetPid)
    if ($Script:BitnessCache.ContainsKey($TargetPid)) { return $Script:BitnessCache[$TargetPid] }
    $text = "unknown"
    try {
        Ensure-ModuleNativeWin32
        $bits = [ZeroHook.ModuleNative]::GetBitness($TargetPid)
        if ($bits -gt 0) { $text = "$bits-bit" }
    } catch {
        Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Read process bitness" -Target "PID=$TargetPid" -ErrorRecord $_
    }
    $Script:BitnessCache[$TargetPid] = $text
    return $text
}

# Version info and (optionally) the digital signature of a DLL, cached per path for the session
function Get-ModuleFileInfo {
    param([string]$Path, [switch]$IncludeSignature)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    $info = $Script:ModuleInfoCache[$Path]
    if (-not $info) {
        $info = [PSCustomObject]@{
            Company = ""; Product = ""; FileDescription = ""; OriginalFilename = ""
            SignatureChecked = $false; Signer = ""; SignatureStatus = ""; IsMicrosoft = $false
        }
        try {
            $ver = [Diagnostics.FileVersionInfo]::GetVersionInfo($Path)
            $info.Company = [string]$ver.CompanyName
            $info.Product = [string]$ver.ProductName
            $info.FileDescription = [string]$ver.FileDescription
            $info.OriginalFilename = [string]$ver.OriginalFilename
        } catch {
            Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Read DLL version info" -Target $Path -ErrorRecord $_
        }
        $Script:ModuleInfoCache[$Path] = $info
    }
    if ($IncludeSignature -and -not $info.SignatureChecked) {
        $info.SignatureChecked = $true
        try {
            $sig = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
            $info.SignatureStatus = [string]$sig.Status
            if ($sig.SignerCertificate) {
                $subject = [string]$sig.SignerCertificate.Subject
                $info.Signer = if ($subject -match 'CN=("[^"]+"|[^,]+)') { $matches[1].Trim('"') } else { $subject }
                $info.IsMicrosoft = ($sig.Status -eq "Valid") -and ($subject -match 'O=Microsoft Corporation')
            }
        } catch {
            Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Read DLL signature" -Target $Path -ErrorRecord $_
        }
    }
    return $info
}

# Windows sometimes reports module paths in long form (\\?\C:\..., \\?\UNC\server\...). ZeroHook compares
# and shows normal paths, so a program's own files are recognised as being in its folder.
function ConvertFrom-LongPath {
    param([string]$Path)
    if ([string]::IsNullOrEmpty($Path)) { return $Path }
    if ($Path.StartsWith('\\?\UNC\', [System.StringComparison]::OrdinalIgnoreCase)) { return '\\' + $Path.Substring(8) }
    if ($Path.StartsWith('\\?\') -or $Path.StartsWith('\\.\')) { return $Path.Substring(4) }
    return $Path
}

# "game" when the watched process runs from a detected store game folder, otherwise "program"
# (Discord, a browser, an emulator ...). Used in the Live tab's wording.
function Get-HookTargetNoun {
    param([string]$Path)
    if ($Path) {
        try { if (Get-StoreForPath -FilePath $Path) { return "game" } } catch { }
        return "program"
    }
    if ($Script:HookTargetNoun) { return $Script:HookTargetNoun }
    return "game"
}

function Format-ModuleFileInfo {
    # -Short: product, maker and signed / not signed only, for the Live tab (the full text is in reports)
    param($Info, [string]$ModuleName, [switch]$Short)
    if (-not $Info) { return "" }
    if ($Short) {
        $sp = @()
        $prod = if ($Info.Product) { "$($Info.Product)" } elseif ($Info.FileDescription) { "$($Info.FileDescription)" } else { "" }
        # Some files shout their product name; show it in normal case
        if ($prod -and $prod -ceq $prod.ToUpperInvariant() -and $prod.Length -gt 6) { $prod = (Get-Culture).TextInfo.ToTitleCase($prod.ToLowerInvariant()) }
        if ($prod) { $sp += $prod }
        if ($Info.Company) { $sp += "by $($Info.Company)" }
        if ($Info.SignatureChecked) { $sp += $(if ($Info.Signer -and $Info.SignatureStatus -eq "Valid") { "signed" } else { "not signed" }) }
        return ($sp -join ", ")
    }
    $parts = @()
    if ($Info.Product) { $parts += $Info.Product } elseif ($Info.FileDescription) { $parts += $Info.FileDescription }
    if ($Info.Company) { $parts += "by $($Info.Company)" }
    if ($Info.SignatureChecked) {
        $parts += if ($Info.Signer -and $Info.SignatureStatus -eq "Valid") { "signed: $($Info.Signer)" } elseif ($Info.Signer) { "signature $($Info.SignatureStatus): $($Info.Signer)" } else { "not signed" }
    }
    # NvTelemetryAPI.dll shipped as NvTelemetryAPI64.dll is the 64-bit build, not a renamed file
    $origBase = (($Info.OriginalFilename -replace '\.mui$', '') -replace '\.dll$', '')
    $modBase = ($ModuleName -replace '\.dll$', '') -replace '(32|64)$', ''
    if ($Info.OriginalFilename -and $ModuleName -and ($Info.OriginalFilename -replace '\.mui$', '') -ine $ModuleName -and $origBase -ine $modBase) {
        $parts += "renamed, original name $($Info.OriginalFilename)"
    }
    return ($parts -join ", ")
}

# The game's install folder: the detected store folder if there is one, otherwise a best guess from the exe path
function Get-GameRootForPath {
    param([string]$GamePath)
    if ([string]::IsNullOrWhiteSpace($GamePath)) { return "" }
    $norm = Normalize-StorePath $GamePath
    foreach ($entry in $Script:StorePrefixEntries) {
        if ($norm.StartsWith($entry.Prefix, [System.StringComparison]::OrdinalIgnoreCase)) { return $entry.Exact }
    }
    $dir = [IO.Path]::GetDirectoryName($norm)
    # Unreal Engine games keep the exe in <Game>\Binaries\Win64 and DLLs in <Root>\Engine\Binaries
    $idx = $dir.IndexOf('\Binaries\', [System.StringComparison]::OrdinalIgnoreCase)
    if ($idx -gt 3) {
        $gameDir = $dir.Substring(0, $idx)
        $parent = [IO.Path]::GetDirectoryName($gameDir)
        if ($parent -and $parent.Length -gt 3) { return $parent }
        return $gameDir
    }
    return $dir
}

# Windows, .NET, WebView2 and Store framework folders: modules from here are never treated as injected
function Test-IsSystemModulePath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $true }
    foreach ($root in @($env:SystemRoot, "$env:ProgramFiles\WindowsApps", "$env:ProgramFiles\dotnet",
                        "${env:ProgramFiles(x86)}\Microsoft\EdgeWebView", "$env:ProgramFiles\Common Files\Microsoft Shared",
                        "${env:ProgramFiles(x86)}\Common Files\Microsoft Shared")) {
        if ($root -and $Path.StartsWith($root.TrimEnd('\') + '\', [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

# Steam client libraries are loaded into every Steam game through steam_api; they are not an overlay
$BenignInjectedModulePattern = '(?i)^(steamclient(64)?|tier0_s(64)?|vstdlib_s(64)?|GameOverlayRenderer(64)?)\.dll$'

# A DLSS / Streamline update the NVIDIA driver downloaded (%ProgramData%\NVIDIA\NGX\models\...), signed by NVIDIA.
# Returns a plain name for it, or "" when the module is not one.
function Get-NvidiaNgxModuleName {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return "" }
    $ngxRoot = Join-Path $env:ProgramData "NVIDIA\NGX"
    if (-not $Path.StartsWith($ngxRoot.TrimEnd('\') + '\', [System.StringComparison]::OrdinalIgnoreCase)) { return "" }
    $info = Get-ModuleFileInfo -Path $Path -IncludeSignature
    if (-not ($info -and $info.SignatureStatus -eq "Valid" -and "$($info.Signer)" -match '(?i)NVIDIA')) { return "" }
    $rel = $Path.Substring($ngxRoot.TrimEnd('\').Length)
    foreach ($k in $NgxModelNames.Keys) {
        if ($rel -match "(?i)\\$([regex]::Escape($k))(_\d+)?\\") { return "$($NgxModelNames[$k]) update" }
    }
    return "NVIDIA driver update"
}

# Modules that are not on ZeroHook's list but were loaded from outside the game and Windows folders
# and are not signed by Microsoft or by the game's own publisher
function Get-UnrecognisedModules {
    param([object[]]$Modules, [string]$GamePath, $MatchedKeys)
    $result = [System.Collections.Generic.List[object]]::new()
    if (-not $Modules -or [string]::IsNullOrWhiteSpace($GamePath)) { return $result.ToArray() }
    $gameRoot = Get-GameRootForPath -GamePath $GamePath
    $gameSigner = (Get-ModuleFileInfo -Path $GamePath -IncludeSignature).Signer
    foreach ($m in $Modules) {
        if ($MatchedKeys.Contains($m.Key)) { continue }
        if ($m.Path -ieq $GamePath) { continue }
        if (Test-IsSystemModulePath $m.Path) { continue }
        if ($gameRoot -and $m.Path.StartsWith($gameRoot.TrimEnd('\') + '\', [System.StringComparison]::OrdinalIgnoreCase)) { continue }
        if ($m.Name -match $BenignInjectedModulePattern) { continue }
        $info = Get-ModuleFileInfo -Path $m.Path -IncludeSignature
        if ($info.IsMicrosoft) { continue }
        if ($gameSigner -and $info.Signer -and $info.Signer -eq $gameSigner -and $info.SignatureStatus -eq "Valid") { continue }
        $m.Description = Format-ModuleFileInfo -Info $info -ModuleName $m.Name
        $m.ShortDescription = Format-ModuleFileInfo -Info $info -ModuleName $m.Name -Short
        [void]$result.Add($m)
    }
    return $result.ToArray()
}

# Anti-cheat drivers usually stop other programs from reading a game's module list. Finding the
# anti-cheat lets ZeroHook explain that instead of showing an unexplained error.
$AntiCheatServices = [ordered]@{
    "EasyAntiCheat"      = "Easy Anti-Cheat"
    "EasyAntiCheat_EOS"  = "Easy Anti-Cheat"
    "BEService"          = "BattlEye"
    "vgc"                = "Riot Vanguard"
    "FACEIT"             = "FACEIT Anti-Cheat"
    "EAAntiCheatService" = "EA Javelin Anti-Cheat"
    "PnkBstrA"           = "PunkBuster"
}

function Get-AntiCheatInfo {
    param([int]$TargetPid, [string]$GamePath, [string[]]$ModuleNames = @())
    $cacheKey = "$TargetPid|$GamePath"
    # Folder and service checks run once per target; only the cheap module-name check runs on every poll
    $base = $Script:AntiCheatCache[$cacheKey]
    if (-not $base) {
        $base = [ordered]@{}
        $gameRoot = Get-GameRootForPath -GamePath $GamePath
        try {
            if ($gameRoot -and (Test-Path -LiteralPath $gameRoot)) {
                # Two folder levels are enough: anti-cheat ships next to the exe or in a folder beside it
                $entries = @(Get-ChildItem -LiteralPath $gameRoot -ErrorAction SilentlyContinue)
                $entries += @($entries | Where-Object { $_.PSIsContainer } | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -ErrorAction SilentlyContinue })
                if ($GamePath) { $entries += @(Get-ChildItem -LiteralPath ([IO.Path]::GetDirectoryName($GamePath)) -ErrorAction SilentlyContinue) }
                foreach ($e in $entries) {
                    if ($e.Name -match '(?i)^start_protected_game\.exe$') { $base["Easy Anti-Cheat"] = "start_protected_game.exe in game folder" }
                    elseif ($e.Name -match '(?i)^EasyAntiCheat') { $base["Easy Anti-Cheat"] = "files in game folder" }
                    elseif ($e.Name -match '(?i)^(BattlEye|BEClient|BEService)') { $base["BattlEye"] = "files in game folder" }
                    elseif ($e.Name -match '(?i)^EAAntiCheat') { $base["EA Javelin Anti-Cheat"] = "files in game folder" }
                }
            }
            if ($GamePath -match '(?i)\\Riot Games\\') {
                $vgc = Get-Service -Name "vgc" -ErrorAction SilentlyContinue
                if ($vgc) { $base["Riot Vanguard"] = "Riot game, vgc service $($vgc.Status)" }
            }
            # A running anti-cheat service is only a hint: it may belong to another game
            if ($base.Count -eq 0) {
                foreach ($svcName in $AntiCheatServices.Keys) {
                    $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
                    if ($svc -and $svc.Status -eq "Running") { $base[$AntiCheatServices[$svcName]] = "service $svcName running, may belong to another game" }
                }
            }
        } catch {
            Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Detect anti-cheat" -Target $GamePath -ErrorRecord $_
        }
        $Script:AntiCheatCache[$cacheKey] = $base
    }
    $found = [ordered]@{}
    foreach ($k in $base.Keys) { $found[$k] = $base[$k] }
    foreach ($n in $ModuleNames) {
        if ($n -match '(?i)^easyanticheat') { $found["Easy Anti-Cheat"] = "loaded in game" }
        elseif ($n -match '(?i)^beclient') { $found["BattlEye"] = "loaded in game" }
        elseif ($n -match '(?i)^eaanticheat') { $found["EA Javelin Anti-Cheat"] = "loaded in game" }
    }
    return @($found.Keys | ForEach-Object { [PSCustomObject]@{ Name = $_; Evidence = $found[$_] } })
}

function Format-AntiCheatText {
    param([object[]]$AntiCheat)
    if (-not $AntiCheat -or $AntiCheat.Count -eq 0) { return "" }
    return (@($AntiCheat | ForEach-Object { "$($_.Name) ($($_.Evidence))" }) -join "; ")
}

# Disk state of a loaded hook DLL, linking the Live tab to the Blocker:
#   BLOCKED   - blocked on disk, but the game loaded it before the block (restart the game)
#   ACTIVE    - on ZeroHook's list and not blocked (can be blocked from the Live tab)
#   EXCLUDED  - on the Exclusions List, kept on purpose
#   ""        - not a file ZeroHook blocks (mods, upscalers, game files)
function Get-HookDiskState {
    param([string]$Path, [string]$CategoryId)
    if ([string]::IsNullOrWhiteSpace($Path)) { return "" }
    if ($OverlayHookCategories -notcontains $CategoryId) { return "" }
    $name = [IO.Path]::GetFileName($Path)
    if (-not ($TargetDLLs | Where-Object { $_ -ieq $name }) -and -not ($CategoryId -eq "RTSS" -and (Test-IsRtssModulePath $Path))) { return "" }
    # Steam Fossilize is opt-in: when its setting is off, a loaded copy is expected, not a missed block
    if ((Test-IsSteamFossilizeItem $name) -and -not (Get-BlockSteamFossilize)) {
        $optAcl = $null
        try { $optAcl = Get-Acl -LiteralPath $Path -ErrorAction Stop } catch { Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Read Fossilize DLL state" -Target $Path -ErrorRecord $_ }
        if ($optAcl) { foreach ($rule in $optAcl.Access) { if (Test-IsEveryoneDenyRule $rule) { return "BLOCKED" } } }
        return "OPTIONAL"
    }
    if ((Test-IsAmdOverlayItem $name) -and -not (Get-BlockAmdOverlay)) {
        $optAcl = $null
        try { $optAcl = Get-Acl -LiteralPath $Path -ErrorAction Stop } catch { Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Read AMD overlay DLL state" -Target $Path -ErrorRecord $_ }
        if ($optAcl) { foreach ($rule in $optAcl.Access) { if (Test-IsEveryoneDenyRule $rule) { return "BLOCKED" } } }
        return "OPTIONAL"
    }
    $cached = $Script:DiskStateCache[$Path]
    if ($cached -and ([DateTime]::UtcNow - $cached.Time).TotalSeconds -lt 10) { return $cached.State }
    $state = "ACTIVE"
    try {
        # Exclusions are read at most every 10 seconds here; the watch can ask many times per poll
        if (-not $Script:LiveExclusionsCache -or ([DateTime]::UtcNow - $Script:LiveExclusionsCache.Time).TotalSeconds -ge 10) {
            $Script:LiveExclusionsCache = [PSCustomObject]@{ Ids = @(Get-SavedExclusions); Time = [DateTime]::UtcNow }
        }
        if (Test-ItemExcluded -Id "DLL|$Path" -ExcludedIds $Script:LiveExclusionsCache.Ids) {
            $state = "EXCLUDED"
        } else {
            $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
            foreach ($rule in $acl.Access) { if (Test-IsEveryoneDenyRule $rule) { $state = "BLOCKED"; break } }
        }
    } catch {
        Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Read hook DLL disk state" -Target $Path -ErrorRecord $_
        $state = ""
    }
    $Script:DiskStateCache[$Path] = [PSCustomObject]@{ State = $state; Time = [DateTime]::UtcNow }
    return $state
}

function Get-HookDiskStateDisplay {
    param([string]$State)
    switch ($State) {
        "BLOCKED"  { return [PSCustomObject]@{ Text = "  [BLOCKED ON DISK - restart game to unload]"; Color = "Yellow" } }
        "ACTIVE"   { return [PSCustomObject]@{ Text = "  [NOT BLOCKED]"; Color = "Red" } }
        "EXCLUDED" { return [PSCustomObject]@{ Text = "  [EXCLUDED - kept on purpose]"; Color = "Muted" } }
        "OPTIONAL" { return [PSCustomObject]@{ Text = "  [KEPT - Steam Fossilize blocking is off]"; Color = "Muted" } }
        default    { return $null }
    }
}

# Blocks one loaded hook DLL from the Live tab, through the same code as the Blocker buttons
function Invoke-BlockLiveHookDll {
    param([string]$Path, [switch]$NoRefresh)
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)) {
        Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [BLOCK FAILED] " -Message "File not found: $(Hide-Username $Path)" -BadgeColor "Red"
        return
    }
    $file = Get-Item -LiteralPath $Path -ErrorAction Stop
    $raw = [PSCustomObject]@{ Name = $file.Name; FullName = $file.FullName; IsBlocked = $false }
    $target = New-BlockTarget -Id "DLL|$($file.FullName)" -Kind "DLL" -App (Get-AppGroupName "$($file.Name) $($file.FullName)") `
        -DetailText "[Overlay DLL] $($file.Name)  ($(Hide-Username $file.FullName))" -LogName (Hide-Username $file.FullName) `
        -IsBlocked $false -RawObject $raw -ExcludedIds @(Get-SavedExclusions)
    if ($target.IsExcluded) {
        Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [EXCLUDED] " -Message "$($file.Name) is on the Exclusions List; remove it there first." -BadgeColor "Yellow"
        return
    }
    try {
        Set-TargetBlocked -Target $target
        $Script:DiskStateCache.Remove($file.FullName)
        Write-DiagnosticLog -Level "INFO" -Source "LIVEHOOK" -Message "Blocked from Live tab: $($file.FullName)" -ForceTrim
        Add-HookTimeline -Badge "[$(Get-Date -Format 'HH:mm:ss')] [BLOCKED DLL] " -Message "$($file.Name) is blocked on disk. Restart the $(Get-HookTargetNoun) to unload it." -BadgeColor "Green" -SkipDiagLog
    } catch {
        $errCtx = Write-DiagnosticError -Source "LIVEHOOK" -Context "Block DLL from Live tab" -Target $file.FullName -ErrorRecord $_ -ForceTrim
        Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [BLOCK FAILED] " -Message "$($file.Name) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -SkipDiagLog
        return
    }
    if ($NoRefresh) { return }
    if ($Script:LastHookSnapshot) { Render-HookLogFromState -ForceSnapshot }
    Update-Dashboard -Filter "NONE"
}

# A proxy-named DLL (dsound.dll, winmm.dll ...) that ZeroHook could not identify from its version info:
# .asi plugins next to it, or in scripts / plugins, mean it is an ASI Loader. Cached per folder.
$Script:ProxyFolderCache = @{}
function Get-ProxyDllDescription {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return "" }
    $dir = [IO.Path]::GetDirectoryName($Path)
    if (-not $Script:ProxyFolderCache.ContainsKey($dir)) {
        $asi = 0
        foreach ($d in @($dir, (Join-Path $dir "scripts"), (Join-Path $dir "plugins"))) {
            try { if (Test-Path -LiteralPath $d) { $asi += @(Get-ChildItem -LiteralPath $d -Filter "*.asi" -File -ErrorAction SilentlyContinue).Count } } catch { }
        }
        $Script:ProxyFolderCache[$dir] = $asi
    }
    $n = [int]$Script:ProxyFolderCache[$dir]
    if ($n -gt 0) { return "ASI Loader - loads $n .asi plugin$(if ($n -ne 1) { 's' }) from this folder" }
    $info = Get-ModuleFileInfo -Path $Path -IncludeSignature
    $named = if ($info -and $info.Product) { " ($($info.Product)$(if ($info.Company) { ", $($info.Company)" }))" } else { "" }
    return "Not identified$named. A mod loader if you installed one here; otherwise probably the game's own file"
}

# Mods are often renamed to a system DLL name (dxgi.dll, version.dll ...). Their version info still names them.
function Get-ModFeatureFromVersionInfo {
    param([string]$Path)
    $info = Get-ModuleFileInfo -Path $Path
    if (-not $info) { return $null }
    $text = "$($info.Product) | $($info.OriginalFilename) | $($info.FileDescription)"
    if ($text -match '(?i)\bReShade\b') { return "ReShade" }
    if ($text -match '(?i)OptiScaler') { return "OptiScaler" }
    if ($text -match '(?i)\bDXVK\b') { return "DXVK" }
    if ($text -match '(?i)ASI Loader|Ultimate ASI|Special ?K') { return "ProxyHook" }
    return $null
}

function Get-LiveHookFeatureKey {
    param([string]$ModuleName, [string]$ModulePath, [string]$GamePath)
    if ([string]::IsNullOrWhiteSpace($ModuleName)) { return $null }
    $name = $ModuleName.ToLowerInvariant()

    # Ignore System32 / SysWOW64 modules except the NVIDIA and AMD capture and overlay DLLs
    if (-not [string]::IsNullOrWhiteSpace($ModulePath)) {
        $modDir = [IO.Path]::GetDirectoryName($ModulePath)
        $sys32  = Join-Path $env:SystemRoot "System32"
        $sysWow = Join-Path $env:SystemRoot "SysWOW64"
        if (($modDir -ieq $sys32 -or $modDir -ieq $sysWow) -and ($name -notin @("nvspcap.dll", "nvspcap64.dll", "amddvr64.dll", "amdihk64.dll", "amdihk32.dll"))) {
            return $null
        }
    }

    if ($name -eq "d3d12core.dll" -and -not [string]::IsNullOrWhiteSpace($ModulePath) -and ($ModulePath -match '(?i)[\\/]D3D12_OptiScaler[\\/]')) {
        return "OptiScaler"
    }

    if ($name -eq "d3dcompiler_47.dll") {
        if (Test-LumaModContext -ModuleName $ModuleName -ModulePath $ModulePath) {
            return "LumaMod"
        }
        return $null
    }

    if ($LiveHookMap.ContainsKey($name)) { return $LiveHookMap[$name] }
    # Renamed RTSSHooks64.dll (RTSS 7.3.7+) or any other DLL loaded from the RTSS folder
    if (Test-IsRtssModulePath $ModulePath) { return "RTSS" }
    if ($name -match '^luma.*\.dll$') { return "LumaMod" }
    if ($name -in @("igo32.dll", "igo64.dll") -and ($ModulePath -match '(?i)[\\/](Electronic Arts|EA Desktop|Origin)[\\/]' -or (Get-AppGroupForPath $ModulePath) -eq "EA / ORIGIN")) { return "EA" }
    if ($name -in @("overlay32.dll", "overlay64.dll") -and ($ModulePath -match '(?i)[\\/]Ubisoft Game Launcher[\\/]' -or (Get-AppGroupForPath $ModulePath) -eq "UBISOFT")) { return "Ubisoft" }
    if ($name -in @("dxgi.dll", "d3d9.dll", "d3d11.dll", "d3d12.dll", "opengl32.dll", "dinput8.dll", "winmm.dll") -and
        $GamePath -and $ModulePath -and ([IO.Path]::GetDirectoryName($ModulePath) -ieq [IO.Path]::GetDirectoryName($GamePath))) {
        $modFeature = Get-ModFeatureFromVersionInfo -Path $ModulePath
        if ($modFeature) { return $modFeature }
        return "LocalProxy"
    }
    # Any other DLL next to the game exe whose version info names a known mod (renamed proxies)
    if ($GamePath -and $ModulePath -and ([IO.Path]::GetDirectoryName($ModulePath) -ieq [IO.Path]::GetDirectoryName($GamePath)) -and ($ModulePath -ine $GamePath)) {
        $modFeature = Get-ModFeatureFromVersionInfo -Path $ModulePath
        if ($modFeature) { return $modFeature }
    }
    return $null
}

function Get-ProcessHookSnapshot {
    param([int]$TargetPid, $ExpectedStartUtc = $null, [string]$GamePath = "")
    if (-not $Script:StoreScanCompleted) {
        $null = Get-InstalledStoreGames
    }
    $byFeature = @{}
    $allModules = [System.Collections.Generic.List[object]]::new()
    $state = "PASS"
    $message = ""
    $proc = $null
    $moduleMethod = ""
    $bitness = Get-ProcessBitnessText -TargetPid $TargetPid

    try {
        $proc = Get-Process -Id $TargetPid -ErrorAction Stop
        if ($null -ne $ExpectedStartUtc) {
            $actualStart = $proc.StartTime.ToUniversalTime()
            if ([Math]::Abs(($actualStart - $ExpectedStartUtc).TotalSeconds) -gt 2) {
                throw "Process start time changed (PID reused or process restarted; expected=$($ExpectedStartUtc.ToString('o')), actual=$($actualStart.ToString('o')))."
            }
        }
        $listing = Get-ProcessModuleList -TargetPid $TargetPid
        $moduleMethod = $listing.Method
        foreach ($m in $listing.Modules) {
            $modPath = ConvertFrom-LongPath ([string]$m.Path)
            # The file name from the path, so keys match the live load events and the case on disk
            $modName = if ($modPath) { [IO.Path]::GetFileName($modPath) } else { [string]$m.Name }
            $storeTag = Get-StoreForPath -FilePath $modPath
            $baseDesc = Get-LiveHookDllDescription -ModuleName $modName -ModulePath $modPath
            $fullDesc = if ($baseDesc) { $baseDesc } elseif ($storeTag) { "Store game directory module" } else { "" }
            $item = [PSCustomObject]@{
                Name        = $modName
                Path        = $modPath
                Description = $fullDesc
                ShortDescription = (Get-LiveHookDllShortDescription -ModuleName $modName -FullDescription $fullDesc)
                Store       = $storeTag
                Key         = "$modName|$modPath"
            }
            [void]$allModules.Add($item)
            $feat = Get-LiveHookFeatureKey -ModuleName $item.Name -ModulePath $item.Path -GamePath $GamePath
            if (-not $feat) {
                $ngxName = Get-NvidiaNgxModuleName -Path $modPath
                if ($ngxName) { $feat = "NvidiaNgx"; $item.ShortDescription = $ngxName; $item.Description = $ngxName }
            }
            if ($feat -in @("ProxyHook", "LocalProxy")) {
                $proxyText = Get-ProxyDllDescription -Path $modPath
                if ($proxyText) { $item.ShortDescription = $proxyText }
            }
            if ($feat -and $NamedModHookCategories -contains $feat -and $fullDesc -match '(?i)proxy' -and
                -not $LiveHookDllShortDescriptions.ContainsKey($modName.ToLowerInvariant())) {
                # A proxy file name (dxgi.dll, version.dll ...) already identified as a specific mod
                $item.ShortDescription = "$($LiveHookFeatures[$feat].Label) (loaded as $modName)"
            }
            if ($feat) {
                if (-not $byFeature.ContainsKey($feat)) { $byFeature[$feat] = [System.Collections.Generic.List[object]]::new() }
                [void]$byFeature[$feat].Add($item)
            }
        }
        $proc.Refresh()
        if ($proc.HasExited) { throw "Target process exited during module scan (ExitCode=$($proc.ExitCode))." }
    } catch {
        $state = "INCONCLUSIVE"
        $message = $_.Exception.GetBaseException().Message
        $byFeature.Clear()
        # Real-time watch repeats this every poll; write the error once per target and message
        $errKey = "$TargetPid|$message"
        if ($Script:LastSnapshotErrorKey -ne $errKey) {
            $Script:LastSnapshotErrorKey = $errKey
            [void](Write-DiagnosticError -Source "LIVEHOOK" -Context "Get-ProcessHookSnapshot" -Target "PID=$TargetPid;Path=$GamePath" -ErrorRecord $_)
        }
    } finally {
        if ($proc) { $proc.Dispose() }
    }

    $antiCheat = @(Get-AntiCheatInfo -TargetPid $TargetPid -GamePath $GamePath -ModuleNames @($allModules | ForEach-Object { $_.Name }))

    if ($state -eq "PASS") {
        $matchedKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($list in $byFeature.Values) { foreach ($item in $list) { [void]$matchedKeys.Add($item.Key) } }
        try {
            $unrecognised = @(Get-UnrecognisedModules -Modules $allModules.ToArray() -GamePath $GamePath -MatchedKeys $matchedKeys)
            if ($unrecognised.Count -gt 0) {
                $byFeature["Unrecognised"] = [System.Collections.Generic.List[object]]::new()
                foreach ($u in $unrecognised) {
                    # Get-UnrecognisedModules writes the full details into Description and a short form into ShortDescription
                    [void]$byFeature["Unrecognised"].Add($u)
                }
            }
        } catch {
            [void](Write-DiagnosticError -Source "LIVEHOOK" -Context "Find unrecognised modules" -Target "PID=$TargetPid" -ErrorRecord $_)
        }
    }

    $findings = @()
    $gameRoot = Get-GameRootForPath -GamePath $GamePath
    foreach ($k in $LiveHookFeatures.Keys) {
        if ($byFeature.ContainsKey($k)) {
            $mods = $byFeature[$k].ToArray()
            # A group counts as a game component only when every DLL in it is one
            $origins = @($mods | ForEach-Object { Get-HookModuleOrigin -CategoryId $k -Path $_.Path -GameRoot $gameRoot } | Select-Object -Unique)
            $origin = if ($origins.Count -eq 1) { $origins[0] } elseif ($origins -contains "Overlay") { "Overlay" } else { "Mod" }
            $findings += [PSCustomObject]@{ Id = $k; Label = $LiveHookFeatures[$k].Label; Modules = $mods; Scope = "Loaded in process"; Origin = $origin }
        }
    }

    $historicalCapture = "Unknown"
    try {
        $val = Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" -Name "HistoricalCaptureEnabled" -ErrorAction Stop
        if ($null -ne $val.HistoricalCaptureEnabled) {
            if ([int]$val.HistoricalCaptureEnabled -eq 1) {
                $historicalCapture = "Enabled"
                $findings += [PSCustomObject]@{ Id = "WindowsCapture"; Label = $LiveHookFeatures["WindowsCapture"].Label; Modules = @(); Scope = "Record what happened is on"; Origin = "Overlay" }
            } else { $historicalCapture = "Off" }
        }
    } catch { Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Read HistoricalCaptureEnabled" -Target "HKCU GameDVR" -ErrorRecord $_ }

    Write-DiagnosticLog -Level "DEBUG" -Source "LIVEHOOK" -Message "Snapshot PID=$TargetPid | State=$state | Bitness=$bitness | Method=$moduleMethod | Modules=$($allModules.Count) | HookGroups=$($findings.Count) | Capture=$historicalCapture | AntiCheat=$(Format-AntiCheatText $antiCheat)"

    # Full module list, written once per target and again whenever the count changes. This is what
    # answers "why is X not detected?" without asking the user for a module dump.
    if ($Script:DebugEnabled -and $state -eq "PASS") {
        $listKey = "$TargetPid|$($allModules.Count)"
        if ($Script:LastModuleListKey -ne $listKey) {
            $Script:LastModuleListKey = $listKey
            Write-DiagnosticLog -Level "DEBUG" -Source "MODULES" -Message "--- Module list for PID=$TargetPid ($($allModules.Count) modules) ---"
            foreach ($m in ($allModules | Sort-Object Name)) {
                $extra = @()
                if ($m.Store) { $extra += "Store=$($m.Store)" }
                if ($m.Description) { $extra += "Desc=$($m.Description)" }
                $extraText = if ($extra.Count -gt 0) { " | " + ($extra -join " | ") } else { "" }
                Write-DiagnosticLog -Level "DEBUG" -Source "MODULES" -Message "$($m.Name) -> $($m.Path)$extraText"
            }
        }
    }

    # The program's own files that are not listed in any group (shown as one line)
    $listedKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($f in $findings) { foreach ($fm in @($f.Modules)) { [void]$listedKeys.Add($fm.Key) } }
    $ownFileCount = 0
    if ($gameRoot) {
        $rootPrefix = $gameRoot.TrimEnd('\') + '\'
        $ownFileCount = @($allModules | Where-Object { $_.Path -and $_.Path -ine $GamePath -and -not $listedKeys.Contains($_.Key) -and $_.Path.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase) }).Count
    }

    return [PSCustomObject]@{
        State = $state; Message = $message; Findings = $findings; GameRoot = $gameRoot; TotalModuleCount = $allModules.Count; HistoricalCapture = $historicalCapture; OwnFileCount = $ownFileCount
        Bitness = $bitness; ModuleMethod = $moduleMethod; AntiCheat = $antiCheat; ModuleKeys = @($allModules | ForEach-Object { $_.Key })
    }
}

# --- BLOCK / RESTORE ENGINE ---
# The GUI buttons, both dialogs and -AutoBlock all go through these functions, so an item is
# detected, identified, blocked and restored the same way everywhere.
$AllTargetKinds     = @("DLL", "VULKAN", "GAMEBAR", "SVC", "RUN", "SHORTCUT", "TASK", "REG")
$OverlayTargetKinds = @("DLL", "VULKAN", "GAMEBAR")
$BlockBadges   = @{ DLL = "BLOCKED DLL"; VULKAN = "DISABLED VULKAN"; GAMEBAR = "DISABLED"; SVC = "MANUAL"; RUN = "DISABLED RUN"; SHORTCUT = "MOVED SHORTCUT"; TASK = "DISABLED TASK"; REG = "TURNED OFF" }
$RestoreBadges = @{ DLL = "RESTORED DLL"; VULKAN = "ENABLED VULKAN"; GAMEBAR = "ENABLED"; SVC = "AUTO / STARTED"; RUN = "ENABLED RUN"; SHORTCUT = "RESTORED SHORTCUT"; TASK = "ENABLED TASK"; REG = "RESTORED SETTING" }

function New-BlockTarget {
    param($Id, $Kind, $App, $DetailText, $LogName, $IsBlocked, $RawObject, $ExcludedIds)
    $isExcluded = Test-ItemExcluded -Id $Id -ExcludedIds $ExcludedIds
    # Under SYSTEM, per-user Run keys appear as HKU\<SID>; exclusions are saved as HKCU
    if (-not $isExcluded -and $Kind -eq "RUN") {
        $isExcluded = Test-ItemExcluded -Id ($Id -replace 'HKU:\\S-1-5-21-[\d-]+\\', 'HKCU:\') -ExcludedIds $ExcludedIds
    }
    return [PSCustomObject]@{
        Id = $Id; Kind = $Kind; App = $App; DetailText = $DetailText; LogName = $LogName
        IsBlocked = [bool]$IsBlocked; IsExcluded = [bool]$isExcluded; RawObject = $RawObject
        # Set by Get-BlockTargets when a service is kept only because its app still starts with Windows
        KeptWith = $null
    }
}

# Groups that are categories, not one vendor's app: keeping one startup entry there must not keep other services
$CompanionSkipGroups = @("WINDOWS", "TELEMETRY", "BACKGROUND UPDATERS", "OTHER")

# Apps whose startup entry or shortcut is on the Exclusions List. Their services are kept too: an app that
# still starts with Windows usually needs them, and asks for admin permission at every start when they are
# set to Manual (NZXT CAM and CAM Service, for example).
function Get-StartupKeptApps {
    param($Targets, [string[]]$Kinds, [string[]]$ExcludedIds, [switch]$IncludeOptional)
    if (-not @($ExcludedIds | Where-Object { "$_" -like "RUN|*" -or "$_" -like "SHORTCUT|*" }).Count) { return @() }
    $startup = @($Targets | Where-Object { $_.Kind -in @("RUN", "SHORTCUT") })
    if (-not (($Kinds -contains "RUN") -and ($Kinds -contains "SHORTCUT"))) {
        $startup = @(Get-BlockTargets -Kinds @("RUN", "SHORTCUT") -ExcludedIds $ExcludedIds -IncludeOptional:$IncludeOptional)
    }
    return @($startup | Where-Object { $_.IsExcluded -and $CompanionSkipGroups -notcontains $_.App } | ForEach-Object { $_.App } | Sort-Object -Unique)
}

function Get-BlockTargets {
    param(
        [string[]]$Kinds = $AllTargetKinds,
        [string[]]$ExcludedIds = @(),
        # Also list items that are only blocked when their opt-in setting is on (Steam Fossilize, AI assistants, updaters)
        [switch]$IncludeOptional
    )
    $list = [System.Collections.Generic.List[object]]::new()
    $skipFossilize = (-not $IncludeOptional) -and -not (Get-BlockSteamFossilize)
    if ($Kinds -contains "DLL") {
        foreach ($f in @(Get-OverlayDLLs)) {
            if ($skipFossilize -and (Test-IsSteamFossilizeItem $f.Name)) { continue }
            if ((-not $IncludeOptional) -and (Test-IsAmdOverlayItem $f.Name) -and -not (Get-BlockAmdOverlay)) { continue }
            if ((-not $IncludeOptional) -and (Test-IsNvTelemetryItem $f.Name) -and -not (Get-BlockNvTelemetry)) { continue }
            if ((-not $IncludeOptional) -and (Test-IsDeepDvcItem $f.FullName) -and -not (Get-BlockDeepDvc)) { continue }
            $dllApp = Get-AppGroupName "$($f.Name) $($f.FullName)"
            [void]$list.Add((New-BlockTarget -Id "DLL|$($f.FullName)" -Kind "DLL" -App $dllApp `
                -DetailText "[Overlay DLL] $($f.Name)  ($(Hide-Username $f.FullName))" -LogName (Hide-Username $f.FullName) `
                -IsBlocked $f.IsBlocked -RawObject $f -ExcludedIds $ExcludedIds))
        }
    }
    if ($Kinds -contains "VULKAN") {
        foreach ($l in @(Get-VulkanLayersList)) {
            if ($skipFossilize -and (Test-IsSteamFossilizeItem $l.Name)) { continue }
            [void]$list.Add((New-BlockTarget -Id "VULKAN|$($l.Key)|$($l.Name)" -Kind "VULKAN" -App (Get-AppGroupName $l.Name) `
                -DetailText "[Vulkan Layer] $(Hide-Username $l.Name)" -LogName (Hide-Username $l.Name) `
                -IsBlocked $l.IsDisabled -RawObject $l -ExcludedIds $ExcludedIds))
        }
    }
    if ($Kinds -contains "GAMEBAR") {
        [void]$list.Add((New-BlockTarget -Id "GAMEBAR|XBOX" -Kind "GAMEBAR" -App "XBOX" `
            -DetailText "[Game capture] Windows game capture (Game DVR) and Game Bar's controller button" -LogName "Windows game capture (Game DVR) and Game Bar's controller button" `
            -IsBlocked (Get-GameBarStatus) -RawObject $null -ExcludedIds $ExcludedIds))
    }
    if ($Kinds -contains "SVC") {
        foreach ($svc in @(Get-UtilityServices -IncludeOptional:$IncludeOptional)) {
            [void]$list.Add((New-BlockTarget -Id "SVC|$($svc.Name)" -Kind "SVC" -App (Get-AppGroupName "$($svc.Name) $($svc.DisplayName)") `
                -DetailText "[Service] $($svc.DisplayName) ($($svc.Name)) [Start: $(Get-ServiceStartTypeEffective $svc)]" -LogName "$($svc.DisplayName) ($($svc.Name))" `
                -IsBlocked (Test-ServiceBlocked $svc) -RawObject $svc -ExcludedIds $ExcludedIds))
        }
    }
    if ($Kinds -contains "RUN") {
        foreach ($item in @(Get-UtilityStartupItems -IncludeOptional:$IncludeOptional)) {
            [void]$list.Add((New-BlockTarget -Id "RUN|$($item.RunPath)|$($item.Name)" -Kind "RUN" -App (Get-AppGroupName "$($item.Name) $($item.Command)") `
                -DetailText "[Startup Run] $($item.Name)  ($(Hide-Username $item.RunPath))" -LogName $item.Name `
                -IsBlocked $item.IsDisabled -RawObject $item -ExcludedIds $ExcludedIds))
        }
    }
    if ($Kinds -contains "SHORTCUT") {
        foreach ($sc in @(Get-UtilityStartupShortcuts)) {
            [void]$list.Add((New-BlockTarget -Id "SHORTCUT|$($sc.OrigFolder)|$($sc.Name)" -Kind "SHORTCUT" -App (Get-AppGroupName "$($sc.Name) $($sc.FullPath)") `
                -DetailText "[Startup Shortcut] $($sc.Name) ($(Hide-Username $sc.OrigFolder))" -LogName $sc.Name `
                -IsBlocked $sc.IsDisabled -RawObject $sc -ExcludedIds $ExcludedIds))
        }
    }
    if ($Kinds -contains "TASK") {
        foreach ($task in @(Get-UtilityScheduledTasks -IncludeOptional:$IncludeOptional)) {
            [void]$list.Add((New-BlockTarget -Id "TASK|$($task.TaskPath)$($task.TaskName)" -Kind "TASK" -App (Get-AppGroupName "$($task.TaskPath)$($task.TaskName)") `
                -DetailText "[Scheduled Task] $($task.TaskPath)$($task.TaskName) [$($task.State)]" -LogName "$($task.TaskPath)$($task.TaskName)" `
                -IsBlocked ($task.State -eq "Disabled") -RawObject $task -ExcludedIds $ExcludedIds))
        }
    }
    if ($Kinds -contains "REG") {
        foreach ($pol in @(Get-WindowsPolicyItems)) {
            if (-not $IncludeOptional -and $pol.Category -and -not (Get-OptionalCategoryEnabled $pol.Category)) { continue }
            if ($pol.IsProtected -and -not $pol.IsBlocked) { continue }
            [void]$list.Add((New-BlockTarget -Id "REG|$($pol.Id)" -Kind "REG" -App $pol.App `
                -DetailText "[Windows setting] $($pol.Name)" -LogName $pol.Name `
                -IsBlocked $pol.IsBlocked -RawObject $pol -ExcludedIds $ExcludedIds))
        }
    }
    if ($Kinds -contains "SVC") {
        $keptApps = @(Get-StartupKeptApps -Targets $list -Kinds $Kinds -ExcludedIds $ExcludedIds -IncludeOptional:$IncludeOptional)
        if ($keptApps.Count) {
            foreach ($t in $list) {
                if ($t.Kind -ne "SVC" -or $t.IsExcluded -or $keptApps -notcontains $t.App) { continue }
                $t.IsExcluded = $true
                $t.KeptWith = $t.App
                $t.DetailText = "$($t.DetailText)  - kept: its app starts with Windows"
            }
        }
    }
    $summary = @($list | Group-Object Kind | Sort-Object Name | ForEach-Object {
        $b = @($_.Group | Where-Object { $_.IsBlocked }).Count
        $e = @($_.Group | Where-Object { $_.IsExcluded }).Count
        "$($_.Name)=$($_.Count) (blocked $b, excluded $e)"
    })
    Write-DiagnosticLog -Level "DEBUG" -Source "TARGETS" -Message "Targets found: $($summary -join ', ')"
    if ($Script:DebugEnabled) {
        foreach ($t in $list) {
            Write-DiagnosticLog -Level "DEBUG" -Source "TARGETS" -Message "$($t.Kind) | Blocked=$($t.IsBlocked) | Excluded=$($t.IsExcluded) | App=$($t.App) | $($t.Id)"
        }
    }
    return $list.ToArray()
}

function Get-UserHiveRoots {
    $isSystem = [System.Security.Principal.WindowsIdentity]::GetCurrent().IsSystem
    if ($isSystem) {
        if (-not (Get-PSDrive -Name "HKU" -ErrorAction SilentlyContinue)) {
            New-PSDrive -Name "HKU" -PSProvider Registry -Root "HKEY_USERS" -Scope Script -ErrorAction SilentlyContinue | Out-Null
        }
        $sids = @(Get-ChildItem -Path "HKU:\" -ErrorAction SilentlyContinue |
            Where-Object { $_.PSChildName -match '^S-1-5-21-[\d-]+$' } |
            ForEach-Object { "HKU:\$($_.PSChildName)" })
        if ($sids.Count -gt 0) { return $sids }
    }
    return "HKCU:"
}

# Applies the block for one target. Throws if it could not be applied.
# Set-Service is refused ("Access is denied") for services that Store/MSIX-packaged apps install,
# such as Claude's CoworkVMService, even from an elevated session. Fall back to the service's
# registry Start value (2 = Automatic, 3 = Manual), which the Service Control Manager reads at the next boot.
# Start type as it will apply at the next boot. A registry change made by the fallback above is only
# picked up by the Service Control Manager after a restart, so Get-Service still reports the old type until then.
function Get-ServiceStartTypeEffective {
    param($Service)
    $type = "$($Service.StartType)"
    try {
        $start = (Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Services\$($Service.Name)" -Name "Start" -ErrorAction Stop).Start
        switch ([int]$start) { 2 { $type = "Automatic" } 3 { $type = "Manual" } 4 { $type = "Disabled" } }
    } catch { }
    return $type
}

# Stop-Service and Start-Service wait until the service has fully stopped or started, with no time limit.
# A service that is still starting (for example right after Restore Everything) cannot be stopped until it
# has started, so Block Everything froze the window for 20 seconds on one slow service. These send the
# request and wait at most a few seconds; the service finishes stopping or starting on its own, and its
# start type is already set, so nothing is lost. Services that others depend on still use Stop-Service -Force,
# which stops the dependents too.
function Stop-ServiceQuick {
    param([string]$Name, [int]$WaitSeconds = 2)
    $sc = $null
    try {
        $sc = New-Object System.ServiceProcess.ServiceController $Name
        $sc.Refresh()
        $status = $sc.Status
        if ($status -in @([System.ServiceProcess.ServiceControllerStatus]::Stopped, [System.ServiceProcess.ServiceControllerStatus]::StopPending)) { return }
        if ($status -eq [System.ServiceProcess.ServiceControllerStatus]::StartPending) {
            try { $sc.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Running, [TimeSpan]::FromSeconds($WaitSeconds)) } catch { }
            $sc.Refresh()
            if ($sc.Status -ne [System.ServiceProcess.ServiceControllerStatus]::Running) {
                Write-DiagnosticLog -Level "INFO" -Source "SERVICE" -Message "$Name is still starting; it is set to start manually and stops at the next restart."
                return
            }
        }
        if (@($sc.DependentServices | Where-Object { $_.Status -ne [System.ServiceProcess.ServiceControllerStatus]::Stopped }).Count -gt 0) {
            Stop-Service -Name $Name -Force -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            return
        }
        if (-not $sc.CanStop) { return }
        $sc.Stop()
        try { $sc.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Stopped, [TimeSpan]::FromSeconds($WaitSeconds)) } catch { }
    } catch {
        Write-DiagnosticLog -Level "INFO" -Source "SERVICE" -Message "Could not stop $($Name): $($_.Exception.Message)"
    } finally {
        if ($sc) { $sc.Dispose() }
    }
}

function Start-ServiceQuick {
    param([string]$Name, [int]$WaitSeconds = 2)
    $sc = $null
    try {
        $sc = New-Object System.ServiceProcess.ServiceController $Name
        $sc.Refresh()
        if ($sc.Status -in @([System.ServiceProcess.ServiceControllerStatus]::Running, [System.ServiceProcess.ServiceControllerStatus]::StartPending)) { return }
        $sc.Start()
        try { $sc.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Running, [TimeSpan]::FromSeconds($WaitSeconds)) } catch { }
    } catch {
        Write-DiagnosticLog -Level "INFO" -Source "SERVICE" -Message "Could not start $($Name): $($_.Exception.Message)"
    } finally {
        if ($sc) { $sc.Dispose() }
    }
}

function Set-ServiceStartMode {
    param([string]$Name, [ValidateSet("Manual", "Automatic", "Disabled")][string]$Mode)
    try {
        Set-Service -Name $Name -StartupType $Mode -ErrorAction Stop
        return
    } catch {
        $firstError = $_.Exception.Message
    }
    $key = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
    $startValue = switch ($Mode) { "Manual" { 3 } "Disabled" { 4 } default { 2 } }
    try {
        if (-not (Test-Path -LiteralPath $key)) { throw "service registry key not found" }
        Set-ItemProperty -LiteralPath $key -Name "Start" -Value $startValue -Type DWord -ErrorAction Stop
        if ($Mode -ne "Automatic") { Remove-ItemProperty -LiteralPath $key -Name "DelayedAutostart" -ErrorAction SilentlyContinue }
        Write-DiagnosticLog -Level "INFO" -Source "SERVICE" -Message "Set-Service refused for $Name ($firstError); set registry Start=$startValue instead."
    } catch {
        throw "Windows does not allow changing the startup type of '$Name' (it belongs to a Store/MSIX-packaged app). Set-Service: $firstError | Registry: $($_.Exception.Message)"
    }
}

function Set-TargetBlocked {
    param($Target)
    $ErrorActionPreference = "Stop"
    $o = $Target.RawObject
    switch ($Target.Kind) {
        "DLL" {
            if (Test-IsNvTelemetryItem $o.Name) { Set-InteractiveOnlyBlock -Path $o.FullName; return }
            $acl = Get-Acl -LiteralPath $o.FullName
            $acl.SetAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($EveryoneSID, "ReadAndExecute", "Deny")))
            Set-Acl -LiteralPath $o.FullName -AclObject $acl
        }
        "VULKAN" {
            Set-ItemProperty -Path $o.Key -Name $o.Name -Value 1 -Type DWord
        }
        "GAMEBAR" {
            foreach ($hive in @(Get-UserHiveRoots)) {
                $dvr = "$hive\Software\Microsoft\Windows\CurrentVersion\GameDVR"
                $cfg = "$hive\System\GameConfigStore"
                $bar = "$hive\Software\Microsoft\GameBar"
                # Create only when missing: New-Item -Force on an existing registry key wipes its contents.
                foreach ($key in @($dvr, $cfg, $bar)) {
                    if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
                }
                Set-ItemProperty -Path $dvr -Name "AppCaptureEnabled" -Value 0 -Type DWord
                Set-ItemProperty -Path $cfg -Name "GameDVR_Enabled" -Value 0 -Type DWord
                # The controller's Xbox button no longer opens Game Bar over the game (Steam can use the button instead)
                Set-ItemProperty -Path $bar -Name "UseNexusForGameBarEnabled" -Value 0 -Type DWord
                Remove-ItemProperty -Path $cfg -Name "GameDVR_FSEBehaviorMode" -ErrorAction SilentlyContinue
            }
        }
        "SVC" {
            if (-not (Test-ServiceBlocked $o)) { Set-ServiceStartMode -Name $o.Name -Mode (Get-ServiceTargetMode $o) }
            # Never waits long, so the window does not freeze on a slow service (see Stop-ServiceQuick)
            Stop-ServiceQuick -Name $o.Name
        }
        "RUN" {
            if ($o.PSObject.Properties['AppxStatePath'] -and $o.AppxStatePath) {
                # 1 = turned off by the user, as Task Manager does
                Set-ItemProperty -LiteralPath $o.AppxStatePath -Name "State" -Value 1 -Type DWord
                return
            }
            $disabledBytes = [byte[]](0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00)
            if (-not (Test-Path $o.ApprovedPath)) { New-Item -Path $o.ApprovedPath -Force | Out-Null }
            Set-ItemProperty -Path $o.ApprovedPath -Name $o.Name -Value $disabledBytes -Type Binary
        }
        "SHORTCUT" {
            if (-not $o.IsDisabled) {
                $sub = if ($o.OrigFolder -eq $StartupFolderPaths[0]) { "User" } else { "Common" }
                $dest = Join-Path $StartupBackupDir $sub
                foreach ($dir in @($StartupBackupDir, $dest)) { Protect-AdminDirectory -Path $dir }
                Move-Item -LiteralPath $o.FullPath -Destination (Join-Path $dest $o.Name) -Force
            }
        }
        "TASK" {
            if ($o.State -ne "Disabled") { Disable-ScheduledTask -TaskName $o.TaskName -TaskPath $o.TaskPath | Out-Null }
        }
        "REG" {
            Set-WindowsPolicyBlocked -Item $o
        }
    }
}

# Restores one target to its default state. Returns $true if something was written. Throws on failure.
function Set-TargetRestored {
    param($Target)
    $ErrorActionPreference = "Stop"
    $o = $Target.RawObject
    switch ($Target.Kind) {
        "DLL" {
            $acl = Get-Acl -LiteralPath $o.FullName
            $removed = $false
            foreach ($rule in @($acl.Access)) {
                if (Test-IsEveryoneDenyRule $rule) { [void]$acl.RemoveAccessRule($rule); $removed = $true }
            }
            if ($removed) { Set-Acl -LiteralPath $o.FullName -AclObject $acl }
            return $removed
        }
        "VULKAN" {
            Set-ItemProperty -Path $o.Key -Name $o.Name -Value 0 -Type DWord
            return $true
        }
        "GAMEBAR" {
            $pairs = @(
                @("HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR", "AppCaptureEnabled"),
                @("HKCU:\System\GameConfigStore", "GameDVR_Enabled"),
                @("HKCU:\Software\Microsoft\GameBar", "UseNexusForGameBarEnabled")
            )
            foreach ($pair in $pairs) {
                if (-not (Test-Path $pair[0])) { New-Item -Path $pair[0] -Force | Out-Null }
                Set-ItemProperty -Path $pair[0] -Name $pair[1] -Value 1 -Type DWord
            }
            return $true
        }
        "SVC" {
            if ((Get-ServiceStartTypeEffective $o) -ne "Automatic") { Set-ServiceStartMode -Name $o.Name -Mode Automatic }
            Start-ServiceQuick -Name $o.Name
            return $true
        }
        "RUN" {
            if ($o.PSObject.Properties['AppxStatePath'] -and $o.AppxStatePath) {
                if (-not (Test-Path -LiteralPath $o.AppxStatePath)) { return $false }
                Set-ItemProperty -LiteralPath $o.AppxStatePath -Name "State" -Value 2 -Type DWord
                return $true
            }
            if (-not (Test-Path $o.ApprovedPath)) { return $false }
            $enabledBytes = [byte[]](0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00)
            Set-ItemProperty -Path $o.ApprovedPath -Name $o.Name -Value $enabledBytes -Type Binary
            return $true
        }
        "SHORTCUT" {
            if (-not $o.IsDisabled) { return $false }
            if (-not (Test-Path -LiteralPath $o.OrigFolder)) { New-Item -Path $o.OrigFolder -ItemType Directory -Force | Out-Null }
            Move-Item -LiteralPath $o.FullPath -Destination (Join-Path $o.OrigFolder $o.Name) -Force
            return $true
        }
        "TASK" {
            if ($o.State -ne "Disabled") { return $false }
            Enable-ScheduledTask -TaskName $o.TaskName -TaskPath $o.TaskPath | Out-Null
            return $true
        }
        "REG" {
            return (Restore-WindowsPolicy -Item $o)
        }
    }
    return $false
}

# Pre-load exclusions so the one-time snapshot is logged at startup
$null = Get-SavedExclusions

# With the setting off, Steam Fossilize items blocked earlier (by an older ZeroHook, or before the
# setting was turned off) are put back to default. -Quiet writes to the diagnostic log only.
# With 'AMD overlay' unticked, AMD's overlay hook DLLs blocked earlier are put back
function Restore-AmdOverlayTargets {
    param([switch]$Quiet)
    $restored = 0
    $targets = @(Get-BlockTargets -Kinds @("DLL") -IncludeOptional | Where-Object { $_.IsBlocked -and (Test-IsAmdOverlayItem $_.Id) })
    foreach ($t in $targets) {
        try {
            if (Set-TargetRestored -Target $t) { $restored++ }
            Write-DiagnosticLog -Level "INFO" -Source "AMD" -Message "Restored, AMD overlay blocking is off: $($t.LogName)"
            if (-not $Quiet) { Add-Log -Badge "[RESTORED][AMD] " -Message $t.LogName -BadgeColor "Cyan" -NoScroll -NoDiag }
        } catch {
            $errCtx = Write-DiagnosticError -Source "AMD" -Context "Restore DLL" -Target $t.Id -ErrorRecord $_
            if (-not $Quiet) { Add-Log -Badge "[FAILED RESTORE][AMD] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag }
        }
    }
    return $restored
}

# With 'NVIDIA telemetry' unticked, the telemetry DLLs blocked earlier are put back
function Restore-NvTelemetryTargets {
    param([switch]$Quiet)
    $restored = 0
    $targets = @(Get-BlockTargets -Kinds @("DLL") -IncludeOptional | Where-Object { $_.IsBlocked -and (Test-IsNvTelemetryItem $_.Id) })
    foreach ($t in $targets) {
        try {
            if (Set-TargetRestored -Target $t) { $restored++ }
            Write-DiagnosticLog -Level "INFO" -Source "NVIDIA" -Message "Restored, NVIDIA telemetry blocking is off: $($t.LogName)"
            if (-not $Quiet) { Add-Log -Badge "[RESTORED][NVIDIA] " -Message $t.LogName -BadgeColor "Cyan" -NoScroll -NoDiag }
        } catch {
            $errCtx = Write-DiagnosticError -Source "NVIDIA" -Context "Restore DLL" -Target $t.Id -ErrorRecord $_
            if (-not $Quiet) { Add-Log -Badge "[FAILED RESTORE][NVIDIA] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag }
        }
    }
    return $restored
}

# With 'RTX Dynamic Vibrance' unticked, the plugins blocked earlier are put back
function Restore-DeepDvcTargets {
    param([switch]$Quiet)
    $restored = 0
    $targets = @(Get-BlockTargets -Kinds @("DLL") -IncludeOptional | Where-Object { $_.IsBlocked -and (Test-IsDeepDvcItem $_.Id) })
    foreach ($t in $targets) {
        try {
            if (Set-TargetRestored -Target $t) { $restored++ }
            Write-DiagnosticLog -Level "INFO" -Source "NVIDIA" -Message "Restored, RTX Dynamic Vibrance blocking is off: $($t.LogName)"
            if (-not $Quiet) { Add-Log -Badge "[RESTORED][NVIDIA] " -Message $t.LogName -BadgeColor "Cyan" -NoScroll -NoDiag }
        } catch {
            $errCtx = Write-DiagnosticError -Source "NVIDIA" -Context "Restore DLL" -Target $t.Id -ErrorRecord $_
            if (-not $Quiet) { Add-Log -Badge "[FAILED RESTORE][NVIDIA] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag }
        }
    }
    return $restored
}

function Restore-SteamFossilizeTargets {
    param([switch]$Quiet)
    $restored = 0
    $targets = @(Get-BlockTargets -Kinds @("DLL", "VULKAN") -IncludeOptional | Where-Object { $_.IsBlocked -and (Test-IsSteamFossilizeItem $_.Id) })
    foreach ($t in $targets) {
        try {
            if (Set-TargetRestored -Target $t) { $restored++ }
            Write-DiagnosticLog -Level "INFO" -Source "FOSSILIZE" -Message "Restored, Steam Fossilize blocking is off: $($t.Kind) | $($t.LogName)"
            if (-not $Quiet) { Add-Log -Badge "[KEPT ON - FOSSILIZE SETTING][$($t.App)] " -Message $t.LogName -BadgeColor "Cyan" -NoScroll -NoDiag }
        } catch {
            $errCtx = Write-DiagnosticError -Source "FOSSILIZE" -Context "Restore $($t.Kind)" -Target $t.Id -ErrorRecord $_
            if (-not $Quiet) { Add-Log -Badge "[FAILED RESTORE][$($t.App)] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag }
        }
    }
    return $restored
}

# --- UPDATER (shared by the app and Auto-Run) ---
# Parses "1.1.1", "v1.1.1", "v.1.0.6", "1.1.1 beta1" or "v1.1.2-rc.2" into numbers plus an optional pre-release tag.
function ConvertTo-ZeroHookVersion {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    if ($Text -notmatch '^\s*[vV]?\.?\s*(\d+)\.(\d+)(?:\.(\d+))?(?:\.(\d+))?\s*[-_ ]?\s*(?:([A-Za-z]+)\s*\.?\s*(\d*))?') { return $null }
    $nums = @([int]$Matches[1], [int]$Matches[2], $(if ($Matches[3]) { [int]$Matches[3] } else { 0 }), $(if ($Matches[4]) { [int]$Matches[4] } else { 0 }))
    $pre = if ($Matches[5]) { $Matches[5].ToLowerInvariant() } else { "" }
    $preNum = if ($Matches[6]) { [int]$Matches[6] } else { 0 }
    return [PSCustomObject]@{ Numbers = $nums; Pre = $pre; PreNum = $preNum }
}

# 1 if A is newer than B, -1 if older, 0 if the same. A release is newer than any pre-release of the same number.
function Compare-ZeroHookVersion {
    param($A, $B)
    for ($i = 0; $i -lt 4; $i++) {
        if ($A.Numbers[$i] -gt $B.Numbers[$i]) { return 1 }
        if ($A.Numbers[$i] -lt $B.Numbers[$i]) { return -1 }
    }
    if (-not $A.Pre -and -not $B.Pre) { return 0 }
    if (-not $A.Pre) { return 1 }
    if (-not $B.Pre) { return -1 }
    $rank = @{ alpha = 1; a = 1; beta = 2; b = 2; pre = 3; preview = 3; rc = 4 }
    $ra = if ($rank.ContainsKey($A.Pre)) { $rank[$A.Pre] } else { 0 }
    $rb = if ($rank.ContainsKey($B.Pre)) { $rank[$B.Pre] } else { 0 }
    if ($ra -ne $rb) { return [Math]::Sign($ra - $rb) }
    return [Math]::Sign($A.PreNum - $B.PreNum)
}

# Refuses a download that does not match GitHub's SHA-256 for the file, or does not look like ZeroHook
function Test-UpdateDownload {
    param([string]$Path, $Asset, [string]$Kind)
    $item = Get-Item -LiteralPath $Path -ErrorAction Stop
    if ($Asset -and $Asset.size -and $item.Length -ne [long]$Asset.size) { throw "Download is incomplete ($($item.Length) of $($Asset.size) bytes)." }
    if ($Asset -and "$($Asset.digest)" -match '^sha256:([0-9a-fA-F]{64})$') {
        $expected = $Matches[1]
        $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
        if ($actual -ine $expected) { throw "Downloaded file does not match GitHub's checksum." }
    }
    if ($Kind -eq "EXE") {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        if ($bytes.Length -lt 100KB -or $bytes[0] -ne 0x4D -or $bytes[1] -ne 0x5A) { throw "Downloaded file is not a valid program." }
        if ("$($item.VersionInfo.ProductName)" -ne "ZeroHook") { throw "Downloaded program is not ZeroHook (product name '$($item.VersionInfo.ProductName)')." }
    } else {
        $text = [System.IO.File]::ReadAllText($Path)
        if ($text.Length -lt 100000 -or $text -notmatch '\$AppVersion\s*=' -or $text -notmatch 'ZeroHook_AutoBlock') { throw "Downloaded script does not look like ZeroHook." }
        $parseErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$parseErrors)
        if (@($parseErrors).Count -gt 0) { throw "Downloaded script has errors: $($parseErrors[0].Message)" }
    }
}

function Get-CheckForUpdates {
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['CheckForUpdates']) { return [bool]$s.CheckForUpdates }
    return [bool]$DefaultCheckForUpdates
}

function Get-AutoInstallUpdates {
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['AutoInstallUpdates']) { return [bool]$s.AutoInstallUpdates }
    return [bool]$DefaultAutoInstallUpdates
}

# The newest release on GitHub that is newer than this version, or $null. Pre-releases count only when this
# version is a pre-release itself.
function Get-NewestZeroHookRelease {
    param([string]$Json)
    $current = ConvertTo-ZeroHookVersion $AppDisplayVersion
    $includePre = [bool]$current.Pre
    $best = $null; $bestVer = $null
    foreach ($rel in @((ConvertFrom-Json $Json) | ForEach-Object { $_ })) {
        if ($rel.draft) { continue }
        if ($rel.prerelease -and -not $includePre) { continue }
        $v = ConvertTo-ZeroHookVersion ([string]$rel.tag_name)
        if (-not $v) { continue }
        if ((Compare-ZeroHookVersion $v $current) -le 0) { continue }
        if (-not $best -or (Compare-ZeroHookVersion $v $bestVer) -gt 0) { $best = $rel; $bestVer = $v }
    }
    return $best
}

# Auto-Run keeps its own copy of ZeroHook up to date, so new blocks and fixes reach PCs where the app is rarely
# opened. Only when "Check for updates on start" and "Install updates automatically" are both ticked, at most every
# $AutoRunUpdateHours hours, and only Auto-Run's protected copy in ProgramData is replaced, never the ZeroHook.exe
# the user starts (the app updates itself the next time it opens). Downloads get the same checks as the app's
# updater; a new exe must also be signed like this one when this one is signed. Returns the new copy's path, or
# $null when nothing was installed.
function Invoke-AutoRunUpdate {
    $hostInfo = Get-HostRuntimeInfo
    $isExe = [bool]$hostInfo.IsPortableExe
    $target = if ($isExe) { $hostInfo.ExePath } else { $hostInfo.SourceScriptPath }
    # Left over from the last update; that exe is no longer running
    if ($isExe -and $target -and (Test-Path -LiteralPath "$target.old")) { Remove-Item -LiteralPath "$target.old" -Force -ErrorAction SilentlyContinue }
    if (-not (Get-CheckForUpdates) -or -not (Get-AutoInstallUpdates)) {
        Write-DiagnosticLog -Level "DEBUG" -Source "UPDATE" -Message "Auto-Run update check skipped: 'Install updates automatically' or 'Check for updates on start' is off."
        return $null
    }
    if (-not $target -or ($target -ne $LocalExePath -and $target -ne $LocalScriptPath)) {
        Write-DiagnosticLog -Level "DEBUG" -Source "UPDATE" -Message "Auto-Run update check skipped: Auto-Run is not running its own copy ($(Hide-Username "$target"))."
        return $null
    }
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['LastAutoRunUpdateCheckUtc']) {
        $last = [DateTime]::MinValue
        if ([DateTime]::TryParse([string]$s.LastAutoRunUpdateCheckUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$last) -and
            ([DateTime]::UtcNow - $last.ToUniversalTime()).TotalHours -lt $AutoRunUpdateHours) { return $null }
    }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $headers = @{ 'User-Agent' = 'ZeroHook-Updater' }
    # The network may not be up yet a minute after sign-in: one more try 20 seconds later
    $json = $null
    for ($try = 1; $try -le 2 -and -not $json; $try++) {
        try {
            $json = [string](Invoke-WebRequest -Uri "https://api.github.com/repos/$UpdateRepo/releases?per_page=20" -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop `
                -Headers @{ 'User-Agent' = 'ZeroHook-Updater'; 'Accept' = 'application/vnd.github+json' }).Content
        } catch {
            if ($try -ge 2) {
                Write-DiagnosticLog -Level "WARN" -Source "UPDATE" -Message "Auto-Run could not reach GitHub to check for updates; it tries again at the next sign-in. ($($_.Exception.Message))" -ForceTrim
                return $null
            }
            Start-Sleep -Seconds 20
        }
    }
    Save-ZeroHookSetting -Name 'LastAutoRunUpdateCheckUtc' -Value ([DateTime]::UtcNow.ToString("o"))
    $rel = Get-NewestZeroHookRelease -Json $json
    if (-not $rel) {
        Write-DiagnosticLog -Level "INFO" -Source "UPDATE" -Message "Auto-Run update check: up to date (v$AppDisplayVersion)."
        return $null
    }
    $tag = [string]$rel.tag_name
    $label = $tag.TrimStart('v', 'V', '.')
    # Never install the same release twice: if it did not change the version, leave it to the user
    if ($s -and $s.PSObject.Properties['LastAutoRunInstalledTag'] -and [string]$s.LastAutoRunInstalledTag -eq $tag) {
        Write-DiagnosticLog -Level "WARN" -Source "UPDATE" -Message "Auto-Run skipped $tag`: it was installed before but the version did not change." -ForceTrim
        return $null
    }
    Write-DiagnosticLog -Level "INFO" -Source "UPDATE" -Message "Auto-Run is installing ZeroHook $tag (was v$AppDisplayVersion)." -ForceTrim
    $assets = @($rel.assets)
    $newFile = "$target.update"
    try {
        if ($isExe) {
            $asset = @($assets | Where-Object { $_.name -ieq "ZeroHook.exe" }) + @($assets | Where-Object { $_.name -match '(?i)^ZeroHook.*\.exe$' }) | Select-Object -First 1
            if (-not $asset) { throw "Release $tag has no ZeroHook.exe attached." }
            Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $newFile -UseBasicParsing -TimeoutSec 120 -Headers $headers -ErrorAction Stop
            Test-UpdateDownload -Path $newFile -Asset $asset -Kind "EXE"
            # Runs as admin with nobody watching, so a signed copy is only replaced by one with the same signer
            $mySig = Get-AuthenticodeSignature -LiteralPath $target
            if ($mySig.Status -eq 'Valid' -and $mySig.SignerCertificate) {
                $newSig = Get-AuthenticodeSignature -LiteralPath $newFile
                if ($newSig.Status -ne 'Valid' -or -not $newSig.SignerCertificate -or $newSig.SignerCertificate.Subject -ne $mySig.SignerCertificate.Subject) {
                    throw "Downloaded program is not signed like this copy of ZeroHook (signature: $($newSig.Status))."
                }
            }
            $oldFile = "$target.old"
            if (Test-Path -LiteralPath $oldFile) { Remove-Item -LiteralPath $oldFile -Force -ErrorAction Stop }
            # A running exe can be renamed but not overwritten: move it aside, put the new one in its place
            [System.IO.File]::Move($target, $oldFile)
            try { [System.IO.File]::Move($newFile, $target) } catch { [System.IO.File]::Move($oldFile, $target); throw }
        } else {
            $asset = @($assets | Where-Object { $_.name -ieq "ZeroHook.ps1" }) | Select-Object -First 1
            $url = if ($asset) { $asset.browser_download_url } else { "https://raw.githubusercontent.com/$UpdateRepo/$tag/ZeroHook.ps1" }
            Invoke-WebRequest -Uri $url -OutFile $newFile -UseBasicParsing -TimeoutSec 120 -Headers $headers -ErrorAction Stop
            Test-UpdateDownload -Path $newFile -Asset $asset -Kind "PS1"
            Copy-Item -LiteralPath $target -Destination "$target.bak" -Force -ErrorAction Stop
            Copy-Item -LiteralPath $newFile -Destination $target -Force -ErrorAction Stop
            Remove-Item -LiteralPath $newFile -Force -ErrorAction SilentlyContinue
        }
    } catch {
        if (Test-Path -LiteralPath $newFile) { Remove-Item -LiteralPath $newFile -Force -ErrorAction SilentlyContinue }
        # Tried again at the next check ($AutoRunUpdateHours hours), not at every sign-in
        [void](Write-DiagnosticError -Source "UPDATE" -Context "Auto-Run update (nothing was changed)" -Target $tag -ErrorRecord $_ -ForceTrim)
        return $null
    }
    Save-ZeroHookSetting -Name 'LastAutoRunInstalledTag' -Value $tag
    Write-DiagnosticLog -Level "INFO" -Source "UPDATE" -Message "Auto-Run updated its copy of ZeroHook to v$label ($(Hide-Username $target)); applying the new version's blocks now. ZeroHook itself updates the next time it is opened." -ForceTrim
    return $target
}

if ($RgbTest) {
    $rgbResults = @()
    try { $rgbResults = @(Invoke-RgbProtectorApply -Keys @(Get-RgbProtectorSelectedKeys)) }
    catch { $rgbResults = @([PSCustomObject]@{ Key = ""; Name = "RGB protector"; Status = "FAILED"; Detail = (Write-DiagnosticError -Source "RGB" -Context "Test run" -Target "RgbTest" -ErrorRecord $_ -ForceTrim) }) }
    try { [IO.File]::WriteAllText($RgbTestResultFile, (ConvertTo-Json -InputObject @($rgbResults) -Depth 3), (New-Object System.Text.UTF8Encoding($false))) }
    catch { Write-DiagnosticSkip -Source "RGB" -Context "Write test result" -Target $RgbTestResultFile -ErrorRecord $_ }
    exit 0
}

if ($AutoBlock) {
    # Exit codes shown as the task's Last Result: 0 = all applied, 2 = some items failed, 1 = the run itself failed
    $abSw = [System.Diagnostics.Stopwatch]::StartNew()
    $abExitCode = 0
    $errCount = 0
    $skippedCount = 0
    $newlyBlocked = 0
    $reapplied = 0
    $abStage = "start"
    $abWhat = if ($AfterUpdate) { "after Auto-Run updated to v$AppDisplayVersion, " } else { "" }
    Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "Starting scheduled AutoBlock run ($($abWhat)respecting exclusions). User context: $([System.Security.Principal.WindowsIdentity]::GetCurrent().Name)" -ForceTrim
    try {
        $abStage = "check NVIDIA telemetry block"
        [void](Repair-NvTelemetryBlocks)
        $abStage = "load exclusions"
        $ExcludedIds = @(Get-SavedExclusions)
        $abStage = "find targets"
        $abTargets = @(Get-BlockTargets -ExcludedIds $ExcludedIds)
        Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "Found $($abTargets.Count) target(s); $(@($abTargets | Where-Object { $_.IsBlocked }).Count) already blocked, $(@($abTargets | Where-Object { $_.IsExcluded }).Count) excluded."

        $abStage = "apply blocks"
        if (-not (Get-BlockSteamFossilize)) {
            $abStage = "restore Steam Fossilize"
            $fossilRestored = Restore-SteamFossilizeTargets -Quiet
            Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "Steam Fossilize blocking is off; restored $fossilRestored item(s) blocked earlier."
            $abStage = "apply blocks"
        }
        if (-not (Get-BlockDeepDvc) -and (Test-DeepDvcEverSet)) {
            $abStage = "restore RTX Dynamic Vibrance"
            $dvcRestored = Restore-DeepDvcTargets -Quiet
            if ($dvcRestored) { Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "RTX Dynamic Vibrance blocking is off; restored $dvcRestored DLL(s) blocked earlier." }
            $abStage = "apply blocks"
        }
        if (-not (Get-BlockNvTelemetry) -and (Test-NvTelemetryEverSet)) {
            $abStage = "restore NVIDIA telemetry"
            $nvRestored = Restore-NvTelemetryTargets -Quiet
            if ($nvRestored) { Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "NVIDIA telemetry blocking is off; restored $nvRestored DLL(s) blocked earlier." }
            $abStage = "apply blocks"
        }
        if (-not (Get-BlockAmdOverlay) -and (Test-AmdOverlayEverSet)) {
            $abStage = "restore AMD overlay"
            $amdRestored = Restore-AmdOverlayTargets -Quiet
            if ($amdRestored) { Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "AMD overlay blocking is off; restored $amdRestored DLL(s) blocked earlier." }
            $abStage = "apply blocks"
        }
        foreach ($t in $abTargets) {
            if ($t.Kind -eq "SHORTCUT" -and $t.IsBlocked) { continue }
            if ($t.KeptWith -and $t.IsBlocked) {
                $skippedCount++
                try {
                    [void](Set-TargetRestored -Target $t)
                    Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "[KEPT - APP STARTS WITH WINDOWS] $($t.Kind) | $($t.App) | $($t.LogName) - set back to automatic"
                } catch {
                    $errCount++
                    [void](Write-DiagnosticError -Source "AUTOBLOCK" -Context "Restore kept service" -Target $t.Id -ErrorRecord $_)
                }
                continue
            }
            if ($t.IsExcluded) {
                $skippedCount++
                $why = if ($t.KeptWith) { "KEPT - APP STARTS WITH WINDOWS" } else { "SKIPPED - EXCLUDED" }
                Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "[$why] $($t.Kind) | $($t.LogName)"
                continue
            }
            try {
                Set-TargetBlocked -Target $t
                # "Was active" means something switched the item back on since the last block
                # (an app update, a launcher re-enabling its Vulkan layer, a reinstall)
                if (-not $t.IsBlocked -and $t.Kind -eq "TASK" -and (Test-WindowsRecurringTask $t.RawObject)) {
                    # Windows turns this one back on at every sign-in; expected, so not counted as newly blocked
                    $reapplied++
                    Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "[RE-APPLIED - WINDOWS TURNS THIS BACK ON] $($t.Kind) | $($t.LogName)"
                } elseif ($t.IsBlocked) {
                    $reapplied++
                    Write-DiagnosticLog -Level "DEBUG" -Source "AUTOBLOCK" -Message "[RE-APPLIED] $($t.Kind) | $($t.LogName) (was already blocked)"
                } else {
                    $newlyBlocked++
                    Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "[BLOCKED] $($t.Kind) | $($t.App) | $($t.LogName) (was active)"
                }
            } catch {
                if (Test-ProtectedSettingError $_) {
                    $skippedCount++
                    Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "[NOT AVAILABLE] $($t.Kind) | $($t.LogName) - $(Get-ProtectedSettingMessage $_)"
                    continue
                }
                $errCount++
                [void](Write-DiagnosticError -Source "AUTOBLOCK" -Context "Block $($t.Kind)" -Target $t.Id -ErrorRecord $_)
            }
        }
        # RGB protector last: the blocks above take about 2 seconds, so Steam's Vulkan layers and the rest are off
        # before the apps get their 20-45 seconds. The apps start their own (now Manual) services, set the lighting,
        # and are closed again with those services, which stay Manual.
        if ((Get-RgbProtectorEnabled) -and -not $AfterUpdate) {
            $abStage = "RGB protector"
            try {
                foreach ($r in @(Invoke-RgbProtectorApply -Keys @(Get-RgbProtectorSelectedKeys))) {
                    $lvl = if ($r.Status -eq "FAILED") { "WARN" } else { "INFO" }
                    Write-DiagnosticLog -Level $lvl -Source "AUTOBLOCK" -Message "[RGB $($r.Status)] $($r.Name) - $($r.Detail)"
                }
            } catch { [void](Write-DiagnosticError -Source "AUTOBLOCK" -Context "RGB protector" -Target "RgbProtector" -ErrorRecord $_) }
        }
        $abStage = "done"
        if ($errCount -gt 0) { $abExitCode = 2 }
    } catch {
        $abExitCode = 1
        [void](Write-DiagnosticError -Source "AUTOBLOCK" -Context "Scheduled run failed during '$abStage'" -Target "AutoBlock" -ErrorRecord $_ -ForceTrim)
    } finally {
        $abSw.Stop()
        $finalLevel = if ($abExitCode -eq 1) { "ERROR" } elseif ($errCount -gt 0) { "WARN" } else { "INFO" }
        $outcome = if ($abExitCode -eq 1) { "FAILED at '$abStage'" } else { "OK" }
        if ($AfterUpdate -and $abExitCode -ne 1) {
            Write-DiagnosticLog -Level "INFO" -Source "AUTOBLOCK" -Message "Applied $newlyBlocked new block(s) from the update to v$AppDisplayVersion." -ForceTrim
        }
        Write-DiagnosticLog -Level $finalLevel -Source "AUTOBLOCK" -Message "Completed scheduled AutoBlock run in $($abSw.ElapsedMilliseconds)ms (Result: $outcome, Newly blocked: $newlyBlocked, Re-applied: $reapplied, Excluded skipped: $skippedCount, Errors: $errCount, ExitCode: $abExitCode)." -ForceTrim
    }
    # Keeps Auto-Run's own copy up to date (see Invoke-AutoRunUpdate). When a new version was installed it runs
    # straight away, so its new blocks apply from this sign-in. Not after an update run, so it never loops.
    if (-not $AfterUpdate) {
        try {
            $abUpdated = Invoke-AutoRunUpdate
            if ($abUpdated) {
                if ($abUpdated -like '*.exe') {
                    Start-Process -FilePath $abUpdated -ArgumentList @("-AutoBlock", "-AfterUpdate") -WorkingDirectory $LocalInstallDir -WindowStyle Hidden -ErrorAction Stop
                } else {
                    $abPsExe = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
                    Start-Process -FilePath $abPsExe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$abUpdated`" -AutoBlock -AfterUpdate" -WorkingDirectory $LocalInstallDir -WindowStyle Hidden -ErrorAction Stop
                }
            }
        } catch {
            [void](Write-DiagnosticError -Source "UPDATE" -Context "Auto-Run update" -Target $UpdateRepo -ErrorRecord $_ -ForceTrim)
        }
    }
    exit $abExitCode
}

# --- WPF GUI SETUP & LOGO LOADING ---
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
# Hover tips stay up for 30 seconds instead of Windows' 5, so the longer ones can be read to the end
try {
    [System.Windows.Controls.ToolTipService]::ShowDurationProperty.OverrideMetadata(
        [System.Windows.FrameworkElement], (New-Object System.Windows.FrameworkPropertyMetadata([int]30000)))
} catch { Write-DiagnosticSkip -Source "UI" -Context "Lengthen tooltip duration" -Target "ToolTipService" -ErrorRecord $_ }
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

Write-DiagnosticLog -Level "INFO" -Source "APP" -Message "ZeroHook GUI started (Build: $AppBuildLabel)."

# App icon (multi-size .ico), embedded so no image file has to ship next to ZeroHook
$ZeroHookIconBase64 = @'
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
QRQpt3YAAAAASUVORK5CYII=
'@

# Window icons use the decoder frame, so Windows can pick the right size for the title bar and taskbar.
# The header image uses the largest frame.
$ZeroHookLogo = $null
$ZeroHookHeaderImage = $null
try {
    $iconStream = New-Object System.IO.MemoryStream(,[System.Convert]::FromBase64String($ZeroHookIconBase64))
    $iconDecoder = [System.Windows.Media.Imaging.BitmapDecoder]::Create($iconStream,
        [System.Windows.Media.Imaging.BitmapCreateOptions]::None,
        [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
    $ZeroHookLogo = $iconDecoder.Frames[0]
    $ZeroHookHeaderImage = $iconDecoder.Frames | Sort-Object PixelWidth | Select-Object -Last 1
} catch {
    [void](Write-DiagnosticError -Source "APP" -Context "Load app icon" -Target "Embedded icon" -ErrorRecord $_)
}

# --- SHARED DARK THEME (used by every window) ---
$ThemeResources = @'
        <SolidColorBrush x:Key="Surface" Color="#1C1C21"/>

        <!-- Hover tips: a dark rounded box with wrapped text instead of Windows' single-line grey bar -->
        <Style TargetType="ToolTip">
            <Setter Property="OverridesDefaultStyle" Value="True"/>
            <Setter Property="HasDropShadow" Value="False"/>
            <Setter Property="MaxWidth" Value="400"/>
            <Setter Property="Placement" Value="Bottom"/>
            <Setter Property="VerticalOffset" Value="4"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ToolTip">
                        <Border Background="#1C1C21" BorderBrush="#3F3F46" BorderThickness="1" CornerRadius="8" Padding="12,9" Margin="2,2,10,10">
                            <Border.Effect>
                                <DropShadowEffect BlurRadius="14" ShadowDepth="3" Opacity="0.55" Color="#000000"/>
                            </Border.Effect>
                            <ContentPresenter>
                                <ContentPresenter.Resources>
                                    <Style TargetType="TextBlock">
                                        <Setter Property="TextWrapping" Value="Wrap"/>
                                        <Setter Property="Foreground" Value="#E4E4E7"/>
                                        <Setter Property="FontSize" Value="12.5"/>
                                        <Setter Property="LineHeight" Value="18"/>
                                    </Style>
                                </ContentPresenter.Resources>
                            </ContentPresenter>
                        </Border>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <SolidColorBrush x:Key="Control" Color="#26262C"/>
        <SolidColorBrush x:Key="Line" Color="#34343C"/>
        <SolidColorBrush x:Key="Muted" Color="#9CA3AF"/>
        <SolidColorBrush x:Key="Accent" Color="#38BDF8"/>

        <Style TargetType="TabItem">
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="TabItem">
                        <Border x:Name="Tab" Background="Transparent" BorderBrush="Transparent" BorderThickness="0,0,0,2" Padding="4,6" Margin="0,0,22,0" Cursor="Hand">
                            <ContentPresenter x:Name="Head" ContentSource="Header" TextElement.Foreground="#9CA3AF" TextElement.FontWeight="SemiBold" TextElement.FontSize="13"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Head" Property="TextElement.Foreground" Value="#E4E4E7"/>
                            </Trigger>
                            <Trigger Property="IsSelected" Value="True">
                                <Setter TargetName="Head" Property="TextElement.Foreground" Value="#FFFFFF"/>
                                <Setter TargetName="Tab" Property="BorderBrush" Value="#38BDF8"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="Button">
            <Setter Property="Background" Value="#26262C"/>
            <Setter Property="Foreground" Value="#F4F4F5"/>
            <Setter Property="BorderBrush" Value="#3A3A43"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="12,4"/>
            <Setter Property="Height" Value="30"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Grid>
                            <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6"/>
                            <Border x:Name="Shade" Background="#FFFFFF" Opacity="0" CornerRadius="6"/>
                            <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Grid>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Shade" Property="Opacity" Value="0.08"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="Shade" Property="Opacity" Value="0.16"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter Property="Opacity" Value="0.45"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="TextBox">
            <Setter Property="Background" Value="#1C1C21"/>
            <Setter Property="Foreground" Value="#F4F4F5"/>
            <Setter Property="CaretBrush" Value="#F4F4F5"/>
            <Setter Property="BorderBrush" Value="#3A3A43"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="TextBox">
                        <Border x:Name="Frame" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="1" CornerRadius="6">
                            <ScrollViewer x:Name="PART_ContentHost" Margin="8,0" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsKeyboardFocused" Value="True">
                                <Setter TargetName="Frame" Property="BorderBrush" Value="#38BDF8"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="CheckBox">
            <Setter Property="Foreground" Value="#E4E4E7"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="CheckBox">
                        <Border x:Name="Row" Background="Transparent" CornerRadius="5" Padding="6,3">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="Auto"/>
                                    <ColumnDefinition Width="*"/>
                                </Grid.ColumnDefinitions>
                                <Border x:Name="Box" Width="16" Height="16" CornerRadius="4" Background="#1C1C21"
                                        BorderBrush="#5B5B66" BorderThickness="1" VerticalAlignment="Center">
                                    <Grid>
                                        <Path x:Name="Tick" Data="M 3,7.5 L 6,10.5 L 11,4.5" Stroke="#0B1220" StrokeThickness="2" Visibility="Collapsed"/>
                                        <Rectangle x:Name="Dash" Width="8" Height="2" Fill="#0B1220" Visibility="Collapsed"/>
                                    </Grid>
                                </Border>
                                <ContentPresenter Grid.Column="1" Margin="9,0,0,0" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Row" Property="Background" Value="#1F1F26"/>
                            </Trigger>
                            <Trigger Property="IsChecked" Value="True">
                                <Setter TargetName="Box" Property="Background" Value="#38BDF8"/>
                                <Setter TargetName="Box" Property="BorderBrush" Value="#38BDF8"/>
                                <Setter TargetName="Tick" Property="Visibility" Value="Visible"/>
                            </Trigger>
                            <Trigger Property="IsChecked" Value="{x:Null}">
                                <Setter TargetName="Box" Property="Background" Value="#38BDF8"/>
                                <Setter TargetName="Box" Property="BorderBrush" Value="#38BDF8"/>
                                <Setter TargetName="Dash" Property="Visibility" Value="Visible"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="ComboBoxItem">
            <Setter Property="Foreground" Value="#E4E4E7"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBoxItem">
                        <Border x:Name="Row" Background="Transparent" CornerRadius="4" Padding="8,4">
                            <ContentPresenter/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsHighlighted" Value="True">
                                <Setter TargetName="Row" Property="Background" Value="#34343F"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="ComboBox">
            <Setter Property="Foreground" Value="#F4F4F5"/>
            <Setter Property="Height" Value="30"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="MaxDropDownHeight" Value="360"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBox">
                        <Grid>
                            <ToggleButton Focusable="False" ClickMode="Press" Cursor="Hand"
                                          IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                                <ToggleButton.Template>
                                    <ControlTemplate TargetType="ToggleButton">
                                        <Border Background="#26262C" BorderBrush="#3A3A43" BorderThickness="1" CornerRadius="6">
                                            <Path Data="M 0,0 L 4,4 L 8,0" Stroke="#9CA3AF" StrokeThickness="1.5"
                                                  HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,10,0"/>
                                        </Border>
                                    </ControlTemplate>
                                </ToggleButton.Template>
                            </ToggleButton>
                            <ContentPresenter Content="{TemplateBinding SelectionBoxItem}"
                                              ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
                                              Margin="10,0,26,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
                            <Popup x:Name="PART_Popup" IsOpen="{TemplateBinding IsDropDownOpen}" Placement="Bottom"
                                   AllowsTransparency="True" Focusable="False">
                                <Border Background="#1C1C21" BorderBrush="#3A3A43" BorderThickness="1" CornerRadius="6" Padding="3"
                                        MinWidth="{Binding ActualWidth, RelativeSource={RelativeSource TemplatedParent}}"
                                        MaxHeight="{TemplateBinding MaxDropDownHeight}">
                                    <ScrollViewer VerticalScrollBarVisibility="Auto">
                                        <ItemsPresenter/>
                                    </ScrollViewer>
                                </Border>
                            </Popup>
                        </Grid>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="ScrollThumb" TargetType="Thumb">
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Thumb">
                        <Border Background="#4A4A55" CornerRadius="4" Margin="2"/>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style TargetType="ScrollBar">
            <Setter Property="Width" Value="11"/>
            <Setter Property="MinWidth" Value="11"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ScrollBar">
                        <Border Background="Transparent">
                            <Track x:Name="PART_Track" IsDirectionReversed="True">
                                <Track.Thumb>
                                    <Thumb Style="{StaticResource ScrollThumb}"/>
                                </Track.Thumb>
                            </Track>
                        </Border>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
            <Style.Triggers>
                <Trigger Property="Orientation" Value="Horizontal">
                    <Setter Property="Width" Value="Auto"/>
                    <Setter Property="MinWidth" Value="0"/>
                    <Setter Property="Height" Value="11"/>
                    <Setter Property="Template">
                        <Setter.Value>
                            <ControlTemplate TargetType="ScrollBar">
                                <Border Background="Transparent">
                                    <Track x:Name="PART_Track">
                                        <Track.Thumb>
                                            <Thumb Style="{StaticResource ScrollThumb}"/>
                                        </Track.Thumb>
                                    </Track>
                                </Border>
                            </ControlTemplate>
                        </Setter.Value>
                    </Setter>
                </Trigger>
            </Style.Triggers>
        </Style>
'@

# Windows draws the title bar; ask for its dark variant so it matches the window
function Enable-DarkTitleBar {
    param($TargetWindow)
    $TargetWindow.Add_SourceInitialized({
        param($win)
        try {
            if (-not ("ZeroHook.Dwm" -as [type])) {
                Add-Type -Namespace ZeroHook -Name Dwm -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);'
            }
            $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
            $on = 1
            [void][ZeroHook.Dwm]::DwmSetWindowAttribute($hwnd, 20, [ref]$on, 4)
        } catch { Write-DiagnosticSkip -Source "UI" -Context "Enable dark title bar" -Target "Window" -ErrorRecord $_ }
    })
}

[xml]$Xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="ZeroHook"
        Height="920" Width="1320" MinHeight="640" MinWidth="1040"
        WindowStartupLocation="CenterScreen"
        Background="#131316" Foreground="#E4E4E7"
        FontFamily="Segoe UI" UseLayoutRounding="True">

    <Window.Resources>
$ThemeResources
        <Style x:Key="CardButton" TargetType="Button">
            <Setter Property="Foreground" Value="#E4E4E7"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Frame" Background="#1C1C21" BorderBrush="#2C2C33" BorderThickness="1" CornerRadius="10" Padding="14,10">
                            <ContentPresenter/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Frame" Property="Background" Value="#23232A"/>
                                <Setter TargetName="Frame" Property="BorderBrush" Value="#38BDF8"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Grid Margin="18,14,18,10">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <StackPanel Grid.Row="2" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,6,0,0">
            <CheckBox x:Name="ChkCheckUpdates" Content="Check for updates on start" FontSize="11" Foreground="#9CA3AF" VerticalAlignment="Center" Margin="0,0,14,0"
                      ToolTip="When ZeroHook opens, ask GitHub whether a newer version exists (nothing about you or your PC is sent). Untick to never contact GitHub unless you click 'Check for updates' at the top."/>
            <CheckBox x:Name="ChkAutoUpdate" Content="Install updates automatically" FontSize="11" Foreground="#9CA3AF" VerticalAlignment="Center" Margin="0,0,14,0"
                      ToolTip="When ZeroHook opens and a newer version is on GitHub, install it and restart without asking. Auto-Run also keeps its own copy up to date at sign-in (checked at most every 12 hours), so new blocks apply even if you don't open ZeroHook. Off by default: ZeroHook shows 'Update available' and asks first."/>
            <Button x:Name="BtnAboutInfo" Content="Guide" Padding="10,2" FontSize="11" Foreground="#38BDF8" Margin="0,0,8,0"
                    ToolTip="How ZeroHook works and everything it can block"/>
            <Button x:Name="BtnPatchNotes" Padding="10,2" FontSize="11"
                    Content="Patch notes" Foreground="#9CA3AF" ToolTip="What's new in this version"/>
        </StackPanel>

        <DockPanel Grid.Row="0" Margin="0,0,0,12" LastChildFill="True">
            <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
                <Button x:Name="BtnWindowsErrors" Content="Windows Errors" Foreground="#F87171" Margin="0,0,8,0"
                        ToolTip="Recent crashes, freezes and graphics driver errors recorded by Windows, explained in plain words"/>
                <Button x:Name="BtnSystemScan" Content="Share System Scan" Foreground="#A78BFA" Margin="0,0,8,0"
                        ToolTip="Save an anonymized list of your services, background programs, tasks and startup entries to send to GS, so new bloat and hooks can be added"/>
                <Button x:Name="BtnDiagnostics" Content="Diagnostics &#x25BE;"
                        ToolTip="Bug reports, logs and debug mode. Use these when GS asks for them."/>
                <!-- Diagnostics menu: the buttons keep their names, so their handlers and labels work as before -->
                <Popup x:Name="PopDiagnostics" PlacementTarget="{Binding ElementName=BtnDiagnostics}" Placement="Custom"
                       HorizontalOffset="10" VerticalOffset="6" StaysOpen="False" AllowsTransparency="True" PopupAnimation="Fade">
                    <Border Background="#1C1C21" BorderBrush="#3F3F46" BorderThickness="1" CornerRadius="8" Padding="12,10,12,12" Margin="0,0,10,10">
                        <Border.Effect>
                            <DropShadowEffect BlurRadius="14" ShadowDepth="3" Opacity="0.5" Color="#000000"/>
                        </Border.Effect>
                        <StackPanel MinWidth="230">
                            <TextBlock Text="DIAGNOSTICS" FontSize="10.5" FontWeight="SemiBold" Foreground="#9CA3AF"/>
                            <TextBlock Text="For bug reports. GS may ask you for these." FontSize="11" Foreground="#6B7280" Margin="0,2,0,10"/>
                            <Button x:Name="BtnSaveBugReport" Content="Save Report" Foreground="#4ADE80" Margin="0,0,0,6" HorizontalContentAlignment="Left" Padding="12,5"
                                    ToolTip="Save the bug report as a .txt file to attach in Discord or email (long pastes get cut off)"/>
                            <Button x:Name="BtnCopyBugReport" Content="Copy Log for Dev" Foreground="#4ADE80" Margin="0,0,0,6" HorizontalContentAlignment="Left" Padding="12,5"
                                    ToolTip="Copy the bug report to the clipboard. For Discord, use Save Report and attach the file instead."/>
                            <Button x:Name="BtnOpenLogs" Content="Open Logs" Margin="0,0,0,6" HorizontalContentAlignment="Left" Padding="12,5" ToolTip="Open the ZeroHook logs folder"/>
                            <Button x:Name="BtnDebugMode" Content="Debug Mode" Foreground="#FACC15" HorizontalContentAlignment="Left" Padding="12,5"/>
                        </StackPanel>
                    </Border>
                </Popup>
            </StackPanel>
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                <Image x:Name="ImgHeaderLogo" Width="36" Height="36" Margin="0,0,12,0" RenderOptions.BitmapScalingMode="HighQuality"/>
                <StackPanel>
                    <StackPanel Orientation="Horizontal">
                        <TextBlock Text="ZeroHook" FontSize="20" FontWeight="Bold" Foreground="#FFFFFF"/>
                        <TextBlock Text="$AppBuildLabel  |  Made by GS  |" FontSize="11" Foreground="#6B7280" Margin="10,0,0,4" VerticalAlignment="Bottom"/>
                        <TextBlock FontSize="11" Margin="6,0,0,4" VerticalAlignment="Bottom" Cursor="Hand">
                            <Hyperlink x:Name="LnkUpdate" Foreground="#60A5FA" TextDecorations="None" ToolTip="Check GitHub for a newer ZeroHook">Check for updates</Hyperlink>
                        </TextBlock>
                    </StackPanel>
                    <TextBlock Text="Bloat and overlay blocker with live game DLL hook detection" FontSize="11.5" Foreground="{StaticResource Muted}"/>
                </StackPanel>
            </StackPanel>
        </DockPanel>

        <TabControl x:Name="MainTabs" Grid.Row="1" Background="Transparent" BorderThickness="0" Padding="0">
            <TabItem Header="Bloat &amp; Overlay Blocker">
                <Grid Margin="0,12,0,0">
                    <Grid.RowDefinitions>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="*"/>
                    </Grid.RowDefinitions>

                    <Grid Grid.Row="0">
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="10"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="10"/>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="10"/>
                            <ColumnDefinition Width="*"/>
                        </Grid.ColumnDefinitions>
                        <Button x:Name="CardTask" Grid.Row="0" Grid.Column="0" Style="{StaticResource CardButton}">
                            <StackPanel>
                                <TextBlock Text="STARTUP AUTO-BLOCK" FontSize="10.5" FontWeight="SemiBold" Foreground="{StaticResource Muted}"/>
                                <TextBlock x:Name="TxtCardTaskStatus" Text="SCANNING..." FontSize="17" FontWeight="Bold" Foreground="#E4E4E7" Margin="0,3,0,2"/>
                                <TextBlock Text="Click for task details" FontSize="10.5" FontWeight="Normal" Foreground="#6B7280" TextTrimming="CharacterEllipsis"/>
                            </StackPanel>
                        </Button>
                        <Button x:Name="CardDlls" Grid.Row="0" Grid.Column="2" Style="{StaticResource CardButton}">
                            <StackPanel>
                                <TextBlock Text="OVERLAY &amp; CAPTURE HOOKS" FontSize="10.5" FontWeight="SemiBold" Foreground="{StaticResource Muted}"/>
                                <TextBlock x:Name="TxtCardDllStatus" Text="SCANNING..." FontSize="17" FontWeight="Bold" Foreground="#E4E4E7" Margin="0,3,0,2"/>
                                <TextBlock x:Name="TxtCardDllSub" Text="Steam, Discord, NVIDIA, OBS, Game DVR..." FontSize="10.5" FontWeight="Normal" Foreground="#6B7280" TextTrimming="CharacterEllipsis"/>
                            </StackPanel>
                        </Button>
                        <Button x:Name="CardVulkan" Grid.Row="0" Grid.Column="4" Style="{StaticResource CardButton}">
                            <Grid>
                                <StackPanel>
                                    <TextBlock Text="VULKAN LAYERS" FontSize="10.5" FontWeight="SemiBold" Foreground="{StaticResource Muted}"/>
                                    <TextBlock x:Name="TxtCardVulkanStatus" Text="SCANNING..." FontSize="17" FontWeight="Bold" Foreground="#E4E4E7" Margin="0,3,0,2"/>
                                    <TextBlock x:Name="TxtCardVulkanSub" Text="Implicit layers loaded into Vulkan games" FontSize="10.5" FontWeight="Normal" Foreground="#6B7280" TextTrimming="CharacterEllipsis"/>
                                </StackPanel>
                                <!-- Small button in the corner; it sits over the card, so the card keeps its height -->
                                <Button x:Name="BtnReapplyVulkan" Content="&#x21BB; Reapply" HorizontalAlignment="Right" VerticalAlignment="Top"
                                        Height="22" FontSize="11" Padding="8,0" Margin="0,-3,-6,0" Foreground="#38BDF8" Cursor="Hand"
                                        ToolTip="Turn the Vulkan layers off again now. Steam turns its layers back on every time it starts; Auto-Run does this a minute after every sign-in, this button does it right away."/>
                            </Grid>
                        </Button>
                        <Button x:Name="CardServices" Grid.Row="2" Grid.Column="0" Style="{StaticResource CardButton}">
                            <StackPanel>
                                <TextBlock Text="RGB, UTILITY &amp; AI SERVICES" FontSize="10.5" FontWeight="SemiBold" Foreground="{StaticResource Muted}"/>
                                <TextBlock x:Name="TxtCardSvcStatus" Text="SCANNING..." FontSize="17" FontWeight="Bold" Foreground="#E4E4E7" Margin="0,3,0,2"/>
                                <TextBlock x:Name="TxtCardSvcSub" Text="MSI, ASUS, Corsair, Razer, Claude, ChatGPT..." FontSize="10.5" FontWeight="Normal" Foreground="#6B7280" TextTrimming="CharacterEllipsis"/>
                            </StackPanel>
                        </Button>
                        <Button x:Name="CardStartup" Grid.Row="2" Grid.Column="2" Style="{StaticResource CardButton}">
                            <StackPanel>
                                <TextBlock Text="STARTUP APPS &amp; TASKS" FontSize="10.5" FontWeight="SemiBold" Foreground="{StaticResource Muted}"/>
                                <TextBlock x:Name="TxtCardStartupStatus" Text="SCANNING..." FontSize="17" FontWeight="Bold" Foreground="#E4E4E7" Margin="0,3,0,2"/>
                                <TextBlock x:Name="TxtCardStartupSub" Text="Run keys, shortcuts and tasks" FontSize="10.5" FontWeight="Normal" Foreground="#6B7280" TextTrimming="CharacterEllipsis"/>
                            </StackPanel>
                        </Button>
                        <Button x:Name="CardLaunchers" Grid.Row="2" Grid.Column="4" Style="{StaticResource CardButton}">
                            <StackPanel>
                                <TextBlock Text="RUNNING IN BACKGROUND" FontSize="10.5" FontWeight="SemiBold" Foreground="{StaticResource Muted}"/>
                                <TextBlock x:Name="TxtCardLauncherStatus" Text="SCANNING..." FontSize="17" FontWeight="Bold" Foreground="#E4E4E7" Margin="0,3,0,2"/>
                                <TextBlock Text="Running overlay, RGB and cloud processes" FontSize="10.5" FontWeight="Normal" Foreground="#6B7280" TextTrimming="CharacterEllipsis"/>
                            </StackPanel>
                        </Button>
                    </Grid>

                    <DockPanel Grid.Row="1" Margin="0,12" LastChildFill="False">
                        <!-- Options row: one "Block:" label instead of repeating it on every checkbox; RGB protector on the right -->
                        <DockPanel DockPanel.Dock="Bottom" Margin="2,10,0,0" LastChildFill="True">
                        <Button x:Name="BtnRgbProtector" DockPanel.Dock="Right" Content="RGB protector: Off" Height="28" Padding="12,0" Margin="16,0,0,0" FontWeight="SemiBold" Foreground="#C084FC" VerticalAlignment="Top"
                                ToolTip="Experimental. Keeps your RGB lighting while your RGB apps stay blocked: about a minute after you sign in, Auto-Run starts your RGB apps (SignalRGB, Corsair iCUE, ASUS Armoury Crate / Aura, OpenRGB), lets them set your lighting, then closes them again. Click to turn it on, choose apps and test it."/>
                        <Button x:Name="BtnGameLaunchers" DockPanel.Dock="Right" Content="Game launchers: Off" Height="28" Padding="12,0" Margin="16,0,0,0" FontWeight="SemiBold" Foreground="#38BDF8" VerticalAlignment="Top"
                                ToolTip="Choose which game launchers (Discord, EA app, Epic, GOG Galaxy, Ubisoft Connect, Riot Client, Battle.net) may not start with Windows. Games still open their launcher when you start them. Steam is not listed: Auto-Run needs it to start with Windows."/>
                        <WrapPanel Orientation="Horizontal">
                            <TextBlock Text="Block:" VerticalAlignment="Center" Margin="0,0,10,0" FontWeight="SemiBold" Foreground="{StaticResource Muted}"/>
                            <CheckBox x:Name="ChkBlockFossilize" Content="Steam Fossilize" VerticalAlignment="Center" Margin="0,0,0,0"
                                      ToolTip="Block Steam Fossilize: blocks Steam's shader-recording add-on in Vulkan games. In some launches Steam makes it run thousands of times every frame, which hurts 1% lows. Recommended. Click ? to learn more."/>
                            <Button x:Name="BtnFossilizeInfo" Content="?" Width="22" Height="22" Padding="0" Margin="6,0,0,0" FontSize="12" FontWeight="Bold" Foreground="#60A5FA" VerticalAlignment="Center"
                                    ToolTip="What is Steam Fossilize?"/>
                            <CheckBox x:Name="ChkBlockAiServices" Content="AI services" VerticalAlignment="Center" Margin="16,0,0,0"
                                      ToolTip="Block AI assistant services: sets the background services of the Claude and ChatGPT desktop apps (CoworkVMService, CodexSandboxService) and Windows' own AI service (Windows AI Components Host, for Recall and Click to Do) to Manual, and stops the Gemini app starting with Windows. Chat keeps working; their local agent workspace or sandbox may stop working until you untick this. On by default."/>
                            <CheckBox x:Name="ChkBlockTelemetry" Content="Telemetry" VerticalAlignment="Center" Margin="16,0,0,0"
                                      ToolTip="Block telemetry: turns off things that only send usage data: Firefox's Default Browser Agent, Chrome's usage metrics helper, Office and NVIDIA telemetry tasks, HP Insights Analytics, the AMD User Experience Program, AppsFlyer tracking IDs left in the startup list, and Windows' own feedback and Customer Experience Improvement Program tasks and tips and promotions tasks. Nothing else changes. On by default."/>
                            <CheckBox x:Name="ChkBlockWindows" Content="Windows extras" VerticalAlignment="Center" Margin="16,0,0,0"
                                      ToolTip="Block Windows extras: turns off the Windows telemetry service (DiagTrack) and the compatibility and disk data tasks, the Widgets board and news feed, Phone Link running in the background, and the Microsoft Edge WebView2 processes Windows Search keeps running (Windows 11). Widgets and Phone Link changes take effect after you sign out, the Search change after a restart. Off by default."/>
                            <CheckBox x:Name="ChkBlockUpdaters" Content="Updaters" VerticalAlignment="Center" Margin="16,0,0,0"
                                      ToolTip="Block background updaters: turns off background updaters: Edge, Google and Brave updaters, Firefox's background update, Opera GX autoupdate, Ubisoft Connect's daily update, Brother's update notifier, NordVPN, NVIDIA App, Zoom, Perplexity Comet and Visual Studio updaters, and AMD Install Manager's update checks, plus Office feature updates and update checks, OneDrive's updater service and Autodesk Access. Office still updates from File > Account. Firefox and Opera still update when opened; Chrome and Edge stop checking in the background (open their About page to update). Also stops the motherboard's BIOS installing apps such as GIGABYTE Update Service or Armoury Crate at every start (WPBT, from the next restart; leave this off on a laptop with anti-theft software). Off by default."/>
                            <CheckBox x:Name="ChkBlockNvTelemetry" Content="NVIDIA telemetry" VerticalAlignment="Center" Margin="16,0,0,0" Visibility="Collapsed"
                                      ToolTip="Block NVIDIA telemetry in games: blocks NVIDIA's telemetry library (NvTelemetryAPI64.dll and its bridge), which DLSS loads into your games. Only programs you start (games, launchers) are blocked; NVIDIA's own background services can still load it, because its LocalSystem Container service keeps crashing without it. DLSS keeps working. Restart Windows afterwards. Not tested yet: if the NVIDIA App or a game acts up, untick it."/>
                            <CheckBox x:Name="ChkBlockDeepDvc" Content="RTX Dynamic Vibrance" VerticalAlignment="Center" Margin="16,0,0,0" Visibility="Collapsed"
                                      ToolTip="Block RTX Dynamic Vibrance: blocks NVIDIA's AI colour filter plugin (DeepDVC), which games load together with DLSS even when the effect is off: the copy your NVIDIA driver downloads and the sl.deepdvc.dll copies games ship. DLSS, Frame Generation and Reflex should keep working; RTX Dynamic Vibrance stops working in games. Restart the game afterwards. Using Steam's file verification may re-download a blocked .dll in the game folder; Block Everything and Auto-Run block it again. Not tested yet: if a game shows an error or won't start, untick it."/>
                            <CheckBox x:Name="ChkBlockAmdOverlay" Content="AMD overlay" VerticalAlignment="Center" Margin="16,0,0,0" Visibility="Collapsed"
                                      ToolTip="Block AMD overlay: blocks AMD's overlay hook (amdihk64.dll / amdihk32.dll) so it can't load into your games, the same way ZeroHook blocks NVIDIA's capture DLL. AMD Software keeps running with its tuning and per-game settings; its in-game overlay, metrics overlay and recording stop working. Restart Windows afterwards. Not tested yet."/>
                            <CheckBox x:Name="ChkBlockAmdSoftware" Content="AMD Software" VerticalAlignment="Center" Margin="16,0,0,0" Visibility="Collapsed"
                                      ToolTip="Block AMD Software at startup: stops AMD Software (Adrenalin) starting with Windows, so its background programs (AMDRSServ.exe, amdow.exe) don't load AMD's overlay hook (amdihk64.dll) into your games. AMD's In-Game Overlay switch only hides the overlay. Also stops AMD Noise Suppression (microphone filter) starting with Windows and the CPU metrics task. Your graphics driver keeps working; AMD's metrics overlay, recording, Instant Replay and per-game controls work again once you open AMD Software yourself. If you undervolt or overclock your graphics card in AMD Software, leave this unticked: your tuning may not be applied at sign-in. Takes effect after a restart. Not tested yet."/>
                        </WrapPanel>
                        </DockPanel>
                        <Button x:Name="BtnBlockAll" Content="Block Everything" Background="#15803D" BorderBrush="#16A34A" Height="36" Padding="20,4"
                                ToolTip="Recommended on first launch. Blocks all overlay hooks, services, startup items and tasks (respects the Exclusions List). Restart Windows afterwards and check your RGB and peripherals; anything can be undone with Restore Selected."/>
                        <Button x:Name="BtnBlockOverlaysOnly" Content="Block Overlay Hooks Only" Background="#1D4ED8" BorderBrush="#2563EB" Height="36" Margin="8,0,0,0"
                                ToolTip="Block only overlay DLLs, Vulkan layers and Game Bar/DVR (respects the Exclusions List)"/>
                        <Button x:Name="BtnCustomBlock" Content="Exclusions List..." Foreground="#FBBF24" Height="36" Margin="8,0,0,0"
                                ToolTip="Choose items that must never be blocked"/>
                        <Button x:Name="BtnRestoreAll" DockPanel.Dock="Right" Content="Restore Everything" Foreground="#F87171" BorderBrush="#7F1D1D" Height="36" Margin="8,0,0,0"
                                ToolTip="Restore everything to default auto-start and turn Auto-Run off"/>
                        <Button x:Name="BtnRestoreSelected" DockPanel.Dock="Right" Content="Restore Selected..." Height="36"
                                ToolTip="Choose specific blocked DLLs, Vulkan layers, services, startup items, or tasks to restore to default"/>
                    </DockPanel>

                    <Border Grid.Row="2" Background="#1C1C21" BorderBrush="#2C2C33" BorderThickness="1" CornerRadius="10" Padding="12">
                        <Grid>
                            <Grid.RowDefinitions>
                                <RowDefinition Height="Auto"/>
                                <RowDefinition Height="Auto"/>
                                <RowDefinition Height="*"/>
                            </Grid.RowDefinitions>
                            <DockPanel Grid.Row="0" Margin="0,0,0,10">
                                <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
                                    <Button x:Name="BtnOverlayStatus" Content="Overlay status" Foreground="#38BDF8" Margin="0,0,8,0"
                                            ToolTip="See which overlay DLLs were found, blocked or not found for each app"/>
                                    <Button x:Name="BtnToggleTask" Content="Auto-Run: ?" Margin="0,0,14,0"
                                            ToolTip="Turn the ZeroHook_AutoBlock scheduled task on or off (runs 60s after logon)"/>
                                    <TextBlock Text="App filter" Foreground="{StaticResource Muted}" VerticalAlignment="Center" Margin="0,0,8,0"/>
                                    <ComboBox x:Name="CmbAppFilter" Width="200"/>
                                    <Button x:Name="BtnQuickFilter" Content="Reset View" Margin="8,0,0,0" ToolTip="Reset category and app filters back to All, and collapse fully blocked apps again"/>
                                    <Button x:Name="BtnRefresh" Content="Full Rescan" Margin="8,0,0,0" ToolTip="Re-scan installed store games, DLLs, services, startup entries, and running processes"/>
                                </StackPanel>
                                <TextBlock x:Name="TxtLogHeader" Text="ACTIVITY &amp; SCAN LOG - ALL APPS &amp; ITEMS" FontSize="11.5" FontWeight="Bold"
                                           Foreground="{StaticResource Muted}" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            </DockPanel>
                            <!-- Shown while a scan or a Block/Restore action runs -->
                            <DockPanel x:Name="PnlProgress" Grid.Row="1" Margin="2,0,2,10" Visibility="Collapsed">
                                <TextBlock x:Name="TxtProgress" DockPanel.Dock="Left" Width="300" FontSize="12" Foreground="#D4D4D8"
                                           VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Margin="0,0,12,0"/>
                                <ProgressBar x:Name="PrgAction" Height="6" VerticalAlignment="Center" Minimum="0" Maximum="1"
                                             Background="#26262C" Foreground="#38BDF8" BorderThickness="0"/>
                            </DockPanel>
                            <RichTextBox x:Name="LogBox" Grid.Row="2" Background="#101013" Foreground="#D4D4D8" BorderThickness="0"
                                         FontFamily="Consolas" FontSize="12.5" IsReadOnly="True"
                                         VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" Padding="8">
                                <RichTextBox.Resources>
                                    <Style TargetType="{x:Type Paragraph}">
                                        <Setter Property="Margin" Value="0,1,0,1"/>
                                    </Style>
                                </RichTextBox.Resources>
                            </RichTextBox>
                        </Grid>
                    </Border>
                </Grid>
            </TabItem>

            <TabItem Header="Live DLL Hooks">
                <Grid Margin="0,12,0,0">
                    <Grid.RowDefinitions>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="*"/>
                    </Grid.RowDefinitions>

                    <Border Grid.Row="0" Background="#1C1C21" BorderBrush="#2C2C33" BorderThickness="1" CornerRadius="10" Padding="12">
                        <StackPanel>
                            <DockPanel>
                                <TextBlock Text="Target process" Foreground="#FFFFFF" FontWeight="SemiBold" VerticalAlignment="Center" Margin="0,0,10,0"/>
                                <Button x:Name="BtnLockForeground" DockPanel.Dock="Right" Content="Pick game window (3s)" Background="#1D4ED8" BorderBrush="#2563EB" Margin="8,0,0,0"/>
                                <Button x:Name="BtnReloadProcs" DockPanel.Dock="Right" Content="Reload Processes" Margin="8,0,0,0"/>
                                <ComboBox x:Name="CmbHookProcess"/>
                            </DockPanel>
                            <DockPanel Margin="0,10,0,0">
                                <Button x:Name="BtnToggleLiveMonitor" Content="Start watching" Background="#15803D" BorderBrush="#16A34A"/>
                                <Button x:Name="BtnScanNowHooks" Content="Scan once" Margin="8,0,0,0"/>
                                <Button x:Name="BtnClearHookLog" Content="Clear Hook Log" Margin="8,0,0,0"/>
                                <CheckBox x:Name="ChkAutoAttach" Content="Auto-attach to games" VerticalAlignment="Center" Margin="12,0,0,0"
                                          ToolTip="Start watching automatically when a game from a detected store folder (Steam, Epic, GOG, EA, Ubisoft, Battle.net, Rockstar, Xbox) opens its window"/>
                                <TextBlock Text="Interval" Foreground="{StaticResource Muted}" VerticalAlignment="Center" Margin="16,0,8,0"/>
                                <ComboBox x:Name="CmbPollInterval" Width="80"/>
                                <TextBlock x:Name="TxtLiveHookStatus" Text="IDLE - Choose a game, or click Pick game window (3s)" Margin="16,0,0,0"
                                           FontWeight="SemiBold" Foreground="#38BDF8" VerticalAlignment="Center" TextAlignment="Right" TextTrimming="CharacterEllipsis"/>
                            </DockPanel>
                        </StackPanel>
                    </Border>

                    <Grid Grid.Row="1" Margin="0,10">
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="10"/>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="10"/>
                            <ColumnDefinition Width="*"/>
                        </Grid.ColumnDefinitions>
                        <Border Grid.Column="0" Background="#1C1C21" BorderBrush="#2C2C33" BorderThickness="1" CornerRadius="10" Padding="14,8"
                                ToolTip="Overlays, mods and other DLLs from outside the game or program. Its own components are not counted.">
                            <StackPanel>
                                <TextBlock Text="OUTSIDE HOOKS LOADED" FontSize="10.5" FontWeight="SemiBold" Foreground="{StaticResource Muted}"/>
                                <TextBlock x:Name="TxtHookGroupCount" Foreground="#FFFFFF" Text="-" FontSize="16" FontWeight="Bold" TextTrimming="CharacterEllipsis"/>
                            </StackPanel>
                        </Border>
                        <Border Grid.Column="2" Background="#1C1C21" BorderBrush="#2C2C33" BorderThickness="1" CornerRadius="10" Padding="14,8"
                                ToolTip="Every DLL loaded in the process, including Windows' own. A big number is normal.">
                            <StackPanel>
                                <TextBlock Text="DLLS LOADED" FontSize="10.5" FontWeight="SemiBold" Foreground="{StaticResource Muted}"/>
                                <TextBlock x:Name="TxtHookModuleTotal" Foreground="#FFFFFF" Text="-" FontSize="16" FontWeight="Bold"/>
                            </StackPanel>
                        </Border>
                        <Border Grid.Column="4" Background="#1C1C21" BorderBrush="#2C2C33" BorderThickness="1" CornerRadius="10" Padding="14,8"
                                ToolTip="Xbox Game Bar's 'Record what happened': Windows keeps recording the last minutes of gameplay in the background, which costs some performance. Off is best for gaming. Block Overlay Hooks Only turns it off.">
                            <StackPanel>
                                <TextBlock Text="WINDOWS BACKGROUND RECORDING" FontSize="10.5" FontWeight="SemiBold" Foreground="{StaticResource Muted}"/>
                                <TextBlock x:Name="TxtHookCaptureState" Foreground="#FFFFFF" Text="-" FontSize="16" FontWeight="Bold" TextTrimming="CharacterEllipsis"/>
                            </StackPanel>
                        </Border>
                    </Grid>

                    <Border Grid.Row="2" Background="#1C1C21" BorderBrush="#2C2C33" BorderThickness="1" CornerRadius="10" Padding="12">
                        <RichTextBox x:Name="HookLogBox" Background="#101013" Foreground="#D4D4D8" BorderThickness="0"
                                     FontFamily="Consolas" FontSize="12.5" IsReadOnly="True" IsDocumentEnabled="True"
                                     VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" Padding="8">
                            <RichTextBox.Resources>
                                <Style TargetType="{x:Type Paragraph}">
                                    <Setter Property="Margin" Value="0,1,0,1"/>
                                </Style>
                            </RichTextBox.Resources>
                        </RichTextBox>
                    </Border>
                </Grid>
            </TabItem>
        </TabControl>
    </Grid>
</Window>
"@

try {
    $Reader = (New-Object System.Xml.XmlNodeReader $Xaml)
    $Window = [Windows.Markup.XamlReader]::Load($Reader)
    if ($ZeroHookLogo) {
        $Window.Icon = $ZeroHookLogo
    }
    # Keep the window inside the screen on small or scaled displays
    $Window.Height = [Math]::Min($Window.Height, [System.Windows.SystemParameters]::WorkArea.Height)
    $Window.Width = [Math]::Min($Window.Width, [System.Windows.SystemParameters]::WorkArea.Width)
    Enable-DarkTitleBar $Window
} catch {
    $innerErr = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { "" }
    $fullErr = if ($innerErr) { "$($_.Exception.Message)`n$innerErr" } else { $_.Exception.Message }
    [void](Write-DiagnosticError -Source "XAML" -Context "Load main GUI XAML" -Target "MainWindow" -ErrorRecord $_ -ForceTrim)
    [System.Windows.MessageBox]::Show("Failed to load GUI XAML:`n$fullErr", "ZeroHook Error") | Out-Null
    return
}

$ImgHeaderLogo        = $Window.FindName("ImgHeaderLogo")
$MainTabs             = $Window.FindName("MainTabs")
$BtnDiagnostics       = $Window.FindName("BtnDiagnostics")
$PopDiagnostics       = $Window.FindName("PopDiagnostics")
$BtnCopyBugReport     = $Window.FindName("BtnCopyBugReport")
$BtnSaveBugReport     = $Window.FindName("BtnSaveBugReport")
$BtnOpenLogs          = $Window.FindName("BtnOpenLogs")
$BtnWindowsErrors     = $Window.FindName("BtnWindowsErrors")
$BtnSystemScan        = $Window.FindName("BtnSystemScan")
$LnkUpdate            = $Window.FindName("LnkUpdate")
$BtnPatchNotes        = $Window.FindName("BtnPatchNotes")
$ChkAutoUpdate        = $Window.FindName("ChkAutoUpdate")
$ChkCheckUpdates      = $Window.FindName("ChkCheckUpdates")
$BtnDebugMode         = $Window.FindName("BtnDebugMode")
$BtnAboutInfo         = $Window.FindName("BtnAboutInfo")
$BtnOverlayStatus     = $Window.FindName("BtnOverlayStatus")
$BtnRefresh           = $Window.FindName("BtnRefresh")
$CardTask             = $Window.FindName("CardTask")
$CardDlls             = $Window.FindName("CardDlls")
$CardVulkan           = $Window.FindName("CardVulkan")
$BtnReapplyVulkan     = $Window.FindName("BtnReapplyVulkan")
$CardServices         = $Window.FindName("CardServices")
$CardStartup          = $Window.FindName("CardStartup")
$CardLaunchers        = $Window.FindName("CardLaunchers")

$TxtCardTaskStatus    = $Window.FindName("TxtCardTaskStatus")
$TxtCardDllStatus     = $Window.FindName("TxtCardDllStatus")
$TxtCardVulkanStatus  = $Window.FindName("TxtCardVulkanStatus")
$TxtCardSvcStatus     = $Window.FindName("TxtCardSvcStatus")
$TxtCardStartupStatus = $Window.FindName("TxtCardStartupStatus")
$TxtCardLauncherStatus= $Window.FindName("TxtCardLauncherStatus")

$BtnBlockAll          = $Window.FindName("BtnBlockAll")
$PnlProgress          = $Window.FindName("PnlProgress")
$TxtProgress          = $Window.FindName("TxtProgress")
$PrgAction            = $Window.FindName("PrgAction")
$BtnCustomBlock       = $Window.FindName("BtnCustomBlock")
$BtnRestoreAll        = $Window.FindName("BtnRestoreAll")
$BtnBlockOverlaysOnly = $Window.FindName("BtnBlockOverlaysOnly")
$BtnRestoreSelected   = $Window.FindName("BtnRestoreSelected")
$ChkBlockFossilize    = $Window.FindName("ChkBlockFossilize")
$BtnFossilizeInfo     = $Window.FindName("BtnFossilizeInfo")
$ChkBlockAiServices   = $Window.FindName("ChkBlockAiServices")
$ChkBlockTelemetry    = $Window.FindName("ChkBlockTelemetry")
$ChkBlockUpdaters     = $Window.FindName("ChkBlockUpdaters")
$ChkBlockAmdSoftware  = $Window.FindName("ChkBlockAmdSoftware")
$ChkBlockAmdOverlay   = $Window.FindName("ChkBlockAmdOverlay")
$ChkBlockNvTelemetry  = $Window.FindName("ChkBlockNvTelemetry")
$ChkBlockDeepDvc      = $Window.FindName("ChkBlockDeepDvc")
$TxtCardDllSub        = $Window.FindName("TxtCardDllSub")
$TxtCardVulkanSub     = $Window.FindName("TxtCardVulkanSub")
$TxtCardSvcSub        = $Window.FindName("TxtCardSvcSub")
$TxtCardStartupSub    = $Window.FindName("TxtCardStartupSub")
$BtnGameLaunchers     = $Window.FindName("BtnGameLaunchers")
$BtnRgbProtector      = $Window.FindName("BtnRgbProtector")
$ChkBlockWindows      = $Window.FindName("ChkBlockWindows")
$BtnToggleTask        = $Window.FindName("BtnToggleTask")
$BtnQuickFilter       = $Window.FindName("BtnQuickFilter")
$TxtLogHeader         = $Window.FindName("TxtLogHeader")
$CmbAppFilter         = $Window.FindName("CmbAppFilter")
$LogBox               = $Window.FindName("LogBox")

$CmbHookProcess       = $Window.FindName("CmbHookProcess")
$BtnReloadProcs       = $Window.FindName("BtnReloadProcs")
$BtnLockForeground    = $Window.FindName("BtnLockForeground")
$BtnToggleLiveMonitor = $Window.FindName("BtnToggleLiveMonitor")
$BtnScanNowHooks      = $Window.FindName("BtnScanNowHooks")
$BtnClearHookLog      = $Window.FindName("BtnClearHookLog")
$ChkAutoAttach        = $Window.FindName("ChkAutoAttach")
$CmbPollInterval      = $Window.FindName("CmbPollInterval")
$TxtLiveHookStatus    = $Window.FindName("TxtLiveHookStatus")
$TxtHookGroupCount    = $Window.FindName("TxtHookGroupCount")
$TxtHookModuleTotal   = $Window.FindName("TxtHookModuleTotal")
$TxtHookCaptureState  = $Window.FindName("TxtHookCaptureState")
$HookLogBox           = $Window.FindName("HookLogBox")

if ($ZeroHookHeaderImage -and $ImgHeaderLogo) {
    $ImgHeaderLogo.Source = $ZeroHookHeaderImage
}

Update-DebugModeButton

$AppFilterOptions = @(
    "ALL APPS",
    "STEAM",
    "DISCORD",
    "EPIC / EOS",
    "EA / ORIGIN",
    "UBISOFT",
    "GOG GALAXY",
    "OVERWOLF",
    "OBS / STREAMLABS",
    "RTSS / RIVATUNER",
    "NVIDIA",
    "RTX DYNAMIC VIBRANCE",
    "AMD",
    "RAZER",
    "SONY / DUALSENSE",
    "MSI",
    "ASUS",
    "CORSAIR",
    "GIGABYTE",
    "ASROCK",
    "NZXT",
    "LOGITECH",
    "KINGSTON",
    "SAMSUNG",
    "STEELSERIES",
    "OPENRGB / SIGNALRGB",
    "ONEDRIVE",
    "DROPBOX",
    "ADOBE",
    "CLAUDE",
    "CHATGPT",
    "GEMINI",
    "WINDOWS AI",
    "ATK / VGN",
    "BLUESTACKS",
    "OPERA GX",
    "HP",
    "MCAFEE",
    "MICROSOFT EDGE",
    "MICROSOFT OFFICE",
    "RIOT CLIENT",
    "BATTLE.NET",
    "WINDOWS",
    "TELEMETRY",
    "BACKGROUND UPDATERS",
    "XBOX",
    "OTHER"
)
foreach ($Opt in $AppFilterOptions) {
    [void]$CmbAppFilter.Items.Add($Opt)
}
$CmbAppFilter.SelectedIndex = 0

foreach ($Secs in @(1, 2, 3, 5)) {
    [void]$CmbPollInterval.Items.Add("${Secs}s")
}
# Live DLL Hooks interval: the last one you picked, 5s by default
$Script:HookPollSeconds = 5
try {
    $pollSetting = Read-ZeroHookSettings
    if ($pollSetting -and $pollSetting.PSObject.Properties['HookPollSeconds'] -and ([int]$pollSetting.HookPollSeconds) -in @(1, 2, 3, 5)) {
        $Script:HookPollSeconds = [int]$pollSetting.HookPollSeconds
    }
} catch { Write-DiagnosticSkip -Source "SETTINGS" -Context "Read Live DLL Hooks interval" -Target $SettingsFile -ErrorRecord $_ }
$CmbPollInterval.SelectedItem = "$($Script:HookPollSeconds)s"

$BrushGreen  = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#4ADE80")
$BrushRed    = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#F87171")
$BrushYellow = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#FACC15")
$BrushCyan   = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#38BDF8")
$BrushPurple = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#C084FC")
$BrushGray   = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#D4D4D8")
$BrushMuted  = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#71717A")

$Script:CurrentCategoryFilter = "ALL"
$Script:SuppressFilterEvent = $false
# A clickable [text] link in the Live tab log that runs an action once per click
$Script:LastHookLinkKey = ""
$Script:LastHookLinkTime = [DateTime]::MinValue
function New-HookActionLink {
    param([string]$Text, [string]$ToolTip, [object]$Tag, [string]$ActionName, [scriptblock]$Action)
    $link = New-Object System.Windows.Documents.Hyperlink
    $link.Tag = [PSCustomObject]@{ Value = $Tag; Action = $Action; Name = $ActionName; Key = "$ActionName|$Tag" }
    $link.TextDecorations = $null
    $link.Foreground = $BrushCyan
    $link.FontWeight = [System.Windows.FontWeights]::Bold
    $link.Cursor = [System.Windows.Input.Cursors]::Hand
    $link.ToolTip = $ToolTip
    [void]$link.Inlines.Add((New-Object System.Windows.Documents.Run(" [$Text]")))
    $onClick = {
        param($linkSender, $e)
        $e.Handled = $true
        $info = $linkSender.Tag
        $now = [DateTime]::UtcNow
        if ($Script:LastHookLinkKey -eq $info.Key -and ($now - $Script:LastHookLinkTime).TotalMilliseconds -lt 800) { return }
        $Script:LastHookLinkKey = $info.Key
        $Script:LastHookLinkTime = $now
        $value = $info.Value
        $act = $info.Action
        Invoke-UiAction $info.Name { & $act $value }
    }
    $link.Add_Click($onClick)
    $link.Add_MouseLeftButtonDown($onClick)
    return $link
}

# Adds a loaded hook DLL to the Exclusions List from the Live tab
function Invoke-ExcludeLiveHookDll {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    $ids = @(Get-SavedExclusions)
    $id = "DLL|$Path"
    if (-not (Test-ItemExcluded -Id $id -ExcludedIds $ids)) { Save-Exclusions -Ids @($ids + $id) }
    $Script:LiveExclusionsCache = $null
    $Script:DiskStateCache.Remove($Path)
    Write-DiagnosticLog -Level "INFO" -Source "LIVEHOOK" -Message "Excluded from Live tab: $(Hide-Username $Path)" -ForceTrim
    Add-HookTimeline -Badge "[$(Get-Date -Format 'HH:mm:ss')] [EXCLUDED] " -Message "$([IO.Path]::GetFileName($Path)) is on the Exclusions List now; ZeroHook will not block it." -BadgeColor "Yellow"
    if ($Script:LastHookSnapshot) { Render-HookLogFromState -ForceSnapshot }
}

# [Block all] in the verdict line: blocks every loaded overlay DLL that is not blocked yet
function Invoke-BlockAllLiveHooks {
    param([string[]]$Paths)
    foreach ($path in @($Paths | Sort-Object -Unique)) { Invoke-BlockLiveHookDll -Path $path -NoRefresh }
    if ($Script:LastHookSnapshot) { Render-HookLogFromState -ForceSnapshot }
    Update-Dashboard -Filter "NONE"
}

# Real-Time Watch events. Kept in a list so they stay visible when the log is redrawn.
$Script:HookTimeline = [System.Collections.Generic.List[object]]::new()
function Add-HookTimeline {
    param([string]$Badge, [string]$Message, [string]$Detail = "", [string]$BadgeColor = "Gray", [string]$MsgColor = "Gray",
          [string]$ToggleCategoryId = "", [string]$DiagMessage = "", [string]$StatusText = "", [string]$StatusColor = "Muted",
          [string]$BlockPath = "", [switch]$SkipDiagLog)
    [void]$Script:HookTimeline.Add([PSCustomObject]@{ Badge = $Badge; Message = $Message; Detail = $Detail; BadgeColor = $BadgeColor; MsgColor = $MsgColor; StatusText = $StatusText; StatusColor = $StatusColor })
    while ($Script:HookTimeline.Count -gt 150) { $Script:HookTimeline.RemoveAt(0) }
    Add-HookLog -Badge $Badge -Message $Message -Detail $Detail -BadgeColor $BadgeColor -MsgColor $MsgColor -ToggleCategoryId $ToggleCategoryId `
        -DiagMessage $DiagMessage -StatusText $StatusText -StatusColor $StatusColor -BlockPath $BlockPath -SkipDiagLog:$SkipDiagLog -NoScroll
    $HookLogBox.ScrollToEnd()
}

# One line explaining the colours, under the target's header
function Add-HookLegend {
    $para = New-Object System.Windows.Documents.Paragraph
    $parts = @(
        @("  Colours: ", $BrushMuted), @("red", $BrushRed), @(" = overlay or capture, ", $BrushMuted),
        @("yellow", $BrushYellow), @(" = mod or third-party DLL, ", $BrushMuted),
        @("grey", $BrushGray), @(" = part of the $(Get-HookTargetNoun) itself", $BrushMuted)
    )
    foreach ($pt in $parts) {
        $run = New-Object System.Windows.Documents.Run($pt[0])
        $run.Foreground = $pt[1]
        $para.Inlines.Add($run)
    }
    $HookLogBox.Document.Blocks.Add($para)
}

$Script:SuppressHookProcessSelection = $false
$Script:ScanData = @{}

$Script:LiveHookTarget = $null
$Script:LastHookSnapshot = $null
$Script:LastHookTargetInfo = $null
$Script:SeenModuleKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
$Script:CollapsedHookCategories = New-Object 'System.Collections.Generic.HashSet[string]'
# Game and driver components start collapsed (nothing to fix); overlays and mods start open
foreach ($cat in @($GameComponentHookCategories + $DriverComponentHookCategories)) {
    [void]$Script:CollapsedHookCategories.Add($cat)
}
$Script:PendingHookDetections = @{}

function Update-AutoRunToggleButton {
    param($ExistingTask = $null)
    if (-not $BtnToggleTask) { return }
    $task = if ($null -ne $ExistingTask) { $ExistingTask } else { Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue }
    if ($task) {
        $BtnToggleTask.Content = "Auto-Run: ON"
        $BtnToggleTask.Foreground = $BrushGreen
        $BtnToggleTask.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#15803D")
        $BtnToggleTask.ToolTip = "Your blocks are re-applied 60 s after each sign-in (ZeroHook_AutoBlock scheduled task). Click to turn it off."
    } else {
        # Yellow while off: without it, Steam and app updates turn some blocks back on
        $BtnToggleTask.Content = "Auto-Run: OFF"
        $BtnToggleTask.Foreground = $BrushYellow
        $BtnToggleTask.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#A16207")
        $BtnToggleTask.ToolTip = "Auto-Run is off, so Steam and app updates can turn some blocks back on. Click to re-apply your blocks 60 s after each sign-in."
    }
}

function Test-IsCollapsibleCategory {
    param([string]$CategoryId)
    return ($CollapsibleHookCategories -contains $CategoryId)
}

function Test-IsCategoryMinimized {
    param([string]$CategoryId)
    if (-not (Test-IsCollapsibleCategory -CategoryId $CategoryId)) { return $false }
    return $Script:CollapsedHookCategories.Contains($CategoryId)
}

function Invoke-ToggleHookCategory {
    param([string]$CategoryId)
    if ([string]::IsNullOrWhiteSpace($CategoryId)) { return }
    if (-not (Test-IsCollapsibleCategory -CategoryId $CategoryId)) { return }

    if ($Script:CollapsedHookCategories.Contains($CategoryId)) {
        [void]$Script:CollapsedHookCategories.Remove($CategoryId)
    } else {
        [void]$Script:CollapsedHookCategories.Add($CategoryId)
    }

    Render-HookLogFromState -ForceSnapshot:($null -ne $Script:LastHookSnapshot)
}

function New-CategoryToggleLink {
    param([string]$CategoryId)
    $isMin = Test-IsCategoryMinimized -CategoryId $CategoryId
    $symbol = if ($isMin) { "[+]" } else { "[-]" }

    $link = New-Object System.Windows.Documents.Hyperlink
    $link.Tag = $CategoryId
    $link.IsEnabled = $true
    $link.TextDecorations = $null
    $link.Foreground = $BrushCyan
    $link.FontWeight = [System.Windows.FontWeights]::Bold
    $link.Cursor = [System.Windows.Input.Cursors]::Hand

    $run = New-Object System.Windows.Documents.Run("$symbol ")
    $run.FontWeight = [System.Windows.FontWeights]::Bold
    $run.Foreground = $BrushCyan
    [void]$link.Inlines.Add($run)

    $link.Add_Click({
        param($sender, $e)
        $e.Handled = $true
        $cid = [string]$sender.Tag
        Invoke-ToggleHookCategory -CategoryId $cid
    })

    $link.Add_MouseLeftButtonDown({
        param($sender, $e)
        $e.Handled = $true
        $cid = [string]$sender.Tag
        Invoke-ToggleHookCategory -CategoryId $cid
    })

    return $link
}

function Save-LocalScriptCopy {
    $hostInfo = Get-HostRuntimeInfo
    if ($hostInfo.IsPortableExe) {
        if ([string]::IsNullOrWhiteSpace($hostInfo.ExePath) -or -not (Test-Path -LiteralPath $hostInfo.ExePath)) {
            throw "Portable executable path could not be resolved."
        }
        Protect-AdminDirectory -Path $LocalInstallDir -Recurse
        if ($hostInfo.ExePath -ne $LocalExePath) {
            try {
                Copy-Item -LiteralPath $hostInfo.ExePath -Destination $LocalExePath -Force -ErrorAction Stop
            } catch {
                # The copy may be running right now (Auto-Run at sign-in); keep using it, it is refreshed next time
                if (-not (Test-Path -LiteralPath $LocalExePath -PathType Leaf)) { throw }
                Write-DiagnosticSkip -Source "TASK" -Context "Refresh protected exe copy (kept the existing one)" -Target $LocalExePath -ErrorRecord $_
            }
        }
        Write-DiagnosticLog -Level "INFO" -Source "TASK" -Message "Portable EXE detected ($(Hide-Username $hostInfo.ExePath)); Auto-Run uses the protected copy $(Hide-Username $LocalExePath)."
        return $LocalExePath
    }

    Protect-AdminDirectory -Path $LocalInstallDir -Recurse

    $utf8Reader = New-Object System.Text.UTF8Encoding($false)
    $utf8BomWriter = New-Object System.Text.UTF8Encoding($true)
    $scriptText = $null
    $sourceUsed = "none"

    if ($hostInfo.SourceScriptPath) {
        $scriptText = [System.IO.File]::ReadAllText($hostInfo.SourceScriptPath, $utf8Reader)
        $sourceUsed = "ScriptFile"
    } elseif ($Script:SelfScriptBlock) {
        $scriptText = $Script:SelfScriptBlock.ToString()
        $sourceUsed = "ScriptBlock"
    }

    if ([string]::IsNullOrWhiteSpace($scriptText) -or $scriptText.Length -lt 1000 -or ($scriptText -notmatch 'ZeroHook_AutoBlock')) {
        throw "Captured script source looks incomplete/empty (source=$sourceUsed, len=$(if ($scriptText) { $scriptText.Length } else { 0 })). Run ZeroHook from a .ps1 file to create the scheduled task."
    }

    [System.IO.File]::WriteAllText($LocalScriptPath, $scriptText, $utf8BomWriter)
    Write-DiagnosticLog -Level "INFO" -Source "TASK" -Message "Saved local script copy to $(Hide-Username $LocalScriptPath) via $sourceUsed (chars=$($scriptText.Length))."
    return $LocalScriptPath
}

# The auto-run task executes its own copy of the script; keep it in step with the version being run.
function Update-AutoRunScriptCopy {
    try {
        # Cheap checks first: the exe never needs this, and reading the task costs ~0.4 s at launch
        $hostInfo = Get-HostRuntimeInfo
        if ($hostInfo.IsPortableExe -or -not $hostInfo.SourceScriptPath) { return }
        if ($hostInfo.SourceScriptPath -eq $LocalScriptPath) { return }
        $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        if (-not $task) { return }
        $taskArgs = [string]($task.Actions | Select-Object -First 1).Arguments
        if (-not $taskArgs.Contains($LocalScriptPath)) { return }
        if ($hostInfo.SourceScriptPath -eq $LocalScriptPath) { return }
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        if ((Test-Path -LiteralPath $LocalScriptPath) -and
            ([System.IO.File]::ReadAllText($hostInfo.SourceScriptPath, $utf8) -ceq [System.IO.File]::ReadAllText($LocalScriptPath, $utf8))) { return }
        # Auto-Run may have updated its copy by itself: an older script never replaces a newer copy
        if (Test-Path -LiteralPath $LocalScriptPath) {
            $copyText = [System.IO.File]::ReadAllText($LocalScriptPath, $utf8)
            if ($copyText -match '(?m)^\$AppVersion\s*=\s*"([^"]+)"') {
                $copyLabel = $Matches[1]
                if ($copyText -match '(?m)^\$AppPreRelease\s*=\s*"([^"]*)"' -and $Matches[1]) { $copyLabel = "$copyLabel $($Matches[1])" }
                $copyVer = ConvertTo-ZeroHookVersion $copyLabel
                if ($copyVer -and (Compare-ZeroHookVersion $copyVer (ConvertTo-ZeroHookVersion $AppDisplayVersion)) -gt 0) {
                    Write-DiagnosticLog -Level "INFO" -Source "TASK" -Message "Kept Auto-Run's script copy: it is v$copyLabel, newer than this v$AppDisplayVersion." -ForceTrim
                    return
                }
            }
        }
        [void](Save-LocalScriptCopy)
        Write-DiagnosticLog -Level "INFO" -Source "TASK" -Message "Updated the auto-run script copy to match the running script." -ForceTrim
    } catch {
        [void](Write-DiagnosticError -Source "TASK" -Context "Update auto-run script copy" -Target $LocalScriptPath -ErrorRecord $_)
    }
}

function Limit-LogBlocks {
    param(
        [System.Windows.Controls.RichTextBox]$Box,
        [int]$MaxBlocks = 500
    )
    if (-not $Box -or -not $Box.Document) { return }
    while ($Box.Document.Blocks.Count -gt $MaxBlocks) {
        $Box.Document.Blocks.Remove($Box.Document.Blocks.FirstBlock)
    }
}

function Clear-Log {
    param([string]$HeaderTitle = "ACTIVITY & SCAN LOG")
    $TxtLogHeader.Text = $HeaderTitle
    $LogBox.Document.Blocks.Clear()
    Write-DiagnosticLog -Level "DEBUG" -Source "UI" -Message "Cleared Blocker log -> '$HeaderTitle'"
}

function Add-Log {
    param(
        [string]$Badge = "",
        [string]$Message = "",
        [string]$BadgeColor = "Gray",
        [string]$MsgColor = "Gray",
        # Text right after the message in its own color (for example ", 1 kept by you" in yellow)
        [string]$Extra = "",
        [string]$ExtraColor = "Yellow",
        # Extra text after the message in the muted color (for example a folder)
        [string]$Detail = "",
        # Adds a [+]/[-] link that shows or hides this app's lines in the per-app summary
        [string]$ToggleApp = "",
        [switch]$ToggleExpanded,
        [switch]$NoScroll,
        [switch]$NoDiag
    )
    if (-not $NoDiag -and ($Badge -ne "" -or $Message -ne "")) {
        $lvl = if ($Badge -match "FAIL|ERROR") { "ERROR" } elseif ($Badge -match "WARN|IMPORTANT") { "WARN" } else { "INFO" }
        Write-DiagnosticLog -Level $lvl -Source "BLOCKER" -Message "$Badge$Message$Extra$Detail".Trim()
    }
    $Para = New-Object System.Windows.Documents.Paragraph
    # Indented lines ("  [TIP] ...") wrap under their text instead of at the left edge.
    # The log font is Consolas, where every character is 0.55 em wide.
    if ($Badge -match '^ +\S') {
        $hang = $Badge.Length * $LogBox.FontSize * 0.55
        $Para.Margin = [System.Windows.Thickness]::new($hang, 1, 0, 1)
        $Para.TextIndent = -$hang
    }
    if ($ToggleApp -ne "") {
        $Para.Inlines.Add((New-LogAppToggleLink -App $ToggleApp -Expanded:$ToggleExpanded))
    }
    if ($Badge -ne "") {
        $RunBadge = New-Object System.Windows.Documents.Run($Badge)
        $RunBadge.FontWeight = [System.Windows.FontWeights]::Bold
        switch ($BadgeColor) {
            "Green"  { $RunBadge.Foreground = $BrushGreen }
            "Red"    { $RunBadge.Foreground = $BrushRed }
            "Yellow" { $RunBadge.Foreground = $BrushYellow }
            "Cyan"   { $RunBadge.Foreground = $BrushCyan }
            "Purple" { $RunBadge.Foreground = $BrushPurple }
            "Muted"  { $RunBadge.Foreground = $BrushMuted }
            default  { $RunBadge.Foreground = $BrushGray }
        }
        $Para.Inlines.Add($RunBadge)
    }
    if ($Message -ne "") {
        $RunMsg = New-Object System.Windows.Documents.Run($Message)
        switch ($MsgColor) {
            "Green"  { $RunMsg.Foreground = $BrushGreen }
            "Red"    { $RunMsg.Foreground = $BrushRed }
            "Yellow" { $RunMsg.Foreground = $BrushYellow }
            "Cyan"   { $RunMsg.Foreground = $BrushCyan }
            "Muted"  { $RunMsg.Foreground = $BrushMuted }
            default  { $RunMsg.Foreground = $BrushGray }
        }
        $Para.Inlines.Add($RunMsg)
    }
    if ($Extra -ne "") {
        $RunExtra = New-Object System.Windows.Documents.Run($Extra)
        $RunExtra.Foreground = Get-LogBrush $ExtraColor
        $Para.Inlines.Add($RunExtra)
    }
    if ($Detail -ne "") {
        $RunDetail = New-Object System.Windows.Documents.Run($Detail)
        $RunDetail.Foreground = $BrushMuted
        $Para.Inlines.Add($RunDetail)
    }
    $LogBox.Document.Blocks.Add($Para)
    Limit-LogBlocks -Box $LogBox -MaxBlocks 3000
    if (-not $NoScroll) { $LogBox.ScrollToEnd() }
}

function Get-LogBrush {
    param([string]$Color)
    switch ($Color) {
        "Green"  { return $BrushGreen }
        "Red"    { return $BrushRed }
        "Yellow" { return $BrushYellow }
        "Cyan"   { return $BrushCyan }
        "Muted"  { return $BrushMuted }
        default  { return $BrushGray }
    }
}

# A [Block] link next to a loaded hook DLL that is not blocked yet
$Script:LastBlockLinkPath = ""
$Script:LastBlockLinkTime = [DateTime]::MinValue
function New-BlockDllLink {
    param([string]$Path)
    $link = New-Object System.Windows.Documents.Hyperlink
    $link.Tag = $Path
    $link.TextDecorations = $null
    $link.Foreground = $BrushCyan
    $link.FontWeight = [System.Windows.FontWeights]::Bold
    $link.Cursor = [System.Windows.Input.Cursors]::Hand
    $link.ToolTip = "Block this DLL now, the same way the Blocker tab does. It stays loaded until you restart the game or program."
    [void]$link.Inlines.Add((New-Object System.Windows.Documents.Run(" [Block]")))
    $onClick = {
        param($linkSender, $e)
        $e.Handled = $true
        $blockPath = [string]$linkSender.Tag
        # Both events below can fire for one click; act once
        $now = [DateTime]::UtcNow
        if ($Script:LastBlockLinkPath -eq $blockPath -and ($now - $Script:LastBlockLinkTime).TotalMilliseconds -lt 800) { return }
        $Script:LastBlockLinkPath = $blockPath
        $Script:LastBlockLinkTime = $now
        Invoke-UiAction "Block DLL from Live tab" { Invoke-BlockLiveHookDll -Path $blockPath }
    }
    $link.Add_Click($onClick)
    $link.Add_MouseLeftButtonDown($onClick)
    return $link
}

function Add-HookLog {
    param(
        [string]$Badge = "",
        [string]$Message = "",
        [string]$BadgeColor = "Gray",
        [string]$MsgColor = "Gray",
        [string]$ToggleCategoryId = "",
        [string]$DiagMessage = "",
        # Extra text after the message in the muted color (for example the DLL's folder)
        [string]$Detail = "",
        # Disk state shown after the message, and the DLL a [Block] link should block
        [string]$StatusText = "",
        [string]$StatusColor = "Muted",
        [string]$BlockPath = "",
        # More links after the line (for example [Exclude] or [Block all])
        [object[]]$ExtraInlines = @(),
        [switch]$SkipDiagLog,
        [switch]$NoScroll
    )
    if (-not $SkipDiagLog -and ($Badge -ne "" -or $Message -ne "" -or $DiagMessage -ne "")) {
        $lvl = if ($Badge -match "FAIL|ERROR|INCONCLUSIVE|EXITED") { "WARN" } else { "INFO" }
        $logText = if (-not [string]::IsNullOrWhiteSpace($DiagMessage)) { $DiagMessage } else { "$Badge$Message".Trim() }
        Write-DiagnosticLog -Level $lvl -Source "LIVEHOOK" -Message $logText
    }
    $Para = New-Object System.Windows.Documents.Paragraph
    if (-not [string]::IsNullOrWhiteSpace($ToggleCategoryId) -and (Test-IsCollapsibleCategory -CategoryId $ToggleCategoryId)) {
        $toggleLink = New-CategoryToggleLink -CategoryId $ToggleCategoryId
        $Para.Inlines.Add($toggleLink)
    }
    if ($Badge -ne "") {
        $RunBadge = New-Object System.Windows.Documents.Run($Badge)
        $RunBadge.FontWeight = [System.Windows.FontWeights]::Bold
        switch ($BadgeColor) {
            "Green"  { $RunBadge.Foreground = $BrushGreen }
            "Red"    { $RunBadge.Foreground = $BrushRed }
            "Yellow" { $RunBadge.Foreground = $BrushYellow }
            "Cyan"   { $RunBadge.Foreground = $BrushCyan }
            "Purple" { $RunBadge.Foreground = $BrushPurple }
            "Muted"  { $RunBadge.Foreground = $BrushMuted }
            default  { $RunBadge.Foreground = $BrushGray }
        }
        $Para.Inlines.Add($RunBadge)
    }
    if ($Message -ne "") {
        $RunMsg = New-Object System.Windows.Documents.Run($Message)
        switch ($MsgColor) {
            "Green"  { $RunMsg.Foreground = $BrushGreen }
            "Red"    { $RunMsg.Foreground = $BrushRed }
            "Yellow" { $RunMsg.Foreground = $BrushYellow }
            "Cyan"   { $RunMsg.Foreground = $BrushCyan }
            "Muted"  { $RunMsg.Foreground = $BrushMuted }
            default  { $RunMsg.Foreground = $BrushGray }
        }
        $Para.Inlines.Add($RunMsg)
    }
    if ($Detail -ne "") {
        $RunDetail = New-Object System.Windows.Documents.Run($Detail)
        $RunDetail.Foreground = $BrushMuted
        $Para.Inlines.Add($RunDetail)
    }
    if ($StatusText -ne "") {
        $RunStatus = New-Object System.Windows.Documents.Run($StatusText)
        $RunStatus.FontWeight = [System.Windows.FontWeights]::Bold
        $RunStatus.Foreground = Get-LogBrush $StatusColor
        $Para.Inlines.Add($RunStatus)
    }
    if ($BlockPath -ne "") {
        $Para.Inlines.Add((New-BlockDllLink -Path $BlockPath))
    }
    foreach ($extra in @($ExtraInlines)) { if ($extra) { $Para.Inlines.Add($extra) } }
    $HookLogBox.Document.Blocks.Add($Para)
    Limit-LogBlocks -Box $HookLogBox -MaxBlocks 500
    if (-not $NoScroll) { $HookLogBox.ScrollToEnd() }
}

function Get-MissingCoreOverlayLabels {
    param($Snapshot)
    $detectedIds = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    if ($Snapshot -and $Snapshot.Findings) {
        foreach ($f in $Snapshot.Findings) {
            if ($f -and -not [string]::IsNullOrWhiteSpace([string]$f.Id)) {
                [void]$detectedIds.Add([string]$f.Id)
            }
        }
    }

    $coreOverlays = @(
        @{ Id = "Steam";   Name = "Steam" },
        @{ Id = "Discord"; Name = "Discord" },
        @{ Id = "NVIDIA";  Name = "NVIDIA" }
    )
    $missing = [System.Collections.Generic.List[string]]::new()
    foreach ($ov in $coreOverlays) {
        if (-not $detectedIds.Contains($ov.Id)) {
            [void]$missing.Add($ov.Name)
        }
    }
    return $missing.ToArray()
}

function Write-MissingCoreOverlaysHookLog {
    param(
        $Snapshot,
        [string]$Prefix = "  ",
        [string]$Timestamp = "",
        [switch]$NoScroll
    )
    if (-not $Snapshot -or $Snapshot.State -eq "INCONCLUSIVE") { return }
    $missing = @(Get-MissingCoreOverlayLabels -Snapshot $Snapshot)
    if ($missing.Count -gt 0) {
        $joined = if ($missing.Count -gt 1) { (($missing[0..($missing.Count - 2)]) -join ", ") + " or " + $missing[-1] } else { $missing[0] }
        if ($Timestamp) {
            # Real-time watch: report only when the result changes
            $stateKey = "$($Script:LastHookTargetInfo.Id)|$joined"
            if ($Script:LastMissingOverlayState -eq $stateKey) { return }
            $Script:LastMissingOverlayState = $stateKey
        }
        $tsPart = if (-not [string]::IsNullOrWhiteSpace($Timestamp)) { "[$Timestamp] " } else { "" }
        Add-HookLog -Badge "${Prefix}${tsPart}[OK] " `
            -Message "No $joined overlay loaded in the game." `
            -BadgeColor "Green" -MsgColor "Green" -SkipDiagLog -NoScroll:$NoScroll
    }
}

function Add-SteamClientTipToLog {
    param([switch]$NoScroll, [switch]$NoDiag)
    Add-Log -Badge "`n[STEAM CLIENT TIP] " -Message "For extra optimization, consider disabling these in your Steam client too (Settings > Interface > Advanced - requires a Steam restart):" -BadgeColor "Cyan" -MsgColor "Gray" -NoScroll:$NoScroll -NoDiag:$NoDiag
    Add-Log -Badge "  - " -Message "Enable smooth scrolling in web views" -BadgeColor "Cyan" -MsgColor "Gray" -NoScroll:$NoScroll -NoDiag:$NoDiag
    Add-Log -Badge "  - " -Message "Enable GPU accelerated rendering in web views" -BadgeColor "Cyan" -MsgColor "Gray" -NoScroll:$NoScroll -NoDiag:$NoDiag
    Add-Log -Badge "  - " -Message "Enable hardware video decoding, if supported" -BadgeColor "Cyan" -MsgColor "Gray" -NoScroll:$NoScroll -NoDiag:$NoDiag
    Add-Log -Badge "  - " -Message "Note: Steam re-enables its Vulkan layers on every launch. Keep Steam auto-startup enabled and use the Auto-Run task scheduler so they are disabled automatically 60s after Windows Startup & Logon." -BadgeColor "Yellow" -MsgColor "Yellow" -NoScroll:$NoScroll -NoDiag:$NoDiag
}

function Refresh-HookProcessList {
    param([switch]$SelectFirstSilently)
    $Script:HookListLoaded = $true

    $Script:SuppressHookProcessSelection = $true
    try {
        $previousId = if ($CmbHookProcess.SelectedItem -and $CmbHookProcess.SelectedItem.Tag) { $CmbHookProcess.SelectedItem.Tag.Id } else { $null }
        $CmbHookProcess.Items.Clear()
        $procs = Get-Process -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Id -ne $PID -and
                $_.MainWindowHandle -ne 0 -and
                ($_.ProcessName -notin $IgnoredForegroundProcesses)
            } |
            Sort-Object ProcessName, Id

        foreach ($p in $procs) {
            $title = if ($p.MainWindowTitle) { " - $($p.MainWindowTitle)" } else { "" }
            $item = New-Object System.Windows.Controls.ComboBoxItem
            $item.Content = "$($p.ProcessName) (PID $($p.Id))$title"
            $item.Tag = [PSCustomObject]@{
                Id   = [int]$p.Id
                Name = [string]$p.ProcessName
                Path = $(try { [string]$p.Path } catch { "" })
            }
            [void]$CmbHookProcess.Items.Add($item)
            if ($p.Id -eq $previousId) { $CmbHookProcess.SelectedItem = $item }
        }

        # Nothing chosen yet: preselect a running game from a detected store folder, never just the first process
        if ($null -eq $CmbHookProcess.SelectedItem -and $Script:StoreScanCompleted) {
            foreach ($item in @($CmbHookProcess.Items)) {
                $t = $item.Tag
                if (-not $t -or -not $t.Path -or $t.Name -in $LauncherProcesses -or $t.Name -match $AutoAttachSkipPattern) { continue }
                if (Get-StoreForPath -FilePath $t.Path) {
                    $CmbHookProcess.SelectedItem = $item
                    if (-not $HookTimer.IsEnabled) {
                        $TxtLiveHookStatus.Text = "SELECTED: $($t.Name) (PID $($t.Id)) - running game"
                        $TxtLiveHookStatus.Foreground = $BrushCyan
                    }
                    break
                }
            }
        }
        if ($null -eq $CmbHookProcess.SelectedItem) {
            $hint = New-Object System.Windows.Controls.ComboBoxItem
            $hint.Content = "Choose a game or program..."
            $hint.IsEnabled = $false
            $hint.Tag = $null
            [void]$CmbHookProcess.Items.Insert(0, $hint)
            $CmbHookProcess.SelectedItem = $hint
        }
        Write-DiagnosticLog -Level "DEBUG" -Source "LIVEHOOK" -Message "Refreshed target process list -> $(@($CmbHookProcess.Items | Where-Object { $_.Tag }).Count) candidate window process(es)."
    } finally {
        $Script:SuppressHookProcessSelection = $false
    }
}

function Get-SelectedHookTarget {
    if ($CmbHookProcess.SelectedItem -and $CmbHookProcess.SelectedItem.Tag) {
        $sel = $CmbHookProcess.SelectedItem.Tag
        try {
            $p = Get-Process -Id $sel.Id -ErrorAction Stop
            $startedUtc = try { $p.StartTime.ToUniversalTime() } catch { $null }
            $path = try { [string]$p.Path } catch { $sel.Path }
            $pName = [string]$p.ProcessName
            $p.Dispose()
            return [PSCustomObject]@{
                Id = [int]$sel.Id; Name = $pName; Path = [string]$path; StartedUtc = $startedUtc
            }
        } catch { return $null }
    }
    return $null
}

# Sections of the Live DLL Hooks log, in display order
$HookLogSections = @(
    [PSCustomObject]@{ Origin = "Overlay"; Title = "OVERLAYS & CAPTURE"; Color = "Red";    Note = "hook into the game; you can usually turn these off" }
    [PSCustomObject]@{ Origin = "Mod";     Title = "MODS & THIRD-PARTY DLLS"; Color = "Yellow"; Note = "added by you or by another program" }
    [PSCustomObject]@{ Origin = "Game";    Title = "GAME COMPONENTS"; Color = "Green";  Note = "part of the game or your drivers - normal, nothing to fix" }
)

function Get-HookFindingOrigin {
    param($Finding)
    if ($Finding -and $Finding.PSObject.Properties['Origin'] -and $Finding.Origin) { return [string]$Finding.Origin }
    if ($Finding -and ($Finding.Id -eq "WindowsCapture" -or $OverlayHookCategories -contains $Finding.Id)) { return "Overlay" }
    return "Mod"
}

function Get-HookOriginColor {
    param([string]$Origin)
    switch ($Origin) {
        "Overlay" { return "Red" }
        "Game"    { return "Gray" }
        default   { return "Yellow" }
    }
}

function Get-HookFindingBadgeColor {
    param($Finding)
    return (Get-HookOriginColor (Get-HookFindingOrigin $Finding))
}

# [OVERLAY DETECTED], [MOD LOADED], [GAME COMPONENT DETECTED] ...
function Get-HookOriginBadge {
    param([string]$Origin, [string]$Verb)
    $kind = switch ($Origin) { "Overlay" { "OVERLAY" } "Game" { "GAME COMPONENT" } default { "MOD" } }
    return "[$kind $Verb]"
}

# "7 groups: 2 mods, 5 game components" for the status line; counts for the summary card
function Get-HookGroupCounts {
    param($Snapshot)
    $c = [ordered]@{ Overlay = 0; Mod = 0; Game = 0 }
    foreach ($f in @($Snapshot.Findings)) { $c[(Get-HookFindingOrigin $f)]++ }
    return [PSCustomObject]$c
}

function Format-HookGroupSummary {
    param($Snapshot)
    $c = Get-HookGroupCounts $Snapshot
    $total = $c.Overlay + $c.Mod + $c.Game
    if ($total -eq 0) { return "no hooks found" }
    $parts = @()
    if ($c.Overlay -gt 0) { $parts += "$($c.Overlay) overlay$(if ($c.Overlay -ne 1) { 's' })" }
    if ($c.Mod -gt 0) { $parts += "$($c.Mod) mod$(if ($c.Mod -ne 1) { 's' })" }
    if ($c.Game -gt 0) { $parts += "$($c.Game) game component$(if ($c.Game -ne 1) { 's' })" }
    return "$total group$(if ($total -ne 1) { 's' }): $($parts -join ', ')"
}

function Render-HookLogFromState {
    param([switch]$ForceSnapshot)
    $snap = $Script:LastHookSnapshot
    $target = $Script:LastHookTargetInfo
    if (-not $snap -or -not $target) { return }

    $HookLogBox.Document.Blocks.Clear()
    $Script:PendingHookDetections.Clear()

    if ($ForceSnapshot) {
        $noun = Get-HookTargetNoun -Path $target.Path
        $Script:HookTargetNoun = $noun
        $nounTitle = (Get-Culture).TextInfo.ToTitleCase($noun)
        $dot = [string][char]0x2022
        $gameRoot = if ($snap.PSObject.Properties['GameRoot']) { $snap.GameRoot } else { Get-GameRootForPath -GamePath $target.Path }

        Add-HookLog -Badge "`n=== $($target.Name) (PID $($target.Id)) ===" -BadgeColor "Cyan" -SkipDiagLog -NoScroll
        if ($target.Path) { Add-HookLog -Message "  ${nounTitle}: $(Hide-Username $target.Path)" -MsgColor "Muted" -SkipDiagLog -NoScroll }
        $acText = Format-AntiCheatText $snap.AntiCheat
        # Module read method and live load events are in the diagnostic log and bug report, not here
        Add-HookLog -Message "  $($snap.Bitness) | started $(Format-SinceStart -StartedUtc $target.StartedUtc) ago$(if ($acText) { " | Anti-cheat: $acText" })" -MsgColor "Muted" -SkipDiagLog -NoScroll

        # First pass: what state each overlay DLL is in, for the verdict line
        $activePaths = [System.Collections.Generic.List[string]]::new()
        $activeLabels = [System.Collections.Generic.List[string]]::new()
        $keptLabels = [System.Collections.Generic.List[string]]::new()
        $unblockableLabels = [System.Collections.Generic.List[string]]::new()
        $loadedButBlocked = 0
        $captureOn = $false
        foreach ($f in @($snap.Findings | Where-Object { (Get-HookFindingOrigin $_) -eq "Overlay" })) {
            if ($f.Id -eq "WindowsCapture") { $captureOn = $true; continue }
            foreach ($m in @($f.Modules)) {
                switch (Get-HookDiskState -Path $m.Path -CategoryId $f.Id) {
                    "ACTIVE"   { [void]$activePaths.Add($m.Path); if (-not $activeLabels.Contains($f.Label)) { [void]$activeLabels.Add($f.Label) } }
                    "BLOCKED"  { $loadedButBlocked++ }
                    "EXCLUDED" { if (-not $keptLabels.Contains($f.Label)) { [void]$keptLabels.Add($f.Label) } }
                    "OPTIONAL" { if (-not $keptLabels.Contains($f.Label)) { [void]$keptLabels.Add($f.Label) } }
                    default    { if (-not $unblockableLabels.Contains($f.Label)) { [void]$unblockableLabels.Add($f.Label) } }
                }
            }
        }
        $modGroups = @($snap.Findings | Where-Object { (Get-HookFindingOrigin $_) -eq "Mod" }).Count

        # Verdict: the one line most people need
        $check = [string][char]0x2713
        $warn = [string][char]0x26A0
        if ($activePaths.Count -gt 0) {
            $blockAll = New-HookActionLink -Text "Block all" -ToolTip "Block every overlay DLL listed as NOT BLOCKED, the same way the Blocker tab does. They stay loaded until you restart the $noun." `
                -Tag (@($activePaths) -join "|") -ActionName "Block all overlays from Live tab" -Action { param($v) Invoke-BlockAllLiveHooks -Paths ("$v" -split '\|') }
            Add-HookLog -Badge "`n  $warn " -Message "$($activePaths.Count) overlay file$(if ($activePaths.Count -ne 1) { 's are' } else { ' is' }) loaded and not blocked: $($activeLabels -join ', ')." `
                -BadgeColor "Red" -MsgColor "Red" -ExtraInlines @($blockAll) -SkipDiagLog -NoScroll
        } elseif ($unblockableLabels.Count -gt 0) {
            Add-HookLog -Badge "`n  $warn " -Message "Overlay loaded: $($unblockableLabels -join ', '). ZeroHook doesn't block this file; turn the overlay off in its own app." -BadgeColor "Yellow" -MsgColor "Yellow" -SkipDiagLog -NoScroll
        } elseif ($loadedButBlocked -gt 0) {
            Add-HookLog -Badge "`n  $warn " -Message "The overlays are blocked on disk but were loaded before the block. Restart the $noun to unload them." -BadgeColor "Yellow" -MsgColor "Yellow" -SkipDiagLog -NoScroll
        } elseif ($captureOn) {
            Add-HookLog -Badge "`n  $warn " -Message "Windows background recording (Game Bar's 'Record what happened') is on. Block Overlay Hooks Only on the first tab turns it off." -BadgeColor "Yellow" -MsgColor "Yellow" -SkipDiagLog -NoScroll
        } elseif ($modGroups -gt 0) {
            Add-HookLog -Badge "`n  $check " -Message "No overlays loaded. The mods and third-party DLLs below are fine if you added them yourself." -BadgeColor "Green" -MsgColor "Green" -SkipDiagLog -NoScroll
        } else {
            Add-HookLog -Badge "`n  $check " -Message "Nothing to worry about: no overlays or hooks are loaded in this $noun." -BadgeColor "Green" -MsgColor "Green" -SkipDiagLog -NoScroll
        }
        if ($keptLabels.Count -gt 0) {
            Add-HookLog -Message "    Kept on purpose: $($keptLabels -join ', ') (Exclusions List or an option that is off)." -MsgColor "Muted" -SkipDiagLog -NoScroll
        }
        if ($activePaths.Count -gt 0 -and $captureOn) {
            Add-HookLog -Message "    Windows background recording is also on." -MsgColor "Muted" -SkipDiagLog -NoScroll
        }
        Add-HookLegend
        if ($noun -eq "game") { Write-SteamFossilizeEnvHookLog -Snapshot $snap -Target $target -Prefix "  " }

        foreach ($sec in $HookLogSections) {
            $secFindings = @($snap.Findings | Where-Object { (Get-HookFindingOrigin $_) -eq $sec.Origin })
            if ($secFindings.Count -eq 0) { continue }
            $secTitle = if ($sec.Origin -eq "Game") { "$($noun.ToUpper()) COMPONENTS" } else { $sec.Title }
            Add-HookLog -Badge "`n  $secTitle ($($secFindings.Count)) " -Message "- $($sec.Note -replace '\bgame\b', $noun)" -BadgeColor $sec.Color -MsgColor "Muted" -SkipDiagLog -NoScroll
            foreach ($f in $secFindings) {
                $findingColor = Get-HookFindingBadgeColor $f
                $isCollapsible = Test-IsCollapsibleCategory -CategoryId $f.Id
                $isMin = Test-IsCategoryMinimized -CategoryId $f.Id
                $countText = if ($f.Modules.Count -eq 0) { $f.Scope } elseif ($f.Modules.Count -eq 1) { "1 file" } else { "$($f.Modules.Count) files" }
                if ($isCollapsible -and $isMin) {
                    $modDetails = @($f.Modules | ForEach-Object {
                        $d = if (-not [string]::IsNullOrWhiteSpace($_.Description)) { " ($($_.Description))" } else { "" }
                        "$($_.Name) -> $(Hide-Username $_.Path)$d"
                    }) -join " | "
                    Add-HookLog -Badge "    $($f.Label) " -Message "($countText - click [+] to show)" `
                        -BadgeColor $findingColor -MsgColor "Muted" -ToggleCategoryId $f.Id `
                        -DiagMessage "[$($f.Id)] $($f.Label) [$(Get-HookFindingOrigin $f)] ($($f.Modules.Count) module(s) - minimized in UI): $modDetails" -NoScroll
                } else {
                    Add-HookLog -Badge "    $($f.Label) " -Message "($countText)" -BadgeColor $findingColor -MsgColor "Muted" -ToggleCategoryId $f.Id -SkipDiagLog -NoScroll
                    foreach ($m in $f.Modules) {
                        $short = if ($m.PSObject.Properties['ShortDescription']) { $m.ShortDescription } else { $m.Description }
                        $descPart = if (-not [string]::IsNullOrWhiteSpace($short)) { " - $short" } else { "" }
                        $lateSuffix = if (Test-LoadedAfterBaseline -Key $m.Key) { " (loaded after first scan)" } else { "" }
                        $folder = Format-HookModuleFolder -Path $m.Path -GameRoot $gameRoot
                        $diskState = Get-HookDiskState -Path $m.Path -CategoryId $f.Id
                        $disp = Get-HookDiskStateDisplay $diskState
                        $extras = @()
                        if ($diskState -eq "ACTIVE") {
                            $extras += New-HookActionLink -Text "Exclude" -ToolTip "Keep this DLL: add it to the Exclusions List so Block Everything and Auto-Run leave it alone." `
                                -Tag $m.Path -ActionName "Exclude DLL from Live tab" -Action { param($v) Invoke-ExcludeLiveHookDll -Path "$v" }
                        }
                        Add-HookLog -Badge "       $($m.Name)" -Message $descPart -Detail "   $folder$lateSuffix" -BadgeColor "Gray" -MsgColor "Gray" -SkipDiagLog -NoScroll `
                            -StatusText $(if ($disp) { $disp.Text } else { "" }) -StatusColor $(if ($disp) { $disp.Color } else { "Muted" }) `
                            -BlockPath $(if ($diskState -eq "ACTIVE") { $m.Path } else { "" }) -ExtraInlines $extras
                    }
                }
            }
        }
        # The program's own files are not listed; their count is in the diagnostic log for bug reports
        $ownCount = if ($snap.PSObject.Properties['OwnFileCount']) { [int]$snap.OwnFileCount } else { 0 }
        if ($ownCount -gt 0) { Write-DiagnosticLog -Level "DEBUG" -Source "LIVEHOOK" -Message "$($target.Name): $ownCount own file(s) from its folder not listed." }

        # Real-Time Watch timeline: kept across redraws, new events are added below it
        if ($HookTimer.IsEnabled -or $Script:HookTimeline.Count -gt 0) {
            Add-HookLog -Badge "`n  WHILE WATCHING " -Message "- DLLs that load or unload from now on appear here with the time" -BadgeColor "Cyan" -MsgColor "Muted" -SkipDiagLog -NoScroll
            foreach ($t in $Script:HookTimeline) {
                Add-HookLog -Badge $t.Badge -Message $t.Message -Detail $t.Detail -BadgeColor $t.BadgeColor -MsgColor $t.MsgColor `
                    -StatusText $t.StatusText -StatusColor $t.StatusColor -SkipDiagLog -NoScroll
            }
        }
        $Script:LastLiveHookSummary = [PSCustomObject]@{ Target = "$($target.Name) (PID $($target.Id))"; Snapshot = $snap; LoadedButBlocked = $loadedButBlocked; NotBlocked = $activePaths.Count }
        $HookLogBox.ScrollToEnd()
    }
}

function Invoke-HookMonitorStep {
    param([switch]$ForceLogSnapshot)

    $target = $Script:LiveHookTarget
    if (-not $target) {
        $target = Get-SelectedHookTarget
        if ($target) { $Script:LiveHookTarget = $target }
    }

    if (-not $target) {
        $TxtLiveHookStatus.Text = "NO VALID TARGET - Pick a process or lock onto foreground window"
        $TxtLiveHookStatus.Foreground = $BrushYellow
        Write-DiagnosticLog -Level "DEBUG" -Source "LIVEHOOK" -Message "Monitor step skipped: no valid target process."
        return
    }

    $currentProc = $null
    try {
        $currentProc = Get-Process -Id $target.Id -ErrorAction Stop
        if ($null -ne $target.StartedUtc) {
            $nowUtc = $currentProc.StartTime.ToUniversalTime()
            if ([Math]::Abs(($nowUtc - $target.StartedUtc).TotalSeconds) -gt 2) {
                throw "PID restarted."
            }
        }
    } catch {
        $TxtLiveHookStatus.Text = "TARGET EXITED: $($target.Name) (PID $($target.Id))"
        $TxtLiveHookStatus.Foreground = $BrushRed
        Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [EXITED] " -Message "$($target.Name) (PID $($target.Id)) is no longer running." -BadgeColor "Red"
        Write-DiagnosticLog -Level "INFO" -Source "LIVEHOOK" -Message "Target exited: $($target.Name) (PID $($target.Id))."
        $Script:LiveHookTarget = $null
        $Script:LastHookSnapshot = $null
        $Script:LastHookTargetInfo = $null
        $Script:HookBaseline = $null
        $Script:SeenModuleKeys.Clear(); $Script:HookTimeline.Clear()
        $Script:PendingHookDetections.Clear()
        Unregister-ModuleLoadEvents
        return
    } finally {
        if ($currentProc) { $currentProc.Dispose() }
    }

    # Real-time watch also listens for every DLL load, so a hook that loads and unloads between two
    # polls is still caught. Turned on only while the watch runs; polling keeps working without it.
    if ($HookTimer.IsEnabled) {
        Register-ModuleLoadEvents -TargetPid $target.Id
        foreach ($loadedPath in @(Read-ModuleLoadEvents -TargetPid $target.Id)) {
            $loadedName = [IO.Path]::GetFileName($loadedPath)
            $feat = Get-LiveHookFeatureKey -ModuleName $loadedName -ModulePath $loadedPath -GamePath $target.Path
            if (-not $feat) { continue }
            $key = "$loadedName|$loadedPath"
            if ($Script:SeenModuleKeys.Contains($key)) { continue }
            [void]$Script:SeenModuleKeys.Add($key)
            $diskState = Get-HookDiskState -Path $loadedPath -CategoryId $feat
            $disp = Get-HookDiskStateDisplay $diskState
            $liveOrigin = Get-HookModuleOrigin -CategoryId $feat -Path $loadedPath -GameRoot (Get-GameRootForPath -GamePath $target.Path)
            Add-HookTimeline -Badge "[$(Get-Date -Format 'HH:mm:ss')] $(Get-HookOriginBadge $liveOrigin 'LOADED') $($LiveHookFeatures[$feat].Label): " `
                -Message "$loadedName" -Detail "   $(Format-HookModuleFolder -Path $loadedPath -GameRoot (Get-GameRootForPath -GamePath $target.Path)) - $(Format-SinceStart -StartedUtc $target.StartedUtc) after it started" `
                -DiagMessage "[HOOK LOADED][$feat][$liveOrigin] $loadedName -> $(Hide-Username $loadedPath) (live event, $(Format-SinceStart -StartedUtc $target.StartedUtc) after start)" `
                -BadgeColor (Get-HookOriginColor $liveOrigin) -MsgColor "Gray" -ToggleCategoryId $feat `
                -StatusText $(if ($disp) { $disp.Text } else { "" }) -StatusColor $(if ($disp) { $disp.Color } else { "Muted" }) `
                -BlockPath $(if ($diskState -eq "ACTIVE") { $loadedPath } else { "" })
        }
    }

    $snap = Get-ProcessHookSnapshot -TargetPid $target.Id -ExpectedStartUtc $target.StartedUtc -GamePath $target.Path
    $Script:LastHookSnapshot = $snap
    $Script:LastHookTargetInfo = $target
    $Script:HookTargetNoun = Get-HookTargetNoun -Path $target.Path

    # Overlays and mods are what the user may want to act on; the program's own components are not counted
    $grp = Get-HookGroupCounts $snap
    $review = $grp.Overlay + $grp.Mod
    if ($review -eq 0) {
        $TxtHookGroupCount.Text = "NONE"
    } else {
        $parts = @()
        if ($grp.Overlay) { $parts += "$($grp.Overlay) OVERLAY$(if ($grp.Overlay -ne 1) { 'S' })" }
        if ($grp.Mod) { $parts += "$($grp.Mod) MOD$(if ($grp.Mod -ne 1) { 'S' }) / THIRD-PARTY" }
        $TxtHookGroupCount.Text = $parts -join " + "
    }
    $TxtHookGroupCount.Foreground = if ($grp.Overlay -gt 0) { $BrushRed } elseif ($grp.Mod -gt 0) { $BrushYellow } else { $BrushGreen }

    $TxtHookModuleTotal.Text = "$($snap.TotalModuleCount)"
    $TxtHookModuleTotal.Foreground = $BrushCyan

    # Game Bar's 'Record what happened'. No value means Windows' default, which is off.
    $TxtHookCaptureState.Text = switch ($snap.HistoricalCapture) { "Enabled" { "ON" } "Off" { "OFF" } default { "OFF (WINDOWS DEFAULT)" } }
    $TxtHookCaptureState.Foreground = if ($snap.HistoricalCapture -eq "Enabled") { $BrushYellow } else { $BrushGreen }

    if ($snap.State -eq "INCONCLUSIVE") {
        $acText = Format-AntiCheatText $snap.AntiCheat
        $Script:LastLiveHookSummary = [PSCustomObject]@{ Target = "$($target.Name) (PID $($target.Id))"; Snapshot = $snap; LoadedButBlocked = 0; NotBlocked = 0 }
        if ($acText -and $snap.Message -match '(?i)denied|partial|access') {
            # Expected with anti-cheat; say so instead of showing what looks like a ZeroHook error
            $acName = $snap.AntiCheat[0].Name
            $TxtLiveHookStatus.Text = "PROTECTED BY $($acName.ToUpper()): $($target.Name) (PID $($target.Id))"
            $TxtLiveHookStatus.Foreground = $BrushYellow
            if ($ForceLogSnapshot) {
                Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [PROTECTED] " -Message "$($target.Name) is protected by anti-cheat ($acText). Windows will not share its module list with other programs, so ZeroHook cannot list its DLLs. This is expected and not a ZeroHook error. Blocks set on the first tab still apply." -BadgeColor "Yellow" -MsgColor "Gray"
            }
        } else {
            $TxtLiveHookStatus.Text = "INCONCLUSIVE: $($target.Name) (PID $($target.Id))"
            $TxtLiveHookStatus.Foreground = $BrushRed
            if ($ForceLogSnapshot) {
                $acHint = if ($acText) { " Anti-cheat found: $acText." } else { "" }
                Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [INCONCLUSIVE] " -Message "Module list unavailable for $($target.Name) (PID $($target.Id)): $($snap.Message)$acHint" -BadgeColor "Red"
            }
        }
        return
    }

    # The first full scan of a game is its baseline; DLLs that appear later are marked with the time they loaded
    $isFirstScan = (-not $Script:HookBaseline -or $Script:HookBaseline.Pid -ne $target.Id)
    # A new target's first scan is always drawn as the full list (also when the watch's timer found it)
    if ($isFirstScan) { $ForceLogSnapshot = $true }
    if ($isFirstScan) {
        $baseKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($k in $snap.ModuleKeys) { [void]$baseKeys.Add($k) }
        $Script:HookBaseline = [PSCustomObject]@{ Pid = $target.Id; Keys = $baseKeys; TakenUtc = [DateTime]::UtcNow; SinceStart = (Format-SinceStart -StartedUtc $target.StartedUtc) }
        Write-DiagnosticLog -Level "INFO" -Source "LIVEHOOK" -Message "Baseline for $($target.Name) (PID $($target.Id), $($snap.Bitness), $($snap.ModuleMethod)): $($snap.TotalModuleCount) modules, $(Format-HookGroupSummary $snap), taken $($Script:HookBaseline.SinceStart) after game start. Anti-cheat: $(Format-AntiCheatText $snap.AntiCheat)"
    }

    $liveEvents = if ($Script:ModuleEventPid -eq $target.Id) { " | live load events" } else { "" }
    $TxtLiveHookStatus.Text = "MONITORING: $($target.Name) (PID $($target.Id), $($snap.Bitness)) | $(Format-HookGroupSummary $snap)$liveEvents"
    $TxtLiveHookStatus.Foreground = $BrushGreen

    if (-not $ForceLogSnapshot -and $Script:HookTargetNoun -eq "game") {
        Write-MissingCoreOverlaysHookLog -Snapshot $snap -Prefix "" -Timestamp (Get-Date -Format 'HH:mm:ss') -NoScroll
    }

    $currentHookKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($f in $snap.Findings) {
        $findingColor = Get-HookFindingBadgeColor $f
        $findingBadge = Get-HookOriginBadge (Get-HookFindingOrigin $f) "DETECTED"
        $isCollapsible = Test-IsCollapsibleCategory -CategoryId $f.Id
        $isMin = Test-IsCategoryMinimized -CategoryId $f.Id
        $newModsInGroup = [System.Collections.Generic.List[object]]::new()

        foreach ($m in $f.Modules) {
            [void]$currentHookKeys.Add($m.Key)
            if (-not $Script:SeenModuleKeys.Contains($m.Key)) {
                [void]$Script:SeenModuleKeys.Add($m.Key)
                [void]$newModsInGroup.Add($m)
            }
        }

        if ($newModsInGroup.Count -gt 0) {
            foreach ($nm in $newModsInGroup) {
                $descPart = if (-not [string]::IsNullOrWhiteSpace($nm.Description)) { " | Desc: $($nm.Description)" } else { "" }
                $minTag = if ($isCollapsible -and $isMin) { " [UI-MINIMIZED]" } else { "" }
                Write-DiagnosticLog -Level "INFO" -Source "LIVEHOOK" -Message "[HOOK DETECTED][$($f.Id)][$(Get-HookFindingOrigin $f)]$minTag $($nm.Name) -> $(Hide-Username $nm.Path)$descPart"
            }

            if ($isCollapsible -and $isMin) {
                if (-not $Script:PendingHookDetections.ContainsKey($f.Id)) {
                    $Script:PendingHookDetections[$f.Id] = [System.Collections.Generic.List[object]]::new()
                }
                foreach ($nm in $newModsInGroup) { [void]$Script:PendingHookDetections[$f.Id].Add($nm) }
                $totalQueued = $Script:PendingHookDetections[$f.Id].Count
                # The first scan is drawn as the full list below; only later finds go to the timeline
                if (-not $isFirstScan) {
                    Add-HookTimeline -Badge "[$(Get-Date -Format 'HH:mm:ss')] $findingBadge $($f.Label) " -Message "($totalQueued file$(if ($totalQueued -ne 1) { 's' }) - click [+] to show)" -BadgeColor $findingColor -MsgColor "Muted" -ToggleCategoryId $f.Id -SkipDiagLog
                }
            } else {
                foreach ($nm in $newModsInGroup) {
                    if ($isFirstScan) { continue }
                    $timing = if (Test-LoadedAfterBaseline -Key $nm.Key) { " - loaded $(Format-SinceStart -StartedUtc $target.StartedUtc) after it started" } else { "" }
                    $diskState = Get-HookDiskState -Path $nm.Path -CategoryId $f.Id
                    $disp = Get-HookDiskStateDisplay $diskState
                    $short = if ($nm.PSObject.Properties['ShortDescription']) { $nm.ShortDescription } else { $nm.Description }
                    $descPart = if (-not [string]::IsNullOrWhiteSpace($short)) { " - $short" } else { "" }
                    Add-HookTimeline -Badge "[$(Get-Date -Format 'HH:mm:ss')] $findingBadge $($f.Label): " -Message "$($nm.Name)$descPart" `
                        -Detail "   $(Format-HookModuleFolder -Path $nm.Path -GameRoot $snap.GameRoot)$timing" -BadgeColor $findingColor -MsgColor "Gray" -ToggleCategoryId $f.Id -SkipDiagLog `
                        -StatusText $(if ($disp) { $disp.Text } else { "" }) -StatusColor $(if ($disp) { $disp.Color } else { "Muted" }) `
                        -BlockPath $(if ($diskState -eq "ACTIVE") { $nm.Path } else { "" })
                }
            }
        }
    }

    $removedKeys = @()
    foreach ($prevKey in $Script:SeenModuleKeys) {
        if (-not $currentHookKeys.Contains($prevKey)) { $removedKeys += $prevKey }
    }
    foreach ($rk in $removedKeys) {
        [void]$Script:SeenModuleKeys.Remove($rk)
        # Keys are "name|path"; show the file name with its folder
        $rkParts = $rk.Split('|', 2)
        $rkPath = if ($rkParts.Count -gt 1) { $rkParts[1] } else { "" }
        Add-HookTimeline -Badge "[$(Get-Date -Format 'HH:mm:ss')] [UNLOADED] " -Message $rkParts[0] -Detail "   $(Format-HookModuleFolder -Path $rkPath -GameRoot $snap.GameRoot)" `
            -DiagMessage "[HOOK UNLOADED] $(Hide-Username $rk)" -BadgeColor "Cyan" -MsgColor "Gray"
    }

    if ($ForceLogSnapshot) {
        Render-HookLogFromState -ForceSnapshot
    } else {
        $HookLogBox.ScrollToEnd()
    }
}

function Format-SinceStart {
    param($StartedUtc)
    if ($null -eq $StartedUtc) { return "unknown time" }
    $span = [DateTime]::UtcNow - $StartedUtc
    if ($span.TotalSeconds -lt 0) { return "0s" }
    if ($span.TotalHours -ge 1) { return ("{0}h {1:00}m" -f [int][Math]::Floor($span.TotalHours), $span.Minutes) }
    if ($span.TotalMinutes -ge 1) { return ("{0}m {1:00}s" -f [int][Math]::Floor($span.TotalMinutes), $span.Seconds) }
    return ("{0}s" -f [int]$span.TotalSeconds)
}

# True when a module was not loaded yet at the first full scan of the current game
function Test-LoadedAfterBaseline {
    param([string]$Key)
    $b = $Script:HookBaseline
    if (-not $b -or -not $Script:LastHookTargetInfo -or $b.Pid -ne $Script:LastHookTargetInfo.Id) { return $false }
    return (-not $b.Keys.Contains($Key))
}

# --- LIVE MODULE LOAD EVENTS ---
# Windows reports every DLL load through the Win32_ModuleLoadTrace kernel event (needs Administrator).
# Events queue up between polls and are read on each tick, so nothing runs on a background thread.
$ModuleEventSource = "ZeroHook.ModuleLoad"
$Script:ModuleEventPid = 0
$Script:ModuleEventFailedPid = 0

function Register-ModuleLoadEvents {
    param([int]$TargetPid)
    if ($Script:ModuleEventPid -eq $TargetPid -or $Script:ModuleEventFailedPid -eq $TargetPid) { return }
    Unregister-ModuleLoadEvents
    try {
        Ensure-ModuleNativeWin32
        [ZeroHook.ModuleNative]::RefreshDriveMap()
        $query = "SELECT * FROM Win32_ModuleLoadTrace WHERE ProcessID = $TargetPid"
        Register-CimIndicationEvent -Namespace "root/cimv2" -Query $query -SourceIdentifier $ModuleEventSource -ErrorAction Stop | Out-Null
        $Script:ModuleEventPid = $TargetPid
        Write-DiagnosticLog -Level "INFO" -Source "LIVEHOOK" -Message "Live module load events on for PID $TargetPid."
    } catch {
        $Script:ModuleEventFailedPid = $TargetPid
        Write-DiagnosticLog -Level "WARN" -Source "LIVEHOOK" -Message "Live module load events are not available for PID $TargetPid; using polling only. $($_.Exception.GetBaseException().Message)"
    }
}

function Unregister-ModuleLoadEvents {
    try { Get-EventSubscriber -SourceIdentifier $ModuleEventSource -ErrorAction SilentlyContinue | Unregister-Event -ErrorAction SilentlyContinue } catch {}
    try { Get-Event -SourceIdentifier $ModuleEventSource -ErrorAction SilentlyContinue | Remove-Event -ErrorAction SilentlyContinue } catch {}
    if ($Script:ModuleEventPid) {
        Write-DiagnosticLog -Level "DEBUG" -Source "LIVEHOOK" -Message "Live module load events off for PID $($Script:ModuleEventPid)."
    }
    $Script:ModuleEventPid = 0
}

# Returns the paths of DLLs the target loaded since the last call
function Read-ModuleLoadEvents {
    param([int]$TargetPid)
    $paths = [System.Collections.Generic.List[string]]::new()
    if ($Script:ModuleEventPid -ne $TargetPid) { return $paths.ToArray() }
    foreach ($ev in @(Get-Event -SourceIdentifier $ModuleEventSource -ErrorAction SilentlyContinue)) {
        try {
            $ne = $ev.SourceEventArgs.NewEvent
            $evPid = [int]$ne.CimInstanceProperties["ProcessID"].Value
            $fileName = [string]$ne.CimInstanceProperties["FileName"].Value
            if ($evPid -eq $TargetPid -and $fileName) {
                $dosPath = ConvertFrom-LongPath ([ZeroHook.ModuleNative]::DevicePathToDosPath($fileName))
                if ($dosPath -and $dosPath -match '(?i)\.(dll|addon(32|64)?|asi)$') { [void]$paths.Add($dosPath) }
            }
        } catch {
            Write-DiagnosticSkip -Source "LIVEHOOK" -Context "Read module load event" -Target "PID=$TargetPid" -ErrorRecord $_
        } finally {
            Remove-Event -EventIdentifier $ev.EventIdentifier -ErrorAction SilentlyContinue
        }
    }
    if ($paths.Count -gt 0) {
        Write-DiagnosticLog -Level "DEBUG" -Source "LIVEHOOK" -Message "Load events for PID ${TargetPid}: $($paths.Count) DLL(s)"
    }
    return $paths.ToArray()
}

# --- AUTO-ATTACH ---
# Watches for a process started from a detected store game folder and starts the real-time watch on it
$AutoAttachSkipPattern = '(?i)(crash|report|launcher|setup|install|unins|redist|helper|updater|EasyAntiCheat|BEService|start_protected_game|dxsetup|vcredist|Battle\.net|Agent|webhelper|cefprocess|QtWebEngine)'
$Script:AutoAttachKnownPids = New-Object 'System.Collections.Generic.HashSet[int]'
$Script:AutoAttachPending = @{}

function Test-HookTargetAlive {
    param($Target)
    if (-not $Target) { return $false }
    $p = $null
    try {
        $p = Get-Process -Id $Target.Id -ErrorAction Stop
        if ($null -ne $Target.StartedUtc -and [Math]::Abs(($p.StartTime.ToUniversalTime() - $Target.StartedUtc).TotalSeconds) -gt 2) { return $false }
        return $true
    } catch {
        return $false
    } finally {
        if ($p) { $p.Dispose() }
    }
}

function Start-LiveHookWatchOn {
    param($TargetObj, [string]$Reason)
    $Script:LiveHookTarget = $TargetObj
    $Script:SeenModuleKeys.Clear(); $Script:HookTimeline.Clear()
    $Script:PendingHookDetections.Clear()
    $Script:HookBaseline = $null

    Refresh-HookProcessList -SelectFirstSilently
    $matchedItem = $null
    foreach ($item in $CmbHookProcess.Items) {
        if ($item.Tag -and $item.Tag.Id -eq $TargetObj.Id) { $matchedItem = $item; break }
    }
    if (-not $matchedItem) {
        $matchedItem = New-Object System.Windows.Controls.ComboBoxItem
        $matchedItem.Content = "$($TargetObj.Name) (PID $($TargetObj.Id)) [Auto]"
        $matchedItem.Tag = [PSCustomObject]@{ Id = $TargetObj.Id; Name = $TargetObj.Name; Path = $TargetObj.Path }
        [void]$CmbHookProcess.Items.Insert(0, $matchedItem)
    }
    $Script:SuppressHookProcessSelection = $true
    $CmbHookProcess.SelectedItem = $matchedItem
    $Script:SuppressHookProcessSelection = $false

    Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [AUTO-ATTACHED] " -Message "$($TargetObj.Name) (PID $($TargetObj.Id)) - $Reason" -BadgeColor "Green"
    if (-not $HookTimer.IsEnabled) {
        $HookTimer.Start()
        $BtnToggleLiveMonitor.Content = "Stop watching"
        $BtnToggleLiveMonitor.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#DC2626")
    }
    Invoke-HookMonitorStep -ForceLogSnapshot
}

function Invoke-AutoAttachStep {
    if ($Script:LiveHookTarget -and (Test-HookTargetAlive $Script:LiveHookTarget)) { return }
    if (-not $Script:StoreScanCompleted) { $null = Get-InstalledStoreGames }

    $alive = New-Object 'System.Collections.Generic.HashSet[int]'
    $attachTo = $null
    foreach ($p in @(Get-Process -ErrorAction SilentlyContinue)) {
        [void]$alive.Add($p.Id)
        if ($p.Id -eq $PID) { continue }
        if (-not $Script:AutoAttachKnownPids.Contains($p.Id)) {
            [void]$Script:AutoAttachKnownPids.Add($p.Id)
            if ($p.ProcessName -in $IgnoredForegroundProcesses -or $p.ProcessName -in $LauncherProcesses -or $p.ProcessName -match $AutoAttachSkipPattern) { continue }
            $path = try { [string]$p.Path } catch { "" }
            if (-not $path) { continue }
            $store = Get-StoreForPath -FilePath $path
            if (-not $store) { continue }
            $Script:AutoAttachPending[$p.Id] = [PSCustomObject]@{ Seen = [DateTime]::UtcNow; Path = $path; Store = $store }
            Write-DiagnosticLog -Level "DEBUG" -Source "AUTOATTACH" -Message "Candidate: $($p.ProcessName) (PID $($p.Id)) from $store folder $path"
        }
        if (-not $attachTo -and $Script:AutoAttachPending.ContainsKey($p.Id)) {
            $pend = $Script:AutoAttachPending[$p.Id]
            # Wait for a window: games often start a short-lived pre-launcher first
            if ($p.MainWindowHandle -ne 0) {
                $attachTo = [PSCustomObject]@{
                    Id = [int]$p.Id; Name = [string]$p.ProcessName; Path = $pend.Path; Store = $pend.Store
                    StartedUtc = $(try { $p.StartTime.ToUniversalTime() } catch { $null })
                }
                $Script:AutoAttachPending.Remove($p.Id)
            } elseif (([DateTime]::UtcNow - $pend.Seen).TotalSeconds -gt 180) {
                $Script:AutoAttachPending.Remove($p.Id)
            }
        }
    }
    foreach ($known in @($Script:AutoAttachKnownPids)) {
        if (-not $alive.Contains($known)) {
            [void]$Script:AutoAttachKnownPids.Remove($known)
            $Script:AutoAttachPending.Remove($known)
        }
    }
    if ($attachTo) {
        Write-DiagnosticLog -Level "INFO" -Source "AUTOATTACH" -Message "Attaching to $($attachTo.Name) (PID $($attachTo.Id)), $($attachTo.Store) game: $($attachTo.Path)"
        Start-LiveHookWatchOn -TargetObj $attachTo -Reason "$($attachTo.Store) game started"
    }
}

# Live DLL Hooks section of the bug report
function Get-LiveHookReportLines {
    $sum = $Script:LastLiveHookSummary
    if (-not $sum -or -not $sum.Snapshot) { return @("No Live DLL Hooks scan in this session.") }
    $snap = $sum.Snapshot
    $lines = [System.Collections.Generic.List[string]]::new()
    [void]$lines.Add("Target: $($sum.Target) | $($snap.Bitness) | Method: $($snap.ModuleMethod) | State: $($snap.State) | Modules: $($snap.TotalModuleCount) | Live events: $(if ($Script:ModuleEventPid) { 'on' } else { 'off' })")
    $ac = Format-AntiCheatText $snap.AntiCheat
    if ($ac) { [void]$lines.Add("Anti-cheat: $ac") }
    if ($snap.Message) { [void]$lines.Add("Message: $($snap.Message)") }
    if ($Script:HookBaseline) { [void]$lines.Add("Baseline taken $($Script:HookBaseline.SinceStart) after game start") }
    [void]$lines.Add("Loaded but blocked on disk: $($sum.LoadedButBlocked) | Loaded and not blocked: $($sum.NotBlocked)")
    $fzTarget = $Script:LastHookTargetInfo
    if ($fzTarget -and $fzTarget.Id) {
        $fz = Get-SteamFossilizeEnvState -TargetPid ([int]$fzTarget.Id) -CacheKey ([string]$fzTarget.StartedUtc)
        [void]$lines.Add("Steam Fossilize: block setting=$(Get-BlockSteamFossilize) | env readable=$($fz.Readable) | pipeline-use=$($fz.PipelineUse) | precompile QA=$($fz.PrecompileQA) | vars=$(if ($fz.Names.Count) { $fz.Names -join ',' } else { 'none' })")
    }
    foreach ($f in $snap.Findings) {
        [void]$lines.Add("[$($f.Id)] $($f.Label) [$(Get-HookFindingOrigin $f)] ($($f.Modules.Count))")
        foreach ($m in $f.Modules) {
            $state = Get-HookDiskState -Path $m.Path -CategoryId $f.Id
            $late = if (Test-LoadedAfterBaseline -Key $m.Key) { " [after baseline]" } else { "" }
            $desc = if ($m.Description) { " - $($m.Description)" } else { "" }
            [void]$lines.Add("    $($m.Path)$(if ($state) { " [$state]" })$late$desc")
        }
    }
    return $lines.ToArray()
}

$HookTimer = New-Object System.Windows.Threading.DispatcherTimer
$HookTimer.Interval = [TimeSpan]::FromSeconds($Script:HookPollSeconds)
$HookTimer.Add_Tick({ Invoke-UiAction "Real-time hook watch" -Quiet { Invoke-HookMonitorStep } })

# --- GUIDE AND OVERLAY STATUS WINDOWS ---
$OverlayApps = @(
    @{ Name = "Steam"; Group = "STEAM"; Files = @("GameOverlayRenderer.dll", "GameOverlayRenderer64.dll", "SteamOverlayVulkanLayer.dll", "SteamOverlayVulkanLayer64.dll", "SteamFossilizeVulkanLayer.dll", "SteamFossilizeVulkanLayer64.dll")
       Folders = @("${env:ProgramFiles(x86)}\Steam", "$env:ProgramFiles\Steam") },
    @{ Name = "Discord"; Group = "DISCORD"; Files = @("DiscordHook.dll", "DiscordHook32.dll", "DiscordHook64.dll", "DiscordOverlay.dll")
       Folders = @("$env:LOCALAPPDATA\Discord", "$env:LOCALAPPDATA\DiscordCanary", "$env:LOCALAPPDATA\DiscordPTB") },
    @{ Name = "Epic / EOS"; Group = "EPIC / EOS"; Files = @("EOSOVH-Win32-Shipping.dll", "EOSOVH-Win64-Shipping.dll")
       Folders = @("${env:ProgramFiles(x86)}\Epic Games\Launcher", "${env:ProgramFiles(x86)}\Epic Games\Epic Online Services", "$env:ProgramFiles\Epic Games\Launcher", "$env:ProgramFiles\Epic Games\Epic Online Services") },
    @{ Name = "EA / Origin"; Group = "EA / ORIGIN"; Files = @("IGO32.dll", "IGO64.dll")
       Folders = @("$env:ProgramFiles\Electronic Arts", "${env:ProgramFiles(x86)}\Origin") },
    @{ Name = "Ubisoft Connect"; Group = "UBISOFT"; Files = @("overlay.dll", "overlay32.dll", "overlay64.dll"); PathMatch = '\\Ubisoft'
       Folders = @("${env:ProgramFiles(x86)}\Ubisoft\Ubisoft Game Launcher") },
    @{ Name = "GOG Galaxy"; Group = "GOG GALAXY"; Files = @("GalaxyOverlay.dll", "OverlayInjector.dll"); Generic = @("overlay.dll", "overlay32.dll", "overlay64.dll"); PathMatch = '\\GOG Galaxy|\\GOG\.com\\Galaxy'
       Folders = @("${env:ProgramFiles(x86)}\GOG Galaxy", "$env:ProgramFiles\GOG Galaxy", "$env:ProgramData\GOG.com\Galaxy\redists") },
    @{ Name = "Overwolf"; Group = "OVERWOLF"; Files = @("OWClient.dll", "OWExplorer.dll", "OWUtils.dll", "ow-graphics-hook.dll", "ow-graphics-hook32.dll", "ow-graphics-hook64.dll", "ow-graphics-vulkan.dll", "ow-vulkan-overlay32.dll", "ow-vulkan-overlay64.dll", "ow-obs-vulkan32.dll", "ow-obs-vulkan64.dll")
       Folders = @("${env:ProgramFiles(x86)}\Overwolf", "$env:ProgramFiles\Overwolf", "$env:LOCALAPPDATA\Overwolf") },
    @{ Name = "OBS / Streamlabs"; Group = "OBS / STREAMLABS"; Files = @("graphics-hook32.dll", "graphics-hook64.dll", "obs-vulkan32.dll", "obs-vulkan64.dll")
       Folders = @("$env:ProgramFiles\obs-studio", "$env:ProgramFiles\Streamlabs OBS", "$env:ProgramData\obs-studio-hook") },
    @{ Name = "RTSS / RivaTuner"; Group = "RTSS / RIVATUNER"; Files = @("RTSSHooks.dll", "RTSSHooks64.dll", "RTSSVkLayer32.dll", "RTSSVkLayer64.dll")
       Folders = @("${env:ProgramFiles(x86)}\RivaTuner Statistics Server") },
    @{ Name = "NVIDIA"; Group = "NVIDIA"; Files = @("nvspcap.dll", "nvspcap64.dll")
       Folders = @("$env:ProgramFiles\NVIDIA Corporation") },
    @{ Name = "AMD"; Group = "AMD"; Files = @("amddvr64.dll", "amdihk64.dll", "amdihk32.dll")
       Folders = @("$env:ProgramFiles\AMD") }
)

function New-UiText {
    param([string]$Text, [object]$Color = "#D4D4D8", [double]$Size = 12.5, [switch]$Bold, [switch]$Mono, [string]$Margin = "0")
    $tb = New-Object System.Windows.Controls.TextBlock
    $tb.Text = $Text
    $tb.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $tb.FontSize = $Size
    $tb.Margin = [System.Windows.ThicknessConverter]::new().ConvertFromString($Margin)
    $tb.Foreground = if ($Color -is [string]) { [System.Windows.Media.BrushConverter]::new().ConvertFromString($Color) } else { $Color }
    if ($Bold) { $tb.FontWeight = [System.Windows.FontWeights]::Bold }
    if ($Mono) { $tb.FontFamily = New-Object System.Windows.Media.FontFamily("Consolas") }
    return $tb
}

function New-UiPill {
    param([string]$Text, [string]$Background, [object]$Foreground, [double]$Width = 120)
    $pill = New-Object System.Windows.Controls.Border
    $pill.CornerRadius = New-Object System.Windows.CornerRadius(4)
    $pill.Padding = New-Object System.Windows.Thickness(0, 2, 0, 2)
    $pill.Width = $Width
    $pill.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
    $pill.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString($Background)
    # Not "$text": variable names ignore case, so it would be the [string]$Text parameter
    $label = New-UiText -Text $Text -Color $Foreground -Size 10 -Bold
    $label.TextAlignment = [System.Windows.TextAlignment]::Center
    $pill.Child = $label
    return $pill
}

# Adds a titled card to a panel and returns the card's content panel
function Add-UiCard {
    param($Panel, [string]$Title, [object]$Pill = $null)
    $card = New-Object System.Windows.Controls.Border
    $card.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#1C1C21")
    $card.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#2C2C33")
    $card.BorderThickness = New-Object System.Windows.Thickness(1)
    $card.CornerRadius = New-Object System.Windows.CornerRadius(10)
    $card.Padding = New-Object System.Windows.Thickness(14, 10, 14, 12)
    $card.Margin = New-Object System.Windows.Thickness(0, 0, 6, 10)
    $body = New-Object System.Windows.Controls.StackPanel
    $head = New-Object System.Windows.Controls.DockPanel
    $head.Margin = New-Object System.Windows.Thickness(0, 0, 0, 4)
    if ($Pill) {
        [System.Windows.Controls.DockPanel]::SetDock($Pill, [System.Windows.Controls.Dock]::Right)
        [void]$head.Children.Add($Pill)
    }
    [void]$head.Children.Add((New-UiText -Text $Title -Color "#FFFFFF" -Size 13.5 -Bold))
    [void]$body.Children.Add($head)
    $card.Child = $body
    [void]$Panel.Children.Add($card)
    return $body
}

# ON / OFF badge for option cards in the Guide
function New-GuideStatePill {
    param([bool]$On)
    if ($On) { return (New-UiPill "ON" "#14351F" $BrushGreen 56) }
    return (New-UiPill "OFF" "#27272A" "#9CA3AF" 56)
}

function Add-GuideCard {
    param($Panel, [string]$Title, [string[]]$Lines, [string]$Detail = "", [object]$Pill = $null)
    $body = Add-UiCard -Panel $Panel -Title $Title -Pill $Pill
    foreach ($line in $Lines) { [void]$body.Children.Add((New-UiText -Text $line -Margin "0,3,0,0")) }
    if ($Detail) { [void]$body.Children.Add((New-UiText -Text $Detail -Color "#9CA3AF" -Size 11.5 -Mono -Margin "0,8,0,0")) }
}

function Show-AboutInfoWindow {
    [xml]$InfoXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Guide - ZeroHook"
        Height="720" Width="940" MinHeight="480" MinWidth="700"
        WindowStartupLocation="CenterOwner"
        Background="#131316" Foreground="#E4E4E7"
        FontFamily="Segoe UI" UseLayoutRounding="True">
    <Window.Resources>
$ThemeResources
    </Window.Resources>
    <Grid Margin="16">
        <Grid.RowDefinitions>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <TabControl Grid.Row="0" Background="Transparent" BorderThickness="0" Padding="0">
            <TabItem Header="How it works">
                <ScrollViewer VerticalScrollBarVisibility="Auto" Margin="0,12,0,0">
                    <StackPanel x:Name="HowPanel"/>
                </ScrollViewer>
            </TabItem>
            <TabItem Header="Options">
                <ScrollViewer VerticalScrollBarVisibility="Auto" Margin="0,12,0,0">
                    <StackPanel x:Name="OptionsPanel"/>
                </ScrollViewer>
            </TabItem>
            <TabItem Header="What gets blocked">
                <ScrollViewer VerticalScrollBarVisibility="Auto" Margin="0,12,0,0">
                    <StackPanel x:Name="BlockPanel"/>
                </ScrollViewer>
            </TabItem>
            <TabItem Header="Tools">
                <ScrollViewer VerticalScrollBarVisibility="Auto" Margin="0,12,0,0">
                    <StackPanel x:Name="ToolsPanel"/>
                </ScrollViewer>
            </TabItem>
            <TabItem Header="Questions">
                <ScrollViewer VerticalScrollBarVisibility="Auto" Margin="0,12,0,0">
                    <StackPanel x:Name="QuestionsPanel"/>
                </ScrollViewer>
            </TabItem>
            <TabItem Header="Tips &amp; files">
                <ScrollViewer VerticalScrollBarVisibility="Auto" Margin="0,12,0,0">
                    <StackPanel x:Name="TipsPanel"/>
                </ScrollViewer>
            </TabItem>
        </TabControl>
        <Button x:Name="BtnCloseInfo" Grid.Row="1" Content="Close" HorizontalAlignment="Right" Margin="0,10,0,0" Padding="22,4"/>
    </Grid>
</Window>
"@
    $InfoWin = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $InfoXaml))
    $InfoWin.Owner = $Window
    Enable-DarkTitleBar $InfoWin
    if ($ZeroHookLogo) { $InfoWin.Icon = $ZeroHookLogo }

    $how = $InfoWin.FindName("HowPanel")
    Add-GuideCard $how "Quick start (recommended)" @(
        "1. Click Block Everything. It blocks overlay hooks, vendor services, startup apps and background tasks in one go.",
        "2. Auto-Run turns on with it and repeats your blocks 60 seconds after each logon, because app updates and Steam launches can undo them. Both Block buttons turn it on, unless you turned it off yourself with the Auto-Run button.",
        "3. Restart Windows and check that everything still works: RGB lighting, mouse and keyboard software, controllers.",
        "4. Something stopped working? Use Restore Selected to bring back just that item and add it to the Exclusions List, or Restore Everything to undo it all. Nothing is deleted, so trying costs you nothing.",
        "5. Optional: look through the options under the buttons. The Options tab explains each one. Prefer a lighter touch? Block Overlay Hooks Only leaves services, startup apps and tasks alone."
    )
    Add-GuideCard $how "The buttons" @(
        "Block Everything - blocks every matched item that is not excluded.",
        "Block Overlay Hooks Only - leaves services, startup apps and tasks alone.",
        "Exclusions List - items that are never blocked. Saving also restores newly excluded items. Keeping an app's startup entry also keeps that app's services, so it does not ask for admin permission at every start.",
        "Restore Selected - restores only the items you check. Auto-Run blocks them again unless you exclude them.",
        "Both have quick selects (RGB & peripherals, controllers, Steam and Discord overlays, recording & streaming, FPS counter, cloud storage, AI assistants, background updaters). Each shows how many items it ticks; in Restore Selected they only tick blocked items.",
        "Restore Everything - restores all matched items and turns Auto-Run off.",
        "Overlay status - shows, per app, which overlay DLLs were found, blocked or not found.",
        "Full Rescan (above the log) - scans everything again, including your installed games.",
        "The checkboxes and RGB protector under the buttons are the options; the Options tab explains each one."
    )
    Add-GuideCard $how "What blocking changes" @(
        "Overlay DLLs: adds a Deny (Read and Execute) permission for Everyone. No file is deleted or edited.",
        "Vulkan layers: marks the layer as disabled in the registry.",
        "Xbox Game Bar / DVR: turns off background capture. Windows Game Mode is not touched.",
        "Services: switches them to Manual start and stops them. Windows' own telemetry service (DiagTrack, under Windows extras) is set to Disabled instead, because Windows would otherwise start it again on demand.",
        "Startup entries: disables them the same way Task Manager does. Startup shortcuts are moved to a backup folder.",
        "Scheduled tasks: disables matching non-Microsoft tasks, plus a few of Windows' own: its feedback, usage-data and tips tasks while Block telemetry is ticked, and its compatibility and disk data tasks while Windows extras is ticked.",
        "Windows settings (Windows extras): sets Windows policy values for Widgets and Phone Link. Unticking removes only the values ZeroHook added. If your Windows build doesn't allow a setting to be changed, ZeroHook shows NOT AVAILABLE and skips it until the next Windows update."
    )
    Add-GuideCard $how "Before you restore" @(
        "Restoring puts items back to enabled: services return to Automatic start, and startup entries and tasks are switched on, even if they were already off before you used ZeroHook."
    )
    Add-GuideCard $how "Live DLL Hooks tab" @(
        "Choose a running game or program, click Pick game window (3s) and switch to the game, or tick Auto-attach to games, to see which overlay and hook DLLs are loaded in it. Works for 32-bit and 64-bit programs.",
        "The first line is the verdict: nothing to worry about, or which overlays are loaded and not blocked, with [Block all] to block them in one click.",
        "Each hook DLL shows its state on disk: NOT BLOCKED (click [Block] to block it, or [Exclude] to keep it), BLOCKED ON DISK (it was loaded before the block; restart the game) or EXCLUDED.",
        "Colours: red = overlay or capture, yellow = mod or third-party DLL, grey = part of the game or program itself. Files from the game's or program's own folder are not listed, because they are part of it.",
        "While Start watching is on, DLLs that load or unload appear under WHILE WATCHING with the time, and stay there when the list is redrawn.",
        "Game components (DLSS, FSR, XeSS, the DirectX 12 runtime) and NVIDIA DLSS model updates from your driver are normal and start collapsed. The driver's updates are newer versions of the game's own DLSS / Streamline files and are not counted as outside hooks.",
        "Proxy DLLs (dsound.dll, winmm.dll ...) are named ASI Loader when .asi plugins sit next to them; otherwise ZeroHook says it could not identify them.",
        "Steam Fossilize is only reported for games that use Vulkan, and only called blocked when its block is actually in place on disk.",
        "The log sorts what it finds into three parts: Overlays & Capture (red), Mods & Third-Party DLLs (yellow), and Game Components - upscalers like DLSS, FSR and XeSS and the DirectX 12 runtime that the game itself ships. Game components are normal and need no action.",
        "Paths inside the game's install folder are shown as <game>\...; the full paths are in Save Report and Copy Log for Dev.",
        "Other Third-Party DLLs lists DLLs that come from outside the game and Windows folders and are not signed by Microsoft or the game's publisher, such as antivirus or recording tools.",
        "Watching also catches DLLs that load and unload between checks, and marks DLLs that loaded after the game started.",
        "Games protected by anti-cheat (Easy Anti-Cheat, BattlEye, Vanguard...) usually hide their DLL list. ZeroHook says so; blocks from the first tab still apply."
    )

    $block = $InfoWin.FindName("BlockPanel")
    $overlayLines = @($OverlayApps | ForEach-Object { "$($_.Name):  $($_.Files -join ', ')" })
    Add-GuideCard $block "Overlay and hook DLLs ($($TargetDLLs.Count) file names)" $overlayLines
    $listed = @($OverlayApps | ForEach-Object { $_.Files })
    $others = @($TargetDLLs | Where-Object { $listed -notcontains $_ })
    if ($others.Count -gt 0) { Add-GuideCard $block "Other hook DLLs" @($others -join ", ") }
    Update-AppFolders
    $appFolderLines = @($Script:AppFolders | Where-Object { $_ } | ForEach-Object { "$($_.Group): $(Hide-Username $_.Path)  (from $($_.Source))" })
    if ($appFolderLines.Count -eq 0) { $appFolderLines = @("None found outside the default folders.") }
    Add-GuideCard $block "Apps found in custom folders" $appFolderLines -Detail "Found from uninstall entries, running launcher processes, Vulkan layer manifests and launcher registry values. Searched for overlay DLLs like the default folders."
    Add-GuideCard $block "Vulkan implicit layers" @("Layers whose name contains: $($BlockedLayerKeywords -join ', ')", "Steam Fossilize (Steam's shader-collection layer and its DLLs) is blocked while 'Block Steam Fossilize' is ticked (the default). It normally runs only while a game creates shaders; when Steam turns on pipeline-use recording it runs on every pipeline bind. The Live tab shows which Steam options a running game has. Currently: $(if (Get-BlockSteamFossilize) { 'blocked' } else { 'not blocked' }).") -Detail ($VulkanKeys -join "`n")
    Add-GuideCard $block "Why RGB, fan and monitoring apps cost you 1% lows" @(
        "Apps like iCUE, Armoury Crate, SignalRGB, MSI Center and NZXT CAM keep running while you play. To animate lighting and show temperatures, they read sensors and talk to your RAM, motherboard, fans and GPU many times a second.",
        "Those reads often go over slow shared connections (the SMBus and the motherboard's embedded controller) or through the GPU driver. One read can take milliseconds and briefly hold up the driver or the CPU core your game is using.",
        "Average FPS barely changes, so it is easy to miss, but the short stalls show up as frame-time spikes: worse 1% and 0.1% lows and microstutter.",
        "ZeroHook sets their services to Manual and stops the apps starting with Windows, so nothing polls in the background unless you open the app yourself. If your lighting resets without them, the RGB protector applies it at sign-in and closes the app again.",
        "Use an on-screen monitor (MSI Afterburner, HWiNFO)? Turning off the sensors you do not need, especially GPU power and embedded controller sensors, helps the same way."
    )
    Add-GuideCard $block "Services ($($TargetServicePatterns.Count) name patterns)" @(($TargetServicePatterns -join ", "), "Always skipped: MSI OLED Care (MSI Center's burn-in protection for OLED screens).", "The options add more services; their lists are further down.")
    Add-GuideCard $block "Startup entries, shortcuts and tasks" @("Names containing: $($StartupUtilityKeywords -join ', ')", "Short words ($($WholeWordStartupKeywords -join ', ')) only match as whole words.")
    Add-GuideCard $block "Background processes (listed only, never closed)" @(($LauncherProcesses -join ", "), "The activity log adds a tip when one of these is running: how to turn off NVIDIA Overlay in the NVIDIA app, or that an app whose startup is blocked can simply be closed or will be gone after a restart.")
    # What each option covers, from the same lists ZeroHook blocks with
    foreach ($key in $OptionalBlockCategories.Keys) {
        if ($key -like "LAUNCHER_*") { continue }
        $cat = $OptionalBlockCategories[$key]
        $lines = @()
        if (@($cat.Services).Count) { $lines += "Services: $(@($cat.Services) -join ', ')" }
        if (@($cat.Run).Count) { $lines += "Startup entries: $(@($cat.Run) -join ', ')" }
        if (@($cat.Tasks).Count) { $lines += "Scheduled tasks: $(@($cat.Tasks) -join ', ')" }
        if ($key -eq "WINDOWS") { $lines += "Windows settings: $(@($WindowsPolicyItems | ForEach-Object { $_.Name }) -join ', ')" }
        Add-GuideCard $block "Option: $($cat.Label)" $lines -Pill (New-GuideStatePill (Get-OptionalCategoryEnabled $key))
    }
    Add-GuideCard $block "Option: Game launchers at startup" @($GameLauncherProfiles.Keys | ForEach-Object {
        "$($GameLauncherProfiles[$_].Name): $(@($GameLauncherProfiles[$_].Run) -join ', ')$(if (@(Get-BlockedGameLaunchers) -contains $_) { '  (blocked)' })"
    }) -Pill (New-GuideStatePill (@(Get-BlockedGameLaunchers).Count -gt 0))
    Add-GuideCard $block "Option: RGB protector (experimental)" @("Never blocks anything itself. Starts these apps at sign-in, then closes them: $(@($RgbProtectorProfiles.Values | ForEach-Object { if ($_.Tested) { "$($_.Name) (tested)" } else { $_.Name } }) -join ', ').", "Not started, with the reason in the RGB protector window: $(@($RgbInfoOnlyApps | ForEach-Object { $_.Name }) -join ', ').", $RgbMsiNote) -Pill (New-GuideStatePill (Get-RgbProtectorEnabled))

    $tips = $InfoWin.FindName("TipsPanel")
    Add-GuideCard $tips "Steam client settings worth turning off" @(
        "Settings > Interface > Advanced (needs a Steam restart):",
        "- Enable smooth scrolling in web views",
        "- Enable GPU accelerated rendering in web views",
        "- Enable hardware video decoding, if supported",
        "Steam re-enables its Vulkan layers on every launch. Keep Steam auto-start and ZeroHook Auto-Run on so they are disabled again after logon."
    )
    Add-GuideCard $tips "Files ZeroHook keeps" @(
        "Logs, bug reports, your settings and your Exclusions List. Nothing here is sent anywhere unless you send it.",
        "store-games.json remembers your installed games so ZeroHook opens faster; Full Rescan updates it."
    ) -Detail "%LOCALAPPDATA%\ZeroHook\Logs\zerohook-current.log`n%LOCALAPPDATA%\ZeroHook\Logs\zerohook-autoblock.log`n%LOCALAPPDATA%\ZeroHook\Logs\zerohook-report-*.txt`n%LOCALAPPDATA%\ZeroHook\exclusions.json`n%LOCALAPPDATA%\ZeroHook\settings.json`n%LOCALAPPDATA%\ZeroHook\store-games.json`n%ProgramData%\ZeroHook\  (copies used by Auto-Run)`n%ProgramData%\ZeroHook_StartupBackup\  (startup shortcuts ZeroHook moved)"
    Update-SearchPaths
    Add-GuideCard $tips "Folders searched for DLLs" @("Steam libraries are detected automatically. Apps installed in other custom folders may be missed.") `
        -Detail (($Script:SearchPaths | ForEach-Object { Hide-Username $_ }) -join "`n")

    # --- Options ---
    $opt = $InfoWin.FindName("OptionsPanel")
    Add-GuideCard $opt "How the options work" @(
        "Ticking an option blocks its items straight away. Unticking puts back only what ZeroHook changed for it.",
        "Block Everything and Auto-Run follow your choices. The badge on each card shows whether the option is on now."
    )
    Add-GuideCard $opt "Block Steam Fossilize (on by default)" @(
        "Steam's shader-recording add-on in games that use Vulkan (including DirectX games running through DXVK or VKD3D).",
        "In some launches Steam makes it run thousands of times every frame, which hurts 1% lows. Blocking it only stops the recording; Steam still downloads its shader pre-caches.",
        "Click ? next to the option for the full explanation."
    ) -Pill (New-GuideStatePill (Get-BlockSteamFossilize))
    Add-GuideCard $opt "Block AI assistant services (on by default)" @(
        "Sets the background services of the Claude and ChatGPT desktop apps to Manual, and stops the Gemini app starting with Windows.",
        "Also sets Windows AI Components Host to Manual. Since Windows 11 25H2 it starts with Windows and keeps AI models in memory for Recall, Click to Do and AI search in Settings, sometimes gigabytes. Windows still starts it when a feature needs it.",
        "Chat keeps working. If their local agent workspace or sandbox stops working, untick this."
    ) -Pill (New-GuideStatePill (Get-OptionalCategoryEnabled "AI"))
    Add-GuideCard $opt "Block telemetry (on by default)" @(
        "Turns off things that only send usage data: Firefox's Default Browser Agent, Chrome's usage metrics helper, Office and NVIDIA telemetry tasks, HP Insights Analytics, the AMD User Experience Program and AppsFlyer tracking IDs.",
        "Also Windows' own Customer Experience Improvement Program and feedback tasks, and the tasks that schedule Windows tips, suggestions and promotions.",
        "Windows turns one of those tasks (SoftLandingCreativeManagementTask) back on at every sign-in. ZeroHook and Auto-Run keep turning it off, and the list shows it in grey as WINDOWS TURNS THIS BACK ON instead of as still active.",
        "Nothing else changes."
    ) -Pill (New-GuideStatePill (Get-OptionalCategoryEnabled "TELEMETRY"))
    Add-GuideCard $opt "Block Windows extras (off by default)" @(
        "Turns off the Windows telemetry service (DiagTrack), the Compatibility Appraiser and disk data tasks, the Widgets board and news feed, and Phone Link running in the background.",
        "On Windows 11 it also stops Windows Search keeping Microsoft Edge WebView2 processes in memory (often 100 MB or more). Searching from Start keeps working. This takes effect after a restart.",
        "These change how Windows itself works, so they are off by default. Windows' tips and its feedback and usage-data tasks are under Block telemetry instead.",
        "Widgets and Phone Link changes take effect after you sign out or restart.",
        "Some Windows builds don't let anyone change the Widgets setting. ZeroHook then shows NOT AVAILABLE; turn Widgets off in Settings > Personalisation > Taskbar instead. Once you do, the list shows it as OFF IN WINDOWS SETTINGS."
    ) -Pill (New-GuideStatePill (Get-OptionalCategoryEnabled "WINDOWS"))
    Add-GuideCard $opt "Block background updaters (off by default)" @(
        "Turns off updaters that run on a schedule or at sign-in: Edge, Google, Brave, Opera, Firefox background update, Ubisoft Connect, NVIDIA App, AMD, Ryzen Master, Microsoft Office, OneDrive, Zoom, Plex, MEGA, Autodesk Access and others.",
        "Firefox and Opera still update when you open them. Chrome and Edge stop checking in the background: open their About page to update. Office updates from File > Account > Update Options.",
        "Also stops the motherboard's BIOS installing apps at every start (Windows Platform Binary Table). Gigabyte boards use it to put GIGABYTE Update Service back after every restart, and ASUS boards to install Armoury Crate. Takes effect from the next restart. Leave this off on a laptop with anti-theft software."
    ) -Pill (New-GuideStatePill (Get-OptionalCategoryEnabled "UPDATERS"))
    Add-GuideCard $opt "Game launchers at startup (none by default)" @(
        "Click the Game launchers button at the right of the options row and tick the launchers that should not start with Windows: Discord, EA app, Epic Games Launcher, GOG Galaxy, Ubisoft Connect, Riot Client, Battle.net.",
        "Games still open their launcher when you start them, and you can open any launcher yourself.",
        "Steam is not included: it needs to start with Windows so Auto-Run can keep its Vulkan layers blocked."
    ) -Pill (New-GuideStatePill (@(Get-BlockedGameLaunchers).Count -gt 0))
    Add-GuideCard $opt "RGB protector (experimental, off by default)" @(
        "Your RGB apps stay blocked, but about a minute after you sign in Auto-Run starts the ones you choose, waits while they set your lighting, then closes them again.",
        "Works with $(@($RgbProtectorProfiles.Values | ForEach-Object { $_.Name }) -join ', '). Needs Auto-Run.",
        $RgbMsiNote,
        "Lighting your devices can hold on their own stays (usually static colours on motherboard headers, RAM and fans). Animated effects, and devices that need the app running, go back to their own default.",
        "Click its button in the options row to turn it on, choose apps, set how long each gets, and use Test now."
    ) -Pill (New-GuideStatePill (Get-RgbProtectorEnabled))
    Add-GuideCard $opt "Updates (bottom of the window)" @(
        "Check for updates on start (on by default): asks GitHub whether a newer ZeroHook exists. Nothing about you or your PC is sent.",
        "Install updates automatically (off by default): installs a newer version and restarts ZeroHook without asking.",
        "Beta versions are also offered newer betas; normal versions only see normal releases."
    )

    # --- Tools ---
    $tools = $InfoWin.FindName("ToolsPanel")
    Add-GuideCard $tools "Windows Errors" @(
        "Crashes, freezes, graphics driver resets, blue screens, bad shutdowns and hardware errors recorded by Windows, explained in plain words. Repeats of the same problem are grouped.",
        "Click a type (crashes, freezes ...) to show only that type, and click it again to show everything.",
        "Hide this app stops showing problems from a program you don't care about. Show hidden brings them back.",
        "NEW marks problems that happened since you last opened the window.",
        "ZeroHook only reads these logs; it never clears or changes them."
    )
    Add-GuideCard $tools "Share System Scan" @(
        "Saves a zip on your Desktop listing your services, background programs, scheduled tasks and startup entries, and which of them ZeroHook already handles. GS uses it to add new bloat and hooks.",
        "Your username and PC name are hidden. No command lines, documents, browser data or passwords are included, and nothing is uploaded: you send the zip yourself."
    )
    Add-GuideCard $tools "Diagnostics menu" @(
        "Save Report writes a bug report file for GS with user and computer names masked. Attach it in Discord or email; a pasted report is usually too long for one message.",
        "Copy Log for Dev copies the same report to the clipboard.",
        "Open Logs opens the folder with ZeroHook's logs.",
        "Debug Mode adds detailed logging for $DebugModeHours hours, including the Auto-Run task at the next sign-in, then switches itself off. Turn it on, reproduce the problem, then click Save Report. The Diagnostics button turns yellow while it is on."
    )
    Add-GuideCard $tools "Updates and patch notes" @(
        "Check for updates (next to the version at the top) asks GitHub for a newer ZeroHook right away.",
        "Patch notes (bottom-right) lists what changed in this version."
    )

    # --- Questions ---
    $faq = $InfoWin.FindName("QuestionsPanel")
    Add-GuideCard $faq "A game, app or device stopped working after blocking" @(
        "Use Restore Selected to put back just that item, then add it to the Exclusions List so Block Everything and Auto-Run leave it alone."
    )
    Add-GuideCard $faq "My RGB lighting went back to rainbow or default" @(
        "Many RGB devices only keep your lighting while their app runs. If your device has onboard memory (for example Corsair Device Memory Mode), save your lighting there. Otherwise try RGB protector, or exclude the RGB app.",
        "MSI Mystic Light: LEDKeeper2 sets your saved lighting at sign-in and then keeps running. Block Everything turns it off like the other RGB apps, so keep MSI Mystic Light ticked in RGB protector to have your lighting set at sign-in."
    )
    Add-GuideCard $faq "Something I blocked came back" @(
        "App updates, reinstalls and Steam launches can switch items on again. Auto-Run blocks them again 60 seconds after each sign-in, or click Block again."
    )
    Add-GuideCard $faq "A blocked service is still running" @(
        "Manual start means it no longer starts with Windows. A service that is already running may keep running until its app closes or Windows restarts, and an app you open can still start it."
    )
    Add-GuideCard $faq "What does NOT AVAILABLE mean?" @(
        "Windows doesn't allow that setting to be changed on your build, even for administrators. ZeroHook leaves it alone and tries again after the next Windows update. You can usually change it yourself in Windows Settings; for Widgets, ZeroHook then shows OFF IN WINDOWS SETTINGS and counts it as done."
    )
    Add-GuideCard $faq "My antivirus flagged ZeroHook" @(
        "That is a false positive. ZeroHook is a PowerShell script packed into an exe, and it changes services, startup entries and file permissions, which some antivirus programs treat as suspicious.",
        "Download ZeroHook only from its GitHub Releases page, where the full source is public. Code signing is being set up to reduce these warnings."
    )
    Add-GuideCard $faq "Does ZeroHook connect to the internet?" @(
        "Only to check GitHub for updates (when it opens, if that option is on, or when you click Check for updates) and to download an update you install. Share System Scan and bug reports are saved on your PC and never uploaded."
    )
    Add-GuideCard $faq "How do I undo everything?" @(
        "Restore Everything puts all matched items back on and turns Auto-Run off. Services return to Automatic start and startup entries and tasks are switched on, even ones that were off before you used ZeroHook."
    )

    $InfoWin.FindName("BtnCloseInfo").Add_Click({ $InfoWin.Close() })
    $InfoWin.ShowDialog() | Out-Null
}

# Fills the overlay status list from the last scan
function Update-OverlayStatusPanel {
    param($Panel, $Summary)
    $Panel.Children.Clear()
    Update-SearchPaths
    $dlls = @($Script:ScanData.Dlls)
    $excludedIds = @(Get-SavedExclusions)

    $rows = foreach ($app in $OverlayApps) {
        $found = @($dlls | Where-Object {
            $byName = ($app.Files -contains $_.Name) -or ($app.Group -eq "RTSS / RIVATUNER" -and (Test-IsRtssModulePath $_.FullName))
            $generic = $app.Generic -and ($app.Generic -contains $_.Name)
            # overlay*.dll is a common name: it only counts for the app whose folder it is in
            if ($app.PathMatch -and ($_.Name -like "overlay*.dll")) { ($byName -or $generic) -and ($_.FullName -match $app.PathMatch -or (Get-AppGroupForPath $_.FullName) -eq $app.Group) }
            else { $byName }
        })
        $folders = @($app.Folders)
        if ($app.Name -eq "Steam") { $folders += @($Script:SearchPaths | Where-Object { $_ -match 'steam' }) }
        if ($app.Name -eq "GOG Galaxy") { $folders += @($Script:SearchPaths | Where-Object { $_ -match 'GOG' }) }
        if ($app.Group -eq "RTSS / RIVATUNER") { $folders += @($Script:RtssFolders) }
        $folders += @($Script:AppFolders | Where-Object { $_ -and $_.Group -eq $app.Group } | ForEach-Object { $_.Path })
        $installed = @($folders | Where-Object { Test-Path -LiteralPath $_ }).Count -gt 0
        $rank = if ($found.Count -gt 0) { 0 } elseif ($installed) { 1 } else { 2 }
        [PSCustomObject]@{ App = $app; Found = $found; Installed = $installed; Rank = $rank }
    }

    foreach ($row in @($rows | Sort-Object Rank, { $_.App.Name })) {
        $files = @($row.Found | Sort-Object FullName | ForEach-Object {
            $state = if ($_.IsBlocked) { "BLOCKED" } elseif (Test-ItemExcluded -Id "DLL|$($_.FullName)" -ExcludedIds $excludedIds) { "EXCLUDED" } elseif ((Test-IsSteamFossilizeItem $_.Name) -and -not (Get-BlockSteamFossilize)) { "OPTIONAL" } elseif ((Test-IsAmdOverlayItem $_.Name) -and -not (Get-BlockAmdOverlay)) { "OPTIONAL" } else { "ACTIVE" }
            [PSCustomObject]@{ State = $state; Path = (Hide-Username $_.FullName) }
        })
        $blocked = @($files | Where-Object { $_.State -eq "BLOCKED" }).Count
        $active = @($files | Where-Object { $_.State -eq "ACTIVE" }).Count

        $isDiscord = ($row.App.Name -eq "Discord")
        if ($files.Count -eq 0 -and $row.Installed -and $isDiscord) { $pill = New-UiPill "NO HOOK DLL" "#2A2A30" "#9CA3AF" }
        elseif ($files.Count -eq 0 -and $row.Installed) { $pill = New-UiPill "NO DLL FOUND" "#3A3115" $BrushYellow }
        elseif ($files.Count -eq 0)                 { $pill = New-UiPill "APP NOT FOUND" "#2A2A30" "#9CA3AF" }
        elseif ($blocked -eq $files.Count)          { $pill = New-UiPill "BLOCKED $blocked/$($files.Count)" "#14351F" $BrushGreen }
        elseif ($active -gt 0 -and $blocked -gt 0)  { $pill = New-UiPill "BLOCKED $blocked/$($files.Count)" "#3A3115" $BrushYellow }
        elseif ($active -gt 0)                      { $pill = New-UiPill "ACTIVE" "#3A1D1D" $BrushRed }
        else                                        { $pill = New-UiPill "KEPT (EXCLUDED)" "#3A3115" $BrushYellow }

        $body = Add-UiCard -Panel $Panel -Title $row.App.Name -Pill $pill
        foreach ($f in $files) {
            $color = switch ($f.State) { "BLOCKED" { $BrushGreen } "EXCLUDED" { $BrushYellow } "OPTIONAL" { "#9CA3AF" } default { $BrushRed } }
            $line = New-Object System.Windows.Controls.DockPanel
            $line.Margin = New-Object System.Windows.Thickness(0, 3, 0, 0)
            $tag = New-UiText -Text $f.State -Color $color -Size 11 -Bold -Mono
            $tag.Width = 72
            [void]$line.Children.Add($tag)
            [void]$line.Children.Add((New-UiText -Text $f.Path -Size 11.5 -Mono))
            [void]$body.Children.Add($line)
        }

        if ($files.Count -eq 0 -and $row.Installed -and $isDiscord) {
            [void]$body.Children.Add((New-UiText -Text "Discord's hook DLL isn't installed on this PC, so there is nothing for games to load." -Color "#9CA3AF" -Size 11.5 -Margin "0,2,0,0"))
        } elseif ($files.Count -eq 0) {
            $why = if ($row.Installed) { "The app folder exists, but none of these files were found: " } else { "Nothing found in the folders ZeroHook searches. Looks for: " }
            [void]$body.Children.Add((New-UiText -Text ($why + ($row.App.Files -join ", ")) -Color "#9CA3AF" -Size 11.5 -Margin "0,2,0,0"))
        } else {
            $foundNames = @($row.Found | ForEach-Object { $_.Name })
            $missing = @($row.App.Files | Where-Object { $foundNames -notcontains $_ })
            if ($missing.Count -gt 0) {
                [void]$body.Children.Add((New-UiText -Text "Not found: $($missing -join ', ')" -Color "#9CA3AF" -Size 11.5 -Margin "0,6,0,0"))
            }
        }
        # Discord's current overlay is a separate window over the game, not a DLL inside it
        if ($isDiscord -and ($row.Installed -or $files.Count -gt 0)) {
            [void]$body.Children.Add((New-UiText -Text "Discord's in-game overlay is now a separate window on top of your game, not a DLL, so ZeroHook can't block it. To turn it off: Discord > User Settings > Game Overlay. It can also stop G-Sync / FreeSync and the borderless flip-model optimisation from working." -Color "#9CA3AF" -Size 11.5 -Margin "0,6,0,0"))
        }
    }

    $withDlls = @($rows | Where-Object { $_.Found.Count -gt 0 }).Count
    $noDll = @($rows | Where-Object { $_.Rank -eq 1 -and $_.App.Name -ne "Discord" } | ForEach-Object { $_.App.Name })
    $text = "Overlay DLLs found for $withDlls of $($OverlayApps.Count) apps."
    if ($noDll.Count -gt 0) { $text += " Installed but no DLL found: $($noDll -join ', ')." }
    $Summary.Text = $text
    Write-DiagnosticLog -Level "INFO" -Source "UI" -Message "Overlay DLL status: $text"
}

# --- WINDOWS ERRORS (crashes, freezes and driver errors from the Windows event logs) ---
# Read-only: ZeroHook never clears or changes the event logs.
# Event properties are read by position (language neutral); message text is only a fallback.
$ProblemEventQueries = @(
    @{ Kind = "Crash";      Filter = @{ LogName = "Application"; ProviderName = "Application Error"; Id = 1000 } },
    @{ Kind = "Hang";       Filter = @{ LogName = "Application"; ProviderName = "Application Hang"; Id = 1002 } },
    @{ Kind = "DotNet";     Filter = @{ LogName = "Application"; ProviderName = ".NET Runtime"; Id = 1026 } },
    @{ Kind = "GpuReset";   Filter = @{ LogName = "System"; ProviderName = "Display"; Id = 4101 } },
    @{ Kind = "GpuError";   Filter = @{ LogName = "System"; ProviderName = "nvlddmkm"; Level = @(1, 2) } },
    @{ Kind = "GpuError";   Filter = @{ LogName = "System"; ProviderName = "amdkmdag"; Level = @(1, 2) } },
    @{ Kind = "BlueScreen"; Filter = @{ LogName = "System"; ProviderName = "Microsoft-Windows-WER-SystemErrorReporting"; Id = 1001 } },
    @{ Kind = "BlueScreen"; Filter = @{ LogName = "System"; ProviderName = "BugCheck"; Id = 1001 } },
    @{ Kind = "Restart";    Filter = @{ LogName = "System"; ProviderName = "Microsoft-Windows-Kernel-Power"; Id = 41 } },
    @{ Kind = "Hardware";   Filter = @{ LogName = "System"; ProviderName = "Microsoft-Windows-WHEA-Logger"; Level = @(1, 2) } }
)

$ProblemKindInfo = @{
    Crash      = @{ Pill = "CRASH";        Bg = "#3A1D1D"; Fg = "#F87171"; Group = "Programs" }
    Hang       = @{ Pill = "FREEZE";       Bg = "#3A3115"; Fg = "#FACC15"; Group = "Programs" }
    DotNet     = @{ Pill = ".NET CRASH";   Bg = "#3A1D1D"; Fg = "#F87171"; Group = "Programs" }
    GpuReset   = @{ Pill = "GPU RESET";    Bg = "#3A2A15"; Fg = "#FB923C"; Group = "Graphics" }
    GpuError   = @{ Pill = "GPU ERROR";    Bg = "#3A2A15"; Fg = "#FB923C"; Group = "Graphics" }
    BlueScreen = @{ Pill = "BLUE SCREEN";  Bg = "#3A1D1D"; Fg = "#F87171"; Group = "System" }
    Restart    = @{ Pill = "BAD SHUTDOWN"; Bg = "#3A3115"; Fg = "#FACC15"; Group = "System" }
    Hardware   = @{ Pill = "HARDWARE";     Bg = "#3A1D1D"; Fg = "#F87171"; Group = "System" }
}

$CrashCodeExplanations = @{
    "c0000005" = "It tried to use memory it wasn't allowed to (access violation). The most common crash type: a bug in the program, a mod or overlay injected into it, or unstable RAM or overclock."
    "c0000409" = "It shut itself down on purpose after detecting a serious problem (fail-fast). Often a bug, anti-cheat, or a DLL injected into it."
    "c0000374" = "Its memory got corrupted (heap corruption). Usually a bug, a mod, or a DLL injected into it."
    "c00000fd" = "It ran out of stack space (stack overflow), usually a bug."
    "c000001d" = "The CPU couldn't run one of its instructions (illegal instruction). Can mean an unstable CPU overclock or undervolt."
    "80000003" = "It hit a breakpoint: one of the program's own safety checks failed."
    "e06d7363" = "The program hit an internal error it didn't handle (C++ exception)."
    "e0434352" = "The program hit an internal error it didn't handle (.NET exception)."
    "c0000142" = "A DLL failed to start inside it (DLL initialization failed)."
    "c0000006" = "It couldn't read part of its own files from disk (in-page error): a disk, storage or antivirus problem."
}

$StopCodeNames = @{
    "0x0000000a" = @("IRQL_NOT_LESS_OR_EQUAL", "Usually a faulty driver or unstable RAM.")
    "0x0000001a" = @("MEMORY_MANAGEMENT", "Usually unstable or faulty RAM (check XMP/EXPO and memory overclocks).")
    "0x0000001e" = @("KMODE_EXCEPTION_NOT_HANDLED", "A driver crashed.")
    "0x0000003b" = @("SYSTEM_SERVICE_EXCEPTION", "A driver or system service crashed.")
    "0x00000050" = @("PAGE_FAULT_IN_NONPAGED_AREA", "A driver or RAM problem.")
    "0x0000007e" = @("SYSTEM_THREAD_EXCEPTION_NOT_HANDLED", "A driver crashed.")
    "0x0000009f" = @("DRIVER_POWER_STATE_FAILURE", "A driver failed during sleep, wake or power changes.")
    "0x000000d1" = @("DRIVER_IRQL_NOT_LESS_OR_EQUAL", "A faulty driver (often network, audio or graphics).")
    "0x000000ef" = @("CRITICAL_PROCESS_DIED", "A core Windows process stopped.")
    "0x00000101" = @("CLOCK_WATCHDOG_TIMEOUT", "A CPU core stopped responding, often an unstable CPU overclock or undervolt.")
    "0x00000116" = @("VIDEO_TDR_FAILURE", "The graphics driver stopped responding and couldn't recover.")
    "0x00000124" = @("WHEA_UNCORRECTABLE_ERROR", "A hardware error, often an unstable CPU or RAM overclock, or failing hardware.")
    "0x00000133" = @("DPC_WATCHDOG_VIOLATION", "A driver took too long, often storage or graphics drivers.")
    "0x00000139" = @("KERNEL_SECURITY_CHECK_FAILURE", "A driver or memory problem.")
}

# GPU driver user-mode and kernel modules (NVIDIA, AMD, Intel)
$GpuDriverModuleRegex = '^(nvwgf2um|nvoglv|nvd3dum|nvgpucomp|nvlddmkm|nvcuda|amdxx|amdxc|atiumd|atidxx|amdvlk|aticfx|igd|ig\d+icd|igvk|igxe|igc)'
$WindowsRuntimeModules = @("ntdll.dll", "kernelbase.dll", "kernel32.dll", "ucrtbase.dll", "msvcp140.dll", "vcruntime140.dll", "vcruntime140_1.dll", "combase.dll", "user32.dll", "win32u.dll")

function Get-EventPropText {
    param($EventRecord, [int]$Index)
    try {
        if ($EventRecord.Properties -and $EventRecord.Properties.Count -gt $Index) { return ([string]$EventRecord.Properties[$Index].Value).Trim() }
    } catch { }
    return ""
}

# "Steam" from C:\...\steam.exe (file description when it is short and useful), else the exe name without .exe
function Get-FriendlyProgramName {
    param([string]$ExeName, [string]$ExePath)
    $name = if ($ExeName) { [IO.Path]::GetFileNameWithoutExtension($ExeName) } else { "A program" }
    if ($ExePath -and (Test-Path -LiteralPath $ExePath -PathType Leaf)) {
        $info = Get-ModuleFileInfo -Path $ExePath
        $desc = if ($info) { ([string]$info.FileDescription).Trim() } else { "" }
        if ($desc -and $desc.Length -le 50 -and $desc -notmatch '(?i)^(application|launcher|game|client)$') { return $desc }
    }
    return $name
}

function Format-RelativeTime {
    param([DateTime]$Time)
    $span = (Get-Date) - $Time
    if ($span.TotalMinutes -lt 1) { return "just now" }
    if ($span.TotalMinutes -lt 60) { return "$([int]$span.TotalMinutes) min ago" }
    if ($span.TotalHours -lt 24) { return "$([int]$span.TotalHours) h ago" }
    if ($span.TotalDays -lt 2) { return "yesterday" }
    return "$([int]$span.TotalDays) days ago"
}

# A plain-language line about the DLL a crash happened in, or $null
# Microsoft GameInput (controllers, and keyboard and mouse in some games) is never blocked: games such as
# Minecraft Bedrock lose input without it. Controller stutter and crashes have been linked to it, mostly on
# Windows 10 and when an update left two installs, so ZeroHook only points the way when it sees that.
$GameInputTipText = "Controller stutter, FPS drops and crashes have been linked to Microsoft GameInput (the input service that games use for controllers), mostly on Windows 10 and when two versions are installed. In Settings > Apps > Installed apps, search for 'Microsoft GameInput': if it is listed twice, uninstall the older one and restart. If the stutter continues while a controller is connected, setting 'GameInput Service' to Disabled in services.msc is the last resort, but games that use GameInput (such as Minecraft Bedrock) then lose controller and sometimes mouse input. ZeroHook does not block it."

# The Microsoft GameInput installs listed in Installed apps (the copy built into Windows 11 is not listed). Read once.
function Get-GameInputInstalls {
    if ($null -ne $Script:GameInputInstallCache) { return $Script:GameInputInstallCache }
    $found = [System.Collections.Generic.List[object]]::new()
    foreach ($root in @("HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall", "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall")) {
        foreach ($sub in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            try {
                $display = [string]$sub.GetValue("DisplayName")
                if ($display -notmatch '(?i)^Microsoft GameInput\b') { continue }
                [void]$found.Add([PSCustomObject]@{ Name = $display; Version = [string]$sub.GetValue("DisplayVersion") })
            } catch { Write-DiagnosticSkip -Source "SCAN" -Context "Read GameInput uninstall entry" -Target $sub.Name -ErrorRecord $_ }
        }
    }
    $Script:GameInputInstallCache = @($found | Sort-Object Name, Version -Unique)
    return $Script:GameInputInstallCache
}

# After the full summary: only when two GameInput installs are found
function Add-GameInputTipToLog {
    try {
        $installs = @(Get-GameInputInstalls)
        if ($installs.Count -lt 2) { return }
        $versions = (@($installs | ForEach-Object { if ($_.Version) { "v$($_.Version)" } else { "unknown version" } }) -join " and ")
        Add-Log -Badge "`n[GAMEINPUT TIP] " -Message "Microsoft GameInput is installed twice ($versions). $GameInputTipText" -BadgeColor "Cyan" -MsgColor "Muted" -NoScroll -NoDiag
    } catch { Write-DiagnosticSkip -Source "SCAN" -Context "GameInput tip" -Target "GameInput" -ErrorRecord $_ }
}

function Get-CrashModuleHint {
    param([string]$Module, [string]$ModulePath, [string]$AppName, [string]$AppPath)
    if ([string]::IsNullOrWhiteSpace($Module)) { return $null }
    $m = $Module.ToLowerInvariant()
    if ($AppName -and $m -ieq $AppName) {
        return [PSCustomObject]@{ Text = "It happened in the program's own code."; Color = "#9CA3AF" }
    }
    $hookGroup = $null
    if ($LiveHookMap.ContainsKey($m)) { $hookGroup = $LiveHookMap[$m] }
    elseif ($TargetDLLs | Where-Object { $_ -ieq $m }) { $hookGroup = Get-AppGroupName "$Module $ModulePath" }
    elseif ($ModulePath -and (Test-IsRtssModulePath $ModulePath)) { $hookGroup = "RTSS" }
    if ($hookGroup) {
        return [PSCustomObject]@{ Text = "It happened inside $Module, a $hookGroup overlay, hook or mod DLL loaded into the program. If this keeps happening, block or remove it."; Color = "#F87171" }
    }
    if ($m -match $GpuDriverModuleRegex) {
        return [PSCustomObject]@{ Text = "It happened inside the graphics driver ($Module). Try a clean driver install and remove any GPU overclock or undervolt."; Color = "#FB923C" }
    }
    if ($WindowsRuntimeModules -contains $m) {
        return [PSCustomObject]@{ Text = "It was reported in a Windows or runtime file ($Module). That is only where the error surfaced; the cause is usually the program or something loaded into it."; Color = "#9CA3AF" }
    }
    if ($ModulePath -and $AppPath) {
        $appDir = [IO.Path]::GetDirectoryName($AppPath)
        if ($appDir -and $ModulePath.StartsWith($appDir + "\", [System.StringComparison]::OrdinalIgnoreCase)) {
            return [PSCustomObject]@{ Text = "It happened in $Module, a file that came with the program (or a mod placed in its folder)."; Color = "#9CA3AF" }
        }
    }
    return [PSCustomObject]@{ Text = "It happened in $Module."; Color = "#9CA3AF" }
}

# Turns one event record into a plain-language problem, or $null
function ConvertTo-ProblemEvent {
    param($EventRecord, [string]$Kind)
    $msg = ""
    try { $msg = [string]$EventRecord.Message } catch { }
    $firstLine = (($msg -split "`r?`n") | Where-Object { $_.Trim() } | Select-Object -First 1)
    $p = [ordered]@{
        Time = $EventRecord.TimeCreated; Kind = $Kind; Title = ""; Explain = ""; Hint = $null
        App = ""; Module = ""; Code = ""; Details = @(); Raw = ""; GroupKey = ""
        AppPath = ""; ProcessId = 0; StartTime = $null
    }
    $details = [System.Collections.Generic.List[string]]::new()
    switch ($Kind) {
        "Crash" {
            $app = Get-EventPropText $EventRecord 0; $ver = Get-EventPropText $EventRecord 1
            $mod = Get-EventPropText $EventRecord 3; $modVer = Get-EventPropText $EventRecord 4
            $code = (Get-EventPropText $EventRecord 6).ToLowerInvariant() -replace '^0x', ''
            $offset = Get-EventPropText $EventRecord 7
            $appPath = Get-EventPropText $EventRecord 10; $modPath = Get-EventPropText $EventRecord 11
            if (-not $app -and $msg -match '(?m)^\S.*?:\s*(\S+\.exe)') { $app = $Matches[1] }
            $p.App = $app; $p.Module = $mod; $p.Code = $code
            # For the mod logs: which game session crashed
            $p.AppPath = $appPath
            $p.ProcessId = ConvertTo-EventProcessId (Get-EventPropText $EventRecord 8)
            $p.StartTime = ConvertTo-EventStartTime (Get-EventPropText $EventRecord 9)
            $p.Title = "$(Get-FriendlyProgramName $app $appPath) crashed"
            $p.Explain = if ($CrashCodeExplanations.ContainsKey($code)) { $CrashCodeExplanations[$code] } elseif ($code) { "Error code 0x$code." } else { "Windows recorded a crash." }
            $p.Hint = Get-CrashModuleHint -Module $mod -ModulePath $modPath -AppName $app -AppPath $appPath
            $details.Add("Program: $app $ver"); if ($appPath) { $details.Add("Path: $(Hide-Username $appPath)") }
            if ($mod) { $details.Add("Crashed in: $mod $modVer"); if ($modPath) { $details.Add("Module path: $(Hide-Username $modPath)") } }
            if ($code) { $details.Add("Exception code: 0x$code$(if ($offset) { "  Offset: 0x$($offset -replace '^0x','')" })") }
        }
        "Hang" {
            $app = Get-EventPropText $EventRecord 0; $ver = Get-EventPropText $EventRecord 1
            if (-not $app -and $msg -match '(\S+\.exe)') { $app = $Matches[1] }
            $p.App = $app
            $hangPath = Get-EventPropText $EventRecord 5
            if ($hangPath -match '^[A-Za-z]:\\') { $p.AppPath = $hangPath }
            $p.ProcessId = ConvertTo-EventProcessId (Get-EventPropText $EventRecord 2)
            $p.StartTime = ConvertTo-EventStartTime (Get-EventPropText $EventRecord 3)
            $p.Title = "$(Get-FriendlyProgramName $app $p.AppPath) stopped responding"
            $p.Explain = "It froze and was closed, either by you or by Windows. A freeze is not a crash: the program got stuck, often while loading or waiting on a file, the network or another program."
            $details.Add("Program: $app $ver"); if ($p.AppPath) { $details.Add("Path: $(Hide-Username $p.AppPath)") }
        }
        "DotNet" {
            $app = if ($msg -match '(?m)^\s*Application:\s*(.+?)\s*$') { $Matches[1] } else { "" }
            $exc = if ($msg -match '(?m)^\s*Exception Info:\s*(.+?)\s*$') { $Matches[1] } else { "" }
            $p.App = $app; $p.Code = $exc
            $p.Title = "$(if ($app) { Get-FriendlyProgramName $app '' } else { 'A .NET program' }) crashed"
            $p.Explain = "The program hit an internal error it didn't handle.$(if ($exc) { " Error: $exc" })"
            if ($app) { $details.Add("Program: $app") }
            if ($exc) { $details.Add("Exception: $exc") }
        }
        "GpuReset" {
            $p.Title = "Graphics driver stopped responding and recovered"
            $p.Explain = "The screen probably went black or a game froze for a few seconds. Common causes: a GPU overclock or undervolt, overheating, an unstable driver, or a game pushing the GPU very hard."
            if ($firstLine) { $details.Add($firstLine.Trim()) }
        }
        "GpuError" {
            $vendor = if ($EventRecord.ProviderName -match '(?i)nvlddmkm') { "NVIDIA" } else { "AMD" }
            $p.App = $vendor
            $p.Code = [string]$EventRecord.Id
            $p.Title = "$vendor graphics driver reported an error"
            $p.Explain = "The graphics driver logged an error (event $($EventRecord.Id)). It often appears together with a driver reset or a game crash at the same time."
            if ($firstLine) { $details.Add($firstLine.Trim()) }
        }
        "BlueScreen" {
            $src = "$(Get-EventPropText $EventRecord 0) $msg"
            $code = if ($src -match '0x[0-9a-fA-F]{8}') { $Matches[0].ToLowerInvariant() } else { "" }
            $p.Code = $code
            if ($code -and $StopCodeNames.ContainsKey($code)) {
                $p.Title = "Blue screen: $($StopCodeNames[$code][0])"
                $p.Explain = "Windows crashed and restarted. $($StopCodeNames[$code][1])"
            } else {
                $p.Title = "Blue screen$(if ($code) { " ($code)" })"
                $p.Explain = "Windows crashed and restarted. Search the stop code to find the usual causes."
            }
            if ($firstLine) { $details.Add($firstLine.Trim()) }
        }
        "Restart" {
            $bug = Get-EventPropText $EventRecord 0
            $p.Title = "PC restarted without shutting down properly"
            $p.Explain = "Windows didn't shut down cleanly: a blue screen, a hard freeze that needed the power button, or a power cut.$(if ($bug -and $bug -ne '0') { ' A blue screen was recorded for this restart.' })"
            if ($firstLine) { $details.Add($firstLine.Trim()) }
        }
        "Hardware" {
            $p.Title = "Hardware error reported"
            $p.Explain = "Windows reported a hardware error. Common causes: a CPU or memory overclock, an XMP/EXPO memory profile, or a failing component."
            if ($firstLine) { $details.Add($firstLine.Trim()) }
            $p.Code = [string]$EventRecord.Id
        }
    }
    if ($Kind -in @("Crash", "Hang") -and ("$($p.App)" -match '(?i)^gameinput' -or "$($p.Module)" -match '(?i)^gameinput')) {
        $dup = ""
        try { if (@(Get-GameInputInstalls).Count -ge 2) { $dup = " ZeroHook found two GameInput installs on this PC." } } catch { }
        $p.Hint = [PSCustomObject]@{ Text = "This involves Microsoft GameInput.$dup $GameInputTipText"; Color = "#FB923C" }
    }
    $details.Add("Source: $($EventRecord.LogName) / $($EventRecord.ProviderName) / event $($EventRecord.Id)")
    $p.Details = $details.ToArray()
    $p.Raw = Hide-Username ("$($EventRecord.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss')) | $($EventRecord.ProviderName) $($EventRecord.Id)`r`n$msg".Trim())
    $p.GroupKey = "$Kind|$($p.App.ToLowerInvariant())|$($p.Module.ToLowerInvariant())|$($p.Code)"
    return [PSCustomObject]$p
}

# --- MOD LOGS (ReLimiter, UE4SS, ReShade) ---
# Modded games keep their own logs next to the game's exe. When a game crashes or freezes, ZeroHook reads
# those logs (read only, never changed) and shows the lines that matter on the Windows Errors card.
$Script:ModLogCache = @{}
$Script:XboxContentCache = @{}
# Warnings these tools write in every session, which say nothing about a crash
$ModLogNoiseRegex = '(?i)Hardening: SetProcessInformation failed err=1|VRR poll:|G-Sync:|Ignoring LoadLibrary\(|OnInitPipelineLayout\('

# Process id from a crash or freeze event (stored as hex, with or without 0x), 0 when missing
function ConvertTo-EventProcessId {
    param([string]$Text)
    $t = ([string]$Text).Trim() -replace '^0x', ''
    if ($t -notmatch '^[0-9a-fA-F]{1,8}$') { return 0 }
    try { return [int][Convert]::ToInt64($t, 16) } catch { return 0 }
}

# Process start time from a crash or freeze event (a hex FILETIME), $null when missing
function ConvertTo-EventStartTime {
    param([string]$Text)
    $t = ([string]$Text).Trim() -replace '^0x', ''
    if ($t -notmatch '^[0-9a-fA-F]{12,16}$') { return $null }
    try {
        $time = [DateTime]::FromFileTime([Convert]::ToInt64($t, 16))
        if ($time.Year -lt 2000 -or $time -gt (Get-Date).AddDays(1)) { return $null }
        return $time
    } catch { return $null }
}

# The game's folder. Xbox app / Game Pass games report a path in WindowsApps, but their files
# are in <drive>:\XboxGames\<Game>\Content\..., so that path is looked up instead.
function Get-ModLogFolder {
    param([string]$AppPath)
    $dir = ""
    try { $dir = [IO.Path]::GetDirectoryName($AppPath) } catch { return "" }
    if (-not $dir -or $dir -match '(?i)^[A-Z]:\\Windows(\\|$)') { return "" }
    if ($dir -match '(?i)\\WindowsApps\\[^\\]+\\(.+)$') {
        $rel = $Matches[1]
        if ($Script:XboxContentCache.ContainsKey($rel)) { return $Script:XboxContentCache[$rel] }
        $found = ""
        foreach ($drive in @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq [IO.DriveType]::Fixed -and $_.IsReady })) {
            $root = Join-Path $drive.RootDirectory.FullName "XboxGames"
            if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
            foreach ($game in @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue)) {
                $cand = Join-Path (Join-Path $game.FullName "Content") $rel
                if (Test-Path -LiteralPath $cand -PathType Container) { $found = $cand; break }
            }
            if ($found) { break }
        }
        $Script:XboxContentCache[$rel] = $found
        if ($found) { return $found }
    }
    if (Test-Path -LiteralPath $dir -PathType Container) { return $dir }
    return ""
}

# Whole text of a log the game may still have open (only the end when it is very large), $null when unreadable
function Read-ModLogText {
    param([string]$Path, [long]$MaxBytes = 4MB)
    $fs = $null
    try {
        $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]'ReadWrite, Delete')
        if ($fs.Length -gt $MaxBytes) { [void]$fs.Seek(-$MaxBytes, [IO.SeekOrigin]::End) }
        $reader = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8, $true)
        return $reader.ReadToEnd()
    } catch {
        return $null
    } finally {
        if ($fs) { $fs.Dispose() }
    }
}

# The same message repeated becomes one line ending in "(x5)". Keeps the last $Max (closest to the crash).
function Compress-ModLogLines {
    param([string[]]$Lines, [int]$Max = 8)
    $order = [System.Collections.Generic.List[string]]::new()
    $count = @{}
    foreach ($l in $Lines) {
        $k = ([string]$l).Trim()
        if (-not $k) { continue }
        if ($k.Length -gt 220) { $k = $k.Substring(0, 217) + "..." }
        if ($count.ContainsKey($k)) { $count[$k]++ } else { $count[$k] = 1; $order.Add($k) }
    }
    $out = @($order | ForEach-Object { if ($count[$_] -gt 1) { "$_  (x$($count[$_]))" } else { $_ } })
    if ($out.Count -gt $Max) {
        $skipped = $out.Count - $Max
        $out = @("... $skipped earlier line$(if ($skipped -ne 1) { 's' }) not shown") + @($out | Select-Object -Last $Max)
    }
    return $out
}

function New-ModLogItem {
    param([string]$Tool, [string]$Version, [string]$File, [string]$Match, [string[]]$Lines, [string[]]$Notes, [string]$Dump = "", [long]$DumpBytes = 0, [switch]$NoLog)
    # NoLog: the tool's log for the crashed session is gone (a later launch replaced it), so no lines were read
    return [PSCustomObject]@{
        Tool = $Tool; Version = $Version; File = $File; Match = $Match
        Lines = @($Lines | Where-Object { $_ }); Notes = @($Notes | Where-Object { $_ }); Dump = $Dump; DumpBytes = $DumpBytes; NoLog = [bool]$NoLog
    }
}

# ReLimiter: relimiter_<exe>.log and .prev.log. The header has the game's process id, so the log
# of the session that crashed is found exactly. Without a process id, the time is used.
function Get-ReLimiterLogForProblem {
    param([string]$Folder, [string]$ExeBase, [int]$ProcId, [DateTime]$Time)
    $files = @(@("relimiter_$ExeBase.log", "relimiter_$ExeBase.prev.log") | ForEach-Object { Join-Path $Folder $_ } |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | ForEach-Object { Get-Item -LiteralPath $_ } |
        Sort-Object LastWriteTime -Descending)
    $pick = $null; $text = $null; $match = ""
    foreach ($f in $files) {
        # Older than the crash by days: a different session, even if Windows reused the process id
        if ($f.LastWriteTime -lt $Time.AddDays(-2) -or $f.LastWriteTime -gt $Time.AddDays(2)) { continue }
        if ($ProcId) {
            $t = Read-ModLogText $f.FullName
            if ($t -and $t -match "\(PID $ProcId\)") { $pick = $f; $text = $t; $match = "same game session (PID $ProcId)"; break }
        } elseif ($f.LastWriteTime -le $Time.AddMinutes(5) -and $f.LastWriteTime -ge $Time.AddHours(-6)) {
            $pick = $f; $text = Read-ModLogText $f.FullName; $match = "last written $(Format-RelativeTime $f.LastWriteTime)"; break
        }
    }
    if (-not $pick -or $null -eq $text) { return $null }
    $all = @($text -split "\r?\n" | Where-Object { $_.Trim() })
    $version = if ($text -match '(?m)^ReLimiter\s+(\d[\w.]*)') { $Matches[1] } else { "" }
    $problems = @($all | Where-Object { $_ -match '\[(WARN|ERROR|FATAL)\]' -and $_ -notmatch $ModLogNoiseRegex } |
        ForEach-Object { $_ -replace '^\[\s*[\d.]+\]\s*', '' })
    $last = @($all | Where-Object { $_ -notmatch '^===' -and $_ -notmatch '^ReLimiter\s+\d' } | Select-Object -Last 1)
    $notes = @()
    if ($last.Count) { $notes += "Last line: $(($last[0] -replace '^\[\s*[\d.]+\]\s*', '').Trim())" }
    return (New-ModLogItem -Tool "ReLimiter" -Version $version -File $pick.FullName -Match $match -Lines (Compress-ModLogLines $problems) -Notes $notes)
}

# UE4SS: ue4ss\UE4SS.log (or UE4SS.log next to the exe) holds the latest session only. UE4SS also saves
# crash_<date>.dmp when it catches a crash, which is the strongest sign that this crash was seen by the mod loader.
function Get-UE4SSLogForProblem {
    param([string]$Folder, [DateTime]$Time, $StartTime)
    $logPath = @((Join-Path $Folder "ue4ss\UE4SS.log"), (Join-Path $Folder "UE4SS.log")) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    # Crash dump within 3 minutes of the crash, from its file name or its file time. Crashes can be
    # minutes apart, so the dump closest to this crash is used.
    $dump = $null; $bestGap = [double]::MaxValue
    foreach ($dumpDir in @((Join-Path $Folder "ue4ss"), $Folder)) {
        if (-not (Test-Path -LiteralPath $dumpDir -PathType Container)) { continue }
        foreach ($d in @(Get-ChildItem -LiteralPath $dumpDir -Filter "crash_*.dmp" -File -ErrorAction SilentlyContinue)) {
            $nameTime = $null
            if ($d.Name -match '^crash_(\d{4})_(\d\d)_(\d\d)_(\d\d)_(\d\d)_(\d\d)') {
                try { $nameTime = [DateTime]::new([int]$Matches[1], [int]$Matches[2], [int]$Matches[3], [int]$Matches[4], [int]$Matches[5], [int]$Matches[6]) } catch { }
            }
            $gap = [Math]::Abs(($d.LastWriteTime - $Time).TotalSeconds)
            if ($nameTime) { $gap = [Math]::Min($gap, [Math]::Abs(($nameTime - $Time).TotalSeconds)) }
            if ($gap -le 180 -and $gap -lt $bestGap) { $dump = $d; $bestGap = $gap }
        }
    }
    if (-not $logPath -and -not $dump) { return $null }

    $version = ""; $mods = @(); $problems = @(); $match = ""; $logFile = ""
    if ($logPath) {
        $text = Read-ModLogText $logPath
        if ($text) {
            $start = $null
            if ($text -match '^\s*\[(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)') {
                try { $start = [DateTime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) } catch { }
            }
            $sameSession = $false
            if ($start) {
                if ($StartTime) { $sameSession = [Math]::Abs(($start - $StartTime).TotalMinutes) -le 3 }
                else { $sameSession = ($start -le $Time.AddMinutes(1) -and $start -ge $Time.AddHours(-12)) }
            }
            if ($sameSession) {
                $logFile = $logPath
                $match = "game started $($start.ToString('HH:mm'))"
                if ($text -match '(?m)UE4SS - (v[^\r\n]*?)\s+-\s+Git SHA') { $version = $Matches[1].Trim() }
                $mods = @([regex]::Matches($text, "(?m)(?:Starting (?:Lua|C\+\+) mod '([^']+)'|Mod '([^']+)' has enabled\.txt)") |
                    ForEach-Object { if ($_.Groups[1].Success) { $_.Groups[1].Value } else { $_.Groups[2].Value } } | Select-Object -Unique)
                $problems = @($text -split "\r?\n" |
                    Where-Object { $_ -match '(?i)\b(error|exception|fatal|failed|crash)\b' -and $_ -notmatch '=\s*0x[0-9A-Fa-f]+\s*$' -and $_ -notmatch '(?i)setCVar' } |
                    ForEach-Object { $_ -replace '^\s*\[\d{4}-[^\]]*\]\s*', '' })
            }
        }
    }
    if (-not $logFile -and -not $dump) { return $null }
    $notes = @()
    if ($mods.Count) { $notes += "Mods loaded: $($mods -join ', ')" }
    if (-not $logFile) { $match = "crash dump only (UE4SS.log was replaced by a later launch)" }
    elseif ($dump) { $match += ", UE4SS caught this crash" }
    return (New-ModLogItem -Tool "UE4SS" -Version $version -File $(if ($logFile) { $logFile } else { $dump.FullName }) -Match $match `
        -Lines (Compress-ModLogLines $problems) -Notes $notes -Dump $(if ($dump) { $dump.FullName } else { "" }) -DumpBytes $(if ($dump) { $dump.Length } else { 0 }) -NoLog:(-not $logFile))
}

# ReShade: ReShade.log (this launch) and ReShade.log1 (the one before). Lines only have the time of day,
# so the date comes from the file time.
function Get-ReShadeLogForProblem {
    param([string]$Folder, [string]$ExeName, [DateTime]$Time, $StartTime)
    foreach ($name in @("ReShade.log", "ReShade.log1")) {
        $path = Join-Path $Folder $name
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        $f = Get-Item -LiteralPath $path
        $text = Read-ModLogText $path
        if (-not $text -or $text -notmatch '^\s*(\d\d):(\d\d):(\d\d)') { continue }
        $start = $f.LastWriteTime.Date.AddHours([int]$Matches[1]).AddMinutes([int]$Matches[2]).AddSeconds([int]$Matches[3])
        if ($start -gt $f.LastWriteTime.AddMinutes(1)) { $start = $start.AddDays(-1) }   # Started before midnight
        $sameSession = if ($StartTime) { [Math]::Abs(($start - $StartTime).TotalMinutes) -le 3 } else { $start -le $Time.AddMinutes(1) -and $start -ge $Time.AddHours(-12) -and $f.LastWriteTime -ge $Time.AddMinutes(-1) }
        if (-not $sameSession) { continue }
        # ReShade also loads into helper programs in other folders; only use a log for this exe
        if ($ExeName -and $text -match "into '([^']+)'" -and ([IO.Path]::GetFileName($Matches[1]) -ne $ExeName)) { continue }
        $version = if ($text -match "ReShade version '([\d.]+)'") { $Matches[1] } else { "" }
        $addons = @([regex]::Matches($text, 'Registered add-on "([^"]+)" v([\w.]+)') | ForEach-Object { if ($_.Groups[2].Value -match '^0(\.0)*$') { $_.Groups[1].Value } else { "$($_.Groups[1].Value) $($_.Groups[2].Value)" } } | Select-Object -Unique)
        $problems = @($text -split "\r?\n" | Where-Object { $_ -match '\|\s*(ERROR|WARN)\s*\|' -and $_ -notmatch $ModLogNoiseRegex } |
            ForEach-Object { $_ -replace '^[\d:]+\s+\[\s*\d+\]\s*\|\s*(\w+)\s*\|\s*', '[$1] ' })
        $notes = @()
        if ($addons.Count) { $notes += "Add-ons: $($addons -join ', ')" }
        return (New-ModLogItem -Tool "ReShade" -Version $version -File $path -Match "game started $($start.ToString('HH:mm'))" -Lines (Compress-ModLogLines $problems) -Notes $notes)
    }
    # ReShade keeps only its last two logs, so after a few launches the crashed session's log is gone.
    # Still say ReShade is installed and which add-ons are in the folder now.
    $latest = Join-Path $Folder "ReShade.log"
    if (Test-Path -LiteralPath $latest -PathType Leaf) {
        $addonFiles = @(Get-ChildItem -LiteralPath $Folder -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in @(".addon", ".addon64") } |
            ForEach-Object { $_.BaseName } | Sort-Object -Unique)
        $notes = @()
        if ($addonFiles.Count) { $notes += "Add-ons in the game folder now: $($addonFiles -join ', ')" }
        return (New-ModLogItem -Tool "ReShade" -File $latest -Match "installed, but its log was replaced by a later launch" -Notes $notes -NoLog)
    }
    return $null
}

# Mod logs for one crash or freeze (cached; Refresh clears the cache)
function Get-ModLogsForProblem {
    param($Problem)
    if (-not $Problem -or $Problem.Kind -notin @("Crash", "Hang") -or -not $Problem.AppPath) { return @() }
    $key = "$($Problem.AppPath)|$($Problem.Time.Ticks)|$($Problem.ProcessId)"
    if ($Script:ModLogCache.ContainsKey($key)) { return @($Script:ModLogCache[$key]) }
    $result = @()
    try {
        $folder = Get-ModLogFolder $Problem.AppPath
        if ($folder) {
            $exeName = [IO.Path]::GetFileName($Problem.AppPath)
            $exeBase = [IO.Path]::GetFileNameWithoutExtension($Problem.AppPath)
            $result = @(
                (Get-ReLimiterLogForProblem -Folder $folder -ExeBase $exeBase -ProcId $Problem.ProcessId -Time $Problem.Time)
                (Get-UE4SSLogForProblem -Folder $folder -Time $Problem.Time -StartTime $Problem.StartTime)
                (Get-ReShadeLogForProblem -Folder $folder -ExeName $exeName -Time $Problem.Time -StartTime $Problem.StartTime)
            ) | Where-Object { $_ }
        }
    } catch {
        Write-DiagnosticSkip -Source "EVENTS" -Context "Read mod logs" -Target (Hide-Username $Problem.AppPath) -ErrorRecord $_
    }
    $Script:ModLogCache[$key] = @($result)
    return @($result)
}

# Text for Copy, Copy All and bug reports
function Format-ModLogText {
    param([object[]]$Logs, [string]$Indent = "    ")
    $lines = [System.Collections.Generic.List[string]]::new()
    if (-not @($Logs).Count) { return @() }
    $lines.Add("$($Indent)Mod logs:")
    foreach ($l in $Logs) {
        $lines.Add("$Indent  $($l.Tool)$(if ($l.Version) { " $($l.Version)" }) ($($l.Match)): $(Hide-Username $l.File)")
        foreach ($n in $l.Notes) { $lines.Add("$Indent    $(Hide-Username $n)") }
        if ($l.Lines.Count) { foreach ($x in $l.Lines) { $lines.Add("$Indent    > $(Hide-Username $x)") } }
        elseif (-not $l.NoLog) { $lines.Add("$Indent    No warnings or errors") }
        if ($l.Dump) { $lines.Add("$Indent    Crash dump: $(Hide-Username $l.Dump) ($([Math]::Round($l.DumpBytes / 1MB)) MB)") }
    }
    return $lines.ToArray()
}

# Problems from the last $Days days, newest first. Cached for 60 seconds per range.
function Get-RecentProblemEvents {
    param([int]$Days = 7, [switch]$Force)
    $c = $Script:ProblemEventCache
    if (-not $Force -and $c -and $c.Days -eq $Days -and ([DateTime]::UtcNow - $c.Time).TotalSeconds -lt 60) { return $c.Items }
    $since = (Get-Date).AddDays(-$Days)
    $items = [System.Collections.Generic.List[object]]::new()
    foreach ($q in $ProblemEventQueries) {
        $filter = @{}
        foreach ($k in $q.Filter.Keys) { $filter[$k] = $q.Filter[$k] }
        $filter["StartTime"] = $since
        $events = @()
        try {
            $events = @(Get-WinEvent -FilterHashtable $filter -MaxEvents 300 -ErrorAction Stop)
        } catch {
            # No matching events, or a provider that isn't installed (no AMD/NVIDIA driver): both are normal
            if ($_.FullyQualifiedErrorId -notmatch 'NoMatching') {
                Write-DiagnosticSkip -Source "EVENTS" -Context "Read Windows event log" -Target "$($q.Filter.LogName)/$($q.Filter.ProviderName)" -ErrorRecord $_
            }
        }
        foreach ($ev in $events) {
            try {
                $item = ConvertTo-ProblemEvent -EventRecord $ev -Kind $q.Kind
                if ($item) { [void]$items.Add($item) }
            } catch { Write-DiagnosticSkip -Source "EVENTS" -Context "Read event" -Target "$($ev.ProviderName) $($ev.Id)" -ErrorRecord $_ }
        }
    }
    $sorted = @($items | Sort-Object Time -Descending)
    $Script:ProblemEventCache = [PSCustomObject]@{ Days = $Days; Time = [DateTime]::UtcNow; Items = $sorted }
    return $sorted
}

# Same problem repeated (same program, DLL and code) becomes one entry with a count
function Group-ProblemEvents {
    param([object[]]$Items)
    return @($Items | Group-Object GroupKey | ForEach-Object {
        $all = @($_.Group | Sort-Object Time -Descending)
        [PSCustomObject]@{ Latest = $all[0]; Count = $all.Count; First = $all[-1].Time }
    } | Sort-Object { $_.Latest.Time } -Descending)
}

function Format-ProblemEventsText {
    param([object[]]$Groups, [int]$Max = 200)
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($g in @($Groups | Select-Object -First $Max)) {
        $e = $g.Latest
        $pill = $ProblemKindInfo[$e.Kind].Pill
        $lines.Add("$($e.Time.ToString('yyyy-MM-dd HH:mm')) | $pill | $($e.Title)$(if ($g.Count -gt 1) { " | x$($g.Count) since $($g.First.ToString('yyyy-MM-dd HH:mm'))" })")
        foreach ($d in $e.Details) { $lines.Add("    $d") }
        if ($e.Hint) { $lines.Add("    Note: $($e.Hint.Text)") }
        foreach ($m in @(Format-ModLogText -Logs @(Get-ModLogsForProblem $e))) { $lines.Add($m) }
    }
    return $lines.ToArray()
}

function Get-ProblemEventsReportLines {
    try {
        $groups = Group-ProblemEvents (Get-RecentProblemEvents -Days 3)
        if ($groups.Count -eq 0) { return @("No crashes, freezes or driver errors in the last 3 days.") }
        return @(Format-ProblemEventsText -Groups $groups -Max 40)
    } catch {
        return @("Could not read the Windows event logs: $($_.Exception.Message)")
    }
}

# --- SYSTEM SCAN FOR GS ---
# Builds an anonymized zip of services, background processes, scheduled tasks and startup entries,
# each marked with whether ZeroHook already handles it, so users can send it to GS to grow the lists.
# The username and PC name are replaced, no command lines are included, and nothing is uploaded.
# For the scan: which opt-in checkbox handles an item ("" when none), and whether it is ticked
function Get-ScanOptionLabel {
    param([string]$Kind, $Item)
    $key = Get-OptionalCategoryKey -Kind $Kind -Item $Item
    if (-not $key) { return "" }
    return "$($OptionalBlockCategories[$key].Label) ($(if (Get-OptionalCategoryEnabled $key) { 'ticked' } else { 'not ticked' }))"
}

function Test-ZeroHookCoversService {
    param($Name, $DisplayName)
    foreach ($pattern in @($TargetServicePatterns) + @($AiServicePatterns)) {
        if ("$Name" -like $pattern -or "$DisplayName" -like $pattern) { return $true }
    }
    return $false
}

function Get-FileVendorInfo {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    try {
        if (Test-Path -LiteralPath $Path -PathType Leaf) { return (Get-Item -LiteralPath $Path -ErrorAction Stop).VersionInfo }
    } catch { }
    return $null
}

function Export-SystemScanForGS {
    $stamp = Get-Date -Format "yyyy-MM-dd_HHmm"
    $work = Join-Path $env:TEMP "ZeroHook-SystemScan-$stamp"
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
    [void][System.IO.Directory]::CreateDirectory($work)
    $winDir = "$env:SystemRoot".TrimEnd('\') + '\'

    # Services: all of them (names are not personal), with vendor and coverage
    $services = foreach ($svc in @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue)) {
        $exe = Get-CommandExePath $svc.PathName
        $vi = Get-FileVendorInfo $exe
        [PSCustomObject]@{
            Name = $svc.Name; DisplayName = $svc.DisplayName; StartMode = $svc.StartMode; State = $svc.State
            Company = "$($vi.CompanyName)".Trim(); Product = "$($vi.ProductName)".Trim(); Exe = Hide-Username $exe
            ZeroHookCovers = (Test-ZeroHookCoversService $svc.Name $svc.DisplayName) -or [bool](Get-OptionalCategoryKey -Kind "SVC" -Item $svc)
            ZeroHookOption = Get-ScanOptionLabel -Kind "SVC" -Item $svc
        }
    }
    $services | Sort-Object ZeroHookCovers, Company, Name | Export-Csv (Join-Path $work "services.csv") -NoTypeInformation -Encoding UTF8

    # Processes: one row per program outside the Windows folder, no command lines or PIDs
    $procRows = @{}
    foreach ($proc in @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)) {
        $path = "$($proc.ExecutablePath)"
        if ($path -and $path.StartsWith($winDir, [StringComparison]::OrdinalIgnoreCase)) { continue }
        $key = if ($path) { $path.ToLowerInvariant() } else { "name:" + "$($proc.Name)".ToLowerInvariant() }
        if (-not $procRows.ContainsKey($key)) {
            $vi = Get-FileVendorInfo $path
            $baseName = [IO.Path]::GetFileNameWithoutExtension("$($proc.Name)")
            $procRows[$key] = [PSCustomObject]@{
                Name = $proc.Name; Instances = 0; MemoryMB = 0.0
                Company = "$($vi.CompanyName)".Trim(); Product = "$($vi.ProductName)".Trim(); Description = "$($vi.FileDescription)".Trim()
                Path = Hide-Username $path
                ZeroHookCovers = ($LauncherProcesses -contains $baseName)
            }
        }
        $procRows[$key].Instances++
        $procRows[$key].MemoryMB = [math]::Round($procRows[$key].MemoryMB + ($proc.WorkingSetSize / 1MB), 1)
    }
    $procRows.Values | Sort-Object ZeroHookCovers, @{ Expression = "MemoryMB"; Descending = $true } | Export-Csv (Join-Path $work "processes.csv") -NoTypeInformation -Encoding UTF8

    # Scheduled tasks outside Windows' own folders
    $tasks = foreach ($t in @(Get-ScheduledTask -ErrorAction SilentlyContinue)) {
        # ZeroHook's own tasks (Auto-Run, or a user's "run without UAC prompt" task) are left out
        if ($t.TaskPath -like "\Microsoft\Windows\*" -or $t.TaskName -like "ZeroHook*") { continue }
        $full = "$($t.TaskPath)$($t.TaskName)"
        [PSCustomObject]@{
            Task = Hide-Username $full; State = "$($t.State)"
            Triggers = (@($t.Triggers | ForEach-Object { $_.CimClass.CimClassName -replace '^MSFT_Task|Trigger$' }) -join ',')
            Program = Hide-Username ((@($t.Actions | ForEach-Object { "$($_.Execute)" }) -join ' | '))
            ZeroHookCovers = ($full -match $StartupKeywordRegex) -or [bool](Get-OptionalCategoryKey -Kind "TASK" -Item $t)
            ZeroHookOption = Get-ScanOptionLabel -Kind "TASK" -Item $t
        }
    }
    $tasks | Sort-Object ZeroHookCovers, Task | Export-Csv (Join-Path $work "tasks.csv") -NoTypeInformation -Encoding UTF8

    # Startup entries: program path only, arguments left out
    $startup = [System.Collections.Generic.List[object]]::new()
    foreach ($loc in @(Get-EffectiveStartupLocations)) {
        if (-not (Test-Path $loc.Run)) { continue }
        $props = Get-ItemProperty -Path $loc.Run -ErrorAction SilentlyContinue
        foreach ($pr in @($props.PSObject.Properties)) {
            if ($pr.Name -in @("PSPath", "PSParentPath", "PSChildName", "PSDrive", "PSProvider")) { continue }
            $cmd = "$($pr.Value)"
            $exe = Get-CommandExePath $cmd
            [void]$startup.Add([PSCustomObject]@{
                Source = ($loc.Run -replace 'S-1-5-21-[\d-]+', '<user>'); Name = Hide-Username $pr.Name; Program = Hide-Username $exe
                ZeroHookCovers = ($pr.Name -match $StartupKeywordRegex -or $cmd -match $StartupKeywordRegex) -or
                    [bool](Get-OptionalCategoryKey -Kind "RUN" -Item ([PSCustomObject]@{ Name = $pr.Name; Command = $cmd }))
                ZeroHookOption = Get-ScanOptionLabel -Kind "RUN" -Item ([PSCustomObject]@{ Name = $pr.Name; Command = $cmd })
            })
        }
    }
    $wsh = $null
    try { $wsh = New-Object -ComObject WScript.Shell } catch { }
    foreach ($folder in @([Environment]::GetFolderPath("Startup"), [Environment]::GetFolderPath("CommonStartup"))) {
        if (-not $folder -or -not (Test-Path -LiteralPath $folder)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $folder -File -ErrorAction SilentlyContinue)) {
            if ($f.Name -ieq "desktop.ini") { continue }
            # Shortcuts: show the program they open
            $target = ""
            if ($wsh -and $f.Extension -ieq ".lnk") { try { $target = "$($wsh.CreateShortcut($f.FullName).TargetPath)" } catch { } }
            [void]$startup.Add([PSCustomObject]@{
                Source = "Startup folder"; Name = Hide-Username $f.Name; Program = Hide-Username $target
                ZeroHookCovers = ($f.Name -match $StartupKeywordRegex -or ($target -and $target -match $StartupKeywordRegex))
                ZeroHookOption = ""
            })
        }
    }
    $startup | Sort-Object ZeroHookCovers, Name | Export-Csv (Join-Path $work "startup.csv") -NoTypeInformation -Encoding UTF8

    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    @(
        "ZeroHook system scan for GS",
        "ZeroHook: $AppDisplayVersion",
        "Windows: $($os.Caption) build $($os.BuildNumber)",
        "Created: $(Get-Date -Format 'yyyy-MM-dd HH:mm')",
        "",
        "Contents: services, programs running outside the Windows folder, scheduled tasks and startup entries.",
        "ZeroHookCovers = True means ZeroHook already handles the item. ZeroHookOption names the checkbox that controls it, if any.",
        "Your Windows username and PC name are replaced with %USERNAME% and %COMPUTERNAME%.",
        "No command lines, documents, browser data, passwords or files from your folders are included.",
        "Nothing was uploaded; this zip only goes where you send it."
    ) | Out-File (Join-Path $work "README.txt") -Encoding UTF8

    $desktop = [Environment]::GetFolderPath("Desktop")
    if (-not $desktop -or -not (Test-Path -LiteralPath $desktop)) { $desktop = $env:USERPROFILE }
    $zip = Join-Path $desktop "ZeroHook-SystemScan-$stamp.zip"
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
    Compress-Archive -Path (Join-Path $work "*") -DestinationPath $zip -Force
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    Write-DiagnosticLog -Level "INFO" -Source "SYSTEMSCAN" -Message "System scan saved: $(Hide-Username $zip) | Services=$(@($services).Count) Programs=$($procRows.Count) Tasks=$(@($tasks).Count) Startup=$($startup.Count)" -ForceTrim
    return [PSCustomObject]@{
        Zip = $zip
        Services = @($services).Count; Programs = $procRows.Count; Tasks = @($tasks).Count; Startup = $startup.Count
    }
}

function Invoke-SystemScanForGS {
    $answer = Show-ZeroHookMessage -Title "Share System Scan" -Kind Question -Heading "Help GS improve ZeroHook's block lists." `
        -Text "This saves a zip on your Desktop listing your services, background programs, scheduled tasks and startup entries, and which of them ZeroHook already handles.`n`nYour username and PC name are hidden. No command lines, documents, browser data or passwords are included, and nothing is uploaded: send the zip to GS yourself (for example on Discord).`n`nCreate the scan now?" `
        -OkText "Yes" -CancelText "No"
    if (-not $answer) { return }
    Clear-Log "ACTIVITY LOG - SYSTEM SCAN FOR GS"
    Add-Log -Badge "[SYSTEM SCAN] " -Message "Collecting services, programs, tasks and startup entries..." -BadgeColor "Cyan"
    $Window.Cursor = [System.Windows.Input.Cursors]::Wait
    try { $r = Export-SystemScanForGS } finally { $Window.Cursor = $null }
    Add-Log -Badge "[SAVED] " -Message "$(Hide-Username $r.Zip)" -BadgeColor "Green" -NoScroll
    Add-Log -Message "$($r.Services) services, $($r.Programs) programs, $($r.Tasks) scheduled tasks, $($r.Startup) startup entries. Send this zip to GS. Thank you!" -MsgColor "Muted"
    Start-Process explorer.exe -ArgumentList "/select,`"$($r.Zip)`""
}

# --- UPDATER ---
function Set-UpdateLinkText {
    param([string]$Text, [string]$Color = "#60A5FA", [string]$Tip = "")
    if (-not $LnkUpdate) { return }
    $LnkUpdate.Inlines.Clear()
    [void]$LnkUpdate.Inlines.Add((New-Object System.Windows.Documents.Run($Text)))
    $LnkUpdate.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString($Color)
    if ($Tip) { $LnkUpdate.ToolTip = $Tip }
}

# Asks GitHub for the releases on a background thread, so the window never waits on the network
function Start-UpdateCheck {
    param([switch]$Manual)
    if ($Script:UpdateCheckPs) { return }
    $Script:UpdateCheckManual = [bool]$Manual
    Set-UpdateLinkText -Text "Checking for updates..." -Color "#9CA3AF"
    $url = "https://api.github.com/repos/$UpdateRepo/releases?per_page=20"
    $ps = [PowerShell]::Create()
    [void]$ps.AddScript({
        param($Url)
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $r = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop `
            -Headers @{ 'User-Agent' = 'ZeroHook-Updater'; 'Accept' = 'application/vnd.github+json' }
        [string]$r.Content
    }).AddArgument($url)
    $Script:UpdateCheckPs = $ps
    $Script:UpdateCheckHandle = $ps.BeginInvoke()
    $Script:UpdateCheckTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Script:UpdateCheckTimer.Interval = [TimeSpan]::FromMilliseconds(400)
    $Script:UpdateCheckTimer.Add_Tick({
        if (-not $Script:UpdateCheckHandle.IsCompleted) { return }
        $Script:UpdateCheckTimer.Stop()
        $json = $null; $err = $null
        try {
            $out = $Script:UpdateCheckPs.EndInvoke($Script:UpdateCheckHandle)
            $json = (@($out) | ForEach-Object { [string]$_ }) -join ""
            if ($Script:UpdateCheckPs.Streams.Error.Count -gt 0 -and -not $json) { $err = $Script:UpdateCheckPs.Streams.Error[0].ToString() }
        } catch {
            $err = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
        } finally {
            try { $Script:UpdateCheckPs.Dispose() } catch {}
            $Script:UpdateCheckPs = $null
        }
        try { Complete-UpdateCheck -Json $json -ErrorText $err } catch {
            [void](Write-DiagnosticError -Source "UPDATE" -Context "Process update check" -Target $UpdateRepo -ErrorRecord $_)
            Set-UpdateLinkText -Text "Check for updates"
        }
    })
    $Script:UpdateCheckTimer.Start()
}

function Complete-UpdateCheck {
    param([string]$Json, [string]$ErrorText)
    Save-ZeroHookSetting -Name 'LastUpdateCheckUtc' -Value ([DateTime]::UtcNow.ToString("o"))
    if (-not $Json) {
        Write-DiagnosticLog -Level "WARN" -Source "UPDATE" -Message "Update check failed: $ErrorText"
        Set-UpdateLinkText -Text "Check for updates"
        if ($Script:UpdateCheckManual) {
            [void](Show-ZeroHookMessage -Title "ZeroHook update" -Kind Warning -Heading "Could not reach GitHub" -Text "ZeroHook could not check for updates.`n`n$ErrorText")
        }
        return
    }
    $includePre = [bool](ConvertTo-ZeroHookVersion $AppDisplayVersion).Pre
    $best = Get-NewestZeroHookRelease -Json $Json
    $Script:AvailableUpdate = $best
    if (-not $best) {
        Write-DiagnosticLog -Level "INFO" -Source "UPDATE" -Message "Up to date (v$AppDisplayVersion, pre-releases $(if ($includePre) { 'included' } else { 'ignored' }))."
        Set-UpdateLinkText -Text "Check for updates" -Tip "You have the latest version (checked $(Get-Date -Format 'HH:mm'))"
        if ($Script:UpdateCheckManual) {
            [void](Show-ZeroHookMessage -Title "ZeroHook update" -Heading "You're up to date" -Text "You have the latest version of ZeroHook (v$AppDisplayVersion).")
        }
        return
    }
    $label = ([string]$best.tag_name).TrimStart('v', 'V', '.')
    Write-DiagnosticLog -Level "INFO" -Source "UPDATE" -Message "Update available: $($best.tag_name) (current v$AppDisplayVersion)." -ForceTrim
    Set-UpdateLinkText -Text "Update available: v$label" -Color "#4ADE80" -Tip "Click to see what's new and install it"
    Add-Log -Badge "[UPDATE] " -Message "ZeroHook v$label is available. Click 'Update available' at the top to install it." -BadgeColor "Green" -NoScroll
    if ($Script:UpdateCheckManual) { Invoke-InstallUpdate; return }
    if (Get-AutoInstallUpdates) {
        # Never install the same release automatically twice: if it did not change the version
        # (for example a build that still reports the old number), stop and leave it to the user
        $s = Read-ZeroHookSettings
        if ($s -and $s.PSObject.Properties['LastAutoInstalledTag'] -and [string]$s.LastAutoInstalledTag -eq [string]$best.tag_name) {
            Write-DiagnosticLog -Level "WARN" -Source "UPDATE" -Message "Skipped automatic install of $($best.tag_name): it was installed automatically before but the version did not change." -ForceTrim
            return
        }
        Invoke-InstallUpdate -Auto
    }
}

function Invoke-UpdateLinkClick {
    if ($Script:AvailableUpdate) { Invoke-InstallUpdate } else { Start-UpdateCheck -Manual }
}

# Downloads the release's ZeroHook.exe (or ZeroHook.ps1 when running as a script), checks it, swaps it in and restarts
function Invoke-InstallUpdate {
    # -Auto: installs without asking ("Install updates automatically" is ticked); failures go to the log, not a dialog
    param([switch]$Auto)
    $rel = $Script:AvailableUpdate
    if (-not $rel) { return }
    $label = ([string]$rel.tag_name).TrimStart('v', 'V', '.')
    # Release notes are Markdown: show them as plain text (no #, ** or backticks; list dashes become bullets)
    $notes = "$($rel.body)" -replace '\r', ''
    $notes = $notes -replace '(?m)^[ \t]{0,3}#{1,6}[ \t]*', '' -replace '\*\*|__|`', '' -replace '(?m)^[ \t]*[-*+][ \t]+', ("  " + [char]0x2022 + " ") -replace '\[([^\]]+)\]\([^)]+\)', '$1' -replace '\n{3,}', "`n`n"
    $notes = $notes.Trim()
    if ($notes.Length -gt 700) { $notes = $notes.Substring(0, 700).TrimEnd() + " ..." }
    if (-not $notes) { $notes = "(no release notes)" }
    $kind = if ($rel.prerelease) { "beta" } else { "release" }
    if ($Auto) {
        Add-Log -Badge "[UPDATE] " -Message "Installing ZeroHook v$label automatically. ZeroHook will restart in a moment..." -BadgeColor "Green"
    } else {
        $answer = Show-ZeroHookMessage -Title "ZeroHook update" -Kind Question -Heading "ZeroHook v$label ($kind) is available" `
            -Text "You have v$AppDisplayVersion.`n`nWhat's new:`n$notes`n`nZeroHook restarts after installing. Your blocks, exclusions and settings are kept." `
            -OkText "Install update" -CancelText "Not now"
        if (-not $answer) { return }
    }

    $hostInfo = Get-HostRuntimeInfo
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $headers = @{ 'User-Agent' = 'ZeroHook-Updater' }
    $Window.Cursor = [System.Windows.Input.Cursors]::Wait
    Set-UpdateLinkText -Text "Downloading v$label..." -Color "#9CA3AF"
    $newFile = $null
    try {
        $assets = @($rel.assets)
        if ($hostInfo.IsPortableExe) {
            $asset = @($assets | Where-Object { $_.name -ieq "ZeroHook.exe" }) + @($assets | Where-Object { $_.name -match '(?i)^ZeroHook.*\.exe$' }) | Select-Object -First 1
            if (-not $asset) { throw "Release $($rel.tag_name) has no ZeroHook.exe attached." }
            $exe = $hostInfo.ExePath
            $newFile = "$exe.update"
            Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $newFile -UseBasicParsing -TimeoutSec 120 -Headers $headers -ErrorAction Stop
            Test-UpdateDownload -Path $newFile -Asset $asset -Kind "EXE"
            $oldFile = "$exe.old"
            if (Test-Path -LiteralPath $oldFile) { Remove-Item -LiteralPath $oldFile -Force -ErrorAction Stop }
            # A running exe can be renamed but not overwritten: move it aside, put the new one in its place
            [System.IO.File]::Move($exe, $oldFile)
            try { [System.IO.File]::Move($newFile, $exe) } catch { [System.IO.File]::Move($oldFile, $exe); throw }
            Write-DiagnosticLog -Level "INFO" -Source "UPDATE" -Message "Installed $($rel.tag_name) over $(Hide-Username $exe); restarting." -ForceTrim
            Start-Process -FilePath $exe
        } elseif ($hostInfo.SourceScriptPath) {
            $asset = @($assets | Where-Object { $_.name -ieq "ZeroHook.ps1" }) | Select-Object -First 1
            $url = if ($asset) { $asset.browser_download_url } else { "https://raw.githubusercontent.com/$UpdateRepo/$($rel.tag_name)/ZeroHook.ps1" }
            $newFile = Join-Path $env:TEMP "ZeroHook-update-$([guid]::NewGuid().ToString('N')).ps1"
            Invoke-WebRequest -Uri $url -OutFile $newFile -UseBasicParsing -TimeoutSec 120 -Headers $headers -ErrorAction Stop
            Test-UpdateDownload -Path $newFile -Asset $asset -Kind "PS1"
            $target = $hostInfo.SourceScriptPath
            Copy-Item -LiteralPath $target -Destination "$target.bak" -Force
            Copy-Item -LiteralPath $newFile -Destination $target -Force
            Remove-Item -LiteralPath $newFile -Force -ErrorAction SilentlyContinue
            Write-DiagnosticLog -Level "INFO" -Source "UPDATE" -Message "Installed $($rel.tag_name) over $(Hide-Username $target); restarting." -ForceTrim
            Start-Process -FilePath $hostInfo.ExePath -ArgumentList @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$target`"")
        } else {
            if (-not $Auto) { Start-Process "https://github.com/$UpdateRepo/releases" }
            throw "This copy of ZeroHook was started without a file on disk. Run the Quick Start command again, or download ZeroHook.exe from the Releases page that just opened."
        }
        # Remembered only once the new version is in place, so a failed download is retried next time
        if ($Auto) { Save-ZeroHookSetting -Name 'LastAutoInstalledTag' -Value ([string]$rel.tag_name) }
        $Window.Close()
    } catch {
        $errCtx = Write-DiagnosticError -Source "UPDATE" -Context "Install update" -Target ([string]$rel.tag_name) -ErrorRecord $_ -ForceTrim
        foreach ($leftover in @($newFile)) { if ($leftover -and (Test-Path -LiteralPath $leftover)) { Remove-Item -LiteralPath $leftover -Force -ErrorAction SilentlyContinue } }
        Set-UpdateLinkText -Text "Update available: v$label" -Color "#4ADE80"
        if ($Auto) {
            Add-Log -Badge "[UPDATE FAILED] " -Message "v$label could not be installed automatically; nothing was changed. Click 'Update available' at the top to try again. ($errCtx)" -BadgeColor "Red" -MsgColor "Red" -NoDiag
        } else {
            [void](Show-ZeroHookMessage -Title "ZeroHook update" -Kind Warning -Heading "The update could not be installed" -Text "Nothing was changed.`n`n$errCtx")
        }
    } finally {
        $Window.Cursor = $null
    }
}

# Installing automatically needs the check on start, so that box is greyed out while checking is off
function Update-AutoUpdateCheckboxState {
    $ChkAutoUpdate.IsEnabled = [bool]$ChkCheckUpdates.IsChecked
    $ChkAutoUpdate.Opacity = if ($ChkAutoUpdate.IsEnabled) { 1.0 } else { 0.5 }
}

function Invoke-ToggleCheckForUpdates {
    $enabled = [bool]$ChkCheckUpdates.IsChecked
    Save-ZeroHookSetting -Name 'CheckForUpdates' -Value $enabled
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Check for updates on start set to $enabled." -ForceTrim
    Update-AutoUpdateCheckboxState
    if ($enabled) {
        Add-Log -Badge "[SETTING] " -Message "ZeroHook will check GitHub for a newer version when it opens." -BadgeColor "Cyan"
    } else {
        Add-Log -Badge "[SETTING] " -Message "ZeroHook will not contact GitHub on its own. Click 'Check for updates' at the top whenever you want to check." -BadgeColor "Cyan"
    }
}

function Invoke-ToggleAutoInstallUpdates {
    $enabled = [bool]$ChkAutoUpdate.IsChecked
    Save-ZeroHookSetting -Name 'AutoInstallUpdates' -Value $enabled
    Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "Install updates automatically set to $enabled." -ForceTrim
    if ($enabled) {
        Add-Log -Badge "[SETTING] " -Message "Updates will install automatically when ZeroHook opens. ZeroHook restarts by itself when one is installed. Auto-Run also updates its own copy at sign-in, so new blocks apply even if you don't open ZeroHook." -BadgeColor "Cyan"
    } else {
        Add-Log -Badge "[SETTING] " -Message "ZeroHook will ask before installing updates." -BadgeColor "Cyan"
    }
}

# Checks on start at most every $UpdateCheckHours hours (every start when updates install automatically);
# leftovers from the last update are cleaned up
function Invoke-StartupUpdateCheck {
    try {
        $hostInfo = Get-HostRuntimeInfo
        if ($hostInfo.IsPortableExe -and (Test-Path -LiteralPath "$($hostInfo.ExePath).old")) {
            Remove-Item -LiteralPath "$($hostInfo.ExePath).old" -Force -ErrorAction SilentlyContinue
        }
        if (-not (Get-CheckForUpdates)) {
            Write-DiagnosticLog -Level "DEBUG" -Source "UPDATE" -Message "Check for updates on start is off; not contacting GitHub."
            return
        }
        $s = Read-ZeroHookSettings
        if (-not (Get-AutoInstallUpdates) -and $s -and $s.PSObject.Properties['LastUpdateCheckUtc']) {
            $last = [DateTime]::MinValue
            if ([DateTime]::TryParse([string]$s.LastUpdateCheckUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$last) -and
                ([DateTime]::UtcNow - $last.ToUniversalTime()).TotalHours -lt $UpdateCheckHours) { return }
        }
        Start-UpdateCheck
    } catch {
        [void](Write-DiagnosticError -Source "UPDATE" -Context "Startup update check" -Target $UpdateRepo -ErrorRecord $_)
    }
}

# Patch notes window, opened from the small button in the bottom-right corner (never on its own)
function Show-PatchNotesWindow {
    [xml]$PnXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Patch notes - ZeroHook"
        Height="640" Width="720" MinHeight="400" MinWidth="520"
        WindowStartupLocation="CenterOwner"
        Background="#131316" Foreground="#E4E4E7"
        FontFamily="Segoe UI" UseLayoutRounding="True">
    <Window.Resources>
$ThemeResources
    </Window.Resources>
    <Grid Margin="16">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <StackPanel Grid.Row="0" Margin="0,0,0,10">
            <TextBlock Text="What's new in ZeroHook" FontSize="17" FontWeight="Bold" Foreground="#FFFFFF"/>
            <TextBlock x:Name="TxtPnSub" FontSize="12" Foreground="{StaticResource Muted}" Margin="0,3,0,0"/>
        </StackPanel>
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto">
            <StackPanel x:Name="PnPanel" Margin="0,0,8,0"/>
        </ScrollViewer>
        <DockPanel Grid.Row="2" Margin="0,10,0,0">
            <Button x:Name="BtnPnClose" DockPanel.Dock="Right" Content="Close" Padding="22,4"/>
            <TextBlock/>
        </DockPanel>
    </Grid>
</Window>
"@
    $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $PnXaml))
    $win.Owner = $Window
    Enable-DarkTitleBar $win
    if ($ZeroHookLogo) { $win.Icon = $ZeroHookLogo }
    $panel = $win.FindName("PnPanel")
    $win.FindName("TxtPnSub").Text = "You have v$AppDisplayVersion."
    $bc = [System.Windows.Media.BrushConverter]::new()
    $sectionColors = @{ "New" = "#4ADE80"; "Improved" = "#38BDF8"; "Fixed" = "#FBBF24" }
    $bullet = [string][char]0x2022
    foreach ($pn in $PatchNotes) {
        $head = New-Object System.Windows.Controls.TextBlock
        $head.Text = "v$($pn.Version)  -  $($pn.Date)"
        $head.FontSize = 15; $head.FontWeight = [System.Windows.FontWeights]::Bold
        $head.Foreground = $bc.ConvertFromString("#FFFFFF"); $head.Margin = [System.Windows.Thickness]::new(0, 4, 0, 4)
        [void]$panel.Children.Add($head)
        foreach ($section in $pn.Sections.Keys) {
            $st = New-Object System.Windows.Controls.TextBlock
            $st.Text = $section.ToUpperInvariant()
            $st.FontSize = 11; $st.FontWeight = [System.Windows.FontWeights]::SemiBold
            $color = if ($sectionColors.ContainsKey($section)) { $sectionColors[$section] } else { "#9CA3AF" }
            $st.Foreground = $bc.ConvertFromString($color); $st.Margin = [System.Windows.Thickness]::new(0, 10, 0, 4)
            [void]$panel.Children.Add($st)
            foreach ($line in @($pn.Sections[$section])) {
                $tb = New-Object System.Windows.Controls.TextBlock
                $tb.Text = "$bullet  $line"
                $tb.TextWrapping = [System.Windows.TextWrapping]::Wrap
                $tb.FontSize = 12.5; $tb.Foreground = $bc.ConvertFromString("#D4D4D8")
                $tb.Margin = [System.Windows.Thickness]::new(6, 2, 0, 2)
                [void]$panel.Children.Add($tb)
            }
        }
        $sep = New-Object System.Windows.Controls.Border
        $sep.Height = 1; $sep.Background = $bc.ConvertFromString("#2C2C33"); $sep.Margin = [System.Windows.Thickness]::new(0, 14, 0, 6)
        [void]$panel.Children.Add($sep)
    }
    $win.FindName("BtnPnClose").Add_Click({ $win.Close() }.GetNewClosure())
    [void]$win.ShowDialog()
}

# Programs the user hid in the Windows Errors window (lower-case exe names)
function Get-HiddenProblemApps {
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['HiddenProblemApps']) { return @($s.HiddenProblemApps | Where-Object { $_ } | ForEach-Object { "$_".ToLowerInvariant() }) }
    return @()
}

function Set-HiddenProblemApps {
    param([string[]]$Apps)
    $clean = @($Apps | Where-Object { $_ } | Sort-Object -Unique)
    Save-ZeroHookSetting -Name "HiddenProblemApps" -Value $clean
    Write-DiagnosticLog -Level "INFO" -Source "EVENTS" -Message "Hidden apps in Windows Errors: $(if ($clean.Count) { $clean -join ', ' } else { 'none' })."
}

# Only program problems can be hidden; blue screens, driver and hardware errors always show
function Test-ProblemEventHideable {
    param($Problem)
    return [bool]($Problem.App -and ($Problem.Kind -in @("Crash", "Hang", "DotNet")))
}

function Test-ProblemEventHidden {
    param($Problem, [string[]]$HiddenApps)
    return [bool]((Test-ProblemEventHideable $Problem) -and (@($HiddenApps) -contains $Problem.App.ToLowerInvariant()))
}

# When the Windows Errors window was last opened (UTC), or $null the first time
function Get-ErrorsLastSeenUtc {
    $s = Read-ZeroHookSettings
    if (-not ($s -and $s.PSObject.Properties['ErrorsLastSeenUtc'])) { return $null }
    $v = $s.ErrorsLastSeenUtc
    if ($v -is [DateTime]) { return $v.ToUniversalTime() }
    try { return [DateTime]::Parse("$v", [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime() } catch { return $null }
}

function Show-WindowsErrorsWindow {
    [xml]$EvXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Windows Errors - ZeroHook"
        Height="760" Width="920" MinHeight="480" MinWidth="700"
        WindowStartupLocation="CenterOwner"
        Background="#131316" Foreground="#E4E4E7"
        FontFamily="Segoe UI" UseLayoutRounding="True">
    <Window.Resources>
$ThemeResources
    </Window.Resources>
    <Grid Margin="16">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <DockPanel Grid.Row="0" Margin="0,0,0,12" LastChildFill="True">
            <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Top">
                <ComboBox x:Name="CmbEvType" Width="170" Margin="0,0,8,0"/>
                <ComboBox x:Name="CmbEvRange" Width="130"/>
            </StackPanel>
            <StackPanel>
                <TextBlock Text="Crashes, freezes and driver errors" FontSize="17" FontWeight="Bold" Foreground="#FFFFFF"/>
                <TextBlock x:Name="TxtEvSummary" FontSize="12" Foreground="{StaticResource Muted}" Margin="0,3,12,0" TextWrapping="Wrap"/>
                <WrapPanel x:Name="EvChips" Margin="0,8,0,0"/>
            </StackPanel>
        </DockPanel>
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto">
            <StackPanel x:Name="EvPanel"/>
        </ScrollViewer>
        <DockPanel Grid.Row="2" Margin="0,10,0,0">
            <Button x:Name="BtnEvClose" DockPanel.Dock="Right" Content="Close" Padding="22,4"/>
            <Button x:Name="BtnEvRefresh" DockPanel.Dock="Right" Content="Refresh" Margin="0,0,8,0" Padding="18,4"/>
            <Button x:Name="BtnEvCopyAll" DockPanel.Dock="Right" Content="Copy All" Margin="0,0,8,0" Padding="18,4"/>
            <Button x:Name="BtnEvOpenViewer" DockPanel.Dock="Right" Content="Open Event Viewer" Margin="0,0,8,0" Padding="18,4"/>
            <TextBlock Text="Read from Windows Event Viewer. ZeroHook only reads these logs; it never clears or changes them." FontSize="11.5"
                       Foreground="{StaticResource Muted}" VerticalAlignment="Center" TextWrapping="Wrap" Margin="0,0,12,0"/>
        </DockPanel>
    </Grid>
</Window>
"@
    $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $EvXaml))
    $win.Owner = $Window
    Enable-DarkTitleBar $win
    if ($ZeroHookLogo) { $win.Icon = $ZeroHookLogo }
    $evPanel = $win.FindName("EvPanel")
    $evSummary = $win.FindName("TxtEvSummary")
    $cmbRange = $win.FindName("CmbEvRange")
    $cmbType = $win.FindName("CmbEvType")
    $rangeDays = @(1, 7, 30)
    foreach ($r in @("Last 24 hours", "Last 7 days", "Last 30 days")) { [void]$cmbRange.Items.Add($r) }
    $typeGroups = @("", "Programs", "Graphics", "System")
    foreach ($t in @("Everything", "Programs and games", "Graphics driver", "PC crashes and hardware")) { [void]$cmbType.Items.Add($t) }
    $cmbRange.SelectedIndex = 1
    $cmbType.SelectedIndex = 0
    $Script:EvVisibleGroups = @()
    $evChips = $win.FindName("EvChips")
    $conv = [System.Windows.Media.BrushConverter]::new()
    # Type chip the user clicked ("" = all types), and whether hidden apps are shown
    $Script:EvKindFilter = ""
    $Script:EvShowHidden = $false
    # Problems newer than the last time this window was opened get a NEW badge
    $lastSeen = Get-ErrorsLastSeenUtc
    try { Save-ZeroHookSetting -Name "ErrorsLastSeenUtc" -Value ([DateTime]::UtcNow.ToString("o")) }
    catch { Write-DiagnosticSkip -Source "EVENTS" -Context "Save when Windows Errors was opened" -Target "settings" -ErrorRecord $_ }
    $kindLabel = {
        param([string]$Kind, [int]$Count)
        $label = switch ($Kind) { "Crash" { "crash" } "Hang" { "freeze" } "DotNet" { ".NET crash" } "GpuReset" { "GPU driver reset" } "GpuError" { "GPU driver error" } "BlueScreen" { "blue screen" } "Restart" { "bad shutdown" } default { "hardware error" } }
        if ($Count -ne 1) { $label = if ($label.EndsWith("crash")) { "$($label)es" } else { "$($label)s" } }
        "$Count $label"
    }

    $render = {
        param([switch]$Force)
        if ($Force) { $Script:ModLogCache = @{}; $Script:XboxContentCache = @{} }
        $days = $rangeDays[[Math]::Max(0, $cmbRange.SelectedIndex)]
        $groupFilter = $typeGroups[[Math]::Max(0, $cmbType.SelectedIndex)]
        $win.Cursor = [System.Windows.Input.Cursors]::Wait
        try { $items = @(Get-RecentProblemEvents -Days $days -Force:$Force) } finally { $win.Cursor = $null }
        if ($groupFilter) { $items = @($items | Where-Object { $ProblemKindInfo[$_.Kind].Group -eq $groupFilter }) }

        # Apps the user chose to hide
        $hiddenApps = @(Get-HiddenProblemApps)
        $hiddenItems = @($items | Where-Object { Test-ProblemEventHidden -Problem $_ -HiddenApps $hiddenApps })
        if (-not $Script:EvShowHidden) { $items = @($items | Where-Object { -not (Test-ProblemEventHidden -Problem $_ -HiddenApps $hiddenApps) }) }

        # Type chips: counts of what is shown, click one to show only that type
        $kindCounts = @($items | Group-Object Kind | Sort-Object Count -Descending)
        if ($Script:EvKindFilter -and -not (@($kindCounts | Where-Object { $_.Name -eq $Script:EvKindFilter }).Count)) { $Script:EvKindFilter = "" }
        $evChips.Children.Clear()
        foreach ($kc in $kindCounts) {
            $ki = $ProblemKindInfo[$kc.Name]
            $active = ($Script:EvKindFilter -eq $kc.Name)
            $chip = New-Object System.Windows.Controls.Button
            $chip.Content = & $kindLabel $kc.Name $kc.Count
            $chip.Tag = $kc.Name
            $chip.FontSize = 11.5
            $chip.Padding = [System.Windows.Thickness]::new(10, 2, 10, 2)
            $chip.Margin = [System.Windows.Thickness]::new(0, 0, 6, 6)
            $chip.Foreground = $conv.ConvertFromString($ki.Fg)
            if ($active) {
                $chip.Background = $conv.ConvertFromString($ki.Bg)
                $chip.BorderBrush = $conv.ConvertFromString($ki.Fg)
                $chip.FontWeight = [System.Windows.FontWeights]::SemiBold
                $chip.ToolTip = "Showing only these. Click again to show everything."
            } else {
                $chip.ToolTip = "Show only these"
            }
            $chip.Add_Click({
                param($sender, $eventArgs)
                Invoke-UiAction "Windows errors: type chip" {
                    $Script:EvKindFilter = if ($Script:EvKindFilter -eq [string]$sender.Tag) { "" } else { [string]$sender.Tag }
                    & $render
                }
            })
            [void]$evChips.Children.Add($chip)
        }
        if ($hiddenItems.Count) {
            $hiddenAppCount = @($hiddenItems | ForEach-Object { $_.App.ToLowerInvariant() } | Sort-Object -Unique).Count
            $btnHidden = New-Object System.Windows.Controls.Button
            $btnHidden.Content = if ($Script:EvShowHidden) { "Stop showing hidden ($($hiddenItems.Count))" } else { "Show hidden ($($hiddenItems.Count))" }
            $btnHidden.FontSize = 11.5
            $btnHidden.Padding = [System.Windows.Thickness]::new(10, 2, 10, 2)
            $btnHidden.Margin = [System.Windows.Thickness]::new(0, 0, 6, 6)
            $btnHidden.Foreground = $conv.ConvertFromString("#9CA3AF")
            $btnHidden.ToolTip = "$($hiddenItems.Count) problem$(if ($hiddenItems.Count -ne 1) { 's' }) from $hiddenAppCount app$(if ($hiddenAppCount -ne 1) { 's' }) you chose to hide"
            $btnHidden.Add_Click({
                Invoke-UiAction "Windows errors: show hidden" {
                    $Script:EvShowHidden = -not $Script:EvShowHidden
                    & $render
                }
            })
            [void]$evChips.Children.Add($btnHidden)
        }
        $evChips.Visibility = if ($evChips.Children.Count) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }

        $listItems = if ($Script:EvKindFilter) { @($items | Where-Object { $_.Kind -eq $Script:EvKindFilter }) } else { $items }
        $groups = @(Group-ProblemEvents $listItems)
        $Script:EvVisibleGroups = $groups
        $evPanel.Children.Clear()

        $rangeText = ([string]$cmbRange.SelectedItem).ToLowerInvariant()
        if ($items.Count -eq 0) {
            $evSummary.Text = if ($hiddenItems.Count) { "Nothing to show in the $rangeText, apart from apps you chose to hide." } else { "Nothing found in the $rangeText." }
            $body = Add-UiCard -Panel $evPanel -Title "No crashes, freezes or driver errors" -Pill (New-UiPill "ALL CLEAR" "#14351F" $BrushGreen 96)
            [void]$body.Children.Add((New-UiText -Text "Windows hasn't recorded any problems of this kind in the $rangeText." -Margin "0,3,0,0"))
            return
        }
        $newCount = if ($lastSeen) { @($items | Where-Object { $_.Time.ToUniversalTime() -gt $lastSeen }).Count } else { 0 }
        $evSummary.Text = "$($items.Count) problem$(if ($items.Count -ne 1) { 's' }) in the $($rangeText)$(if ($newCount) { ", $newCount new since you last looked" }). Click a type to show only that. Repeats of the same problem are grouped."

        foreach ($g in $groups) {
            $e = $g.Latest
            $ki = $ProblemKindInfo[$e.Kind]
            $body = Add-UiCard -Panel $evPanel -Title $e.Title -Pill (New-UiPill $ki.Pill $ki.Bg $ki.Fg 104)
            $isHidden = Test-ProblemEventHidden -Problem $e -HiddenApps $hiddenApps
            if ($isHidden) { $body.Parent.Opacity = 0.6 }
            if ($lastSeen -and $e.Time.ToUniversalTime() -gt $lastSeen) {
                # Next to the type pill, in the card's title row
                $newPill = New-UiPill "NEW" "#14351F" $BrushGreen 46
                $newPill.Margin = [System.Windows.Thickness]::new(0, 0, 8, 0)
                [System.Windows.Controls.DockPanel]::SetDock($newPill, [System.Windows.Controls.Dock]::Right)
                $body.Children[0].Children.Insert(1, $newPill)
            }
            $whenText = "$($e.Time.ToString('ddd d MMM, HH:mm')) ($(Format-RelativeTime $e.Time))"
            if ($g.Count -gt 1) { $whenText += "  -  happened $($g.Count) times since $($g.First.ToString('d MMM HH:mm'))" }
            if ($isHidden) { $whenText += "  -  hidden" }
            [void]$body.Children.Add((New-UiText -Text $whenText -Color "#9CA3AF" -Size 11.5))
            [void]$body.Children.Add((New-UiText -Text $e.Explain -Margin "0,5,0,0"))
            if ($e.Hint) { [void]$body.Children.Add((New-UiText -Text $e.Hint.Text -Color $e.Hint.Color -Margin "0,5,0,0")) }

            # Logs from mod tools in the game's folder (ReLimiter, UE4SS, ReShade) for this game session
            $modLogs = @(Get-ModLogsForProblem $e)
            if ($modLogs.Count) {
                $modBox = New-Object System.Windows.Controls.Border
                $modBox.Background = $conv.ConvertFromString("#17171B")
                $modBox.BorderBrush = $conv.ConvertFromString("#2C2C33")
                $modBox.BorderThickness = New-Object System.Windows.Thickness(1)
                $modBox.CornerRadius = New-Object System.Windows.CornerRadius(6)
                $modBox.Padding = New-Object System.Windows.Thickness(10, 7, 10, 8)
                $modBox.Margin = New-Object System.Windows.Thickness(0, 8, 0, 0)
                $modStack = New-Object System.Windows.Controls.StackPanel
                [void]$modStack.Children.Add((New-UiText -Text "Mod logs from the game's folder" -Color "#FFFFFF" -Size 12 -Bold))
                foreach ($ml in $modLogs) {
                    $head = New-Object System.Windows.Controls.DockPanel
                    $head.Margin = New-Object System.Windows.Thickness(0, 7, 0, 0)
                    $btnOpen = New-Object System.Windows.Controls.Button
                    $btnOpen.Content = "Show file"
                    $btnOpen.FontSize = 11
                    $btnOpen.Padding = New-Object System.Windows.Thickness(8, 1, 8, 1)
                    $btnOpen.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
                    $btnOpen.ToolTip = "Show $([IO.Path]::GetFileName($ml.File)) in File Explorer"
                    $btnOpen.Tag = $ml.File
                    $btnOpen.Add_Click({
                        param($sender, $eventArgs)
                        Invoke-UiAction "Windows errors: show mod log" {
                            Start-Process -FilePath "explorer.exe" -ArgumentList "/select,`"$([string]$sender.Tag)`"" | Out-Null
                        }
                    })
                    [System.Windows.Controls.DockPanel]::SetDock($btnOpen, [System.Windows.Controls.Dock]::Right)
                    # A crash dump without its log has its own Show dump button below
                    if ($ml.File -ne $ml.Dump) { [void]$head.Children.Add($btnOpen) }
                    $headText = New-UiText -Text "$($ml.Tool)$(if ($ml.Version) { " $($ml.Version)" })  -  $($ml.Match)" -Color $BrushCyan -Size 12 -Bold
                    $headText.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
                    [void]$head.Children.Add($headText)
                    [void]$modStack.Children.Add($head)
                    foreach ($n in $ml.Notes) { [void]$modStack.Children.Add((New-UiText -Text $n -Color "#9CA3AF" -Size 11.5 -Margin "0,2,0,0")) }
                    if ($ml.Lines.Count) {
                        [void]$modStack.Children.Add((New-UiText -Text ($ml.Lines -join "`n") -Color $BrushYellow -Size 11 -Mono -Margin "0,4,0,0"))
                    } elseif ($ml.NoLog) {
                        # Nothing was read, so say nothing about warnings
                    } else {
                        [void]$modStack.Children.Add((New-UiText -Text "No warnings or errors in this log." -Color "#9CA3AF" -Size 11.5 -Margin "0,2,0,0"))
                    }
                    if ($ml.Dump) {
                        $dumpRow = New-Object System.Windows.Controls.DockPanel
                        $dumpRow.Margin = New-Object System.Windows.Thickness(0, 5, 0, 0)
                        $btnDump = New-Object System.Windows.Controls.Button
                        $btnDump.Content = "Show dump"
                        $btnDump.FontSize = 11
                        $btnDump.Padding = New-Object System.Windows.Thickness(8, 1, 8, 1)
                        $btnDump.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
                        $btnDump.Tag = $ml.Dump
                        $btnDump.Add_Click({
                            param($sender, $eventArgs)
                            Invoke-UiAction "Windows errors: show crash dump" {
                                Start-Process -FilePath "explorer.exe" -ArgumentList "/select,`"$([string]$sender.Tag)`"" | Out-Null
                            }
                        })
                        [System.Windows.Controls.DockPanel]::SetDock($btnDump, [System.Windows.Controls.Dock]::Right)
                        [void]$dumpRow.Children.Add($btnDump)
                        $dumpText = New-UiText -Text "UE4SS saved a crash dump at the moment of the crash: $([IO.Path]::GetFileName($ml.Dump)) ($([Math]::Round($ml.DumpBytes / 1MB)) MB). Send it to the mod's author if you report the crash." -Color $BrushRed -Size 11.5
                        $dumpText.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
                        $dumpText.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0)
                        [void]$dumpRow.Children.Add($dumpText)
                        [void]$modStack.Children.Add($dumpRow)
                    }
                }
                $modBox.Child = $modStack
                [void]$body.Children.Add($modBox)
            }

            $detailBox = New-UiText -Text (($e.Details -join "`n") + "`n`n" + $e.Raw) -Color "#9CA3AF" -Size 11 -Mono -Margin "0,8,0,0"
            $detailBox.Visibility = [System.Windows.Visibility]::Collapsed
            $buttons = New-Object System.Windows.Controls.StackPanel
            $buttons.Orientation = [System.Windows.Controls.Orientation]::Horizontal
            $buttons.Margin = New-Object System.Windows.Thickness(0, 8, 0, 0)
            $btnDetails = New-Object System.Windows.Controls.Button
            $btnDetails.Content = "Show details"
            $btnDetails.Padding = New-Object System.Windows.Thickness(12, 2, 12, 2)
            $btnDetails.Tag = $detailBox
            $btnDetails.Add_Click({
                param($sender, $eventArgs)
                $box = $sender.Tag
                if ($box.Visibility -eq [System.Windows.Visibility]::Visible) {
                    $box.Visibility = [System.Windows.Visibility]::Collapsed; $sender.Content = "Show details"
                } else {
                    $box.Visibility = [System.Windows.Visibility]::Visible; $sender.Content = "Hide details"
                }
            })
            $btnCopy = New-Object System.Windows.Controls.Button
            $btnCopy.Content = "Copy"
            $btnCopy.Padding = New-Object System.Windows.Thickness(12, 2, 12, 2)
            $btnCopy.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
            $btnCopy.Tag = ((Format-ProblemEventsText -Groups @($g)) -join "`r`n") + "`r`n`r`n" + $e.Raw
            $btnCopy.Add_Click({
                param($sender, $eventArgs)
                try { [System.Windows.Clipboard]::SetText([string]$sender.Tag); $sender.Content = "Copied" } catch { $sender.Content = "Copy failed" }
            })
            [void]$buttons.Children.Add($btnDetails)
            [void]$buttons.Children.Add($btnCopy)
            # Details and Copy on the left, the small Hide / Unhide button on the right
            $btnRow = New-Object System.Windows.Controls.DockPanel
            $btnRow.LastChildFill = $false
            $btnRow.Margin = $buttons.Margin
            $buttons.Margin = New-Object System.Windows.Thickness(0)
            # Hide / unhide every problem from this program
            if (Test-ProblemEventHideable $e) {
                $appName = Get-FriendlyProgramName $e.App ''
                $btnHide = New-Object System.Windows.Controls.Button
                $btnHide.Content = if ($isHidden) { "Unhide this app" } else { "Hide this app" }
                $btnHide.FontSize = 11
                $btnHide.Padding = New-Object System.Windows.Thickness(8, 1, 8, 1)
                $btnHide.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
                $btnHide.Foreground = $conv.ConvertFromString("#9CA3AF")
                $btnHide.ToolTip = if ($isHidden) { "Show problems from $appName again" } else { "Stop showing problems from $appName. 'Show hidden' at the top brings them back." }
                $btnHide.Tag = $e.App.ToLowerInvariant()
                $btnHide.Add_Click({
                    param($sender, $eventArgs)
                    Invoke-UiAction "Windows errors: hide or unhide app" {
                        $key = [string]$sender.Tag
                        $list = @(Get-HiddenProblemApps)
                        $list = if ($list -contains $key) { @($list | Where-Object { $_ -ne $key }) } else { @($list + $key) }
                        Set-HiddenProblemApps -Apps $list
                        & $render
                    }
                })
                [System.Windows.Controls.DockPanel]::SetDock($btnHide, [System.Windows.Controls.Dock]::Right)
                [void]$btnRow.Children.Add($btnHide)
            }
            [System.Windows.Controls.DockPanel]::SetDock($buttons, [System.Windows.Controls.Dock]::Left)
            [void]$btnRow.Children.Add($buttons)
            [void]$body.Children.Add($btnRow)
            [void]$body.Children.Add($detailBox)
        }
    }

    $cmbRange.Add_SelectionChanged({ Invoke-UiAction "Windows errors: change range" { & $render } })
    $cmbType.Add_SelectionChanged({ Invoke-UiAction "Windows errors: change type" { & $render } })
    $win.FindName("BtnEvRefresh").Add_Click({ Invoke-UiAction "Windows errors: refresh" { & $render -Force } })
    $win.FindName("BtnEvCopyAll").Add_Click({
        Invoke-UiAction "Windows errors: copy all" {
            $text = (Format-ProblemEventsText -Groups $Script:EvVisibleGroups) -join "`r`n"
            if (-not $text) { $text = "No crashes, freezes or driver errors found." }
            [System.Windows.Clipboard]::SetText($text)
        }
    })
    $win.FindName("BtnEvOpenViewer").Add_Click({ Invoke-UiAction "Open Event Viewer" { Start-Process "eventvwr.msc" } })
    $win.FindName("BtnEvClose").Add_Click({ $win.Close() })

    & $render
    Write-DiagnosticLog -Level "INFO" -Source "EVENTS" -Message "Opened Windows Errors window."
    $win.ShowDialog() | Out-Null
}

function Show-OverlayStatusWindow {
    [xml]$StatusXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Overlay status - ZeroHook"
        Height="720" Width="900" MinHeight="460" MinWidth="680"
        WindowStartupLocation="CenterOwner"
        Background="#131316" Foreground="#E4E4E7"
        FontFamily="Segoe UI" UseLayoutRounding="True">
    <Window.Resources>
$ThemeResources
    </Window.Resources>
    <Grid Margin="16">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <StackPanel Grid.Row="0" Margin="0,0,0,12">
            <TextBlock Text="Overlay DLL status" FontSize="17" FontWeight="Bold" Foreground="#FFFFFF"/>
            <TextBlock x:Name="TxtStatusSummary" FontSize="12" Foreground="{StaticResource Muted}" Margin="0,3,0,0" TextWrapping="Wrap"/>
        </StackPanel>
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto">
            <StackPanel x:Name="StatusPanel"/>
        </ScrollViewer>
        <DockPanel Grid.Row="2" Margin="0,10,0,0">
            <Button x:Name="BtnStatusClose" DockPanel.Dock="Right" Content="Close" Padding="22,4"/>
            <Button x:Name="BtnStatusRescan" DockPanel.Dock="Right" Content="Rescan" Margin="0,0,8,0" Padding="18,4"/>
            <TextBlock Text="Apps usually ship only some of the listed names, so a few 'Not found' files are normal." FontSize="11.5"
                       Foreground="{StaticResource Muted}" VerticalAlignment="Center" TextWrapping="Wrap" Margin="0,0,12,0"/>
        </DockPanel>
    </Grid>
</Window>
"@
    $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $StatusXaml))
    $win.Owner = $Window
    Enable-DarkTitleBar $win
    if ($ZeroHookLogo) { $win.Icon = $ZeroHookLogo }
    $statusPanel = $win.FindName("StatusPanel")
    $statusSummary = $win.FindName("TxtStatusSummary")

    if ($Script:ScanData.Count -eq 0 -or ([DateTime]::UtcNow - $Script:ScanData.Time).TotalSeconds -gt 30) {
        Update-Dashboard -Filter "NONE"
    }
    Update-OverlayStatusPanel -Panel $statusPanel -Summary $statusSummary

    $win.FindName("BtnStatusRescan").Add_Click({
        Update-Dashboard -Filter "NONE"
        Update-OverlayStatusPanel -Panel $statusPanel -Summary $statusSummary
    })
    $win.FindName("BtnStatusClose").Add_Click({ $win.Close() })
    $win.ShowDialog() | Out-Null
}

function Invoke-RestoreTargets {
    param([object[]]$Targets, [string]$FailBadge = "FAILED RESTORE")
    Set-UiProgressTotal @($Targets).Count
    $done = 0
    foreach ($t in $Targets) {
        Step-UiProgress -Text (Get-ProgressLabel $t.Kind -Restore) -Done $done
        $done++
        try {
            if (Set-TargetRestored -Target $t) {
                Add-Log -Badge "[$($RestoreBadges[$t.Kind])][$($t.App)] " -Message $t.LogName -BadgeColor "Green" -NoScroll
            } else {
                Add-Log -Badge "[ALREADY DEFAULT][$($t.App)] " -Message $t.LogName -BadgeColor "Cyan" -NoScroll
            }
        } catch {
            $errCtx = Write-DiagnosticError -Source "RESTORE" -Context "Restore $($t.Kind)" -Target $t.DetailText -ErrorRecord $_
            Add-Log -Badge "[$FailBadge][$($t.App)] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag
        }
    }
}

# Shared checklist window for "Restore Selected" and "Exclusions List".
# Returns $null when cancelled, otherwise the checked items (possibly an empty array).
# Plain-word name and description for one row of the Exclusions List and Restore Selected.
# The full technical text (paths, registry keys) goes into the row's tooltip.
function Get-PickerItemText {
    param($Candidate)
    $raw = $Candidate.RawObject
    $name = "$($Candidate.LogName)"; $sub = ""
    $scopeOf = {
        param([string]$Path)
        if ($Path -match '(?i)^(HKCU|HKU|HKEY_CURRENT_USER|HKEY_USERS)') { "your account" }
        elseif ($Path -match '(?i)WOW6432Node') { "all users, 32-bit" }
        else { "all users" }
    }
    switch ($Candidate.Kind) {
        "DLL" {
            $name = "$($raw.Name)"
            $sub = "Overlay DLL in $(Compress-PathMiddle (Hide-Username ([IO.Path]::GetDirectoryName("$($raw.FullName)"))))"
        }
        "VULKAN" {
            $name = [IO.Path]::GetFileName("$($raw.Name)")
            if (-not $name) { $name = Hide-Username "$($raw.Name)" }
            $sub = "Vulkan layer"
        }
        "GAMEBAR" { $sub = "Windows setting" }
        "SVC" {
            $name = if ($raw.DisplayName) { "$($raw.DisplayName)" } else { "$($raw.Name)" }
            # Some display names already end with the service name, e.g. "Microsoft Edge Update Service (edgeupdate)"
            $name = $name -replace (" \(" + [regex]::Escape("$($raw.Name)") + "\)$"), ""
            $sub = if ($raw.DisplayName -and $raw.DisplayName -ne $raw.Name) { "Service ($($raw.Name))" } else { "Service" }
        }
        "RUN" {
            $name = "$($raw.Name)"
            $sub = "Starts with Windows, $(& $scopeOf "$($raw.RunPath)")"
        }
        "SHORTCUT" {
            $name = [IO.Path]::GetFileNameWithoutExtension("$($raw.Name)")
            $sub = if ("$($raw.OrigFolder)" -eq $StartupFolderPaths[0]) { "Startup folder, your account" } else { "Startup folder, all users" }
        }
        "TASK" {
            $name = "$($raw.TaskName)"
            $folder = "$($raw.TaskPath)".Trim('\')
            $sub = if ($folder) { "Scheduled task in \$folder" } else { "Scheduled task" }
        }
        "REG" { $sub = "Windows setting" }
    }
    if ([string]::IsNullOrWhiteSpace($name)) { $name = "$($Candidate.DetailText)" }
    return [PSCustomObject]@{ Name = $name; Sub = $sub; Tip = "$($Candidate.DetailText)" }
}

function Show-ItemPicker {
    param(
        [object[]]$Candidates,
        [string]$Title,
        [string]$Heading,
        [string]$Description,
        [string]$ConfirmLabel,
        [string]$ConfirmColor,
        [string]$CheckedWord,
        [object[]]$Presets,
        [switch]$PrecheckExcluded
    )
    [xml]$PickerXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Height="760" Width="1040" MinHeight="500" MinWidth="760"
        WindowStartupLocation="CenterOwner"
        Background="#131316" Foreground="#E4E4E7"
        FontFamily="Segoe UI" UseLayoutRounding="True">
    <Window.Resources>
$ThemeResources
    </Window.Resources>
    <Grid Margin="16">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <StackPanel Grid.Row="0" Margin="0,0,0,12">
            <TextBlock x:Name="TxtHeading" FontSize="17" FontWeight="Bold" Foreground="#FFFFFF"/>
            <TextBlock x:Name="TxtDescription" FontSize="12" Foreground="{StaticResource Muted}" Margin="0,3,0,0" TextWrapping="Wrap"/>
        </StackPanel>
        <Grid Grid.Row="1" Margin="0,0,0,10">
            <TextBox x:Name="TxtFilterBox" Height="32" FontSize="13" VerticalContentAlignment="Center" Padding="6,0"/>
            <TextBlock x:Name="TxtFilterHint" Text="Search by app or name..." Foreground="#6B7280" FontSize="13"
                       VerticalAlignment="Center" Margin="12,0,0,0" IsHitTestVisible="False"/>
        </Grid>
        <WrapPanel x:Name="PresetPanel" Grid.Row="2" Margin="0,0,0,8">
            <TextBlock Text="Quick select:" Foreground="{StaticResource Muted}" FontSize="12" VerticalAlignment="Center" Margin="0,0,8,6"/>
        </WrapPanel>
        <Border Grid.Row="3" Background="#1C1C21" BorderBrush="#2C2C33" BorderThickness="1" CornerRadius="10" Padding="8">
            <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
                <StackPanel x:Name="ItemsPanel"/>
            </ScrollViewer>
        </Border>
        <DockPanel Grid.Row="4" Margin="0,12,0,0">
            <Button x:Name="BtnCancel" DockPanel.Dock="Right" Content="Cancel" Height="34" Padding="18,4"/>
            <Button x:Name="BtnConfirm" DockPanel.Dock="Right" Height="34" Padding="18,4" Margin="0,0,8,0"/>
            <Button x:Name="BtnCheckVisible" Content="Check all" Height="28" Padding="10,0" FontSize="12"
                    ToolTip="Check every item in the list (only the ones that match your search, if you searched)"/>
            <Button x:Name="BtnUncheckVisible" Content="Uncheck all" Height="28" Padding="10,0" FontSize="12" Margin="6,0,14,0"
                    ToolTip="Uncheck every item in the list (only the ones that match your search, if you searched)"/>
            <TextBlock x:Name="TxtPickCount" Foreground="{StaticResource Muted}" VerticalAlignment="Center"/>
        </DockPanel>
    </Grid>
</Window>
"@
    $picker = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $PickerXaml))
    $picker.Owner = $Window
    $picker.Title = $Title
    if ($ZeroHookLogo) { $picker.Icon = $ZeroHookLogo }
    Enable-DarkTitleBar $picker

    $picker.FindName("TxtHeading").Text = $Heading
    $picker.FindName("TxtDescription").Text = $Description
    $filterBox    = $picker.FindName("TxtFilterBox")
    $presetPanel  = $picker.FindName("PresetPanel")
    $itemsPanel   = $picker.FindName("ItemsPanel")
    $countText    = $picker.FindName("TxtPickCount")
    $btnConfirm   = $picker.FindName("BtnConfirm")
    $btnConfirm.Content = $ConfirmLabel
    $btnConfirm.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString($ConfirmColor)

    $entries = [System.Collections.Generic.List[object]]::new()
    $groups  = [System.Collections.Generic.List[object]]::new()

    $updateState = {
        $checked = @($entries | Where-Object { $_.CheckBox.IsChecked }).Count
        $blocked = @($entries | Where-Object { $_.Candidate.IsBlocked }).Count
        $countText.Text = "$checked $CheckedWord  |  $blocked currently blocked  |  $($entries.Count) total"
        foreach ($g in $groups) {
            $on = @($g.Entries | Where-Object { $_.CheckBox.IsChecked }).Count
            $g.Toggle.IsChecked = if ($on -eq 0) { $false } elseif ($on -eq $g.Entries.Count) { $true } else { $null }
        }
    }

    foreach ($group in @($Candidates | Group-Object App | Sort-Object Name)) {
        $toggle = New-Object System.Windows.Controls.CheckBox
        $toggle.Margin = New-Object System.Windows.Thickness(0, 8, 0, 2)
        $header = New-Object System.Windows.Controls.TextBlock
        $header.Text = "$($group.Name)  ($($group.Count))"
        $header.Foreground = $BrushCyan
        $header.FontWeight = [System.Windows.FontWeights]::Bold
        $header.FontSize = 12.5
        $toggle.Content = $header
        [void]$itemsPanel.Children.Add($toggle)

        $groupEntries = [System.Collections.Generic.List[object]]::new()
        foreach ($c in $group.Group) {
            # One line per item: a quiet state label, the name, then a short description in grey.
            # Only ACTIVE gets a coloured pill, so it stands out among the blocked items.
            $txt = Get-PickerItemText $c
            $row = New-Object System.Windows.Controls.DockPanel

            $state = New-Object System.Windows.Controls.Border
            $state.Width = 62
            $state.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
            $state.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
            $stateText = New-Object System.Windows.Controls.TextBlock
            $stateText.FontSize = 10.5
            $stateText.TextAlignment = [System.Windows.TextAlignment]::Center
            if ($c.IsBlocked) {
                $stateText.Text = "Blocked"
                $stateText.Foreground = $BrushGreen
            } else {
                $state.CornerRadius = New-Object System.Windows.CornerRadius(4)
                $state.Padding = New-Object System.Windows.Thickness(0, 1, 0, 1)
                $state.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#3A1D1D")
                $stateText.Text = "ACTIVE"
                $stateText.Foreground = $BrushRed
                $stateText.FontWeight = [System.Windows.FontWeights]::Bold
            }
            $state.Child = $stateText
            [System.Windows.Controls.DockPanel]::SetDock($state, [System.Windows.Controls.Dock]::Left)
            [void]$row.Children.Add($state)

            $detail = New-Object System.Windows.Controls.TextBlock
            $detail.TextTrimming = [System.Windows.TextTrimming]::CharacterEllipsis
            $detail.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
            $nameRun = New-Object System.Windows.Documents.Run $txt.Name
            $nameRun.FontSize = 13
            $nameRun.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#E4E4E7")
            [void]$detail.Inlines.Add($nameRun)
            if ($txt.Sub) {
                $subRun = New-Object System.Windows.Documents.Run "    $($txt.Sub)"
                $subRun.FontSize = 12
                $subRun.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#7C7C86")
                [void]$detail.Inlines.Add($subRun)
            }
            [void]$row.Children.Add($detail)

            $box = New-Object System.Windows.Controls.CheckBox
            $box.Content = $row
            $box.ToolTip = $txt.Tip
            $box.Margin = New-Object System.Windows.Thickness(22, 2, 0, 2)
            $box.IsChecked = [bool]($PrecheckExcluded -and $c.IsExcluded)
            [void]$itemsPanel.Children.Add($box)

            $stateWord = if ($c.IsBlocked) { "blocked" } else { "active" }
            $entry = [PSCustomObject]@{ CheckBox = $box; Candidate = $c; SearchText = "$($group.Name) $($txt.Name) $($txt.Sub) $($c.DetailText) $stateWord".ToLowerInvariant() }
            [void]$entries.Add($entry)
            [void]$groupEntries.Add($entry)
            $box.Add_Click({ & $updateState })
        }

        $groupInfo = [PSCustomObject]@{ Toggle = $toggle; Entries = $groupEntries }
        [void]$groups.Add($groupInfo)
        $toggle.Tag = $groupInfo
        # Group box: check all visible items, or uncheck them if they are all checked already
        $toggle.Add_Click({
            param($clicked)
            $visible = @($clicked.Tag.Entries | Where-Object { $_.CheckBox.Visibility -eq [System.Windows.Visibility]::Visible })
            $target = @($visible | Where-Object { -not $_.CheckBox.IsChecked }).Count -gt 0
            foreach ($entry in $visible) { $entry.CheckBox.IsChecked = $target }
            & $updateState
        })
    }

    # Applies a check state to every visible item matching the filter
    $setVisible = {
        param([bool]$Value, [scriptblock]$Match)
        foreach ($entry in $entries) {
            if ($entry.CheckBox.Visibility -ne [System.Windows.Visibility]::Visible) { continue }
            if ($Match -and -not (& $Match $entry.Candidate)) { continue }
            $entry.CheckBox.IsChecked = $Value
        }
        & $updateState
    }

    # Each quick-select button shows how many items it checks; buttons that match nothing on this PC are hidden
    foreach ($preset in $Presets) {
        $presetMatch = $preset.Match
        $hits = @($Candidates | Where-Object { & $presetMatch $_ }).Count
        if ($hits -eq 0) { continue }
        $button = New-Object System.Windows.Controls.Button
        $button.Content = "$($preset.Label) ($hits)"
        if ($preset.ContainsKey('Tip')) { $button.ToolTip = $preset.Tip }
        $button.Tag = $preset.Match
        $button.Height = 28
        $button.FontSize = 12
        $button.Padding = New-Object System.Windows.Thickness(10, 0, 10, 0)
        $button.Margin = New-Object System.Windows.Thickness(0, 0, 6, 6)
        $button.Add_Click({ param($clicked) & $setVisible $true $clicked.Tag })
        [void]$presetPanel.Children.Add($button)
    }

    $picker.FindName("BtnCheckVisible").Add_Click({ & $setVisible $true $null })
    $picker.FindName("BtnUncheckVisible").Add_Click({ & $setVisible $false $null })
    $filterHint = $picker.FindName("TxtFilterHint")
    $filterBox.Add_TextChanged({
        $filterHint.Visibility = if ([string]::IsNullOrEmpty($filterBox.Text)) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
        $query = ([string]$filterBox.Text).Trim().ToLowerInvariant()
        foreach ($g in $groups) {
            $any = $false
            foreach ($entry in $g.Entries) {
                $match = (-not $query) -or $entry.SearchText.Contains($query)
                $entry.CheckBox.Visibility = if ($match) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
                if ($match) { $any = $true }
            }
            $g.Toggle.Visibility = if ($any) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
        }
    })
    $btnConfirm.Add_Click({ $picker.DialogResult = $true })
    $picker.FindName("BtnCancel").Add_Click({ $picker.DialogResult = $false })

    & $updateState
    if ($picker.ShowDialog() -ne $true) { return $null }
    $result = @($entries | Where-Object { $_.CheckBox.IsChecked } | ForEach-Object { $_.Candidate })
    return , $result
}

# Quick selects by app type, shared by the Exclusions List ("Keep these if ...") and Restore Selected
# ("Restore these if ..."). Each covers what it says on the button; the tooltip explains why you might want it.
$Script:QuickSelectBlockedOnly = $false
$RgbPeripheralApps = @("MSI", "ASUS", "CORSAIR", "GIGABYTE", "ASROCK", "NZXT", "LOGITECH", "KINGSTON", "STEELSERIES", "OPENRGB / SIGNALRGB", "RAZER", "ATK / VGN")
function Get-AppQuickSelectPresets {
    param([string]$Verb = "Keep")
    return @(
        @{ Label = "RGB & peripherals"; Match = { param($c) (-not $Script:QuickSelectBlockedOnly -or $c.IsBlocked) -and ($c.App -in $RgbPeripheralApps) }
           Tip = "RGB, mouse and keyboard software (MSI, ASUS, Corsair, Razer, Logitech, SteelSeries, SignalRGB ...). $Verb these if you need their lighting, macros or DPI settings." },
        @{ Label = "Controller / gamepad"; Match = { param($c) (-not $Script:QuickSelectBlockedOnly -or $c.IsBlocked) -and ($c.App -eq "SONY / DUALSENSE") }
           Tip = "DualSense and other controller software. $Verb it if you use adaptive triggers, haptics or remapping." },
        @{ Label = "Steam overlay"; Match = { param($c) (-not $Script:QuickSelectBlockedOnly -or $c.IsBlocked) -and ($c.App -eq "STEAM" -and $c.Kind -in @("DLL", "VULKAN") -and -not (Test-IsSteamFossilizeItem $c.Id) -and -not (Test-IsDeepDvcItem $c.Id)) }
           Tip = "Steam's in-game overlay (Shift+Tab chat, screenshots, purchases). $Verb it if you use it." },
        @{ Label = "Discord overlay"; Match = { param($c) (-not $Script:QuickSelectBlockedOnly -or $c.IsBlocked) -and ($c.App -eq "DISCORD" -and $c.Kind -eq "DLL") }
           Tip = "Discord's in-game overlay (voice chat display and notifications in game). $Verb it if you use it." },
        @{ Label = "Recording & streaming"; Match = { param($c) (-not $Script:QuickSelectBlockedOnly -or $c.IsBlocked) -and ($c.App -in @("OBS / STREAMLABS", "XBOX") -or ($c.Kind -eq "DLL" -and $c.App -in @("NVIDIA", "AMD") -and -not (Test-IsNvTelemetryItem $c.Id) -and -not (Test-IsDeepDvcItem $c.Id))) }
           Tip = "OBS and Streamlabs game capture, NVIDIA and AMD recording and overlay hooks, and Xbox Game Bar (recording and the controller's Xbox button). $Verb these if you record or stream games." },
        @{ Label = "FPS counter"; Match = { param($c) (-not $Script:QuickSelectBlockedOnly -or $c.IsBlocked) -and ($c.App -in @("RTSS / RIVATUNER", "FPS / OVERLAY HOOKS")) }
           Tip = "RivaTuner (RTSS) and other on-screen FPS counters, often used with MSI Afterburner. $Verb these if you want an FPS counter in games." },
        @{ Label = "Cloud storage"; Match = { param($c) (-not $Script:QuickSelectBlockedOnly -or $c.IsBlocked) -and ($c.App -in @("ONEDRIVE", "DROPBOX")) }
           Tip = "OneDrive and Dropbox starting with Windows. $Verb these if you want your files to sync right after sign-in." },
        @{ Label = "AI assistants"; Match = { param($c) (-not $Script:QuickSelectBlockedOnly -or $c.IsBlocked) -and ($c.App -in @("CLAUDE", "CHATGPT", "GEMINI", "WINDOWS AI")) }
           Tip = "The Claude and ChatGPT background services, the Gemini app at startup, and Windows AI Components Host (Recall, Click to Do). $Verb these if you use their local agent features or Recall." },
        @{ Label = "Background updaters"; Match = { param($c) (-not $Script:QuickSelectBlockedOnly -or $c.IsBlocked) -and ($c.App -eq "BACKGROUND UPDATERS") }
           Tip = "Browser and driver updaters (Edge, Google, Firefox, AMD ...) and apps your motherboard's BIOS installs at every start (WPBT). $Verb these if you want apps to update in the background." },
        @{ Label = "Microsoft Edge"; Match = { param($c) (-not $Script:QuickSelectBlockedOnly -or $c.IsBlocked) -and ($c.App -eq "MICROSOFT EDGE") }
           Tip = "Edge starting at sign-in (startup boost) and running after you close it (background mode). $Verb these if you want Edge to open faster or its web apps and extensions to keep running." },
        @{ Label = "AMD Software"; Match = { param($c) (-not $Script:QuickSelectBlockedOnly -or $c.IsBlocked) -and ((Get-OptionalCategoryKey -Kind $c.Kind -Item $c.RawObject) -eq "AMDSW") }
           Tip = "AMD Software starting with Windows, AMD Noise Suppression and AMD's CPU metrics task. $Verb these if you use Noise Suppression or a tuning profile that AMD Software applies at sign-in." }
    )
}

function Show-SelectiveRestoreDialog {
    # Only what is blocked can be restored, so every quick select here picks blocked items
    $presets = @(
        @{ Label = "Everything blocked";          Match = { param($c) $c.IsBlocked } },
        @{ Label = "DLL hooks, Vulkan, Game Bar"; Match = { param($c) $c.IsBlocked -and $c.Kind -in @("DLL", "VULKAN", "GAMEBAR") } },
        @{ Label = "Services, startup, tasks, settings"; Match = { param($c) $c.IsBlocked -and $c.Kind -in @("SVC", "RUN", "SHORTCUT", "TASK", "REG") } }
    )
    # The app quick selects below pick only blocked items while this dialog is open
    $Script:QuickSelectBlockedOnly = $true
    $presets += @(Get-AppQuickSelectPresets -Verb "Restore")
    $selected = Show-ItemPicker -Candidates @(Get-BlockTargets) -Presets $presets `
        -Title "Restore Selected - ZeroHook" -Heading "Restore selected items" `
        -Description "Check the items you want to return to their default state, then click Restore Selected." `
        -ConfirmLabel "Restore Selected" -ConfirmColor "#B91C1C" -CheckedWord "selected to restore"

    if ($null -eq $selected) {
        Write-DiagnosticLog -Level "DEBUG" -Source "RESTORE" -Message "Selective restore dialog cancelled without changes."
        return
    }
    if ($selected.Count -eq 0) {
        Write-DiagnosticLog -Level "INFO" -Source "RESTORE" -Message "Selective restore confirmed with 0 items selected."
        return
    }

    Write-DiagnosticLog -Level "INFO" -Source "RESTORE" -Message "Restoring $($selected.Count) selected item(s) to default state." -ForceTrim
    Clear-Log "ACTIVITY LOG - RESTORING SELECTED ITEMS"
    Add-Log -Badge "[SELECTIVE RESTORE] " -Message "Restoring $($selected.Count) selected item(s) to default state..." -BadgeColor "Cyan" -NoScroll
    Start-UiProgress "Restoring..."
    try {
        Invoke-RestoreTargets -Targets $selected
        if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
            Add-Log -Badge "`n[IMPORTANT] " -Message "Auto-Run is ON: restored items are blocked again at next logon unless you also add them to the Exclusions List." -BadgeColor "Yellow" -MsgColor "Yellow" -NoScroll
        }
        Add-Log -Badge "`n=== SELECTIVE RESTORE COMPLETE ===" -BadgeColor "Cyan"
        Set-UiProgressWaiting "Refreshing status..."
        Update-Dashboard -Filter "NONE"
    } finally { Stop-UiProgress }
}

function Show-ExclusionsDialog {
    $previousIds = @(Get-SavedExclusions)
    $candidates = @(Get-BlockTargets -ExcludedIds $previousIds)
    # Services kept with their app's startup entry are not exclusions of their own: leave them unticked
    foreach ($c in $candidates) { if ($c.KeptWith) { $c.IsExcluded = $false } }
    $Script:QuickSelectBlockedOnly = $false
    $presets = @(Get-AppQuickSelectPresets -Verb "Keep")
    $excluded = Show-ItemPicker -Candidates $candidates -Presets $presets -PrecheckExcluded `
        -Title "Exclusions List - ZeroHook" -Heading "Exclusions list" `
        -Description "Checked items are never blocked. Saving restores any newly checked item that is currently blocked. Unchecked items are blocked again the next time you run a Block action." `
        -ConfirmLabel "Save Exclusions" -ConfirmColor "#15803D" -CheckedWord "excluded"

    if ($null -eq $excluded) {
        Write-DiagnosticLog -Level "DEBUG" -Source "EXCLUSIONS" -Message "Exclusions dialog cancelled without changes."
        return
    }

    # Keep exclusions for items that are not present right now (app being updated or uninstalled), but drop
    # old DLL entries that were recorded through a folder link: they duplicate the real file.
    $listedKeys = @($candidates | ForEach-Object { Get-ExclusionKey $_.Id })
    $unlistedIds = @($previousIds | Where-Object {
        ($listedKeys -notcontains (Get-ExclusionKey $_)) -and
        -not ($_ -like "DLL|*" -and (Test-PathThroughLink $_.Substring(4)))
    })
    $excludedIds = @($excluded | ForEach-Object { [string]$_.Id })
    Save-Exclusions -Ids (@($excludedIds) + @($unlistedIds))

    # Restore newly excluded items that are blocked. A blocked DLL is always ZeroHook's doing, so an
    # excluded DLL is restored even if it was already on the list.
    $toRestore = @($excluded | Where-Object { $_.IsBlocked -and ((-not $_.IsExcluded) -or $_.Kind -eq "DLL") })
    # Services of apps whose startup entry is now kept, so the app does not ask for admin permission at each start
    $keptIds = @($toRestore | ForEach-Object { $_.Id })
    $toRestore += @(Get-BlockTargets -Kinds @("SVC", "RUN", "SHORTCUT") -ExcludedIds (@($excludedIds) + @($unlistedIds)) |
        Where-Object { $_.KeptWith -and $_.IsBlocked -and $keptIds -notcontains $_.Id })
    $released = @($candidates | Where-Object { $_.IsExcluded -and ($excludedIds -notcontains $_.Id) -and -not $_.IsBlocked })

    Clear-Log "ACTIVITY LOG - SAVING EXCLUSIONS LIST"
    Add-Log -Badge "[EXCLUSIONS SAVED] " -Message "$($excludedIds.Count) item(s) are excluded from blocking." -BadgeColor "Green" -NoScroll
    Invoke-RestoreTargets -Targets $toRestore -FailBadge "FAILED UNEXCLUDE"
    foreach ($t in $released) {
        Add-Log -Badge "[NO LONGER EXCLUDED][$($t.App)] " -Message "$($t.LogName) - still active; it is blocked on the next Block action." -BadgeColor "Yellow" -NoScroll
    }
    if ($toRestore.Count -eq 0 -and $released.Count -eq 0) {
        Add-Log -Message "No system changes were needed." -MsgColor "Muted" -NoScroll
    }
    Add-Log -Badge "`n=== EXCLUSIONS UPDATED ===" -BadgeColor "Cyan"
    Update-Dashboard -Filter "NONE"
}

# Details shown when the Startup Auto-Block card is clicked
function Show-TaskStatus {
    Clear-Log "STARTUP AUTO-BLOCK - SCHEDULED TASK STATUS"
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Update-AutoRunToggleButton -ExistingTask $task
    $line = {
        param([string]$Label, [string]$Value, [string]$Color = "Gray")
        Add-Log -Badge ("  " + $Label.PadRight(18)) -Message $Value -BadgeColor "Muted" -MsgColor $Color -NoScroll -NoDiag
    }
    Write-DiagnosticLog -Level "INFO" -Source "UI" -Message "Showing scheduled task status."

    if (-not $task) {
        $TxtCardTaskStatus.Text = "NOT SET"
        $TxtCardTaskStatus.Foreground = $BrushYellow
        & $line "Task" "$TaskName is not registered." "Yellow"
        & $line "How to enable" "Click 'Auto-Run: OFF' above to run your blocks 60s after logon."
        return
    }
    $TxtCardTaskStatus.Text = "ENABLED ($($task.State))"
    $TxtCardTaskStatus.Foreground = $BrushGreen

    try {
        $info = Get-ScheduledTaskInfo -TaskName $TaskName -ErrorAction Stop
        $trigger = $task.Triggers | Select-Object -First 1
        $action = $task.Actions | Select-Object -First 1
        $neverRun = (-not $info.LastRunTime) -or $info.LastRunTime.Year -lt 2000
        $result = [int64]$info.LastTaskResult
        $resultText = switch ($result) {
            0          { "Success (0)" }
            267009     { "Currently running" }
            267011     { "Has not run yet" }
            267014     { "Stopped by user" }
            1          { "Run failed (see Last AutoBlock below / zerohook-autoblock.log)" }
            2          { "Finished, but some items could not be blocked (see zerohook-autoblock.log)" }
            2147942402 { "Program file not found" }
            default    { "Error code 0x{0:X}" -f $result }
        }
        $resultColor = if ($result -eq 0) { "Green" } elseif ($result -in @(267009, 267011)) { "Gray" } else { "Red" }

        & $line "Task" $TaskName
        & $line "State" "$($task.State)" $(if ("$($task.State)" -eq "Disabled") { "Red" } else { "Green" })
        & $line "Last run" $(if ($neverRun) { "Never" } else { $info.LastRunTime.ToString("yyyy-MM-dd HH:mm:ss") })
        & $line "Last result" $resultText $resultColor
        & $line "Trigger" "At logon$(if ($trigger.UserId) { " of $($trigger.UserId -replace '^.*\\', '' -replace [regex]::Escape($env:USERNAME), '%USERNAME%')" }), delay $(if ($trigger.Delay -eq 'PT60S' -or $trigger.Delay -eq 'PT1M') { '60 seconds' } else { $trigger.Delay })"
        & $line "Run level" "$($task.Principal.RunLevel) privileges"
        & $line "Program" (Hide-Username ([string]$action.Execute))
        & $line "Arguments" (Hide-Username ([string]$action.Arguments))

        $targetFile = if ([string]$action.Arguments -match '-File\s+"([^"]+)"') { $matches[1] } else { ([string]$action.Execute).Trim('"') }
        $targetExists = Test-Path -LiteralPath $targetFile
        & $line "Target file" $(if ($targetExists) { "Found" } else { "MISSING - turn Auto-Run off and on again" }) $(if ($targetExists) { "Green" } else { "Red" })
    } catch {
        $errCtx = Write-DiagnosticError -Source "TASK" -Context "Read task details" -Target $TaskName -ErrorRecord $_
        & $line "Error" $errCtx "Red"
    }

    & $line "Exclusions" "$(@(Get-SavedExclusions).Count) item(s) skipped by the task"
    & $line "Last AutoBlock" (Get-LastAutoBlockRun -MaxLines 1).Summary
    & $line "Run log" (Hide-Username $AutoBlockLogFile)
    & $line "Debug mode" (Get-DebugStateText)
    $LogBox.ScrollToHome()
}

# Per-app summary: which apps were shown expanded or collapsed by the user ([+]/[-] in the app header)
$Script:LogAppExpanded = New-Object 'System.Collections.Hashtable' ([System.StringComparer]::OrdinalIgnoreCase)
$Script:LastPerAppRender = $null
$Script:LastLogToggleApp = ""
$Script:LastLogToggleTime = [DateTime]::MinValue

function New-LogAppToggleLink {
    param([string]$App, [switch]$Expanded)
    $link = New-Object System.Windows.Documents.Hyperlink
    $link.Tag = $App
    $link.TextDecorations = $null
    $link.Foreground = $BrushCyan
    $link.FontWeight = [System.Windows.FontWeights]::Bold
    $link.Cursor = [System.Windows.Input.Cursors]::Hand
    [void]$link.Inlines.Add((New-Object System.Windows.Documents.Run($(if ($Expanded) { "[-] " } else { "[+] " }))))
    $onClick = {
        param($linkSender, $e)
        $e.Handled = $true
        $app = [string]$linkSender.Tag
        # Both events below can fire for one click; act once
        $now = [DateTime]::UtcNow
        if ($Script:LastLogToggleApp -eq $app -and ($now - $Script:LastLogToggleTime).TotalMilliseconds -lt 400) { return }
        $Script:LastLogToggleApp = $app
        $Script:LastLogToggleTime = $now
        Invoke-UiAction "Toggle app in log" { Invoke-ToggleLogApp -App $app }
    }
    $link.Add_Click($onClick)
    $link.Add_MouseLeftButtonDown($onClick)
    return $link
}

function Invoke-ToggleLogApp {
    param([string]$App)
    $r = $Script:LastPerAppRender
    if (-not $r -or [string]::IsNullOrWhiteSpace($App)) { return }
    $current = if ($r.Expanded.ContainsKey($App)) { [bool]$r.Expanded[$App] } else { $true }
    $Script:LogAppExpanded[$App] = -not $current
    # Keep the scroll position so the log does not jump to the end after a click
    $box = $LogBox
    $offset = $LogBox.VerticalOffset
    Render-PerAppSummary -AppFilter $r.AppFilter -CategoryFilter $r.CategoryFilter -KeepScroll
    # Runs after the new lines are laid out; the closure keeps $box and $offset
    $null = $box.Dispatcher.BeginInvoke([Action]({ $box.ScrollToVerticalOffset($offset) }.GetNewClosure()), [System.Windows.Threading.DispatcherPriority]::Background)
}

# "GameOverlayRenderer.dll, GameOverlayRenderer64.dll" -> "GameOverlayRenderer(64).dll"
function Join-CompactFileNames {
    param([string[]]$Names)
    $groups = [ordered]@{}
    foreach ($n in $Names) {
        $ext = [IO.Path]::GetExtension($n)
        $stem = $n.Substring(0, $n.Length - $ext.Length)
        $suffix = ""
        if ($stem -match '^(.+?)(32|64)$') { $stem = $Matches[1]; $suffix = $Matches[2] }
        $key = "$stem|$ext"
        if (-not $groups.Contains($key)) { $groups[$key] = [System.Collections.Generic.List[string]]::new() }
        [void]$groups[$key].Add($suffix)
    }
    $out = foreach ($key in $groups.Keys) {
        $parts = $key.Split('|', 2)
        $sfx = @($groups[$key] | Sort-Object -Unique)
        if ($sfx.Count -eq 1) { "$($parts[0])$($sfx[0])$($parts[1])" }
        else { "$($parts[0])($((@($sfx | Where-Object { $_ })) -join '/'))$($parts[1])" }
    }
    return (@($out) -join ", ")
}

# Kind order and labels for the per-app summary lines
$LogKindInfo = [ordered]@{
    DLL      = @{ One = "DLL";              Many = "DLLs" }
    VULKAN   = @{ One = "Vulkan layer";     Many = "Vulkan layers" }
    GAMEBAR  = @{ One = "Game capture";     Many = "Game capture" }
    SERVICE  = @{ One = "Service";          Many = "Services" }
    RUN      = @{ One = "Startup entry";    Many = "Startup entries" }
    SHORTCUT = @{ One = "Startup shortcut"; Many = "Startup shortcuts" }
    TASK     = @{ One = "Scheduled task";   Many = "Scheduled tasks" }
    POLICY   = @{ One = "Windows setting";  Many = "Windows settings" }
    PROCESS  = @{ One = "Process";          Many = "Processes" }
}

function Render-PerAppSummary {
    param([string]$AppFilter = "ALL APPS", [string]$CategoryFilter = "ALL", [switch]$ShowSteamTip, [switch]$KeepScroll)
    $D = $Script:ScanData
    if (-not $D -or $D.Count -eq 0) { return }
    $Entries = @()
    # One entry per item. State is the tag shown in the log; Level is Blocked, Active (still on),
    # Optional (kept because its opt-in setting is off) or Info (running process).
    $newEntry = {
        param($App, $Kind, $Name, $Folder, $State, $Level, $Diag)
        [PSCustomObject]@{ App = $App; Kind = $Kind; Name = $Name; Folder = $Folder; State = $State; Level = $Level; Diag = $Diag }
    }
    # Items still on because the user keeps them (Exclusions List, or a service whose app is kept starting
    # with Windows) are shown as KEPT, not as "still active"
    $exKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($ex in @(Get-SavedExclusions)) { if ($ex) { [void]$exKeys.Add((Get-ExclusionKey $ex)) } }
    $isKept = { param([string]$Id) ($exKeys.Count -gt 0) -and $exKeys.Contains((Get-ExclusionKey $Id)) }
    $keptApps = @()
    if ($exKeys.Count -gt 0) {
        $keptApps = @(@(@($D.StartupItems) | Where-Object { $_ -and (& $isKept "RUN|$($_.RunPath)|$($_.Name)") } | ForEach-Object { Get-AppGroupName "$($_.Name) $($_.Command)" }) +
                      @(@($D.Shortcuts) | Where-Object { $_ -and (& $isKept "SHORTCUT|$($_.OrigFolder)|$($_.Name)") } | ForEach-Object { Get-AppGroupName "$($_.Name) $($_.FullPath)" }) |
                      Where-Object { $CompanionSkipGroups -notcontains $_ } | Sort-Object -Unique)
    }
    $keptState = "KEPT (EXCLUSIONS)"

    if ($CategoryFilter -in @("ALL", "DLLS")) {
        foreach ($File in $D.Dlls) {
            $b = [bool]$File.IsBlocked
            $k = (-not $b) -and (& $isKept "DLL|$($File.FullName)")
            $Entries += & $newEntry (Get-AppGroupName "$($File.Name) $($File.FullName)") "DLL" $File.Name (Hide-Username ([IO.Path]::GetDirectoryName($File.FullName))) `
                $(if ($b -and (Test-IsNvTelemetryItem $File.Name)) { "BLOCKED FOR GAMES" } elseif ($b) { "BLOCKED" } elseif ($k) { $keptState } else { "NOT BLOCKED" }) $(if ($b) { "Blocked" } elseif ($k) { "Kept" } else { "Active" }) (Hide-Username $File.FullName)
        }
        $b = [bool]$D.GameBarOff
        $k = (-not $b) -and (& $isKept "GAMEBAR|XBOX")
        $Entries += & $newEntry "XBOX" "GAMEBAR" "Windows game capture (Game DVR) and Game Bar's controller button" "" `
            $(if ($b) { "TURNED OFF" } elseif ($k) { $keptState } else { "ON" }) $(if ($b) { "Blocked" } elseif ($k) { "Kept" } else { "Active" }) "Windows game capture (Game DVR)"
    }
    if ($CategoryFilter -in @("ALL", "VULKAN")) {
        foreach ($Layer in $D.VulkanLayers) {
            $b = [bool]$Layer.IsDisabled
            $k = (-not $b) -and (& $isKept "VULKAN|$($Layer.Key)|$($Layer.Name)")
            $Entries += & $newEntry (Get-AppGroupName $Layer.Name) "VULKAN" ([IO.Path]::GetFileName([string]$Layer.Name)) (Hide-Username ([IO.Path]::GetDirectoryName([string]$Layer.Name))) `
                $(if ($b) { "DISABLED" } elseif ($k) { $keptState } else { "ENABLED" }) $(if ($b) { "Blocked" } elseif ($k) { "Kept" } else { "Active" }) (Hide-Username $Layer.Name)
        }
    }
    if ($CategoryFilter -in @("ALL", "SERVICES")) {
        foreach ($Svc in $D.Services) {
            $svcStart = Get-ServiceStartTypeEffective $Svc
            $b = Test-ServiceBlocked $Svc
            $svcName = if ($Svc.DisplayName -and $Svc.DisplayName -ne $Svc.Name) { "$($Svc.DisplayName) ($($Svc.Name))" } else { [string]$Svc.Name }
            if ("$($Svc.Status)" -eq "Running") { $svcName += " - running" }
            # Opt-in services are listed while their setting is off, but not counted as still active
            $svcState = "$svcStart".ToUpper()
            $svcLevel = if ($b) { "Blocked" } else { "Active" }
            $svcApp = Get-AppGroupName "$($Svc.Name) $($Svc.DisplayName)"
            if (Test-OptionalItemOff -Kind "SVC" -Item $Svc) { $svcState = "$svcState - SETTING OFF"; $svcLevel = "Optional" }
            elseif (-not $b -and (& $isKept "SVC|$($Svc.Name)")) { $svcState = "$svcState - $keptState"; $svcLevel = "Kept" }
            elseif (-not $b -and $keptApps -contains $svcApp) { $svcState = "$svcState - KEPT (APP STARTS WITH WINDOWS)"; $svcLevel = "Kept" }
            $Entries += & $newEntry $svcApp "SERVICE" $svcName "" `
                $svcState $svcLevel "$($Svc.DisplayName) ($($Svc.Name)) $svcStart ($($Svc.Status))"
        }
    }
    if ($CategoryFilter -in @("ALL", "STARTUP")) {
        foreach ($Item in $D.StartupItems) {
            $b = [bool]$Item.IsDisabled
            $runState = if ($b) { "DISABLED" } else { "ENABLED" }
            $runLevel = if ($b) { "Blocked" } else { "Active" }
            # An entry with no program does nothing at sign-in (GOG Galaxy leaves one when its own autostart is off)
            if ([string]::IsNullOrWhiteSpace("$($Item.Command)")) { continue }
            if (Test-OptionalItemOff -Kind "RUN" -Item $Item) {
                $runOptKey = Get-OptionalCategoryKey -Kind "RUN" -Item $Item
                $runState = if ("$runOptKey" -like "LAUNCHER_*") { "$runState - NOT SELECTED UNDER GAME LAUNCHERS" } else { "$runState - SETTING OFF" }
                $runLevel = "Optional"
            }
            elseif (-not $b -and (& $isKept "RUN|$($Item.RunPath)|$($Item.Name)")) { $runState = $keptState; $runLevel = "Kept" }
            $Entries += & $newEntry (Get-AppGroupName "$($Item.Name) $($Item.Command)") "RUN" $Item.Name "" `
                $runState $runLevel "$($Item.Name) ($(Hide-Username $Item.Command))"
        }
        foreach ($Sc in $D.Shortcuts) {
            $b = [bool]$Sc.IsDisabled
            $k = (-not $b) -and (& $isKept "SHORTCUT|$($Sc.OrigFolder)|$($Sc.Name)")
            $Entries += & $newEntry (Get-AppGroupName "$($Sc.Name) $($Sc.FullPath)") "SHORTCUT" $Sc.Name (Hide-Username $Sc.OrigFolder) `
                $(if ($b) { "DISABLED" } elseif ($k) { $keptState } else { "ENABLED" }) $(if ($b) { "Blocked" } elseif ($k) { "Kept" } else { "Active" }) "$($Sc.Name) ($(Hide-Username $Sc.OrigFolder))"
        }
        foreach ($Task in $D.VendorTasks) {
            $b = ($Task.State -eq "Disabled")
            $taskState = if ($b) { "DISABLED" } else { "ENABLED" }
            $taskLevel = if ($b) { "Blocked" } else { "Active" }
            if (Test-OptionalItemOff -Kind "TASK" -Item $Task) { $taskState = "$taskState - SETTING OFF"; $taskLevel = "Optional" }
            elseif (-not $b -and (& $isKept "TASK|$($Task.TaskPath)$($Task.TaskName)")) { $taskState = $keptState; $taskLevel = "Kept" }
            elseif (-not $b -and (Test-WindowsRecurringTask $Task)) { $taskState = "ENABLED - WINDOWS TURNS THIS BACK ON"; $taskLevel = "Optional" }
            $Entries += & $newEntry (Get-AppGroupName "$($Task.TaskPath)$($Task.TaskName)") "TASK" ("$($Task.TaskPath)$($Task.TaskName)".TrimStart('\')) "" `
                $taskState $taskLevel "$($Task.TaskPath)$($Task.TaskName) [$($Task.State)]"
        }
    }
    if ($CategoryFilter -in @("ALL", "STARTUP")) {
        $winOff = -not (Get-BlockWindowsExtras)
        foreach ($Pol in @($D.WindowsPolicies)) {
            if (-not $Pol) { continue }
            $b = [bool]$Pol.IsBlocked
            $polState = if ($b) { "TURNED OFF" } else { "ON" }
            $polLevel = if ($b) { "Blocked" } else { "Active" }
            if (-not $b -and $Pol.PSObject.Properties['IsProtected'] -and $Pol.IsProtected) {
                # Windows doesn't let ZeroHook set this one; what matters is the user's own switch
                if ($Pol.OffInSettings) { $polState = "OFF IN WINDOWS SETTINGS"; $polLevel = "Blocked" }
                else { $polState = "NOT AVAILABLE - turn it off in Windows Settings"; $polLevel = "Optional" }
            } elseif (-not $b -and $Pol.PSObject.Properties['OffInSettings'] -and $Pol.OffInSettings) {
                $polState = "OFF IN WINDOWS SETTINGS"; $polLevel = "Blocked"
            }
            if ($Pol.Category -eq "WINDOWS" -and $winOff) { $polState = "$polState - SETTING OFF"; $polLevel = "Optional" }
            elseif ($Pol.Category -and $Pol.Category -ne "WINDOWS" -and -not $b -and -not (Get-OptionalCategoryEnabled $Pol.Category)) { $polState = "$polState - SETTING OFF"; $polLevel = "Optional" }
            elseif (-not $Pol.Category -and -not $b -and (& $isKept "REG|$($Pol.Id)")) { $polState = $keptState; $polLevel = "Kept" }
            $Entries += & $newEntry $Pol.App "POLICY" $Pol.Name "" $polState $polLevel "$($Pol.Name) [$($Pol.ValueName)]"
        }
    }
    if ($CategoryFilter -in @("ALL", "LAUNCHERS")) {
        foreach ($Proc in $D.RunningProcs) {
            $procLabel = $Proc.ProcessName
            if ($Proc.ProcessName -match '(?i)^fossilize[-_]replay') { $procLabel = "$($Proc.ProcessName) - Steam compiling Vulkan shaders" }
            $Entries += & $newEntry (Get-AppGroupName $Proc.ProcessName) "PROCESS" $procLabel "" "RUNNING" "Info" "$procLabel (PID $($Proc.Id))"
        }
    }

    if ($AppFilter -ne "ALL APPS") { $Entries = @($Entries | Where-Object { $_.App -eq $AppFilter }) }

    $CatLabel = switch ($CategoryFilter) {
        "DLLS"      { "OVERLAY & CAPTURE HOOKS" }
        "VULKAN"    { "VULKAN LAYERS" }
        "SERVICES"  { "RGB, UTILITY & AI SERVICES" }
        "STARTUP"   { "STARTUP APPS & TASKS" }
        "LAUNCHERS" { "RUNNING IN BACKGROUND" }
        default     { "ALL ITEMS" }
    }
    $HeaderTitle = "ACTIVITY & SCAN LOG - $AppFilter  [$CatLabel]"
    $TxtLogHeader.Text = $HeaderTitle
    $LogBox.Document.Blocks.Clear()
    $render = [PSCustomObject]@{ AppFilter = $AppFilter; CategoryFilter = $CategoryFilter; Expanded = @{} }
    $Script:LastPerAppRender = $render

    if ($CategoryFilter -eq "ALL" -and $AppFilter -eq "ALL APPS") {
        $TaskStatus = if ($D.Task) { "REGISTERED ($($D.Task.State))" } else { "NOT REGISTERED" }
        Add-Log -Badge "[TASK] " -Message "$TaskName -> $TaskStatus" -BadgeColor $(if ($D.Task) { "Green" } else { "Yellow" }) -NoScroll -NoDiag
        Add-Log -Badge "[STORE GAMES] " -Message "Detected $($D.StoreGamesCount) game folder(s) across Steam, Epic, GOG, EA, Ubisoft, Battle.net, Rockstar & Xbox." -BadgeColor "Cyan" -NoScroll -NoDiag
    }

    if ($Entries.Count -eq 0) {
        Add-Log -Message "`nNo matching items found for '$AppFilter' in [$CatLabel]." -MsgColor "Yellow" -NoScroll -NoDiag
        if ($ShowSteamTip -or ($AppFilter -eq "STEAM")) { Add-SteamClientTipToLog -NoScroll -NoDiag }
        if (-not $KeepScroll) { $LogBox.ScrollToEnd() }
        return
    }

    # Apps with something still active come first, then the rest by name; apps that only have
    # running processes (nothing to block) go to the end so they don't split the list
    $Grouped = @($Entries | Group-Object App | Sort-Object `
        @{ Expression = { @($_.Group | Where-Object { $_.Level -eq "Active" }).Count -eq 0 } },
        @{ Expression = { @($_.Group | Where-Object { $_.Level -ne "Info" }).Count -eq 0 } },
        Name)
    $kindKeys = @($LogKindInfo.Keys)
    foreach ($Grp in $Grouped) {
        $items = @($Grp.Group)
        $blockable = @($items | Where-Object { $_.Level -in @("Blocked", "Active") })
        $active = @($blockable | Where-Object { $_.Level -eq "Active" })
        $optional = @($items | Where-Object { $_.Level -eq "Optional" })
        $kept = @($items | Where-Object { $_.Level -eq "Kept" })
        $procs = @($items | Where-Object { $_.Level -eq "Info" })

        $statusText = ""; $statusColor = "Gray"
        $keptPart = ""
        if ($blockable.Count -gt 0) {
            # The kept count is yellow, like on the status cards; the comma keeps the status colour
            if ($active.Count -eq 0) { $statusText = "- all blocked"; $statusColor = "Green" }
            else { $statusText = "- $($active.Count) of $($blockable.Count) still active"; $statusColor = "Red" }
            if ($kept.Count -gt 0) { $statusText += ","; $keptPart = " $($kept.Count) kept by you" }
        } elseif ($kept.Count -gt 0) {
            $statusText = "- kept by you (Exclusions List)"; $statusColor = "Yellow"
        } elseif ($optional.Count -gt 0) {
            # Game launchers: yellow while one starts with Windows (the user can tick it), green when its own autostart is off
            $launcherOpt = @($optional | Where-Object { "$($_.State)" -like "*GAME LAUNCHERS*" })
            if ($launcherOpt.Count -eq $optional.Count) {
                if (@($launcherOpt | Where-Object { "$($_.State)" -like "ENABLED*" }).Count -gt 0) { $statusText = "- starts with Windows (not selected under Game launchers)"; $statusColor = "Yellow" }
                else { $statusText = "- doesn't start with Windows"; $statusColor = "Green" }
            } else { $statusText = "- not blocked (its option is off)"; $statusColor = "Muted" }
        }
        $procText = ""
        if ($procs.Count -gt 0) {
            $procText = "$($procs.Count) process$(if ($procs.Count -ne 1) { 'es' }) running (not touched)"
            if ($statusText) { $procText = " | $procText" } else { $statusText = "- $procText"; $statusColor = "Yellow"; $procText = "" }
        }

        # Fully blocked apps start collapsed; a click on [+]/[-] is remembered for the session
        $canToggle = ($AppFilter -eq "ALL APPS" -and ($blockable.Count + $optional.Count + $kept.Count) -gt 0)
        $expanded = if (-not $canToggle) { $true } elseif ($Script:LogAppExpanded.ContainsKey($Grp.Name)) { [bool]$Script:LogAppExpanded[$Grp.Name] } else { $active.Count -gt 0 }
        $render.Expanded[$Grp.Name] = $expanded
        $hint = if ($expanded) { "" } else { "  ($($items.Count) item$(if ($items.Count -ne 1) { 's' }) - click [+] to show)" }

        Add-Log -Badge " " -NoScroll -NoDiag
        Add-Log -Badge "=== $($Grp.Name) " -Message $statusText -Extra $keptPart -Detail "$procText$hint" -BadgeColor "Cyan" -MsgColor $statusColor `
            -ToggleApp $(if ($canToggle) { $Grp.Name } else { "" }) -ToggleExpanded:$expanded -NoScroll -NoDiag
        if ($Script:DebugEnabled) {
            foreach ($it in $items) { Write-DiagnosticLog -Level "DEBUG" -Source "UI" -Message "[$($Grp.Name)] [$($it.State)] [$($it.Kind)] $($it.Diag)" }
        }
        if (-not $expanded) { continue }

        # One line per state, kind and folder: still active first, then blocked, then running processes
        $lineGroups = @($items | Group-Object State, Kind, Folder | Sort-Object `
            @{ Expression = { switch ($_.Group[0].Level) { "Active" { 0 } "Kept" { 1 } "Blocked" { 2 } "Optional" { 3 } default { 4 } } } },
            @{ Expression = { [array]::IndexOf($kindKeys, $_.Group[0].Kind) } })
        foreach ($lg in $lineGroups) {
            $first = $lg.Group[0]
            $kindLabel = if ($lg.Count -gt 1) { $LogKindInfo[$first.Kind].Many } else { $LogKindInfo[$first.Kind].One }
            $names = if ($first.Kind -in @("DLL", "VULKAN")) {
                Join-CompactFileNames -Names @($lg.Group | ForEach-Object { $_.Name } | Sort-Object)
            } elseif ($first.Kind -eq "PROCESS") {
                $kindLabel = $LogKindInfo["PROCESS"].Many
                (@($lg.Group | Group-Object Name | Sort-Object Name | ForEach-Object { if ($_.Count -gt 1) { "$($_.Name) x$($_.Count)" } else { $_.Name } }) -join ", ")
            } else {
                (@($lg.Group | ForEach-Object { $_.Name } | Sort-Object) -join ", ")
            }
            $col = switch ($first.Level) { "Blocked" { "Green" } "Active" { "Red" } "Optional" { "Muted" } "Kept" { "Yellow" } default { "Yellow" } }
            if ($first.Level -eq "Optional" -and "$($first.State)" -like "*GAME LAUNCHERS*") { $col = if ("$($first.State)" -like "ENABLED*") { "Yellow" } else { "Green" } }
            $folderText = if ($first.Folder) { "   in $($first.Folder)" } else { "" }
            # The app's header already says how many processes run, so their line is just the names
            if ($first.Kind -in @("GAMEBAR", "PROCESS")) { $line = $names } else { $line = "${kindLabel}: $names" }
            Add-Log -Badge "  [$($first.State)] " -Message $line -Detail $folderText -BadgeColor $col -MsgColor "Gray" -NoScroll -NoDiag
        }
        # Gigabyte boards with 'APP Center Download & Install' on put GIGABYTE Update Service back from the BIOS at every start
        if ($Grp.Name -eq "GIGABYTE" -and @($items | Where-Object { "$($_.Name)" -match '(?i)GigabyteUpdateService' }).Count) {
            Add-Log -Badge "  [TIP] " -Message "If GIGABYTE Update Service keeps coming back after every restart, your motherboard installs it from the BIOS. Tick Block background updaters to stop Windows running the BIOS installer (from the next restart), or turn off 'APP Center Download & Install Configuration' in the BIOS (usually under Settings > IO Ports or Peripherals). Security researchers recommend turning it off." -BadgeColor "Cyan" -MsgColor "Muted" -NoScroll -NoDiag
        }
        # Running processes are never closed; say what the user can do about them
        if ($procs.Count -gt 0) {
            $procNames = @($procs | ForEach-Object { "$($_.Name)" })
            if (@($procNames | Where-Object { $_ -match '(?i)^(NVIDIA Overlay|nvsphelper64)' }).Count) {
                Add-Log -Badge "  [TIP] " -Message "NVIDIA Overlay runs outside your games. To stop it, turn off NVIDIA Overlay in the NVIDIA app (Settings > Features). Blocking NVIDIA's capture DLL already keeps it out of games." -BadgeColor "Cyan" -MsgColor "Muted" -NoScroll -NoDiag
            }
            if (@($procNames | Where-Object { $_ -match '(?i)^XboxPc(AppFT|Tray)' }).Count) {
                Add-Log -Badge "  [TIP] " -Message "The Xbox app keeps running in the background. To stop it, open the Xbox app > Settings > App and turn off 'Launch Xbox when I start my computer' and 'On close, minimize the app to the system tray' (or turn Xbox off in Windows Settings > Apps > Startup). Game Pass games still start without it running." -BadgeColor "Cyan" -MsgColor "Muted" -NoScroll -NoDiag
            }
            if (@($procNames | Where-Object { $_ -match '(?i)^(WidgetBoard|MicrosoftStartFeedProvider)$' }).Count) {
                Add-Log -Badge "  [TIP] " -Message "Windows Widgets (and its news feed, which uses Microsoft Edge WebView2) is running. To turn it off, go to Settings > Personalisation > Taskbar and switch Widgets off. Some Windows builds don't let ZeroHook's 'Windows extras' do this." -BadgeColor "Cyan" -MsgColor "Muted" -NoScroll -NoDiag
            }
            if (@($procNames | Where-Object { $_ -match '(?i)^AMD Ryzen Master' }).Count) {
                Add-Log -Badge "  [TIP] " -Message "AMD Ryzen Master keeps reading your CPU's sensors while it is open, even minimized. Those constant reads can cost 1% lows, so close it before you play. Settings you applied in it stay on after you close it." -BadgeColor "Cyan" -MsgColor "Muted" -NoScroll -NoDiag
            }
            if (@($procNames | Where-Object { $_ -match '(?i)^HPMediaNetwork' }).Count) {
                Add-Log -Badge "  [TIP] " -Message "HP Media Network shows HP's 'Featured Offer' ad notifications. Turn off offers in myHP > Privacy, or turn off its notifications in Windows Settings > System > Notifications." -BadgeColor "Cyan" -MsgColor "Muted" -NoScroll -NoDiag
            }
            $startupKinds = @("SERVICE", "RUN", "SHORTCUT", "TASK")
            $startupBlocked = @($items | Where-Object { $_.Kind -in $startupKinds -and $_.Level -eq "Blocked" }).Count
            $startupActive = @($items | Where-Object { $_.Kind -in $startupKinds -and $_.Level -in @("Active", "Kept") }).Count
            if ($startupBlocked -gt 0 -and $startupActive -eq 0) {
                Add-Log -Badge "  [TIP] " -Message "It no longer starts with Windows. Close it, or restart Windows, to free the memory it is using now." -BadgeColor "Cyan" -MsgColor "Muted" -NoScroll -NoDiag
            }
        }
    }
    if ($ShowSteamTip -or ($AppFilter -eq "STEAM")) { Add-SteamClientTipToLog -NoScroll -NoDiag }
    if ($AppFilter -eq "ALL APPS" -and $CategoryFilter -eq "ALL") { Add-GameInputTipToLog }
    if (-not $KeepScroll) { $LogBox.ScrollToEnd() }
    Write-DiagnosticLog -Level "DEBUG" -Source "UI" -Message "Rendered log -> AppFilter='$AppFilter', CategoryFilter='$CategoryFilter', Entries=$($Entries.Count)"
}

# Lets the window repaint and handle input (moving, resizing) in the middle of a long scan.
# Button clicks during the launch scan are held back by Invoke-UiAction until the scan is done.
function Invoke-UiYield {
    try { $Window.Dispatcher.Invoke([Action]{ }, [System.Windows.Threading.DispatcherPriority]::Background) } catch { }
}

# --- PROGRESS BAR ---
# A thin bar above the activity log while the launch scan or a Block/Restore action runs. The window repaints
# after each item (so the log fills in live and Windows never calls ZeroHook "Not responding"), and the
# buttons that change things are greyed out; Invoke-UiAction also refuses clicks while $Script:UiBusy is set.
$Script:UiBusy = $false
$Script:ProgressYieldSw = [System.Diagnostics.Stopwatch]::StartNew()
$ProgressLockedControls = @("BtnBlockAll", "BtnBlockOverlaysOnly", "BtnCustomBlock", "BtnRestoreSelected", "BtnRestoreAll",
                            "BtnToggleTask", "BtnGameLaunchers", "BtnRgbProtector", "BtnRefresh",
                            "ChkBlockFossilize", "ChkBlockAiServices", "ChkBlockTelemetry", "ChkBlockWindows", "ChkBlockUpdaters", "ChkBlockNvTelemetry", "ChkBlockDeepDvc", "ChkBlockAmdOverlay", "ChkBlockAmdSoftware",
                            "CmbAppFilter", "BtnQuickFilter", "BtnOverlayStatus", "BtnReapplyVulkan")

function Set-ProgressControlsEnabled {
    param([bool]$Enabled)
    foreach ($n in $ProgressLockedControls) {
        $c = $Window.FindName($n)
        if ($c) { $c.IsEnabled = $Enabled }
    }
}

function Start-UiProgress {
    param([string]$Text, [int]$Total = 0)
    $Script:UiBusy = $true
    try {
        $TxtProgress.Text = $Text
        $PrgAction.IsIndeterminate = ($Total -le 0)
        $PrgAction.Maximum = [Math]::Max(1, $Total)
        $PrgAction.Value = 0
        $PnlProgress.Visibility = [System.Windows.Visibility]::Visible
        Set-ProgressControlsEnabled $false
    } catch { Write-DiagnosticSkip -Source "UI" -Context "Show progress" -Target "PnlProgress" -ErrorRecord $_ }
    Invoke-UiYield
    $Script:ProgressYieldSw.Restart()
}

# Switches to a bar that fills item by item (after the list of items is known)
function Set-UiProgressTotal {
    param([int]$Total)
    if (-not $Script:UiBusy) { return }
    $PrgAction.IsIndeterminate = $false
    $PrgAction.Maximum = [Math]::Max(1, $Total)
    $PrgAction.Value = 0
}

# Moves the bar to $Done and shows what is being worked on. Repaints at most every 40 ms, so a long list
# does not spend more time drawing than working.
function Step-UiProgress {
    param([string]$Text, [int]$Done = -1, [switch]$NoCount)
    if (-not $Script:UiBusy) { return }
    if ($Done -ge 0) { $PrgAction.Value = [Math]::Min($Done, $PrgAction.Maximum) }
    $TxtProgress.Text = if ($NoCount -or $PrgAction.IsIndeterminate) { $Text } else { "$Text  ($([int]$PrgAction.Value + 1) / $([int]$PrgAction.Maximum))" }
    if ($Script:ProgressYieldSw.ElapsedMilliseconds -ge 40) {
        Invoke-UiYield
        $Script:ProgressYieldSw.Restart()
    }
}

# Back to a moving bar for a last step of unknown length (for example the status refresh)
function Set-UiProgressWaiting {
    param([string]$Text)
    if (-not $Script:UiBusy) { return }
    $PrgAction.IsIndeterminate = $true
    $TxtProgress.Text = $Text
    Invoke-UiYield
    $Script:ProgressYieldSw.Restart()
}

function Stop-UiProgress {
    $Script:UiBusy = $false
    try {
        $PnlProgress.Visibility = [System.Windows.Visibility]::Collapsed
        $PrgAction.IsIndeterminate = $false
        Set-ProgressControlsEnabled $true
    } catch { Write-DiagnosticSkip -Source "UI" -Context "Hide progress" -Target "PnlProgress" -ErrorRecord $_ }
}

# What the bar says for each kind of item
function Get-ProgressLabel {
    param([string]$Kind, [switch]$Restore)
    $verb = if ($Restore) { "Restoring" } else { "Blocking" }
    switch ($Kind) {
        "DLL"      { "$verb overlay DLLs" }
        "VULKAN"   { "$verb Vulkan layers" }
        "GAMEBAR"  { if ($Restore) { "Turning Game DVR back on" } else { "Turning off Game DVR" } }
        "SVC"      { if ($Restore) { "Setting services back to automatic" } else { "Setting services to manual" } }
        "RUN"      { "$verb startup apps" }
        "SHORTCUT" { "$verb startup apps" }
        "TASK"     { "$verb scheduled tasks" }
        "REG"      { "$verb Windows settings" }
        default    { "$verb items" }
    }
}

function Update-Dashboard {
    # -Progressive (launch): each card is filled as soon as its part is scanned, and the window repaints
    # and takes input between parts, so it never looks frozen
    param([string]$Filter = "ALL", [switch]$ShowSteamTip, [switch]$RefreshStore, [switch]$Progressive)
    $steps = [System.Collections.Generic.List[string]]::new()
    $stepSw = [System.Diagnostics.Stopwatch]::StartNew()
    # Launch: the progress bar moves one step per part of the scan and names the next part
    $scanNext = @{ Store = "Reading scheduled tasks"; ReadTasks = "Checking Auto-Run"; AutoRunTask = "Checking overlay DLLs"
                   DLLs = "Checking Vulkan layers"; Vulkan = "Checking services"; Services = "Checking startup apps"
                   Startup = "Checking apps running in the background"; Launchers = "Checking Windows settings"; WindowsPolicies = "Building the log" }
    $scanStoreFirst = ($RefreshStore -or (-not $Script:StoreScanCompleted))
    # A hashtable, because & $step runs in its own scope and a plain counter would be reset each time
    $scanState = @{ Done = 0 }
    if ($Progressive) {
        $firstText = if ($scanStoreFirst) { "Finding your installed games" } else { "Reading scheduled tasks" }
        Start-UiProgress -Text "Scanning: $firstText..." -Total ($(if ($scanStoreFirst) { 9 } else { 8 }))
    }
    $step = {
        param([string]$Name)
        [void]$steps.Add("$Name=$($stepSw.ElapsedMilliseconds)ms")
        if ($Progressive) {
            $scanState.Done++
            try { $PrgAction.Value = $scanState.Done; if ($scanNext[$Name]) { $TxtProgress.Text = "Scanning: $($scanNext[$Name])..." } } catch { }
            Invoke-UiYield
        }
        $stepSw.Restart()
    }
    if ($scanStoreFirst) {
        $null = Get-InstalledStoreGames -Refresh
        & $step "Store"
    }

    $scanSw = [System.Diagnostics.Stopwatch]::StartNew()
    # One read of all scheduled tasks serves both the Auto-Run card and the startup card.
    # Get-ScheduledTask -TaskName lists every task internally too, so asking twice cost ~0.4 s.
    $AllTasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue)
    & $step "ReadTasks"
    $Task = $AllTasks | Where-Object { $_.TaskName -eq $TaskName -and $_.TaskPath -eq "\" } | Select-Object -First 1
    Update-AutoRunToggleButton -ExistingTask $Task
    if ($Task) { $TxtCardTaskStatus.Text = "ENABLED ($($Task.State))"; $TxtCardTaskStatus.Foreground = $BrushGreen }
    else { $TxtCardTaskStatus.Text = "NOT SET"; $TxtCardTaskStatus.Foreground = $BrushYellow }
    & $step "AutoRunTask"

    # Items the user kept on purpose (Exclusions List) are not counted as "still active": the cards count only
    # what ZeroHook should block, and the subtitle notes how many were kept
    $exKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($ex in @(Get-SavedExclusions)) { if ($ex) { [void]$exKeys.Add((Get-ExclusionKey $ex)) } }
    $isKept = { param([string]$Id) ($exKeys.Count -gt 0) -and $exKeys.Contains((Get-ExclusionKey $Id)) }
    $dot = [string][char]0x00B7
    # The kept count is yellow, so items on the Exclusions List stand out next to the grey description
    $setSub = {
        param($Box, [string]$Base, [int]$Kept)
        $Box.Inlines.Clear()
        [void]$Box.Inlines.Add((New-Object System.Windows.Documents.Run $Base))
        if ($Kept -gt 0) {
            [void]$Box.Inlines.Add((New-Object System.Windows.Documents.Run "  $dot  "))
            $keptRun = New-Object System.Windows.Documents.Run "$Kept kept (Exclusions)"
            $keptRun.Foreground = $BrushYellow
            [void]$Box.Inlines.Add($keptRun)
        }
    }

    # Windows game capture (Game DVR) is shown with the overlay and capture DLLs: it is a setting, not a file,
    # so it gets its own "+ DVR ..." next to the file count
    $GameBarOff = Get-GameBarStatus
    $GameBarKept = (-not $GameBarOff) -and (& $isKept "GAMEBAR|XBOX")
    $dvrText = if ($GameBarOff) { "OFF" } elseif ($GameBarKept) { "KEPT" } else { "ON" }
    $Dlls = @(Get-OverlayDLLs)
    $BlockedDlls = @($Dlls | Where-Object { $_.IsBlocked }).Count
    $KeptDlls = @($Dlls | Where-Object { -not $_.IsBlocked -and (& $isKept "DLL|$($_.FullName)") }).Count
    $TotalDlls = $Dlls.Count - $KeptDlls
    $dvrOk = ($GameBarOff -or $GameBarKept)
    if ($Dlls.Count -eq 0) { $TxtCardDllStatus.Text = "NO DLLS + DVR $dvrText"; $TxtCardDllStatus.Foreground = $(if ($dvrOk) { $BrushGreen } else { $BrushRed }) }
    else {
        $TxtCardDllStatus.Text = "$BlockedDlls / $TotalDlls BLOCKED + DVR $dvrText"
        $TxtCardDllStatus.Foreground = $(if ($BlockedDlls -eq $TotalDlls -and $dvrOk) { $BrushGreen } else { $BrushRed })
    }
    & $setSub $TxtCardDllSub "Steam, Discord, NVIDIA, OBS, Game DVR..." ($KeptDlls + [int]$GameBarKept)
    & $step "DLLs"

    $VulkanLayers = @(Get-VulkanLayersList)
    $DisabledLayers = @($VulkanLayers | Where-Object { $_.IsDisabled }).Count
    $KeptLayers = @($VulkanLayers | Where-Object { -not $_.IsDisabled -and (& $isKept "VULKAN|$($_.Key)|$($_.Name)") }).Count
    $TotalLayers = $VulkanLayers.Count - $KeptLayers
    $BtnReapplyVulkan.Visibility = if ($VulkanLayers.Count -eq 0) { [System.Windows.Visibility]::Collapsed } else { [System.Windows.Visibility]::Visible }
    if ($VulkanLayers.Count -eq 0) { $TxtCardVulkanStatus.Text = "NONE FOUND"; $TxtCardVulkanStatus.Foreground = $BrushGreen }
    elseif ($DisabledLayers -eq $TotalLayers) { $TxtCardVulkanStatus.Text = "$DisabledLayers / $TotalLayers OFF"; $TxtCardVulkanStatus.Foreground = $BrushGreen }
    else { $TxtCardVulkanStatus.Text = "$DisabledLayers / $TotalLayers OFF"; $TxtCardVulkanStatus.Foreground = $BrushYellow }
    & $setSub $TxtCardVulkanSub "Implicit layers loaded into Vulkan games" $KeptLayers
    & $step "Vulkan"

    $AllServices = @(Get-Service -ErrorAction SilentlyContinue)
    # AI assistant services are listed even with their setting off; the card only counts them while it is on
    $Services = @(Get-UtilityServices -AllServices $AllServices -IncludeOptional)
    # Read here (not in the startup step) so services can be kept with an app whose startup entry is excluded
    $StartupItems = @(Get-UtilityStartupItems -IncludeOptional)
    $Shortcuts = @(Get-UtilityStartupShortcuts)
    $keptApps = @(@($StartupItems | Where-Object { & $isKept "RUN|$($_.RunPath)|$($_.Name)" } | ForEach-Object { Get-AppGroupName "$($_.Name) $($_.Command)" }) +
                  @($Shortcuts | Where-Object { & $isKept "SHORTCUT|$($_.OrigFolder)|$($_.Name)" } | ForEach-Object { Get-AppGroupName "$($_.Name) $($_.FullPath)" }) |
                  Where-Object { $CompanionSkipGroups -notcontains $_ } | Sort-Object -Unique)
    $CountedSvcs = @($Services | Where-Object { -not (Test-OptionalItemOff -Kind "SVC" -Item $_) })
    $KeptSvcs = @($CountedSvcs | Where-Object {
        -not (Test-ServiceBlocked $_) -and ((& $isKept "SVC|$($_.Name)") -or ($keptApps -contains (Get-AppGroupName "$($_.Name) $($_.DisplayName)")))
    }).Count
    $ManualSvcs = @($CountedSvcs | Where-Object { Test-ServiceBlocked $_ }).Count
    $TotalSvcs = @($CountedSvcs).Count - $KeptSvcs
    if ($TotalSvcs -eq 0) { $TxtCardSvcStatus.Text = "NONE FOUND"; $TxtCardSvcStatus.Foreground = $BrushGreen }
    elseif ($ManualSvcs -eq $TotalSvcs) { $TxtCardSvcStatus.Text = "$ManualSvcs / $TotalSvcs MANUAL"; $TxtCardSvcStatus.Foreground = $BrushGreen }
    else { $TxtCardSvcStatus.Text = "$ManualSvcs / $TotalSvcs MANUAL"; $TxtCardSvcStatus.Foreground = $BrushYellow }
    & $setSub $TxtCardSvcSub "MSI, ASUS, Corsair, Razer, Claude, ChatGPT..." $KeptSvcs
    & $step "Services"

    $VendorTasks = @(Get-UtilityScheduledTasks -AllTasks $AllTasks -IncludeOptional)
    # Opt-in startup entries and tasks only count while their setting is on
    $CountedRun = @($StartupItems | Where-Object { -not [string]::IsNullOrWhiteSpace("$($_.Command)") -and -not (Test-OptionalItemOff -Kind "RUN" -Item $_) })
    $CountedTasks = @($VendorTasks | Where-Object { -not (Test-OptionalItemOff -Kind "TASK" -Item $_) -and -not ($_.State -ne "Disabled" -and (Test-WindowsRecurringTask $_)) })
    $DisabledRun = @($CountedRun | Where-Object { $_.IsDisabled }).Count
    $DisabledSc = @($Shortcuts | Where-Object { $_.IsDisabled }).Count
    $DisabledTasks = @($CountedTasks | Where-Object { $_.State -eq "Disabled" }).Count
    $KeptStartup = @($CountedRun | Where-Object { -not $_.IsDisabled -and (& $isKept "RUN|$($_.RunPath)|$($_.Name)") }).Count +
                   @($Shortcuts | Where-Object { -not $_.IsDisabled -and (& $isKept "SHORTCUT|$($_.OrigFolder)|$($_.Name)") }).Count +
                   @($CountedTasks | Where-Object { $_.State -ne "Disabled" -and (& $isKept "TASK|$($_.TaskPath)$($_.TaskName)") }).Count
    $TotalStartup = $CountedRun.Count + $Shortcuts.Count + $CountedTasks.Count - $KeptStartup
    $TotalDisabledStartup = $DisabledRun + $DisabledSc + $DisabledTasks
    if ($TotalStartup -eq 0) { $TxtCardStartupStatus.Text = "NONE FOUND"; $TxtCardStartupStatus.Foreground = $BrushGreen }
    elseif ($TotalDisabledStartup -eq $TotalStartup) { $TxtCardStartupStatus.Text = "$TotalDisabledStartup / $TotalStartup OFF"; $TxtCardStartupStatus.Foreground = $BrushGreen }
    else { $TxtCardStartupStatus.Text = "$TotalDisabledStartup / $TotalStartup OFF"; $TxtCardStartupStatus.Foreground = $BrushYellow }
    & $setSub $TxtCardStartupSub "Run keys, shortcuts and tasks" $KeptStartup
    & $step "Startup"

    $RunningProcs = @(Get-RunningLaunchers)
    $RunCount = $RunningProcs.Count
    # One app (Steam, Discord ...) usually runs several helper processes; the card counts apps
    $RunApps = @($RunningProcs | ForEach-Object { Get-AppGroupName $_.ProcessName } | Sort-Object -Unique).Count
    if ($RunCount -eq 0) { $TxtCardLauncherStatus.Text = "0 RUNNING"; $TxtCardLauncherStatus.Foreground = $BrushGreen }
    else { $TxtCardLauncherStatus.Text = "$RunApps RUNNING ($RunCount PROCESSES)"; $TxtCardLauncherStatus.Foreground = $BrushYellow }
    & $step "Launchers"

    $WindowsPolicies = @(Get-WindowsPolicyItems)
    & $step "WindowsPolicies"
    $scanSw.Stop()

    # A new scan replaces the Live tab's cached Steam Fossilize block state
    $Script:FossilizeBlockCache = $null
    $Script:ScanData = @{
        Task = $Task; Dlls = $Dlls; VulkanLayers = $VulkanLayers; GameBarOff = $GameBarOff
        Services = $Services; StartupItems = $StartupItems; Shortcuts = $Shortcuts
        VendorTasks = $VendorTasks; RunningProcs = $RunningProcs
        WindowsPolicies = $WindowsPolicies
        StoreGamesCount = @($Script:DetectedStoreGames).Count
        Time = [DateTime]::UtcNow
    }

    Write-DiagnosticLog -Level "INFO" -Source "SCAN" -Message "Dashboard scan completed in $($scanSw.ElapsedMilliseconds)ms | Task=$(if ($Task) { 'ON' } else { 'OFF' }) | DLLs=$BlockedDlls/$TotalDlls blocked | Vulkan=$DisabledLayers/$TotalLayers disabled, GameBarOff=$GameBarOff | Svcs=$ManualSvcs/$TotalSvcs manual/disabled | Startup=$TotalDisabledStartup/$TotalStartup disabled | Kept=DLL $KeptDlls, Vulkan $KeptLayers, Svc $KeptSvcs, Startup $KeptStartup | Launchers=$RunApps app(s), $RunCount process(es) | StoreGames=$(@($Script:DetectedStoreGames).Count)" -ForceTrim
    Write-DiagnosticLog -Level "INFO" -Source "SCAN" -Message "Scan steps: $($steps -join ', ')"

    if ($Filter -ne "NONE") {
        $Script:CurrentCategoryFilter = $Filter
        $SelectedApp = if ($CmbAppFilter.SelectedItem) { [string]$CmbAppFilter.SelectedItem } else { "ALL APPS" }
        Render-PerAppSummary -AppFilter $SelectedApp -CategoryFilter $Script:CurrentCategoryFilter -ShowSteamTip:$ShowSteamTip
    }
}

# Plain-language explanation behind the ? next to 'Block Steam Fossilize', in ZeroHook's own window style
function Show-SteamFossilizeInfo {
    [xml]$FzXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Steam Fossilize - ZeroHook"
        Height="720" Width="640" MinHeight="420" MinWidth="480"
        WindowStartupLocation="CenterOwner"
        Background="#131316" Foreground="#E4E4E7"
        FontFamily="Segoe UI" UseLayoutRounding="True">
    <Window.Resources>
$ThemeResources
    </Window.Resources>
    <Grid Margin="18,16,18,16">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <DockPanel Grid.Row="0" Margin="0,0,0,12" LastChildFill="True">
            <Border x:Name="FzPill" DockPanel.Dock="Right" CornerRadius="10" Padding="10,3" VerticalAlignment="Center" BorderThickness="1">
                <TextBlock x:Name="FzPillText" FontSize="11.5" FontWeight="Bold"/>
            </Border>
            <StackPanel>
                <TextBlock Text="Steam Fossilize" FontSize="18" FontWeight="Bold" Foreground="#FFFFFF"/>
                <TextBlock Text="What it does, and why ZeroHook blocks it" FontSize="12" Foreground="{StaticResource Muted}" Margin="0,3,0,0"/>
            </StackPanel>
        </DockPanel>
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto">
            <StackPanel x:Name="FzPanel" Margin="0,0,10,0"/>
        </ScrollViewer>
        <DockPanel Grid.Row="2" Margin="0,12,0,0">
            <Button x:Name="BtnFzClose" DockPanel.Dock="Right" Content="Close" Padding="22,4" VerticalAlignment="Center"/>
            <TextBlock Text="Ticked = blocked (recommended). Untick to allow it again; ZeroHook puts back anything it blocked."
                       FontSize="11.5" Foreground="{StaticResource Muted}" TextWrapping="Wrap" VerticalAlignment="Center" Margin="0,0,14,0"/>
        </DockPanel>
    </Grid>
</Window>
"@
    $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $FzXaml))
    $win.Owner = $Window
    Enable-DarkTitleBar $win
    if ($ZeroHookLogo) { $win.Icon = $ZeroHookLogo }
    $bc = [System.Windows.Media.BrushConverter]::new()
    $panel = $win.FindName("FzPanel")
    # Not named $bullet: PowerShell names are not case-sensitive, so the -Bullet switch below would hide it
    $dotChar = [string][char]0x2022

    # Current state in the top-right corner
    $blocked = [bool](Get-BlockSteamFossilize)
    $pill = $win.FindName("FzPill"); $pillText = $win.FindName("FzPillText")
    $pillText.Text = if ($blocked) { "BLOCKED" } else { "ALLOWED" }
    $pillText.Foreground = $bc.ConvertFromString($(if ($blocked) { "#4ADE80" } else { "#FBBF24" }))
    $pill.BorderBrush = $bc.ConvertFromString($(if ($blocked) { "#166534" } else { "#854D0E" }))
    $pill.Background = $bc.ConvertFromString($(if ($blocked) { "#0F2A1A" } else { "#2A2110" }))

    $addHeading = {
        param([string]$Text, [string]$Color)
        $t = New-Object System.Windows.Controls.TextBlock
        $t.Text = $Text; $t.FontSize = 11.5; $t.FontWeight = [System.Windows.FontWeights]::SemiBold
        $t.Foreground = $bc.ConvertFromString($Color); $t.Margin = [System.Windows.Thickness]::new(0, 14, 0, 6)
        [void]$panel.Children.Add($t)
    }
    $addText = {
        param([string]$Text, [switch]$Bullet)
        $t = New-Object System.Windows.Controls.TextBlock
        $t.Text = if ($Bullet) { "$dotChar  $Text" } else { $Text }
        $t.TextWrapping = [System.Windows.TextWrapping]::Wrap; $t.FontSize = 13; $t.LineHeight = 19
        $t.Foreground = $bc.ConvertFromString("#D4D4D8")
        $t.Margin = if ($Bullet) { [System.Windows.Thickness]::new(6, 2, 0, 4) } else { [System.Windows.Thickness]::new(0, 0, 0, 6) }
        [void]$panel.Children.Add($t)
    }

    & $addHeading "WHAT IS IT?" "#38BDF8"
    & $addText "Steam loads a small add-on into games that draw with Vulkan, including DirectX games that run through DXVK or VKD3D. Games that only use DirectX or OpenGL never load it."
    & $addText "It records the shaders each game builds, so Steam can make shared shader caches for other players."

    & $addHeading "DOES IT SLOW MY GAMES DOWN?" "#FBBF24"
    & $addText -Bullet "Usually only a little. It works when a game builds a new shader, which already causes a short hitch, and adds well under 1 ms per shader."
    & $addText -Bullet "But since January 2026 Steam can switch on an extra recording mode. Then the add-on runs thousands of times every frame."
    & $addText -Bullet "Steam decides this each time a game starts and does not tell you. The Live DLL Hooks tab shows whether it is on for a running game."

    # The measured cost, as a highlighted box
    $box = New-Object System.Windows.Controls.Border
    $box.Background = $bc.ConvertFromString("#1C1C21"); $box.BorderBrush = $bc.ConvertFromString("#3F3F46")
    $box.BorderThickness = [System.Windows.Thickness]::new(1); $box.CornerRadius = [System.Windows.CornerRadius]::new(8)
    $box.Padding = [System.Windows.Thickness]::new(14, 10, 14, 10); $box.Margin = [System.Windows.Thickness]::new(0, 6, 0, 4)
    $grid = New-Object System.Windows.Controls.Primitives.UniformGrid
    $grid.Columns = 3
    foreach ($stat in @(
            @("+0.3 to 3.8 ms", "added to every frame with the recording mode on"),
            @("up to +11 ms", "on the slowest 1% of frames"),
            @("6.9 ms", "is a whole frame at 144 FPS, for scale"))) {
        $sp = New-Object System.Windows.Controls.StackPanel
        $sp.Margin = [System.Windows.Thickness]::new(0, 0, 10, 0)
        $big = New-Object System.Windows.Controls.TextBlock
        $big.Text = $stat[0]; $big.FontSize = 17; $big.FontWeight = [System.Windows.FontWeights]::Bold
        $big.Foreground = $bc.ConvertFromString("#F87171")
        $small = New-Object System.Windows.Controls.TextBlock
        $small.Text = $stat[1]; $small.FontSize = 11.5; $small.TextWrapping = [System.Windows.TextWrapping]::Wrap
        $small.Foreground = $bc.ConvertFromString("#9CA3AF"); $small.Margin = [System.Windows.Thickness]::new(0, 2, 0, 0)
        [void]$sp.Children.Add($big); [void]$sp.Children.Add($small)
        [void]$grid.Children.Add($sp)
    }
    $box.Child = $grid
    [void]$panel.Children.Add($box)
    $note = New-Object System.Windows.Controls.TextBlock
    $note.Text = "Measured by testing Valve's own Fossilize code on a small test machine. Gaming PCs with more cores should see less, but the pattern is the same."
    $note.FontSize = 11.5; $note.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $note.Foreground = $bc.ConvertFromString("#6B7280"); $note.Margin = [System.Windows.Thickness]::new(0, 2, 0, 4)
    [void]$panel.Children.Add($note)

    & $addHeading "WHAT HAPPENS IF I BLOCK IT?" "#4ADE80"
    & $addText -Bullet "Your games run without the add-on. Your graphics driver keeps caching shaders as usual."
    & $addText -Bullet "Steam stops collecting shader data from your PC."
    & $addText -Bullet "Steam still downloads and processes its shader pre-caches (shown as Processing Vulkan shaders). Only the recording on your PC stops."

    $win.FindName("BtnFzClose").Add_Click({ $win.Close() })
    [void]$win.ShowDialog()
}

# --- RGB PROTECTOR UI ---
# The options-row button shows whether RGB protector is on; everything else is in its window
# --- GAME LAUNCHERS UI ---
function Update-GameLaunchersButton {
    $n = @(Get-BlockedGameLaunchers).Count
    $BtnGameLaunchers.Content = if ($n -gt 0) { "Game launchers: $n off" } else { "Game launchers: Off" }
    $BtnGameLaunchers.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString($(if ($n -gt 0) { "#4ADE80" } else { "#38BDF8" }))
}

# Lets the user choose which game launchers may not start with Windows. Save blocks newly ticked ones and
# restores unticked ones straight away; Block Everything and Auto-Run follow the same choice afterwards.
function Show-GameLaunchersWindow {
    [xml]$GlXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Game launchers - ZeroHook"
        Width="600" SizeToContent="Height" ResizeMode="NoResize"
        WindowStartupLocation="CenterOwner"
        Background="#131316" Foreground="#E4E4E7"
        FontFamily="Segoe UI" UseLayoutRounding="True">
    <Window.Resources>
$ThemeResources
    </Window.Resources>
    <StackPanel Margin="20,16,20,16">
        <TextBlock Text="Game launchers at startup" FontSize="18" FontWeight="Bold" Foreground="#FFFFFF"/>
        <TextBlock Text="Tick the launchers that should not start with Windows." FontSize="12" Foreground="{StaticResource Muted}" Margin="0,3,0,12"/>
        <StackPanel x:Name="GlPanel"/>
        <TextBlock x:Name="TxtGlNote" FontSize="12" Foreground="{StaticResource Muted}" TextWrapping="Wrap" LineHeight="17" Margin="0,12,0,0"
                   Text="Games still open their launcher when you start them, and you can open any launcher yourself. Steam is not listed: Auto-Run needs it to start with Windows to keep its Vulkan layers blocked."/>
        <DockPanel Margin="0,16,0,0" LastChildFill="False">
            <Button x:Name="BtnGlClose" DockPanel.Dock="Right" Content="Close" Padding="22,4" Margin="8,0,0,0"/>
            <Button x:Name="BtnGlSave" DockPanel.Dock="Right" Content="Save" Padding="22,4" FontWeight="SemiBold"/>
        </DockPanel>
    </StackPanel>
</Window>
"@
    $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $GlXaml))
    $win.Owner = $Window
    Enable-DarkTitleBar $win
    if ($ZeroHookLogo) { $win.Icon = $ZeroHookLogo }
    $bc = [System.Windows.Media.BrushConverter]::new()
    $panel = $win.FindName("GlPanel")
    $selected = @(Get-BlockedGameLaunchers)
    $targets = @(Get-BlockTargets -Kinds @("RUN") -ExcludedIds @(Get-SavedExclusions) -IncludeOptional)
    $rows = @()
    foreach ($key in $GameLauncherProfiles.Keys) {
        $mine = @($targets | Where-Object { (Get-OptionalCategoryKey -Kind "RUN" -Item $_.RawObject) -eq "LAUNCHER_$key" })
        # An entry with no program does nothing at sign-in (GOG Galaxy leaves one when its own autostart is off)
        $live = @($mine | Where-Object { -not [string]::IsNullOrWhiteSpace("$($_.RawObject.Command)") })
        $g = New-Object System.Windows.Controls.Grid
        $g.Margin = [System.Windows.Thickness]::new(0, 3, 0, 3)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::new(220)
        $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        [void]$g.ColumnDefinitions.Add($c1); [void]$g.ColumnDefinitions.Add($c2)
        $chk = New-Object System.Windows.Controls.CheckBox
        $chk.Content = $GameLauncherProfiles[$key].Name; $chk.FontSize = 13.5; $chk.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $chk.IsChecked = ($selected -contains $key)
        # Ticking a launcher that does not start with Windows now keeps it that way: Block Everything and Auto-Run
        # turn it off again if it adds itself to startup later (for example after an update)
        $info = New-Object System.Windows.Controls.TextBlock
        $info.FontSize = 12; $info.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        # Without a startup entry the launcher is either not installed or its own autostart setting is off
        if ($live.Count -eq 0) {
            $info.Text = "Doesn't start with Windows"; $info.Foreground = $bc.ConvertFromString("#9CA3AF")
        } elseif (@($live | Where-Object { $_.IsExcluded }).Count) {
            $info.Text = "On your Exclusions List, so it keeps starting with Windows"; $info.Foreground = $bc.ConvertFromString("#FBBF24")
        } elseif (@($live | Where-Object { -not $_.IsBlocked }).Count) {
            $info.Text = "Starts with Windows now"; $info.Foreground = $bc.ConvertFromString("#F87171")
        } else {
            # Its startup entry is switched off: same result as having none, so it is shown the same way
            $info.Text = "Doesn't start with Windows"; $info.Foreground = $bc.ConvertFromString("#9CA3AF")
        }
        [System.Windows.Controls.Grid]::SetColumn($chk, 0); [System.Windows.Controls.Grid]::SetColumn($info, 1)
        [void]$g.Children.Add($chk); [void]$g.Children.Add($info)
        [void]$panel.Children.Add($g)
        $rows += [PSCustomObject]@{ Key = $key; Check = $chk }
    }
    $win.FindName("BtnGlSave").Add_Click({
        Invoke-UiAction "Save game launchers" {
            $before = @(Get-BlockedGameLaunchers)
            $after = @($rows | Where-Object { $_.Check.IsChecked } | ForEach-Object { $_.Key })
            Set-BlockedGameLaunchers -Keys $after
            Clear-Log "ACTIVITY LOG - GAME LAUNCHERS AT STARTUP"
            $changed = 0
            foreach ($key in $GameLauncherProfiles.Keys) {
                $name = $GameLauncherProfiles[$key].Name
                if ($after -contains $key -and $before -notcontains $key) {
                    Add-Log -Badge "[SETTING] " -Message "$name no longer starts with Windows." -BadgeColor "Cyan" -NoScroll
                    [void](Invoke-BlockOptionalTargets -Key "LAUNCHER_$key"); $changed++
                } elseif ($before -contains $key -and $after -notcontains $key) {
                    Add-Log -Badge "[SETTING] " -Message "$name may start with Windows again." -BadgeColor "Cyan" -NoScroll
                    [void](Restore-OptionalTargets -Key "LAUNCHER_$key"); $changed++
                }
            }
            if ($changed -eq 0) { Add-Log -Message "Nothing changed." -MsgColor "Muted" -NoScroll }
            else { Add-Log -Message "Games still open their launcher when you start them. Steam keeps starting with Windows." -MsgColor "Muted" -NoScroll }
            Add-Log -Badge "`n=== DONE ===" -BadgeColor "Cyan"
            Update-GameLaunchersButton
            Update-Dashboard -Filter "NONE"
            $win.Close()
        }
    })
    $win.FindName("BtnGlClose").Add_Click({ $win.Close() })
    [void]$win.ShowDialog()
}

function Update-RgbProtectorButton {
    $on = [bool](Get-RgbProtectorEnabled)
    $BtnRgbProtector.Content = "RGB protector (experimental): $(if ($on) { 'On' } else { 'Off' })"
    $BtnRgbProtector.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString($(if ($on) { "#4ADE80" } else { "#C084FC" }))
}

function Invoke-ToggleRgbProtector {
    param([bool]$Enabled)
    $enabled = $Enabled
    Set-RgbProtectorEnabled -Enabled $enabled
    Update-RgbProtectorButton
    if (-not $enabled) {
        Clear-Log "ACTIVITY LOG - RGB PROTECTOR OFF"
        Add-Log -Badge "[SETTING] " -Message "RGB protector is off. Your RGB apps stay blocked and are no longer started at sign-in." -BadgeColor "Cyan"
        return
    }
    Clear-Log "ACTIVITY LOG - RGB PROTECTOR ON (EXPERIMENTAL)"
    Add-Log -Badge "[SETTING] " -Message "About a minute after you sign in, Auto-Run starts your RGB apps, waits while they set your lighting, then closes them." -BadgeColor "Cyan" -NoScroll
    $apps = @(Get-RgbProtectorApps | Where-Object { $_.Selected -and $_.Installed })
    if ($apps.Count -eq 0) {
        Add-Log -Badge "[NOTE] " -Message "No ticked RGB app was found on this PC (supported: $(@($RgbProtectorProfiles.Values | ForEach-Object { $_.Name }) -join ', ')). Check the list in the RGB protector window." -BadgeColor "Yellow" -NoScroll
    }
    $withSignalRgb = [bool](@($apps | Where-Object { $_.Key -eq "SIGNALRGB" }).Count)
    foreach ($a in $apps) {
        if ($a.Excluded) { Add-Log -Badge "[RGB][SKIPPED] " -Message "$($a.Name) - on your Exclusions List, so it already starts with Windows" -BadgeColor "Yellow" -NoScroll; continue }
        if ($withSignalRgb -and (Test-RgbIcueServiceOnly $a)) { Add-Log -Badge "[RGB][SKIPPED] " -Message "$($a.Name) - $RgbIcueSkipDetail" -BadgeColor "Yellow" -NoScroll; continue }
        Add-Log -Badge "[RGB] " -Message "$($a.Name) - closes after $($a.Wait)s" -BadgeColor "Purple" -NoScroll
    }
    if (-not (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue)) {
        Add-Log -Badge "[NOTE] " -Message "Auto-Run is off. RGB protector runs as part of Auto-Run, so turn Auto-Run on as well." -BadgeColor "Yellow" -NoScroll
    }
    Add-Log -Message "Animated effects, and devices that need the app running (many keyboards and mice), go back to their own default when the app closes. Use Test now in the RGB protector window to see the result." -MsgColor "Muted" -NoScroll
    if (@($apps | Where-Object { $_.Key -eq "MSI" }).Count) { Add-Log -Message $RgbMsiNote -MsgColor "Muted" -NoScroll }
    Add-Log -Badge "`n=== DONE ===" -BadgeColor "Cyan"
}

# Writes the result of a test or Auto-Run to the activity log
function Add-RgbResultLog {
    param($Results)
    $any = $false
    foreach ($r in $Results) {
        $any = $true
        $color = switch ("$($r.Status)") { "APPLIED" { "Green" } "SKIPPED" { "Yellow" } default { "Red" } }
        Add-Log -Badge "[RGB $($r.Status)] " -Message "$($r.Name) - $($r.Detail)" -BadgeColor $color -MsgColor $(if ("$($r.Status)" -eq "FAILED") { "Red" } else { "Gray" }) -NoScroll
    }
    if (-not $any) { Add-Log -Message "No ticked RGB app was found on this PC." -MsgColor "Muted" -NoScroll }
}

function Show-RgbProtectorWindow {
    [xml]$RgbXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="RGB protector - ZeroHook"
        Height="760" Width="660" MinHeight="460" MinWidth="500"
        WindowStartupLocation="CenterOwner"
        Background="#131316" Foreground="#E4E4E7"
        FontFamily="Segoe UI" UseLayoutRounding="True">
    <Window.Resources>
$ThemeResources
    </Window.Resources>
    <Grid Margin="18,16,18,16">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <DockPanel Grid.Row="0" Margin="0,0,0,12" LastChildFill="True">
            <Border DockPanel.Dock="Right" CornerRadius="10" Padding="10,3" VerticalAlignment="Center" BorderThickness="1" BorderBrush="#6B21A8" Background="#1E1029">
                <TextBlock Text="EXPERIMENTAL" FontSize="11.5" FontWeight="Bold" Foreground="#C084FC"/>
            </Border>
            <StackPanel>
                <TextBlock Text="RGB protector" FontSize="18" FontWeight="Bold" Foreground="#FFFFFF"/>
                <TextBlock Text="Keep your lighting while your RGB apps stay blocked" FontSize="12" Foreground="{StaticResource Muted}" Margin="0,3,0,0"/>
            </StackPanel>
        </DockPanel>
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto">
            <StackPanel x:Name="RgbPanel" Margin="0,0,10,0"/>
        </ScrollViewer>
        <DockPanel Grid.Row="2" Margin="0,12,0,0">
            <Button x:Name="BtnRgbClose" DockPanel.Dock="Right" Content="Close" Padding="22,4" Margin="8,0,0,0" VerticalAlignment="Center"/>
            <Button x:Name="BtnRgbSave" DockPanel.Dock="Right" Content="Save" Padding="22,4" Margin="8,0,0,0" VerticalAlignment="Center"/>
            <Button x:Name="BtnRgbTest" DockPanel.Dock="Right" Content="Test now" Padding="18,4" VerticalAlignment="Center" Foreground="#C084FC"
                    ToolTip="Saves, then starts the ticked apps, waits, and closes them, just like at sign-in"/>
            <TextBlock x:Name="TxtRgbStatus" Text="Ticked apps are saved right away. Click Save after changing the seconds." FontSize="11.5" Foreground="{StaticResource Muted}"
                       TextWrapping="Wrap" VerticalAlignment="Center" Margin="0,0,14,0"/>
        </DockPanel>
    </Grid>
</Window>
"@
    $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $RgbXaml))
    $win.Owner = $Window
    Enable-DarkTitleBar $win
    if ($ZeroHookLogo) { $win.Icon = $ZeroHookLogo }
    $bc = [System.Windows.Media.BrushConverter]::new()
    $panel = $win.FindName("RgbPanel")
    $status = $win.FindName("TxtRgbStatus")
    $dotChar = [string][char]0x2022

    # On/off switch, applied straight away like the other options
    $onBox = New-Object System.Windows.Controls.Border
    $onBox.Background = $bc.ConvertFromString("#1C1C21"); $onBox.BorderBrush = $bc.ConvertFromString("#3F3F46")
    $onBox.BorderThickness = [System.Windows.Thickness]::new(1); $onBox.CornerRadius = [System.Windows.CornerRadius]::new(8)
    $onBox.Padding = [System.Windows.Thickness]::new(14, 10, 14, 10)
    $onStack = New-Object System.Windows.Controls.StackPanel
    $chkOn = New-Object System.Windows.Controls.CheckBox
    $chkOn.Content = "Turn on RGB protector"; $chkOn.FontSize = 14; $chkOn.FontWeight = [System.Windows.FontWeights]::SemiBold
    $chkOn.IsChecked = [bool](Get-RgbProtectorEnabled)
    $onNote = New-Object System.Windows.Controls.TextBlock
    $onNote.FontSize = 11.5; $onNote.TextWrapping = [System.Windows.TextWrapping]::Wrap; $onNote.Margin = [System.Windows.Thickness]::new(26, 3, 0, 0)
    $setOnNote = {
        $hasTask = [bool](Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue)
        if ($chkOn.IsChecked -and -not $hasTask) {
            $onNote.Text = "Auto-Run is off. RGB protector runs as part of Auto-Run, so turn Auto-Run on as well."
            $onNote.Foreground = $bc.ConvertFromString("#FBBF24")
        } else {
            $onNote.Text = if ($chkOn.IsChecked) { "On: the apps ticked below are started at sign-in." } else { "Off: your RGB apps stay blocked and are not started at sign-in." }
            $onNote.Foreground = $bc.ConvertFromString("#9CA3AF")
        }
    }
    & $setOnNote
    $chkOn.Add_Click({
        Invoke-UiAction "Toggle RGB protector" {
            Invoke-ToggleRgbProtector -Enabled ([bool]$chkOn.IsChecked)
            & $setOnNote
        }
    })
    [void]$onStack.Children.Add($chkOn); [void]$onStack.Children.Add($onNote)
    $onBox.Child = $onStack
    [void]$panel.Children.Add($onBox)

    $addHeading = {
        param([string]$Text, [string]$Color)
        $t = New-Object System.Windows.Controls.TextBlock
        $t.Text = $Text; $t.FontSize = 11.5; $t.FontWeight = [System.Windows.FontWeights]::SemiBold
        $t.Foreground = $bc.ConvertFromString($Color); $t.Margin = [System.Windows.Thickness]::new(0, 14, 0, 6)
        [void]$panel.Children.Add($t)
    }
    $addText = {
        param([string]$Text)
        $t = New-Object System.Windows.Controls.TextBlock
        $t.Text = "$dotChar  $Text"
        $t.TextWrapping = [System.Windows.TextWrapping]::Wrap; $t.FontSize = 13; $t.LineHeight = 19
        $t.Foreground = $bc.ConvertFromString("#D4D4D8"); $t.Margin = [System.Windows.Thickness]::new(6, 2, 0, 4)
        [void]$panel.Children.Add($t)
    }

    & $addHeading "HOW IT WORKS" "#38BDF8"
    & $addText "Your RGB apps stay blocked, so they don't run in the background while you play. While running, they keep polling sensors and talking to your RAM, motherboard and fans to update lighting and temperatures. Those small, constant interruptions can cost 1% lows and cause uneven frame pacing."
    & $addText "About a minute after you sign in, Auto-Run starts the apps ticked below, waits while they send your lighting to your devices, then closes them and their services again."
    & $addText "Their startup entries stay off the whole time, so a crash or power cut changes nothing."

    & $addHeading "WHAT TO EXPECT" "#FBBF24"
    & $addText "Lighting your devices can hold on their own stays, usually a static colour on motherboard headers, RAM and fans."
    & $addText "Animated effects, and devices that need the app running (many keyboards and mice), go back to their own default when the app closes."
    & $addText "Your lighting appears about a minute after sign-in, not straight away."

    & $addHeading "TIP" "#4ADE80"
    & $addText "If your devices have onboard memory (Corsair Device Memory Mode, Logitech On-Board Memory Mode), save your lighting there. Then they keep it without the app."
    & $addText "Click Test now to see the result before your next restart. It works whether RGB protector is on or off."

    & $addHeading "YOUR RGB APPS" "#C084FC"
    $rows = @()
    # Yellow note when two ticked apps fight over the same devices (shown under the list)
    $conflictNote = New-Object System.Windows.Controls.TextBlock
    $conflictNote.TextWrapping = [System.Windows.TextWrapping]::Wrap; $conflictNote.FontSize = 12; $conflictNote.LineHeight = 17
    $conflictNote.Foreground = $bc.ConvertFromString("#FBBF24"); $conflictNote.Margin = [System.Windows.Thickness]::new(6, 6, 0, 4)
    # Keys to save: what is ticked, plus apps that aren't installed keep their earlier choice (for when they are installed later)
    $tickedKeys = { $rows | Where-Object { ($_.Installed -and $_.Check.IsChecked) -or (-not $_.Installed -and $_.WasSelected) } | ForEach-Object { $_.Key } }
    $updateConflict = {
        $ticked = @($rows | Where-Object { $_.Check.IsChecked -and $_.Check.IsEnabled } | ForEach-Object { $_.Key })
        $notes = @()
        $icueServiceOnly = [bool](@($rows | Where-Object { $_.Key -eq "ICUE" -and $_.ServiceOnly }).Count)
        if ($ticked -contains "SIGNALRGB" -and $ticked -contains "ICUE" -and $icueServiceOnly) {
            $notes += "Corsair iCUE: only its service is installed here, not the iCUE app. SignalRGB controls Corsair devices and closes that service, so ZeroHook leaves iCUE out while SignalRGB is ticked. You can untick it."
        } elseif ($ticked -contains "SIGNALRGB" -and $ticked -contains "ICUE") {
            $notes += "SignalRGB also controls Corsair devices and closes iCUE's service (CorsairDeviceControlService) when both run, with a 'Conflicting Process Closed' message. Keep only one ticked unless you need iCUE for a device SignalRGB doesn't support."
        }
        if ($ticked -contains "SIGNALRGB" -and $ticked -contains "OPENRGB") {
            $notes += "SignalRGB and OpenRGB both control the same RGB devices, so whichever sets the lighting last wins and the other may report a conflict. Keep only one ticked unless each one handles different devices."
        }
        $conflictNote.Text = $notes -join "`n`n"
        $conflictNote.Visibility = if ($notes.Count) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
    }
    # Apps found on this PC first; apps that aren't installed are shown unticked and greyed out below them
    $rgbTargets = @(Get-BlockTargets -Kinds @("SVC", "RUN", "SHORTCUT", "TASK") -ExcludedIds @(Get-SavedExclusions))
    $allApps = @(Get-RgbProtectorApps -Targets $rgbTargets)
    foreach ($a in @(@($allApps | Where-Object { $_.Installed }) + @($allApps | Where-Object { -not $_.Installed }))) {
        $g = New-Object System.Windows.Controls.Grid
        $g.Margin = [System.Windows.Thickness]::new(0, 4, 0, 6)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
        $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::Auto
        [void]$g.ColumnDefinitions.Add($c1); [void]$g.ColumnDefinitions.Add($c2)
        $left = New-Object System.Windows.Controls.StackPanel
        $chk = New-Object System.Windows.Controls.CheckBox
        # Name with a TESTED / NOT TESTED YET pill: TESTED apps are confirmed working on real PCs
        $nameRow = New-Object System.Windows.Controls.StackPanel
        $nameRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
        $nameText = New-Object System.Windows.Controls.TextBlock
        $nameText.Text = $a.Name; $nameText.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        [void]$nameRow.Children.Add($nameText)
        $pill = if ($a.Profile.Tested) { New-UiPill -Text "TESTED" -Background "#14532D" -Foreground "#4ADE80" -Width 64 } else { New-UiPill -Text "NOT TESTED YET" -Background "#27272A" -Foreground "#A1A1AA" -Width 100 }
        $pill.Margin = [System.Windows.Thickness]::new(10, 2, 0, 0); $pill.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $pill.ToolTip = if ($a.Profile.Tested) { "Confirmed working on real PCs." } else { "Should work the same way, but hasn't been confirmed on a real PC yet. Use Test now to check." }
        [void]$nameRow.Children.Add($pill)
        $chk.Content = $nameRow; $chk.IsChecked = ($a.Selected -and $a.Installed); $chk.IsEnabled = $a.Installed
        $chk.FontSize = 13.5; $chk.FontWeight = [System.Windows.FontWeights]::SemiBold
        $info = New-Object System.Windows.Controls.TextBlock
        $info.Text = Get-RgbProtectorAppStatus $a
        $info.FontSize = 11.5; $info.TextWrapping = [System.Windows.TextWrapping]::Wrap; $info.Margin = [System.Windows.Thickness]::new(26, 2, 0, 0)
        $info.Foreground = $bc.ConvertFromString($(if (-not $a.Installed) { "#6B7280" } elseif ($a.Excluded) { "#FBBF24" } else { "#4ADE80" }))
        [void]$left.Children.Add($chk); [void]$left.Children.Add($info)
        $right = New-Object System.Windows.Controls.StackPanel
        $right.Orientation = [System.Windows.Controls.Orientation]::Horizontal; $right.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
        $lbl = New-Object System.Windows.Controls.TextBlock
        $lbl.Text = "Close after"; $lbl.FontSize = 12; $lbl.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $lbl.Foreground = $bc.ConvertFromString("#9CA3AF"); $lbl.Margin = [System.Windows.Thickness]::new(0, 0, 6, 0)
        $box = New-Object System.Windows.Controls.TextBox
        $box.Text = "$($a.Wait)"; $box.Width = 48; $box.IsEnabled = $a.Installed; $box.TextAlignment = [System.Windows.TextAlignment]::Center
        $box.ToolTip = "Seconds the app gets to set your lighting ($RgbProtectorMinWait to $RgbProtectorMaxWait). Raise it if your lights are not set in time."
        $sec = New-Object System.Windows.Controls.TextBlock
        $sec.Text = "s"; $sec.FontSize = 12; $sec.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $sec.Foreground = $bc.ConvertFromString("#9CA3AF"); $sec.Margin = [System.Windows.Thickness]::new(4, 0, 0, 0)
        [void]$right.Children.Add($lbl); [void]$right.Children.Add($box); [void]$right.Children.Add($sec)
        [System.Windows.Controls.Grid]::SetColumn($left, 0); [System.Windows.Controls.Grid]::SetColumn($right, 1)
        [void]$g.Children.Add($left); [void]$g.Children.Add($right)
        [void]$panel.Children.Add($g)
        $rows += [PSCustomObject]@{ Key = $a.Key; Check = $chk; Box = $box; ServiceOnly = [bool](Test-RgbIcueServiceOnly $a); Installed = [bool]$a.Installed; WasSelected = [bool]$a.Selected; Name = $a.Name }
        $chk.Add_Click({
            Invoke-UiAction "RGB protector: app ticked" -Quiet {
                & $updateConflict
                # Ticks are saved straight away, so closing the window never loses them
                $keys = @(& $tickedKeys)
                Save-ZeroHookSetting -Name "RgbProtectorApps" -Value @($keys)
                Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "RGB protector apps: $(if ($keys.Count) { $keys -join ', ' } else { 'none' })."
                $shown = @($rows | Where-Object { $_.Installed -and $_.Check.IsChecked } | ForEach-Object { $_.Name })
                $status.Text = "Saved: $(if ($shown.Count) { $shown -join ', ' } else { 'no apps ticked' })."
                $status.Foreground = $bc.ConvertFromString("#4ADE80")
            }
        })
    }
    & $updateConflict
    [void]$panel.Children.Add($conflictNote)
    if (@($allApps | Where-Object { $_.Key -eq "MSI" -and $_.Installed }).Count) {
        $msiNote = New-Object System.Windows.Controls.TextBlock
        $msiNote.Text = $RgbMsiNote
        $msiNote.TextWrapping = [System.Windows.TextWrapping]::Wrap; $msiNote.FontSize = 12; $msiNote.LineHeight = 17
        $msiNote.Foreground = $bc.ConvertFromString("#9CA3AF"); $msiNote.Margin = [System.Windows.Thickness]::new(6, 6, 0, 4)
        [void]$panel.Children.Add($msiNote)
    }

    # RGB apps RGB protector doesn't start, with the reason, so nobody thinks they were forgotten (no tick box)
    & $addHeading "OTHER RGB APPS" "#9CA3AF"
    $infoIntro = New-Object System.Windows.Controls.TextBlock
    $infoIntro.Text = "RGB protector doesn't start these. Here's why, and what to do instead."
    $infoIntro.TextWrapping = [System.Windows.TextWrapping]::Wrap; $infoIntro.FontSize = 12.5
    $infoIntro.Foreground = $bc.ConvertFromString("#D4D4D8"); $infoIntro.Margin = [System.Windows.Thickness]::new(6, 0, 0, 6)
    [void]$panel.Children.Add($infoIntro)
    $kindColors = @{
        "NOT NEEDED"   = @{ Bg = "#0C4A6E"; Fg = "#38BDF8"; Tip = "The hardware keeps your lighting without the app, so blocking it is all that's needed." }
        "NOT POSSIBLE" = @{ Bg = "#450A0A"; Fg = "#F87171"; Tip = "These devices only show your lighting while the app runs, so there is nothing to start and close." }
        "NOT INCLUDED" = @{ Bg = "#422006"; Fg = "#FBBF24"; Tip = "The app does more than lighting (fans, pumps), so closing it after sign-in isn't safe." }
    }
    $infoRows = foreach ($ia in $RgbInfoOnlyApps) {
        $hit = @($rgbTargets | Where-Object { (Get-RgbTargetText $_) -match $ia.Match }).Count
        $hit += @($ia.Exes | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) }).Count
        [PSCustomObject]@{ App = $ia; Found = ($hit -gt 0) }
    }
    foreach ($ir in @(@($infoRows | Where-Object { $_.Found }) + @($infoRows | Where-Object { -not $_.Found }))) {
        $ia = $ir.App
        $infoBox = New-Object System.Windows.Controls.StackPanel
        $infoBox.Margin = [System.Windows.Thickness]::new(6, 4, 0, 6)
        $infoHead = New-Object System.Windows.Controls.StackPanel
        $infoHead.Orientation = [System.Windows.Controls.Orientation]::Horizontal
        $nm = New-Object System.Windows.Controls.TextBlock
        $nm.Text = $ia.Name; $nm.FontSize = 13.5; $nm.FontWeight = [System.Windows.FontWeights]::SemiBold
        $nm.Foreground = $bc.ConvertFromString($(if ($ir.Found) { "#E4E4E7" } else { "#9CA3AF" })); $nm.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        [void]$infoHead.Children.Add($nm)
        $kc = $kindColors[$ia.Kind]
        $kp = New-UiPill -Text $ia.Kind -Background $kc.Bg -Foreground $kc.Fg -Width 96
        $kp.Margin = [System.Windows.Thickness]::new(10, 2, 0, 0); $kp.VerticalAlignment = [System.Windows.VerticalAlignment]::Center; $kp.ToolTip = $kc.Tip
        [void]$infoHead.Children.Add($kp)
        $fd = New-Object System.Windows.Controls.TextBlock
        $fd.Text = if ($ir.Found) { "Found on this PC" } else { "Not found on this PC" }
        $fd.FontSize = 11.5; $fd.Margin = [System.Windows.Thickness]::new(10, 0, 0, 0); $fd.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $fd.Foreground = $bc.ConvertFromString($(if ($ir.Found) { "#4ADE80" } else { "#6B7280" }))
        [void]$infoHead.Children.Add($fd)
        [void]$infoBox.Children.Add($infoHead)
        $why = New-Object System.Windows.Controls.TextBlock
        $why.Text = $ia.Text; $why.TextWrapping = [System.Windows.TextWrapping]::Wrap; $why.FontSize = 12; $why.LineHeight = 17
        $why.Foreground = $bc.ConvertFromString($(if ($ir.Found) { "#A1A1AA" } else { "#71717A" })); $why.Margin = [System.Windows.Thickness]::new(0, 3, 0, 0)
        [void]$infoBox.Children.Add($why)
        # Opt-in block for an app ZeroHook leaves alone by default (NZXT CAM)
        if ($ia.OptKey -and $ir.Found) {
            $optChk = New-Object System.Windows.Controls.CheckBox
            $optChk.Content = $OptionalBlockCategories[$ia.OptKey].Label
            $optChk.IsChecked = [bool](Get-OptionalCategoryEnabled $ia.OptKey)
            $optChk.FontSize = 12.5; $optChk.Margin = [System.Windows.Thickness]::new(0, 6, 0, 0)
            $optChk.ToolTip = "Blocks it from starting with Windows, like the other RGB apps. Untick to put it back."
            $optChk.Tag = $ia.OptKey
            $optChk.Add_Click({
                param($sender, $eventArgs)
                Invoke-UiAction "RGB protector: block NZXT CAM" {
                    $key = [string]$sender.Tag
                    $on = [bool]$sender.IsChecked
                    if ($key -eq "NZXT") { Set-BlockNzxtCam -Enabled $on }
                    Clear-Log "ACTIVITY LOG - $($OptionalBlockCategories[$key].Label.ToUpper()) $(if ($on) { 'ON' } else { 'OFF' })"
                    if ($on) {
                        Add-Log -Badge "[SETTING] " -Message "Blocking NZXT CAM. If your fans or pump depend on CAM, untick this again." -BadgeColor "Cyan" -NoScroll
                        [void](Invoke-BlockOptionalTargets -Key $key)
                    } else {
                        Add-Log -Badge "[SETTING] " -Message "NZXT CAM is no longer blocked. Restoring anything blocked earlier..." -BadgeColor "Cyan" -NoScroll
                        $n = Restore-OptionalTargets -Key $key
                        if ($n -eq 0) { Add-Log -Message "Nothing was blocked." -MsgColor "Muted" -NoScroll }
                    }
                    Add-Log -Badge "`n=== DONE ===" -BadgeColor "Cyan"
                    Update-Dashboard -Filter "NONE"
                    $status.Text = "Saved: $($OptionalBlockCategories[$key].Label) $(if ($on) { 'on' } else { 'off' })."
                    $status.Foreground = $bc.ConvertFromString("#4ADE80")
                }
            })
            [void]$infoBox.Children.Add($optChk)
        }
        [void]$panel.Children.Add($infoBox)
    }

    $save = {
        $keys = @()
        foreach ($r in $rows) {
            if (($r.Installed -and $r.Check.IsChecked) -or (-not $r.Installed -and $r.WasSelected)) { $keys += $r.Key }
            $n = 0
            if (-not [int]::TryParse($r.Box.Text.Trim(), [ref]$n)) { $n = [int]$RgbProtectorProfiles[$r.Key].Wait }
            $n = [Math]::Max($RgbProtectorMinWait, [Math]::Min($RgbProtectorMaxWait, $n))
            $r.Box.Text = "$n"
            Save-ZeroHookSetting -Name "RgbWait_$($r.Key)" -Value $n
        }
        Save-ZeroHookSetting -Name "RgbProtectorApps" -Value @($keys)
        Write-DiagnosticLog -Level "INFO" -Source "SETTINGS" -Message "RGB protector apps: $(if ($keys.Count) { $keys -join ', ' } else { 'none' })."
    }

    $win.FindName("BtnRgbSave").Add_Click({
        Invoke-UiAction "Save RGB protector apps" {
            & $save
            $status.Text = "Saved."
            $status.Foreground = $bc.ConvertFromString("#4ADE80")
        }
    })
    $btnTest = $win.FindName("BtnRgbTest")
    $btnTest.Add_Click({
        Invoke-UiAction "Test RGB protector" {
            & $save
            $chosen = @(Get-RgbProtectorApps | Where-Object { $_.Selected -and $_.Installed -and -not $_.Excluded })
            if ($chosen.Count -eq 0) { $status.Text = "Tick an app that was found on this PC first."; $status.Foreground = $bc.ConvertFromString("#FBBF24"); return }
            $maxWait = ($chosen | Measure-Object -Property Wait -Maximum).Maximum
            Remove-Item -LiteralPath $RgbTestResultFile -Force -ErrorAction SilentlyContinue
            $hostInfo = Get-HostRuntimeInfo
            if ($hostInfo.IsPortableExe) {
                $proc = Start-Process -FilePath $hostInfo.ExePath -ArgumentList "-RgbTest" -WindowStyle Hidden -PassThru -ErrorAction Stop
            } else {
                if (-not $hostInfo.SourceScriptPath) { throw "Can't find ZeroHook.ps1 to run the test from." }
                $psExe = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
                $proc = Start-Process -FilePath $psExe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$($hostInfo.SourceScriptPath)`" -RgbTest" -WindowStyle Hidden -PassThru -ErrorAction Stop
            }
            $btnTest.IsEnabled = $false
            $status.Text = "Testing: watch your lights. ZeroHook closes the apps after up to $maxWait s."
            $status.Foreground = $bc.ConvertFromString("#C084FC")
            Clear-Log "ACTIVITY LOG - RGB PROTECTOR TEST"
            Add-Log -Badge "[TEST] " -Message "Starting $(@($chosen | ForEach-Object { $_.Name }) -join ', '). They are closed again after up to $maxWait s." -BadgeColor "Purple"
            $Script:RgbTestProc = $proc
            $Script:RgbTestTimer = New-Object System.Windows.Threading.DispatcherTimer
            $Script:RgbTestTimer.Interval = [TimeSpan]::FromSeconds(1)
            $Script:RgbTestTimer.Add_Tick({
                Invoke-UiAction "RGB protector test result" -Quiet {
                    if (-not $Script:RgbTestProc.HasExited) { return }
                    $Script:RgbTestTimer.Stop()
                    $results = @()
                    if (Test-Path -LiteralPath $RgbTestResultFile) {
                        $json = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($RgbTestResultFile))
                        foreach ($r in $json) { $results += $r }
                    } else {
                        $results = @([PSCustomObject]@{ Name = "RGB protector"; Status = "FAILED"; Detail = "the test ended without a result (see Diagnostics > Open Logs)" })
                    }
                    Add-RgbResultLog $results
                    Add-Log -Message "Your lights now show what your devices keep without the app. That is what you will see after sign-in." -MsgColor "Muted" -NoScroll
                    Add-Log -Badge "`n=== DONE ===" -BadgeColor "Cyan"
                    try {
                        $failed = @($results | Where-Object { "$($_.Status)" -eq "FAILED" }).Count
                        $status.Text = if ($failed) { "Test finished with $failed problem(s). See the activity log." } else { "Test finished. Your lights now show what you will get after sign-in." }
                        $status.Foreground = $bc.ConvertFromString($(if ($failed) { "#F87171" } else { "#4ADE80" }))
                        $btnTest.IsEnabled = $true
                    } catch { }
                }
            })
            $Script:RgbTestTimer.Start()
        }
    })
    $win.FindName("BtnRgbClose").Add_Click({ $win.Close() })
    [void]$win.ShowDialog()
}

function Invoke-ToggleSteamFossilize {
    $enabled = [bool]$ChkBlockFossilize.IsChecked
    Set-BlockSteamFossilize -Enabled $enabled
    if ($enabled) {
        Clear-Log "ACTIVITY LOG - STEAM FOSSILIZE BLOCKING ON"
        Add-Log -Badge "[SETTING] " -Message "Steam Fossilize is blocked from the next Block action or Auto-Run." -BadgeColor "Cyan" -NoScroll
        Add-Log -Message "Removes any per-frame cost from Steam's pipeline-use recording. Steam stops collecting shader data for these games." -MsgColor "Muted"
    } else {
        Clear-Log "ACTIVITY LOG - STEAM FOSSILIZE BLOCKING OFF"
        Add-Log -Badge "[SETTING] " -Message "Steam Fossilize is no longer blocked. Restoring anything blocked earlier..." -BadgeColor "Cyan" -NoScroll
        $n = Restore-SteamFossilizeTargets
        if ($n -eq 0) { Add-Log -Message "Nothing was blocked." -MsgColor "Muted" -NoScroll }
        Add-Log -Badge "`n=== DONE ===" -BadgeColor "Cyan"
    }
    Update-Dashboard -Filter "NONE"
}

# Unticking an opt-in checkbox puts its items back to default (services Automatic and started, entries and tasks enabled)
function Restore-OptionalTargets {
    param([string]$Key)
    $restored = 0
    $targets = @(Get-BlockTargets -Kinds @("SVC", "RUN", "TASK", "REG") -IncludeOptional | Where-Object { $_.IsBlocked -and (Get-OptionalCategoryKey -Kind $_.Kind -Item $_.RawObject) -eq $Key })
    foreach ($t in $targets) {
        try {
            if (Set-TargetRestored -Target $t) { $restored++ }
            Write-DiagnosticLog -Level "INFO" -Source "OPTIONAL" -Message "Restored, '$($OptionalBlockCategories[$Key].Label)' is off: $($t.Kind) | $($t.LogName)"
            Add-Log -Badge "[RESTORED][$($t.App)] " -Message $t.LogName -BadgeColor "Cyan" -NoScroll -NoDiag
        } catch {
            $errCtx = Write-DiagnosticError -Source "OPTIONAL" -Context "Restore $($t.Kind)" -Target $t.Id -ErrorRecord $_
            Add-Log -Badge "[FAILED RESTORE][$($t.App)] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag
        }
    }
    return $restored
}

# Ticking blocks the category's items straight away (respecting exclusions) instead of waiting for the next Block action
function Invoke-BlockOptionalTargets {
    param([string]$Key)
    $ExcludedIds = @(Get-SavedExclusions)
    $done = 0
    $targets = @(Get-BlockTargets -Kinds @("SVC", "RUN", "TASK", "REG") -ExcludedIds $ExcludedIds | Where-Object { (Get-OptionalCategoryKey -Kind $_.Kind -Item $_.RawObject) -eq $Key })
    foreach ($t in $targets) {
        if ($t.IsExcluded) {
            Add-Log -Badge "[EXCLUDED / KEPT SAFE] " -Message $t.LogName -BadgeColor "Yellow" -NoScroll
            continue
        }
        try {
            $note = ""
            if ($t.Kind -eq "SVC") {
                if (-not $t.IsBlocked -or "$($t.RawObject.Status)" -eq "Running") { Set-TargetBlocked -Target $t }
                $now = Get-Service -Name $t.RawObject.Name -ErrorAction SilentlyContinue
                $note = if ($now -and "$($now.Status)" -eq "Running") { " - still running until the app closes or Windows restarts" } else { " - stopped" }
            } elseif (-not $t.IsBlocked) {
                Set-TargetBlocked -Target $t
            }
            $done++
            Add-Log -Badge "[$(Get-BlockBadge $t)][$($t.App)] " -Message "$($t.LogName)$note" -BadgeColor "Green" -NoScroll
        } catch {
            if (Test-ProtectedSettingError $_) {
                Write-DiagnosticLog -Level "INFO" -Source "OPTIONAL" -Message "[NOT AVAILABLE] $($t.Kind) | $($t.LogName) - $(Get-ProtectedSettingMessage $_)"
                Add-Log -Badge "[NOT AVAILABLE][$($t.App)] " -Message "$($t.LogName) - $(Get-ProtectedSettingMessage $_)" -BadgeColor "Yellow" -NoScroll -NoDiag
                continue
            }
            $errCtx = Write-DiagnosticError -Source "OPTIONAL" -Context "Block $($t.Kind)" -Target $t.Id -ErrorRecord $_
            Add-Log -Badge "[FAILED $($t.Kind)][$($t.App)] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag
        }
    }
    return $done
}

# Log badge for a blocked item: services set to Disabled (Windows extras) say DISABLED, not MANUAL
function Get-BlockBadge {
    param($Target)
    if ($Target.Kind -eq "SVC" -and (Get-ServiceTargetMode $Target.RawObject) -eq "Disabled") { return "DISABLED SERVICE" }
    return $BlockBadges[$Target.Kind]
}

function Invoke-ToggleOptionalCategory {
    # $OnText / $OnNote may be scriptblocks, run when needed (the Windows extras note depends on what was changed)
    param([string]$Key, [bool]$Enabled, [string]$Title, $OnText, $OnNote, [string]$NoneText)
    switch ($Key) {
        "AI"        { Set-BlockAiServices -Enabled $Enabled }
        "TELEMETRY" { Set-BlockTelemetry -Enabled $Enabled }
        "UPDATERS"  { Set-BlockUpdaters -Enabled $Enabled }
        "AMDSW"     { Set-BlockAmdSoftware -Enabled $Enabled }
        "WINDOWS"   { Set-BlockWindowsExtras -Enabled $Enabled }
    }
    if ($Enabled) {
        Clear-Log "ACTIVITY LOG - $Title BLOCKING ON"
        if ($OnText -is [scriptblock]) { $OnText = & $OnText }
        Add-Log -Badge "[SETTING] " -Message $OnText -BadgeColor "Cyan" -NoScroll
        $n = Invoke-BlockOptionalTargets -Key $Key
        if ($n -eq 0) { Add-Log -Message $NoneText -MsgColor "Muted" -NoScroll }
        if ($OnNote -is [scriptblock]) { $OnNote = & $OnNote }
        if ($OnNote) { Add-Log -Message $OnNote -MsgColor "Muted" -NoScroll }
    } else {
        Clear-Log "ACTIVITY LOG - $Title BLOCKING OFF"
        Add-Log -Badge "[SETTING] " -Message "No longer blocked. Restoring anything blocked earlier..." -BadgeColor "Cyan" -NoScroll
        $n = Restore-OptionalTargets -Key $Key
        if ($n -eq 0) { Add-Log -Message "Nothing was blocked." -MsgColor "Muted" -NoScroll }
    }
    Add-Log -Badge "`n=== DONE ===" -BadgeColor "Cyan"
    Update-Dashboard -Filter "NONE"
}

function Invoke-ToggleAiServices {
    Invoke-ToggleOptionalCategory -Key "AI" -Enabled ([bool]$ChkBlockAiServices.IsChecked) -Title "AI ASSISTANT SERVICES" `
        -OnText "Setting Claude and ChatGPT background services to Manual and turning off Gemini at startup..." `
        -OnNote "Chat keeps working. If their local agent workspace or sandbox stops working, untick this." `
        -NoneText "No Claude, ChatGPT or Gemini items found."
}

function Invoke-ToggleNvTelemetry {
    $enabled = [bool]$ChkBlockNvTelemetry.IsChecked
    Set-BlockNvTelemetry -Enabled $enabled
    if ($enabled) {
        Clear-Log "ACTIVITY LOG - NVIDIA TELEMETRY BLOCKING ON"
        Add-Log -Badge "[SETTING] " -Message "Blocking NVIDIA's telemetry library (NvTelemetryAPI64.dll and its bridge) so DLSS can't load it into your games..." -BadgeColor "Cyan" -NoScroll
        $done = 0
        $targets = @(Get-BlockTargets -Kinds @("DLL") -ExcludedIds @(Get-SavedExclusions) | Where-Object { Test-IsNvTelemetryItem $_.Id })
        foreach ($t in $targets) {
            if ($t.IsExcluded) { Add-Log -Badge "[EXCLUDED / KEPT SAFE] " -Message $t.LogName -BadgeColor "Yellow" -NoScroll; continue }
            try {
                if (-not $t.IsBlocked) { Set-TargetBlocked -Target $t }
                $done++
                Add-Log -Badge "[$(Get-BlockBadge $t)][NVIDIA] " -Message $t.LogName -BadgeColor "Green" -NoScroll
            } catch {
                $errCtx = Write-DiagnosticError -Source "NVIDIA" -Context "Block DLL" -Target $t.Id -ErrorRecord $_
                Add-Log -Badge "[FAILED DLL][NVIDIA] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag
            }
        }
        if ($done -eq 0 -and -not $targets.Count) { Add-Log -Message "No NVIDIA telemetry DLLs found." -MsgColor "Muted" -NoScroll }
        Add-Log -Message "Restart Windows: programs that already loaded it keep it until then. DLSS keeps working. If the NVIDIA App or a game acts up, untick this." -MsgColor "Muted" -NoScroll
    } else {
        Clear-Log "ACTIVITY LOG - NVIDIA TELEMETRY BLOCKING OFF"
        Add-Log -Badge "[SETTING] " -Message "NVIDIA's telemetry library is no longer blocked. Restoring anything blocked earlier..." -BadgeColor "Cyan" -NoScroll
        $n = Restore-NvTelemetryTargets
        if ($n -eq 0) { Add-Log -Message "Nothing was blocked." -MsgColor "Muted" -NoScroll }
    }
    Add-Log -Badge "`n=== DONE ===" -BadgeColor "Cyan"
    Update-Dashboard -Filter "NONE"
}

function Invoke-ToggleDeepDvc {
    $enabled = [bool]$ChkBlockDeepDvc.IsChecked
    Set-BlockDeepDvc -Enabled $enabled
    Start-UiProgress $(if ($enabled) { "Blocking RTX Dynamic Vibrance..." } else { "Restoring RTX Dynamic Vibrance..." })
    try {
    if ($enabled) {
        Clear-Log "ACTIVITY LOG - RTX DYNAMIC VIBRANCE BLOCKING ON"
        Add-Log -Badge "[SETTING] " -Message "Blocking NVIDIA's RTX Dynamic Vibrance plugin so games can't load it with DLSS..." -BadgeColor "Cyan" -NoScroll
        $gameCopies = @(Update-DeepDvcGameFiles)
        Set-UiProgressWaiting "Blocking RTX Dynamic Vibrance..."
        Add-Log -Message "Found the driver's copy and $($gameCopies.Count) cop$(if ($gameCopies.Count -eq 1) { 'y' } else { 'ies' }) shipped with your games." -MsgColor "Muted" -NoScroll
        $done = 0
        $targets = @(Get-BlockTargets -Kinds @("DLL") -ExcludedIds @(Get-SavedExclusions) | Where-Object { Test-IsDeepDvcItem $_.Id })
        foreach ($t in $targets) {
            if ($t.IsExcluded) { Add-Log -Badge "[EXCLUDED / KEPT SAFE] " -Message $t.LogName -BadgeColor "Yellow" -NoScroll; continue }
            try {
                if (-not $t.IsBlocked) { Set-TargetBlocked -Target $t }
                $done++
                Add-Log -Badge "[$(Get-BlockBadge $t)][NVIDIA] " -Message $t.LogName -BadgeColor "Green" -NoScroll
            } catch {
                $errCtx = Write-DiagnosticError -Source "NVIDIA" -Context "Block DLL" -Target $t.Id -ErrorRecord $_
                Add-Log -Badge "[FAILED DLL][NVIDIA] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag
            }
        }
        if ($done -eq 0 -and -not $targets.Count) { Add-Log -Message "No RTX Dynamic Vibrance plugin found." -MsgColor "Muted" -NoScroll }
        Add-Log -Message "Restart any game that is open. DLSS, Frame Generation and Reflex should keep working. If a game shows an error or won't start, untick this. Using Steam's 'Verify integrity of game files' may re-download a blocked RTX Dynamic Vibrance .dll in the game folder; Block Everything and Auto-Run block it again. A driver update can download a new copy, and new games are found on Full Rescan; Block Everything and Auto-Run block them again." -MsgColor "Muted" -NoScroll
    } else {
        Clear-Log "ACTIVITY LOG - RTX DYNAMIC VIBRANCE BLOCKING OFF"
        Add-Log -Badge "[SETTING] " -Message "RTX Dynamic Vibrance is no longer blocked. Restoring anything blocked earlier..." -BadgeColor "Cyan" -NoScroll
        $n = Restore-DeepDvcTargets
        if ($n -eq 0) { Add-Log -Message "Nothing was blocked." -MsgColor "Muted" -NoScroll }
    }
    Add-Log -Badge "`n=== DONE ===" -BadgeColor "Cyan"
    Set-UiProgressWaiting "Refreshing status..."
    Update-Dashboard -Filter "NONE"
    } finally { Stop-UiProgress }
}

function Invoke-ToggleAmdOverlay {
    $enabled = [bool]$ChkBlockAmdOverlay.IsChecked
    Set-BlockAmdOverlay -Enabled $enabled
    if ($enabled) {
        Clear-Log "ACTIVITY LOG - AMD OVERLAY BLOCKING ON"
        Add-Log -Badge "[SETTING] " -Message "Blocking AMD's overlay hook (amdihk64.dll / amdihk32.dll) so it can't load into your games..." -BadgeColor "Cyan" -NoScroll
        $done = 0
        $targets = @(Get-BlockTargets -Kinds @("DLL") -ExcludedIds @(Get-SavedExclusions) | Where-Object { Test-IsAmdOverlayItem $_.Id })
        foreach ($t in $targets) {
            if ($t.IsExcluded) { Add-Log -Badge "[EXCLUDED / KEPT SAFE] " -Message $t.LogName -BadgeColor "Yellow" -NoScroll; continue }
            try {
                if (-not $t.IsBlocked) { Set-TargetBlocked -Target $t }
                $done++
                Add-Log -Badge "[$(Get-BlockBadge $t)][AMD] " -Message $t.LogName -BadgeColor "Green" -NoScroll
            } catch {
                $errCtx = Write-DiagnosticError -Source "AMD" -Context "Block DLL" -Target $t.Id -ErrorRecord $_
                Add-Log -Badge "[FAILED DLL][AMD] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag
            }
        }
        if ($done -eq 0 -and -not $targets.Count) { Add-Log -Message "No AMD overlay DLLs found." -MsgColor "Muted" -NoScroll }
        Add-Log -Message "Restart Windows: AMD Software and any open game keep the copy they already loaded until then. AMD Software keeps working; its in-game overlay, metrics overlay and recording don't." -MsgColor "Muted" -NoScroll
    } else {
        Clear-Log "ACTIVITY LOG - AMD OVERLAY BLOCKING OFF"
        Add-Log -Badge "[SETTING] " -Message "AMD's overlay hook is no longer blocked. Restoring anything blocked earlier..." -BadgeColor "Cyan" -NoScroll
        $n = Restore-AmdOverlayTargets
        if ($n -eq 0) { Add-Log -Message "Nothing was blocked." -MsgColor "Muted" -NoScroll }
    }
    Add-Log -Badge "`n=== DONE ===" -BadgeColor "Cyan"
    Update-Dashboard -Filter "NONE"
}

function Invoke-ToggleAmdSoftware {
    Invoke-ToggleOptionalCategory -Key "AMDSW" -Enabled ([bool]$ChkBlockAmdSoftware.IsChecked) -Title "AMD SOFTWARE" `
        -OnText "Stopping AMD Software starting with Windows, so its overlay hook (amdihk64.dll) is not loaded into your games..." `
        -OnNote "AMD Noise Suppression (microphone filter) and AMD's CPU metrics task are turned off too. AMD Software keeps running until you restart or close it from the tray. Your graphics driver keeps working; open AMD Software yourself when you want its metrics, recording or per-game settings. If you undervolt or overclock your graphics card in AMD Software, untick this: your tuning may not be applied at sign-in." `
        -NoneText "No AMD Software startup items found."
}

function Invoke-ToggleTelemetry {
    Invoke-ToggleOptionalCategory -Key "TELEMETRY" -Enabled ([bool]$ChkBlockTelemetry.IsChecked) -Title "TELEMETRY" `
        -OnText "Turning off usage-data tasks (Firefox Default Browser Agent, Chrome usage metrics, Office and NVIDIA telemetry)..." `
        -OnNote "These only send usage data; nothing else changes." `
        -NoneText "No telemetry tasks found."
}

# Widgets items that Windows protects on this build are left out of the Windows extras text
function Test-WidgetsPolicyAvailable {
    return [bool](@(Get-WindowsPolicyItems | Where-Object { $_.Id -in @("WidgetsPolicy", "FeedsPolicy") -and -not $_.IsProtected }).Count)
}

function Get-WindowsExtrasNote {
    $items = @(Get-WindowsPolicyItems | Where-Object { $_.IsBlocked -and $_.Category -eq "WINDOWS" })
    $parts = @()
    if (@($items | Where-Object { $_.Id -in @("WidgetsPolicy", "FeedsPolicy") }).Count) { $parts += "Widgets" }
    if (@($items | Where-Object { $_.Id -notin @("WidgetsPolicy", "FeedsPolicy", "SearchWebView2") }).Count) { $parts += "Phone Link" }
    $note = if ($parts.Count -eq 2) { "Widgets and Phone Link changes take effect after you sign out or restart. " }
            elseif ($parts.Count -eq 1) { "$($parts[0]) changes take effect after you sign out or restart. " }
            else { "" }
    if (@($items | Where-Object { $_.Id -eq "SearchWebView2" }).Count) { $note += "The Windows Search change takes effect after a restart. " }
    return "$($note)Untick this to put everything back."
}

function Invoke-ToggleWindowsExtras {
    Invoke-ToggleOptionalCategory -Key "WINDOWS" -Enabled ([bool]$ChkBlockWindows.IsChecked) -Title "WINDOWS EXTRAS" `
        -OnText {
            if (Test-WidgetsPolicyAvailable) { "Turning off Windows telemetry, tips and suggestions, Widgets and news feed, and Phone Link in the background..." }
            else { "Turning off Windows telemetry, tips and suggestions, and Phone Link in the background..." }
        } `
        -OnNote { Get-WindowsExtrasNote } `
        -NoneText "Nothing to change."
}

function Invoke-ToggleUpdaters {
    Invoke-ToggleOptionalCategory -Key "UPDATERS" -Enabled ([bool]$ChkBlockUpdaters.IsChecked) -Title "BACKGROUND UPDATERS" `
        -OnText "Turning off background updaters (Edge, Google, Brave, Opera, Firefox background update, AMD Install Manager, Office, OneDrive)..." `
        -OnNote "Firefox and Opera still update when opened. Chrome and Edge stop checking in the background: open their About page to update. Office updates from File > Account > Update Options. Or untick this." `
        -NoneText "No background updaters found."
}

function Invoke-BlockTargets {
    param([string[]]$Kinds)
    $ExcludedIds = @(Get-SavedExclusions)
    $blockList = @(Get-BlockTargets -Kinds $Kinds -ExcludedIds $ExcludedIds)
    Set-UiProgressTotal $blockList.Count
    $done = 0
    foreach ($t in $blockList) {
        Step-UiProgress -Text (Get-ProgressLabel $t.Kind) -Done $done
        $done++
        if ($t.Kind -eq "SHORTCUT" -and $t.IsBlocked) { continue }
        if ($t.KeptWith) {
            # Kept because the app still starts with Windows; put it back if an earlier block set it to Manual
            if ($t.IsBlocked) {
                try {
                    [void](Set-TargetRestored -Target $t)
                    Add-Log -Badge "[KEPT - APP STARTS WITH WINDOWS][$($t.App)] " -Message "$($t.LogName) - set back to automatic" -BadgeColor "Yellow" -NoScroll
                } catch {
                    $errCtx = Write-DiagnosticError -Source "BLOCK" -Context "Restore kept service" -Target $t.Id -ErrorRecord $_
                    Add-Log -Badge "[FAILED RESTORE][$($t.App)] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag
                }
            } else {
                Add-Log -Badge "[KEPT - APP STARTS WITH WINDOWS][$($t.App)] " -Message $t.LogName -BadgeColor "Yellow" -NoScroll
            }
            continue
        }
        if ($t.IsExcluded) {
            Add-Log -Badge "[EXCLUDED / KEPT SAFE] " -Message $t.LogName -BadgeColor "Yellow" -NoScroll
            continue
        }
        try {
            Set-TargetBlocked -Target $t
            Add-Log -Badge "[$(Get-BlockBadge $t)] " -Message $t.LogName -BadgeColor "Green" -NoScroll
        } catch {
            if (Test-ProtectedSettingError $_) {
                Write-DiagnosticLog -Level "INFO" -Source "BLOCK" -Message "[NOT AVAILABLE] $($t.Kind) | $($t.LogName) - $(Get-ProtectedSettingMessage $_)"
                Add-Log -Badge "[NOT AVAILABLE][$($t.App)] " -Message "$($t.LogName) - $(Get-ProtectedSettingMessage $_)" -BadgeColor "Yellow" -NoScroll -NoDiag
                continue
            }
            $errCtx = Write-DiagnosticError -Source "BLOCK" -Context "Block $($t.Kind)" -Target $t.Id -ErrorRecord $_
            Add-Log -Badge "[FAILED $($t.Kind)] " -Message "$($t.LogName) - $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag
        }
    }
    if ((($Kinds -contains "DLL") -or ($Kinds -contains "VULKAN")) -and -not (Get-BlockSteamFossilize)) {
        [void](Restore-SteamFossilizeTargets)
    }
}

function Invoke-BlockOverlaysOnly {
    Clear-Log "ACTIVITY LOG - BLOCKING OVERLAY HOOKS ONLY"
    Add-Log -Badge "[OVERLAYS ONLY] " -Message "Blocking overlay/hook DLLs, Vulkan layers, and Game Bar/DVR (respecting exclusions)..." -BadgeColor "Cyan" -NoScroll
    Start-UiProgress "Finding overlay hooks..."
    try {
        Invoke-BlockTargets -Kinds $OverlayTargetKinds
        Add-SteamClientTipToLog -NoScroll
        Set-UiProgressWaiting "Checking Auto-Run..."
        Enable-AutoRunAfterBlock
        Add-Log -Badge "`n=== OVERLAY HOOKS BLOCK COMPLETE ===" -BadgeColor "Cyan"
        Set-UiProgressWaiting "Refreshing status..."
        Update-Dashboard -Filter "NONE"
    } finally { Stop-UiProgress }
}

# --- FIRST LAUNCH WELCOME ---
# Shown once, on the very first launch on this PC. Only explains; the user clicks Block Everything themselves.
function Show-WelcomeWindow {
    [xml]$WelcomeXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Welcome - ZeroHook"
        Width="600" SizeToContent="Height" ResizeMode="NoResize"
        WindowStartupLocation="CenterOwner"
        Background="#131316" Foreground="#E4E4E7"
        FontFamily="Segoe UI" UseLayoutRounding="True">
    <Window.Resources>
$ThemeResources
    </Window.Resources>
    <StackPanel Margin="22,18,22,18">
        <TextBlock Text="Welcome to ZeroHook" FontSize="20" FontWeight="Bold" Foreground="#FFFFFF"/>
        <TextBlock Text="A quick tip before you start" FontSize="12" Foreground="{StaticResource Muted}" Margin="0,3,0,10"/>
        <StackPanel x:Name="WelcomePanel"/>
        <DockPanel Margin="0,16,0,0" LastChildFill="False">
            <Button x:Name="BtnWelcomeOk" DockPanel.Dock="Right" Content="OK" Height="34" Width="96" FontWeight="SemiBold" IsDefault="True"/>
        </DockPanel>
    </StackPanel>
</Window>
"@
    $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $WelcomeXaml))
    $win.Owner = $Window
    Enable-DarkTitleBar $win
    if ($ZeroHookLogo) { $win.Icon = $ZeroHookLogo }
    $bc = New-Object System.Windows.Media.BrushConverter
    $panel = $win.FindName("WelcomePanel")
    $sections = @(
        @{ Head = "RECOMMENDED FIRST STEP"; Color = "#4ADE80"
           Text = "Click Block Everything. It blocks overlay hooks, vendor services, startup apps and background tasks in one go, and skips anything on your Exclusions List. It also includes the options ticked under the buttons. Windows extras and background updaters are off by default; tick them first if you want those blocked too." },
        @{ Head = "AUTO-RUN TURNS ON WITH IT"; Color = "#C084FC"
           Text = "Block Everything also turns on Auto-Run, which re-applies your blocks a minute after every sign-in. Steam and app updates turn some of them back on, and Auto-Run keeps them blocked. Click Auto-Run (above the activity log) to turn it off." },
        @{ Head = "THEN RESTART WINDOWS"; Color = "#38BDF8"
           Text = "After the restart, check that everything still works: RGB lighting, mouse and keyboard software, controllers." },
        @{ Head = "SOMETHING STOPPED WORKING?"; Color = "#FBBF24"
           Text = "Nothing is deleted, so trying costs you nothing. Use Restore Selected to bring back just that item and add it to the Exclusions List, or Restore Everything to undo it all." }
    )
    foreach ($s in $sections) {
        $h = New-Object System.Windows.Controls.TextBlock
        $h.Text = $s.Head; $h.FontSize = 11.5; $h.FontWeight = [System.Windows.FontWeights]::Bold
        $h.Foreground = $bc.ConvertFromString($s.Color); $h.Margin = [System.Windows.Thickness]::new(0, 10, 0, 3)
        $b = New-Object System.Windows.Controls.TextBlock
        $b.Text = $s.Text; $b.FontSize = 13.5; $b.LineHeight = 20; $b.TextWrapping = [System.Windows.TextWrapping]::Wrap
        $b.Foreground = $bc.ConvertFromString("#D4D4D8")
        [void]$panel.Children.Add($h); [void]$panel.Children.Add($b)
    }
    $win.FindName("BtnWelcomeOk").Add_Click({ $win.Close() })
    [void]$win.ShowDialog()
    Write-DiagnosticLog -Level "INFO" -Source "APP" -Message "Welcome window shown."
}

# True when ZeroHook has never run on this PC (no settings, exclusions, Auto-Run task or startup backup).
# Checked before the launch scan, because the update check writes settings.json.
function Test-ZeroHookFirstLaunch {
    foreach ($path in @($SettingsFile, $SharedSettingsFile, $ExclusionsFile, $StartupBackupDir)) {
        if ($path -and (Test-Path -LiteralPath $path)) { return $false }
    }
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) { return $false }
    return $true
}

# Turned off with the Auto-Run button (not by Restore Everything): Block actions then leave it off
function Get-AutoRunOffByUser {
    $s = Read-ZeroHookSettings
    return [bool]($s -and $s.PSObject.Properties['AutoRunOffByUser'] -and $s.AutoRunOffByUser)
}

# After a Block action: blocks do not last without Auto-Run (Steam turns its Vulkan layers back on at every
# start, app updates re-enable services and tasks), so both Block buttons turn it on. Someone who turned
# Auto-Run off with its button keeps it off and only gets a reminder.
function Enable-AutoRunAfterBlock {
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) { return }
    $offByUser = $false
    try { $offByUser = Get-AutoRunOffByUser } catch { Write-DiagnosticSkip -Source "SETTINGS" -Context "Read Auto-Run choice" -Target $SettingsFile -ErrorRecord $_ }
    if ($offByUser) {
        Add-Log -Badge "`n[AUTO-RUN IS OFF] " -Message "You turned Auto-Run off, so Steam and app updates will turn some of these back on. Click Auto-Run (above this log) to re-apply your blocks a minute after every sign-in." -BadgeColor "Yellow" -MsgColor "Yellow" -NoScroll
        return
    }
    try {
        $targetPath = Register-AutoBlockTask
        Update-AutoRunToggleButton
        Add-Log -Badge "`n[AUTO-RUN ON] " -Message "Your blocks are re-applied a minute after every sign-in, because Steam and app updates turn some of them back on. Click Auto-Run (above this log) to turn it off." -BadgeColor "Green" -MsgColor "Green" -NoScroll
    } catch {
        $errCtx = Write-DiagnosticError -Source "TASK" -Context "Turn on Auto-Run after Block" -Target $TaskName -ErrorRecord $_ -ForceTrim
        Add-Log -Badge "`n[AUTO-RUN IS OFF] " -Message "Could not turn Auto-Run on ($errCtx). Click Auto-Run (above this log) to try again." -BadgeColor "Yellow" -MsgColor "Yellow" -NoScroll -NoDiag
    }
}

# The small Reapply button on the Vulkan card: Steam turns its layers back on at every start, and this
# turns them off again without running a full Block action (respects the Exclusions List and Steam Fossilize)
function Invoke-ReapplyVulkanBlock {
    Clear-Log "ACTIVITY LOG - TURNING VULKAN LAYERS OFF AGAIN"
    Start-UiProgress "Finding Vulkan layers..."
    try {
        Invoke-BlockTargets -Kinds @("VULKAN")
        Add-Log -Badge "`n=== VULKAN LAYERS OFF ===" -BadgeColor "Cyan"
        Set-UiProgressWaiting "Refreshing status..."
        Update-Dashboard -Filter "NONE"
    } finally { Stop-UiProgress }
}

function Invoke-BlockEverything {
    Clear-Log "ACTIVITY LOG - BLOCKING EVERYTHING"
    Add-Log -Badge "[BLOCK ALL] " -Message "Applying full overlay, Vulkan, Game Bar, service, and startup blocks (respecting exclusions)..." -BadgeColor "Green" -NoScroll
    Start-UiProgress "Finding what to block..."
    try {
        Invoke-BlockTargets -Kinds $AllTargetKinds
        Add-SteamClientTipToLog -NoScroll
        Set-UiProgressWaiting "Checking Auto-Run..."
        Enable-AutoRunAfterBlock
        Add-Log -Badge "`n=== BLOCK COMPLETE ===" -BadgeColor "Cyan"
        Set-UiProgressWaiting "Refreshing status..."
        Update-Dashboard -Filter "NONE"
    } finally { Stop-UiProgress }
}

function Invoke-RestoreEverything {
    $Confirm = Show-ZeroHookMessage -Title "Restore Everything" -Kind Danger -Heading "Restore everything?" `
        -Text "All blocked overlay DLLs, Vulkan layers, Game Bar/DVR settings, services, startup items and scheduled tasks go back to default auto-start.`n`nThis also turns Auto-Run off." `
        -OkText "Restore everything" -CancelText "Cancel"
    if (-not $Confirm) {
        Write-DiagnosticLog -Level "DEBUG" -Source "RESTORE" -Message "Restore Everything cancelled by user."
        return
    }

    Write-DiagnosticLog -Level "INFO" -Source "RESTORE" -Message "User confirmed Restore Everything." -ForceTrim
    Clear-Log "ACTIVITY LOG - RESTORING EVERYTHING"
    Add-Log -Badge "[RESTORE ALL] " -Message "Restoring DLLs, Vulkan layers, Game Bar/DVR, services, and startup items..." -BadgeColor "Yellow" -NoScroll
    Start-UiProgress "Removing Auto-Run..."
    try {

    # Remove the auto-run task first, otherwise everything is blocked again at the next logon
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        try {
            Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction Stop
            Add-Log -Badge "[REMOVED] " -Message "Scheduled task '$TaskName' deleted." -BadgeColor "Green" -NoScroll
        } catch {
            $errCtx = Write-DiagnosticError -Source "RESTORE" -Context "Remove scheduled task" -Target $TaskName -ErrorRecord $_
            Add-Log -Badge "[FAILED TASK] " -Message "Could not remove '$TaskName': $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoScroll -NoDiag
        }
    }

    # Restore what is currently blocked; Game Bar is written even if only one of its two values is off
    Set-UiProgressWaiting "Finding what to restore..."
    Invoke-RestoreTargets -Targets @(Get-BlockTargets -IncludeOptional | Where-Object { $_.IsBlocked -or $_.Kind -eq "GAMEBAR" })

    Add-Log -Badge "`n=== RESTORE COMPLETE ===" -BadgeColor "Cyan"
    Set-UiProgressWaiting "Refreshing status..."
    Update-Dashboard -Filter "NONE"
    } finally { Stop-UiProgress }
}

# Creates (or replaces) the Auto-Run task for the copy of ZeroHook that is running now. Returns its target.
function Register-AutoBlockTask {
    $targetPath = Save-LocalScriptCopy
    $hostInfo = Get-HostRuntimeInfo
    if ($hostInfo.IsPortableExe) {
        $Action = New-ScheduledTaskAction -Execute $targetPath -Argument "-AutoBlock" -WorkingDirectory ([System.IO.Path]::GetDirectoryName($targetPath))
    } else {
        $psExe = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
        $Action = New-ScheduledTaskAction -Execute $psExe -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$targetPath`" -AutoBlock" -WorkingDirectory $LocalInstallDir
    }
    $CurrentUser = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    $Trigger = New-ScheduledTaskTrigger -AtLogOn -User $CurrentUser
    $Trigger.Delay = "PT60S"
    $Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
    $Principal = New-ScheduledTaskPrincipal -UserId $CurrentUser -LogonType Interactive -RunLevel Highest
    Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Settings $Settings -Principal $Principal -Force -ErrorAction Stop | Out-Null
    Write-DiagnosticLog -Level "INFO" -Source "TASK" -Message "Registered scheduled task '$TaskName' (User=$CurrentUser, Target=$(Hide-Username $targetPath), Delay=60s)." -ForceTrim
    return $targetPath
}

# Auto-Run starts a protected copy of ZeroHook (see $LocalExePath / $LocalScriptPath). Run at launch, this
# keeps the task right: it moves tasks from older versions, which started ZeroHook.exe straight from Downloads
# or the Desktop, to the protected copy, re-creates the task when its file is gone, and refreshes the copy when
# this exe is newer (or the same version, rebuilt). An older exe never replaces a newer one, so two copies
# never keep switching the task.
function Get-ExeFileVersion {
    param([string]$Path)
    try { return [version]((Get-Item -LiteralPath $Path -ErrorAction Stop).VersionInfo.FileVersion) } catch { return $null }
}

function Repair-AutoBlockTaskTarget {
    param($Task)
    if (-not $Task) { return }
    $action = @($Task.Actions)[0]
    if (-not $action) { return }
    $exec = [Environment]::ExpandEnvironmentVariables("$($action.Execute)".Trim('"'))
    $isScriptTask = $exec -match '(?i)\\(powershell|pwsh)\.exe$'
    $taskTarget = if ($isScriptTask) { if ("$($action.Arguments)" -match '-File\s+"([^"]+)"') { $Matches[1] } else { "" } } else { $exec }
    if (-not $taskTarget) { return }
    $hostInfo = Get-HostRuntimeInfo
    $reason = $null
    $refreshOnly = $false
    if (-not (Test-Path -LiteralPath $taskTarget -PathType Leaf)) {
        $reason = "its file no longer exists"
    } elseif ($hostInfo.IsPortableExe -and -not $isScriptTask -and $hostInfo.ExePath -ne $LocalExePath) {
        $myVersion = [version]$AppVersion
        $taskVersion = Get-ExeFileVersion $taskTarget
        $isOlder = ($null -eq $taskVersion -or $taskVersion -lt $myVersion)
        $isSameVersion = ($null -ne $taskVersion -and $taskVersion -eq $myVersion)
        if ($taskTarget -ne $LocalExePath) {
            # A task from an older ZeroHook that starts the exe from a folder anyone can write to
            if ($taskTarget -eq $hostInfo.ExePath -or $isOlder -or $isSameVersion) { $reason = "it started ZeroHook from a folder other programs can change" }
        } elseif ($isOlder) {
            $reason = "it started an older version$(if ($taskVersion) { " (v$taskVersion)" })"; $refreshOnly = $true
        } elseif ($isSameVersion) {
            # Same version number but a different build: keep the copy identical to this exe
            $same = $false
            try { $same = (Get-FileHash -LiteralPath $taskTarget -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $hostInfo.ExePath -Algorithm SHA256).Hash } catch { $same = $true }
            if (-not $same) { $reason = "its copy of ZeroHook was a different build"; $refreshOnly = $true }
        }
    }
    if (-not $reason) { return }
    $newTarget = Register-AutoBlockTask
    Write-DiagnosticLog -Level "INFO" -Source "TASK" -Message "Auto-Run updated: now starts $(Hide-Username $newTarget) (was $(Hide-Username $taskTarget); $reason)." -ForceTrim
    $copyDir = Hide-Username ([IO.Path]::GetDirectoryName($newTarget))
    $msg = if ($refreshOnly) {
        "Auto-Run's copy of ZeroHook in $copyDir now matches this version."
    } elseif ($reason -eq "its file no longer exists") {
        "Auto-Run's ZeroHook file was missing, so Auto-Run was set up again. It now starts its own copy in $copyDir."
    } else {
        "Auto-Run now starts its own copy of ZeroHook in $copyDir, a folder only admins can change. Before, it started this ZeroHook.exe directly, so another program could have replaced the file to get admin rights. Nothing else changes: keep using ZeroHook.exe as before."
    }
    Add-Log -Badge "[AUTO-RUN UPDATED] " -Message $msg -BadgeColor "Green" -NoScroll -NoDiag
}

function Invoke-ToggleTask {
    $Existing = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($Existing) {
        try {
            Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction Stop
            Update-AutoRunToggleButton -ExistingTask $null
            Write-DiagnosticLog -Level "INFO" -Source "TASK" -Message "Removed scheduled task '$TaskName'." -ForceTrim
            try { Save-ZeroHookSetting -Name "AutoRunOffByUser" -Value $true } catch { Write-DiagnosticSkip -Source "SETTINGS" -Context "Save Auto-Run choice" -Target $SettingsFile -ErrorRecord $_ }
            Clear-Log "ACTIVITY LOG - STARTUP TASK REMOVED"
            Add-Log -Badge "[REMOVED] " -Message "Scheduled task '$TaskName' deleted." -BadgeColor "Yellow"
        } catch {
            $errCtx = Write-DiagnosticError -Source "TASK" -Context "Remove scheduled task" -Target $TaskName -ErrorRecord $_ -ForceTrim
            Update-AutoRunToggleButton
            Clear-Log "ACTIVITY LOG - STARTUP TASK ERROR"
            Add-Log -Badge "[ERROR] " -Message "Could not remove scheduled task '$TaskName': $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoDiag
        }
    } else {
        try {
            $targetPath = Register-AutoBlockTask
            Update-AutoRunToggleButton
            try { Save-ZeroHookSetting -Name "AutoRunOffByUser" -Value $false } catch { Write-DiagnosticSkip -Source "SETTINGS" -Context "Save Auto-Run choice" -Target $SettingsFile -ErrorRecord $_ }
            Clear-Log "ACTIVITY LOG - STARTUP TASK CREATED"
            Add-Log -Badge "[CREATED] " -Message "Scheduled task '$TaskName' will run 60s after logon (respects Exclusions List)." -BadgeColor "Green"
            Add-Log -Badge "[TARGET] " -Message (Hide-Username $targetPath) -BadgeColor "Cyan"
        } catch {
            $errCtx = Write-DiagnosticError -Source "TASK" -Context "Register scheduled task" -Target $TaskName -ErrorRecord $_ -ForceTrim
            Update-AutoRunToggleButton
            Clear-Log "ACTIVITY LOG - STARTUP TASK ERROR"
            Add-Log -Badge "[ERROR] " -Message "Could not create scheduled task '$TaskName': $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoDiag
        }
    }
    Update-Dashboard -Filter "NONE"
}

function Invoke-ResetLogAndFilters {
    $Script:SuppressFilterEvent = $true
    try {
        $Script:CurrentCategoryFilter = "ALL"
        $CmbAppFilter.SelectedIndex = 0
        # Also forget which apps were expanded or collapsed by hand
        $Script:LogAppExpanded.Clear()
    } finally {
        $Script:SuppressFilterEvent = $false
    }
    Write-DiagnosticLog -Level "DEBUG" -Source "UI" -Message "Reset log & filters to ALL APPS / ALL."
    Render-PerAppSummary -AppFilter "ALL APPS" -CategoryFilter "ALL"
}

# Runs a button or timer action and logs any failure with the action's name. PowerShell does not
# reliably pass errors thrown inside WPF event handlers on to the window, so each handler catches its own.
$Script:LastUiErrorKey = ""
function Invoke-UiAction {
    param(
        [string]$Name,
        [scriptblock]$Action,
        # For timers: no dialog, and a repeating error is written only once
        [switch]$Quiet
    )
    if (-not $Quiet) { Write-DiagnosticLog -Level "DEBUG" -Source "UI" -Message "Action: $Name" }
    # The launch scan lets the window handle input between its steps; a click there must not start
    # a second scan or a block action halfway through it
    if ($Script:LaunchScanRunning) {
        if (-not $Quiet) { try { Add-Log -Badge "[WAIT] " -Message "Still scanning, try again in a second." -BadgeColor "Yellow" -NoDiag } catch {} }
        return
    }
    # A Block/Restore action is running and the window handles input between its items
    if ($Script:UiBusy) {
        if (-not $Quiet) { try { Add-Log -Badge "[WAIT] " -Message "Still working, try again when the bar above the log is gone." -BadgeColor "Yellow" -NoDiag } catch {} }
        return
    }
    try {
        & $Action
    } catch {
        $errKey = "$Name|$($_.Exception.GetBaseException().Message)"
        if ($Quiet -and $Script:LastUiErrorKey -eq $errKey) { return }
        $Script:LastUiErrorKey = $errKey
        $errCtx = Write-DiagnosticError -Source "UI" -Context $Name -Target "UI action" -ErrorRecord $_ -ForceTrim
        try { Add-Log -Badge "[ERROR] " -Message "$Name failed: $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoDiag } catch {}
        if (-not $Quiet) {
            try {
                [void](Show-ZeroHookMessage -Title "ZeroHook error" -Kind Error -Heading "$Name failed" -Text "$errCtx`n`nClick Diagnostics > Save Report and send the file to GS.")
            } catch {}
        }
    }
}

# Last line of defence for errors that still reach the window: log them and keep ZeroHook running
# Tooltips open below their button, but are moved so they stay inside the window they belong to
# (main window or a dialog): left when they would stick out on the right, above the button when they
# would stick out at the bottom. The shift is undone when the tooltip closes, because WPF reuses it.
function Move-ToolTipInsideWindow {
    param($Tip)
    $target = $Tip.PlacementTarget
    if (-not $target -or $Tip.ActualWidth -le 0) { return }
    $owner = [System.Windows.Window]::GetWindow($target)
    if (-not $owner -or -not $owner.IsVisible -or -not ($owner.Content -is [System.Windows.Media.Visual])) { return }
    $source = [System.Windows.PresentationSource]::FromVisual($Tip)
    if (-not $source) { return }
    $scaleX = $source.CompositionTarget.TransformToDevice.M11
    $scaleY = $source.CompositionTarget.TransformToDevice.M22
    $root = $owner.Content
    $areaTopLeft = $root.PointToScreen([System.Windows.Point]::new(0, 0))
    $areaBottomRight = $root.PointToScreen([System.Windows.Point]::new($root.ActualWidth, $root.ActualHeight))
    $tipTopLeft = $Tip.PointToScreen([System.Windows.Point]::new(0, 0))
    # The template leaves 10px on the right and bottom for the shadow; 8px keeps a small gap to the edge
    $tipRight = $tipTopLeft.X + ($Tip.ActualWidth - 10) * $scaleX
    $tipBottom = $tipTopLeft.Y + ($Tip.ActualHeight - 10) * $scaleY
    $overRight = $tipRight - ($areaBottomRight.X - 8 * $scaleX)
    if ($overRight -gt 0) {
        $roomLeft = $tipTopLeft.X - ($areaTopLeft.X + 8 * $scaleX)
        $shift = [Math]::Min($overRight, [Math]::Max(0, $roomLeft))
        if ($shift -gt 0) { $Tip.HorizontalOffset = $Tip.HorizontalOffset - ($shift / $scaleX) }
    }
    if ($tipBottom -gt ($areaBottomRight.Y - 8 * $scaleY)) {
        $targetTop = $target.PointToScreen([System.Windows.Point]::new(0, 0)).Y
        $newTop = $targetTop - ($Tip.ActualHeight - 10 + 4) * $scaleY
        if ($newTop -ge $areaTopLeft.Y) { $Tip.VerticalOffset = $Tip.VerticalOffset + (($newTop - $tipTopLeft.Y) / $scaleY) }
    }
}
[System.Windows.EventManager]::RegisterClassHandler([System.Windows.Controls.ToolTip], [System.Windows.Controls.ToolTip]::OpenedEvent,
    [System.Windows.RoutedEventHandler]{ param($tipSender, $tipArgs) try { Move-ToolTipInsideWindow $tipSender } catch {} })
[System.Windows.EventManager]::RegisterClassHandler([System.Windows.Controls.ToolTip], [System.Windows.Controls.ToolTip]::ClosedEvent,
    [System.Windows.RoutedEventHandler]{
        param($tipSender, $tipArgs)
        try {
            $tipSender.ClearValue([System.Windows.Controls.ToolTip]::HorizontalOffsetProperty)
            $tipSender.ClearValue([System.Windows.Controls.ToolTip]::VerticalOffsetProperty)
        } catch {}
    })

$Window.Dispatcher.Add_UnhandledException({
    param($dispatcherSender, $e)
    try {
        $ex = $e.Exception.GetBaseException()
        $stack = ([string]$ex.StackTrace -replace '\s+', ' ')
        if ($stack.Length -gt 600) { $stack = $stack.Substring(0, 600) + "..." }
        Write-DiagnosticLog -Level "ERROR" -Source "UI" -Message "Unhandled UI exception: $($ex.GetType().FullName): $($ex.Message) | Stack: $stack" -ForceTrim
    } catch {}
    $e.Handled = $true
})

# Diagnostics menu. Clicking the button while the menu is open first closes it (StaysOpen=False),
# so a click right after it closed must not open it again.
$Script:DiagClosedAt = [DateTime]::MinValue
# Open below the button, lined up with its right edge, so the menu stays inside the window.
# HorizontalOffset makes up for the menu's shadow margin on the right; above the button if there is no room below.
$PopDiagnostics.CustomPopupPlacementCallback = [System.Windows.Controls.Primitives.CustomPopupPlacementCallback]{
    param($popupSize, $targetSize, $offset)
    $x = $targetSize.Width - $popupSize.Width + $offset.X
    [System.Windows.Controls.Primitives.CustomPopupPlacement[]]@(
        (New-Object System.Windows.Controls.Primitives.CustomPopupPlacement ([System.Windows.Point]::new($x, $targetSize.Height + $offset.Y)), ([System.Windows.Controls.Primitives.PopupPrimaryAxis]::Horizontal)),
        (New-Object System.Windows.Controls.Primitives.CustomPopupPlacement ([System.Windows.Point]::new($x, -$popupSize.Height - $offset.Y)), ([System.Windows.Controls.Primitives.PopupPrimaryAxis]::Horizontal))
    )
}
$PopDiagnostics.Add_Closed({ $Script:DiagClosedAt = [DateTime]::UtcNow })
$BtnDiagnostics.Add_Click({
    if (([DateTime]::UtcNow - $Script:DiagClosedAt).TotalMilliseconds -lt 250) { return }
    $PopDiagnostics.IsOpen = -not $PopDiagnostics.IsOpen
})
# Close the menu before these open a window or a folder (registered before their own handlers, so it runs first)
foreach ($diagBtn in @($BtnSaveBugReport, $BtnOpenLogs)) {
    $diagBtn.Add_Click({ $PopDiagnostics.IsOpen = $false })
}

$CopyLabelTimer = New-Object System.Windows.Threading.DispatcherTimer
$CopyLabelTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
$CopyLabelTimer.Add_Tick({
    $CopyLabelTimer.Stop()
    $BtnCopyBugReport.Content = "Copy Log for Dev"
})

$BtnCopyBugReport.Add_Click({
    try {
        $chars = Copy-BugReportToClipboard -FallbackTitle $TxtLogHeader.Text
        $BtnCopyBugReport.Content = "Copied!"
        $CopyLabelTimer.Start()
        Add-Log -Badge "[COPIED] " -Message "Bug report & recent diagnostics copied to clipboard for GS ($chars characters)." -BadgeColor "Green" -NoDiag
        if ($chars -gt 2000) {
            Add-Log -Badge "[TIP] " -Message "This report is too long for a single Discord message. Use 'Save Report' and attach the file instead." -BadgeColor "Yellow" -NoDiag
        }
    } catch {
        $errCtx = Write-DiagnosticError -Source "REPORT" -Context "Copy bug report" -Target "Clipboard" -ErrorRecord $_ -ForceTrim
        [void](Show-ZeroHookMessage -Title "ZeroHook error" -Kind Error -Heading "Could not copy the bug report" -Text "$errCtx`n`nTry Save Report instead.")
    }
})
$BtnSaveBugReport.Add_Click({
    try {
        $reportPath = Save-BugReportToFile -FallbackTitle $TxtLogHeader.Text
        Add-Log -Badge "[SAVED] " -Message "Bug report saved to $(Hide-Username $reportPath). Attach this file when you contact GS." -BadgeColor "Green" -NoDiag
    } catch {
        $errCtx = Write-DiagnosticError -Source "REPORT" -Context "Save bug report" -Target $LogDir -ErrorRecord $_ -ForceTrim
        [void](Show-ZeroHookMessage -Title "ZeroHook error" -Kind Error -Heading "Could not save the bug report" -Text $errCtx)
    }
})
$BtnOpenLogs.Add_Click({ Invoke-UiAction "Open logs folder" { Open-LogsFolder } })
$BtnWindowsErrors.Add_Click({ Invoke-UiAction "Open Windows errors" { Show-WindowsErrorsWindow } })
$BtnSystemScan.Add_Click({ Invoke-UiAction "Share system scan" { Invoke-SystemScanForGS } })
$LnkUpdate.Add_Click({ Invoke-UiAction "Check for updates" { Invoke-UpdateLinkClick } })
$BtnPatchNotes.Content = "Patch notes (v$AppDisplayVersion)"
$BtnPatchNotes.Add_Click({ Invoke-UiAction "Open patch notes" { Show-PatchNotesWindow } })
$ChkAutoUpdate.IsChecked = [bool](Get-AutoInstallUpdates)
$ChkAutoUpdate.Add_Click({ Invoke-UiAction "Toggle automatic updates" { Invoke-ToggleAutoInstallUpdates } })
$ChkCheckUpdates.IsChecked = [bool](Get-CheckForUpdates)
$ChkCheckUpdates.Add_Click({ Invoke-UiAction "Toggle update check on start" { Invoke-ToggleCheckForUpdates } })
Update-AutoUpdateCheckboxState
$BtnDebugMode.Add_Click({ Invoke-UiAction "Toggle debug mode" { Invoke-ToggleDebugMode } })
$BtnAboutInfo.Add_Click({ Invoke-UiAction "Open guide" { Show-AboutInfoWindow } })
$BtnOverlayStatus.Add_Click({ Invoke-UiAction "Open overlay DLL status" { Show-OverlayStatusWindow } })
$BtnRefresh.Add_Click({
    Invoke-UiAction "Full rescan" {
        Write-DiagnosticLog -Level "INFO" -Source "UI" -Message "Manual Full Rescan triggered." -ForceTrim
        if (Get-BlockDeepDvc) {
            Start-UiProgress "Looking for RTX Dynamic Vibrance in your games..."
            try { [void](Update-DeepDvcGameFiles) } catch { [void](Write-DiagnosticError -Source "NVIDIA" -Context "Find sl.deepdvc.dll in games" -Target "Games" -ErrorRecord $_) }
        }
        try { Update-Dashboard -Filter $Script:CurrentCategoryFilter -RefreshStore -Progressive }
        finally { Stop-UiProgress }
        Refresh-HookProcessList -SelectFirstSilently
    }
})

# Card clicks only filter the view; reuse a recent scan instead of rescanning the system each time
function Show-DashboardCategory {
    param([string]$Filter)
    if ($Script:ScanData.Count -eq 0 -or ([DateTime]::UtcNow - $Script:ScanData.Time).TotalSeconds -gt 30) {
        Update-Dashboard -Filter $Filter
        return
    }
    $Script:CurrentCategoryFilter = $Filter
    $app = if ($CmbAppFilter.SelectedItem) { [string]$CmbAppFilter.SelectedItem } else { "ALL APPS" }
    Render-PerAppSummary -AppFilter $app -CategoryFilter $Filter
}

$CardTask.Add_Click({ Invoke-UiAction "Show task status" { Show-TaskStatus } })
$CardDlls.Add_Click({ Invoke-UiAction "Show DLLs" { Show-DashboardCategory -Filter "DLLS" } })
$CardVulkan.Add_Click({ Invoke-UiAction "Show Vulkan layers" { Show-DashboardCategory -Filter "VULKAN" } })
# Handled, so the click does not also count as a click on the card around it
$BtnReapplyVulkan.Add_Click({ param($s, $e) $e.Handled = $true; Invoke-UiAction "Reapply Vulkan layer block" { Invoke-ReapplyVulkanBlock } })
$CardServices.Add_Click({ Invoke-UiAction "Show services" { Show-DashboardCategory -Filter "SERVICES" } })
$CardStartup.Add_Click({ Invoke-UiAction "Show startup items" { Show-DashboardCategory -Filter "STARTUP" } })
$CardLaunchers.Add_Click({ Invoke-UiAction "Show launchers" { Show-DashboardCategory -Filter "LAUNCHERS" } })

$BtnBlockAll.Add_Click({ Invoke-UiAction "Block Everything" { Invoke-BlockEverything } })
$BtnCustomBlock.Add_Click({ Invoke-UiAction "Exclusions List" { Show-ExclusionsDialog } })
$BtnRestoreAll.Add_Click({ Invoke-UiAction "Restore Everything" { Invoke-RestoreEverything } })
$BtnBlockOverlaysOnly.Add_Click({ Invoke-UiAction "Block Overlay Hooks Only" { Invoke-BlockOverlaysOnly } })
$BtnRestoreSelected.Add_Click({ Invoke-UiAction "Restore Selected" { Show-SelectiveRestoreDialog } })
$ChkBlockFossilize.IsChecked = [bool](Get-BlockSteamFossilize)
$ChkBlockFossilize.Add_Click({ Invoke-UiAction "Toggle Steam Fossilize blocking" { Invoke-ToggleSteamFossilize } })
$BtnFossilizeInfo.Add_Click({ Invoke-UiAction "Show Steam Fossilize info" { Show-SteamFossilizeInfo } })
$ChkBlockAiServices.IsChecked = [bool](Get-BlockAiServices)
$ChkBlockAiServices.Add_Click({ Invoke-UiAction "Toggle AI assistant services blocking" { Invoke-ToggleAiServices } })
$ChkBlockTelemetry.IsChecked = [bool](Get-BlockTelemetry)
$ChkBlockTelemetry.Add_Click({ Invoke-UiAction "Toggle telemetry blocking" { Invoke-ToggleTelemetry } })
$ChkBlockWindows.IsChecked = [bool](Get-BlockWindowsExtras)
$ChkBlockWindows.Add_Click({ Invoke-UiAction "Toggle Windows extras blocking" { Invoke-ToggleWindowsExtras } })
$ChkBlockUpdaters.IsChecked = [bool](Get-BlockUpdaters)
$ChkBlockUpdaters.Add_Click({ Invoke-UiAction "Toggle background updaters blocking" { Invoke-ToggleUpdaters } })
$ChkBlockAmdSoftware.IsChecked = [bool](Get-BlockAmdSoftware)
$ChkBlockAmdOverlay.IsChecked = [bool](Get-BlockAmdOverlay)
try {
    $amdSw = [bool](Test-AmdSoftwareInstalled)
    if ($ChkBlockAmdSoftware.IsChecked -or $amdSw) { $ChkBlockAmdSoftware.Visibility = "Visible" }
    if ($ChkBlockAmdOverlay.IsChecked -or $amdSw -or (Test-Path -LiteralPath "$env:SystemRoot\System32\amdihk64.dll")) { $ChkBlockAmdOverlay.Visibility = "Visible" }
} catch { Write-DiagnosticSkip -Source "AMD" -Context "Check AMD Software installed" -Target "AMD Software" -ErrorRecord $_ }
$ChkBlockAmdOverlay.Add_Click({ Invoke-UiAction "Toggle AMD overlay blocking" { Invoke-ToggleAmdOverlay } })
$ChkBlockNvTelemetry.IsChecked = [bool](Get-BlockNvTelemetry)
if ($ChkBlockNvTelemetry.IsChecked -or (Test-Path -LiteralPath "$env:ProgramFiles\NVIDIA Corporation\NvTelemetry\NvTelemetryAPI64.dll")) { $ChkBlockNvTelemetry.Visibility = "Visible" }
$ChkBlockNvTelemetry.Add_Click({ Invoke-UiAction "Toggle NVIDIA telemetry blocking" { Invoke-ToggleNvTelemetry } })
$ChkBlockDeepDvc.IsChecked = [bool](Get-BlockDeepDvc)
if ($ChkBlockDeepDvc.IsChecked -or (Test-DeepDvcInstalled)) { $ChkBlockDeepDvc.Visibility = "Visible" }
$ChkBlockDeepDvc.Add_Click({ Invoke-UiAction "Toggle RTX Dynamic Vibrance blocking" { Invoke-ToggleDeepDvc } })
$ChkBlockAmdSoftware.Add_Click({ Invoke-UiAction "Toggle AMD Software at startup" { Invoke-ToggleAmdSoftware } })
Update-GameLaunchersButton
$BtnGameLaunchers.Add_Click({ Invoke-UiAction "Show game launchers" { Show-GameLaunchersWindow } })
Update-RgbProtectorButton
$BtnRgbProtector.Add_Click({ Invoke-UiAction "Show RGB protector" { Show-RgbProtectorWindow } })
$BtnToggleTask.Add_Click({ Invoke-UiAction "Toggle Auto-Run" { Invoke-ToggleTask } })
$BtnQuickFilter.Add_Click({ Invoke-UiAction "Reset view" { Invoke-ResetLogAndFilters } })

$CmbAppFilter.Add_SelectionChanged({
    if ($Script:SuppressFilterEvent) { return }
    $SelectedApp = if ($CmbAppFilter.SelectedItem) { [string]$CmbAppFilter.SelectedItem } else { "ALL APPS" }
    Render-PerAppSummary -AppFilter $SelectedApp -CategoryFilter $Script:CurrentCategoryFilter
})

$BtnReloadProcs.Add_Click({
    Refresh-HookProcessList
    Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [PROCS] " -Message "Refreshed window process list ($(@($CmbHookProcess.Items | Where-Object { $_.Tag }).Count) found)." -BadgeColor "Cyan"
})

$CmbHookProcess.Add_SelectionChanged({
    if ($Script:SuppressHookProcessSelection) { return }
    $target = Get-SelectedHookTarget
    if ($target) {
        $Script:LiveHookTarget = $target
        $Script:SeenModuleKeys.Clear(); $Script:HookTimeline.Clear()
        $Script:PendingHookDetections.Clear()
        $TxtLiveHookStatus.Text = "SELECTED: $($target.Name) (PID $($target.Id))"
        $TxtLiveHookStatus.Foreground = $BrushCyan
        Write-DiagnosticLog -Level "INFO" -Source "LIVEHOOK" -Message "Selected target process: $($target.Name) (PID $($target.Id))."
    }
})

$LockCountdownTimer = New-Object System.Windows.Threading.DispatcherTimer
$LockCountdownTimer.Interval = [TimeSpan]::FromMilliseconds(250)
$Script:LockDeadline = [DateTime]::MinValue

$LockCountdownTimer.Add_Tick({
    $rem = ($Script:LockDeadline - [DateTime]::Now).TotalSeconds
    if ($rem -gt 0) {
        $TxtLiveHookStatus.Text = ("SWITCH TO GAME WINDOW NOW... {0:N1}s" -f $rem)
        $TxtLiveHookStatus.Foreground = $BrushYellow
        return
    }

    $LockCountdownTimer.Stop()
    $BtnLockForeground.IsEnabled = $true

    try {
        Ensure-ForegroundWin32
        $fgPid = [ZeroHook.Win32Foreground]::GetForegroundPid()
        if ($fgPid -le 0 -or $fgPid -eq $PID) {
            $TxtLiveHookStatus.Text = "LOCK FAILED - No external foreground window detected"
            $TxtLiveHookStatus.Foreground = $BrushRed
            Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [LOCK FAILED] " -Message "Could not capture an external foreground window PID." -BadgeColor "Red"
            return
        }

        $p = Get-Process -Id $fgPid -ErrorAction Stop
        if ($p.ProcessName -in $IgnoredForegroundProcesses) {
            $pName = $p.ProcessName
            $p.Dispose()
            $TxtLiveHookStatus.Text = "IGNORED FOREGROUND: $pName (PID $fgPid)"
            $TxtLiveHookStatus.Foreground = $BrushYellow
            Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [LOCK SKIPPED] " -Message "Foreground process '$pName' (PID $fgPid) is in the ignored utility list." -BadgeColor "Yellow"
            return
        }

        $targetObj = [PSCustomObject]@{
            Id         = [int]$p.Id
            Name       = [string]$p.ProcessName
            Path       = $(try { [string]$p.Path } catch { "" })
            StartedUtc = $(try { $p.StartTime.ToUniversalTime() } catch { $null })
        }
        $p.Dispose()

        $Script:LiveHookTarget = $targetObj
        $Script:SeenModuleKeys.Clear(); $Script:HookTimeline.Clear()
        $Script:PendingHookDetections.Clear()

        Refresh-HookProcessList -SelectFirstSilently
        $matchedItem = $null
        foreach ($item in $CmbHookProcess.Items) {
            if ($item.Tag -and $item.Tag.Id -eq $targetObj.Id) { $matchedItem = $item; break }
        }
        if (-not $matchedItem) {
            $matchedItem = New-Object System.Windows.Controls.ComboBoxItem
            $matchedItem.Content = "$($targetObj.Name) (PID $($targetObj.Id)) [Locked]"
            $matchedItem.Tag = [PSCustomObject]@{ Id = $targetObj.Id; Name = $targetObj.Name; Path = $targetObj.Path }
            [void]$CmbHookProcess.Items.Insert(0, $matchedItem)
        }
        $Script:SuppressHookProcessSelection = $true
        $CmbHookProcess.SelectedItem = $matchedItem
        $Script:SuppressHookProcessSelection = $false

        Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [LOCKED] " -Message "Locked onto $($targetObj.Name) (PID $($targetObj.Id))." -BadgeColor "Green"
        Invoke-HookMonitorStep -ForceLogSnapshot
    } catch {
        $errCtx = Write-DiagnosticError -Source "LIVEHOOK" -Context "Lock foreground process" -Target "ForegroundWindow" -ErrorRecord $_
        $TxtLiveHookStatus.Text = "LOCK ERROR - Could not inspect foreground process"
        $TxtLiveHookStatus.Foreground = $BrushRed
        Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [LOCK ERROR] " -Message $errCtx -BadgeColor "Red" -SkipDiagLog
    }
})

$BtnLockForeground.Add_Click({
    if ($LockCountdownTimer.IsEnabled) { return }
    $BtnLockForeground.IsEnabled = $false
    $Script:LockDeadline = [DateTime]::Now.AddSeconds(3)
    $TxtLiveHookStatus.Text = "SWITCH TO GAME WINDOW NOW... 3.0s"
    $TxtLiveHookStatus.Foreground = $BrushYellow
    $LockCountdownTimer.Start()
})

$CmbPollInterval.Add_SelectionChanged({
    if ($CmbPollInterval.SelectedItem) {
        $txt = [string]$CmbPollInterval.SelectedItem
        if ($txt -match '^(\d+)s$') {
            $secs = [int]$matches[1]
            $HookTimer.Interval = [TimeSpan]::FromSeconds($secs)
            Write-DiagnosticLog -Level "DEBUG" -Source "LIVEHOOK" -Message "Updated poll interval to ${secs}s."
            if ($secs -ne $Script:HookPollSeconds) {
                $Script:HookPollSeconds = $secs
                try { Save-ZeroHookSetting -Name "HookPollSeconds" -Value $secs }
                catch { Write-DiagnosticSkip -Source "SETTINGS" -Context "Save Live DLL Hooks interval" -Target $SettingsFile -ErrorRecord $_ }
            }
        }
    }
})

$BtnToggleLiveMonitor.Add_Click({
    if ($HookTimer.IsEnabled) {
        $HookTimer.Stop()
        $BtnToggleLiveMonitor.Content = "Start watching"
        $BtnToggleLiveMonitor.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#22A055")
        if ($Script:LiveHookTarget) {
            $TxtLiveHookStatus.Text = "PAUSED: $($Script:LiveHookTarget.Name) (PID $($Script:LiveHookTarget.Id))"
            $TxtLiveHookStatus.Foreground = $BrushYellow
        } else {
            $TxtLiveHookStatus.Text = "STOPPED"
            $TxtLiveHookStatus.Foreground = $BrushGray
        }
        Unregister-ModuleLoadEvents
        Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [WATCH] " -Message "Real-time hook monitoring paused." -BadgeColor "Yellow"
    } else {
        $target = Get-SelectedHookTarget
        if (-not $target) {
            $TxtLiveHookStatus.Text = "CHOOSE A GAME FIRST - or click Pick game window (3s)"
            $TxtLiveHookStatus.Foreground = $BrushRed
            Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [WATCH] " -Message "No valid target process selected." -BadgeColor "Red"
            return
        }
        if (-not $Script:LiveHookTarget -or $Script:LiveHookTarget.Id -ne $target.Id) {
            $Script:LiveHookTarget = $target
            $Script:SeenModuleKeys.Clear(); $Script:HookTimeline.Clear()
            $Script:PendingHookDetections.Clear()
        }
        $HookTimer.Start()
        $BtnToggleLiveMonitor.Content = "Stop watching"
        $BtnToggleLiveMonitor.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#DC2626")
        Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [WATCH] " -Message "Started real-time hook monitoring on $($target.Name) (PID $($target.Id))." -BadgeColor "Green"
        Invoke-HookMonitorStep -ForceLogSnapshot
    }
})

$BtnScanNowHooks.Add_Click({ Invoke-UiAction "Scan snapshot" {
    $target = Get-SelectedHookTarget
    if (-not $target) {
        $TxtLiveHookStatus.Text = "CHOOSE A GAME FIRST - or click Pick game window (3s)"
        $TxtLiveHookStatus.Foreground = $BrushRed
        Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [SNAPSHOT] " -Message "No valid target process selected." -BadgeColor "Red"
        return
    }
    if (-not $Script:LiveHookTarget -or $Script:LiveHookTarget.Id -ne $target.Id) {
        $Script:LiveHookTarget = $target
        $Script:SeenModuleKeys.Clear(); $Script:HookTimeline.Clear()
        $Script:PendingHookDetections.Clear()
    }
    Invoke-HookMonitorStep -ForceLogSnapshot
} })

$AutoAttachTimer = New-Object System.Windows.Threading.DispatcherTimer
$AutoAttachTimer.Interval = [TimeSpan]::FromSeconds(2)
$AutoAttachTimer.Add_Tick({ Invoke-UiAction "Auto-attach" -Quiet { Invoke-AutoAttachStep } })

$ChkAutoAttach.Add_Click({
    Invoke-UiAction "Toggle auto-attach" {
        if ($ChkAutoAttach.IsChecked) {
            if (-not $Script:StoreScanCompleted) { $null = Get-InstalledStoreGames }
            $Script:AutoAttachKnownPids.Clear()
            $Script:AutoAttachPending.Clear()
            $gameCount = @($Script:DetectedStoreGames).Count
            Write-DiagnosticLog -Level "INFO" -Source "AUTOATTACH" -Message "Auto-attach on ($gameCount detected game folders)."
            Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [AUTO-ATTACH ON] " -Message "Waiting for a game from $gameCount detected game folder(s) to open its window. A game that is already running is picked up now." -BadgeColor "Cyan" -SkipDiagLog
            $AutoAttachTimer.Start()
            Invoke-AutoAttachStep
        } else {
            $AutoAttachTimer.Stop()
            Write-DiagnosticLog -Level "INFO" -Source "AUTOATTACH" -Message "Auto-attach off."
            Add-HookLog -Badge "[$(Get-Date -Format 'HH:mm:ss')] [AUTO-ATTACH OFF] " -Message "The current watch keeps running until you stop it." -BadgeColor "Muted" -SkipDiagLog
        }
    }
})

$BtnClearHookLog.Add_Click({
    $HookLogBox.Document.Blocks.Clear()
    $Script:PendingHookDetections.Clear()
    $Script:HookTimeline.Clear()
    Write-DiagnosticLog -Level "DEBUG" -Source "UI" -Message "Cleared Live DLL Hook log."
})

$Window.Add_Closed({
    try { $HookTimer.Stop() } catch {}
    try { $LockCountdownTimer.Stop() } catch {}
    try { $AutoAttachTimer.Stop() } catch {}
    try { if ($Script:UpdateCheckTimer) { $Script:UpdateCheckTimer.Stop() } } catch {}
    try { Unregister-ModuleLoadEvents } catch {}
    Write-DiagnosticLog -Level "INFO" -Source "SESSION" -Message "Session closing | SessionId=$Script:SessionId" -ForceTrim
})

# Refreshes a stale store games list a few seconds after launch, when the window is idle
function Start-IdleStoreRefresh {
    $Script:IdleStoreTimer = New-Object System.Windows.Threading.DispatcherTimer([System.Windows.Threading.DispatcherPriority]::ApplicationIdle)
    $Script:IdleStoreTimer.Interval = [TimeSpan]::FromSeconds(4)
    $Script:IdleStoreTimer.Add_Tick({
        $Script:IdleStoreTimer.Stop()
        Invoke-UiAction "Refresh store games" -Quiet {
            $null = Get-InstalledStoreGames -Refresh
            $Script:ScanData.StoreGamesCount = @($Script:DetectedStoreGames).Count
        }
    })
    $Script:IdleStoreTimer.Start()
}

# The Live DLL Hooks process list is filled the first time that tab is opened, not at launch
$Script:HookListLoaded = $false
$MainTabs.Add_SelectionChanged({
    param($sender, $eventArgs)
    if ($eventArgs.OriginalSource -ne $MainTabs -or $Script:HookListLoaded) { return }
    if ($MainTabs.SelectedIndex -ne 1) { return }
    Invoke-UiAction "Load Live DLL Hooks process list" -Quiet { Refresh-HookProcessList -SelectFirstSilently }
})

# --- WINDOW SIZE ---
# Opens at the size and place it had when it was last closed. Before anything is saved, it fills about 56% x 74%
# of the screen (never less than the XAML size), so large monitors get a taller activity log. It never opens
# larger than the screen or off-screen (for example on a monitor that is no longer connected).
$DefaultWindowWidthShare  = 0.56
$DefaultWindowHeightShare = 0.74
function Initialize-MainWindowBounds {
    $wa = [System.Windows.SystemParameters]::WorkArea
    # Small laptop screens: let the window shrink to fit
    $Window.MinWidth  = [Math]::Min($Window.MinWidth, $wa.Width)
    $Window.MinHeight = [Math]::Min($Window.MinHeight, $wa.Height)
    $vl = [System.Windows.SystemParameters]::VirtualScreenLeft
    $vt = [System.Windows.SystemParameters]::VirtualScreenTop
    $vw = [System.Windows.SystemParameters]::VirtualScreenWidth
    $vh = [System.Windows.SystemParameters]::VirtualScreenHeight
    $b = $null
    $s = Read-ZeroHookSettings
    if ($s -and $s.PSObject.Properties['WindowBounds']) { $b = $s.WindowBounds }
    if ($b) {
        try {
            $w = [Math]::Min([Math]::Max([double]$b.Width, $Window.MinWidth), $vw)
            $h = [Math]::Min([Math]::Max([double]$b.Height, $Window.MinHeight), $vh)
            $l = [double]$b.Left; $t = [double]$b.Top
            # At least part of the window and its title bar must be on a connected screen
            $visible = ($l + $w -gt $vl + 120) -and ($l -lt $vl + $vw - 120) -and ($t -ge $vt - 10) -and ($t -lt $vt + $vh - 60)
            if ($visible) {
                $Window.WindowStartupLocation = [System.Windows.WindowStartupLocation]::Manual
                $Window.Left = $l; $Window.Top = $t; $Window.Width = $w; $Window.Height = $h
                if ($b.PSObject.Properties['Maximized'] -and [bool]$b.Maximized) { $Window.WindowState = [System.Windows.WindowState]::Maximized }
                Write-DiagnosticLog -Level "DEBUG" -Source "UI" -Message "Window opened at its saved size: $([int]$w) x $([int]$h)."
                return
            }
            Write-DiagnosticLog -Level "INFO" -Source "UI" -Message "Saved window position is off-screen; using the default size."
        } catch { Write-DiagnosticSkip -Source "UI" -Context "Apply saved window size" -Target "WindowBounds" -ErrorRecord $_ }
    }
    $w = [Math]::Min([Math]::Max($Window.Width, $wa.Width * $DefaultWindowWidthShare), $wa.Width)
    $h = [Math]::Min([Math]::Max($Window.Height, $wa.Height * $DefaultWindowHeightShare), $wa.Height)
    $Window.WindowStartupLocation = [System.Windows.WindowStartupLocation]::Manual
    $Window.Width = $w; $Window.Height = $h
    $Window.Left = $wa.Left + ($wa.Width - $w) / 2
    $Window.Top  = $wa.Top + ($wa.Height - $h) / 2
    Write-DiagnosticLog -Level "DEBUG" -Source "UI" -Message "Window opened at the default size: $([int]$w) x $([int]$h) (work area $([int]$wa.Width) x $([int]$wa.Height))."
}

# Remembers the window's normal size and place (and whether it was maximized) for the next launch
function Save-MainWindowBounds {
    $max = ($Window.WindowState -eq [System.Windows.WindowState]::Maximized)
    $r = if ($Window.WindowState -eq [System.Windows.WindowState]::Normal) {
        [System.Windows.Rect]::new($Window.Left, $Window.Top, $Window.ActualWidth, $Window.ActualHeight)
    } else { $Window.RestoreBounds }
    if ($r.IsEmpty -or $r.Width -le 0 -or [double]::IsNaN($r.Left) -or [double]::IsInfinity($r.Left)) { return }
    Save-ZeroHookSetting -Name "WindowBounds" -Value ([PSCustomObject][ordered]@{
        Left = [int]$r.Left; Top = [int]$r.Top; Width = [int]$r.Width; Height = [int]$r.Height; Maximized = $max
    })
}

try { Initialize-MainWindowBounds } catch { Write-DiagnosticSkip -Source "UI" -Context "Set window size" -Target "Window" -ErrorRecord $_ }
$Window.Add_Closing({
    # Closing halfway through a Block/Restore action would leave it half done; it only takes a few seconds
    if ($Script:UiBusy -and -not $Script:LaunchScanRunning) {
        $_.Cancel = $true
        try { Add-Log -Badge "[WAIT] " -Message "ZeroHook closes when the current action is finished (the bar above the log)." -BadgeColor "Yellow" -NoDiag } catch {}
        return
    }
    try { Save-MainWindowBounds } catch { Write-DiagnosticSkip -Source "UI" -Context "Save window size" -Target "WindowBounds" -ErrorRecord $_ }
})

# Show the window first, then run the initial scan so startup does not look frozen
$Script:InitialScanDone = $false
# Bring the window to the front once at launch. After the UAC restart Windows may not let a new window
# take the foreground, so it can open behind other windows; briefly making it topmost brings it up, then
# it behaves like a normal window again.
$Window.Add_SourceInitialized({
    try { $Window.Topmost = $true } catch {}
})
$Window.Add_ContentRendered({
    if ($Script:InitialScanDone) { return }
    $Script:InitialScanDone = $true
    try {
        if ($Window.WindowState -eq [System.Windows.WindowState]::Minimized) { $Window.WindowState = [System.Windows.WindowState]::Normal }
        [void]$Window.Activate()
        $Window.Topmost = $false
        [void]$Window.Focus()
    } catch { Write-DiagnosticSkip -Source "APP" -Context "Bring window to front" -Target "Window" -ErrorRecord $_ }
    $launchSw = [System.Diagnostics.Stopwatch]::StartNew()
    $firstLaunch = $false
    try { $firstLaunch = Test-ZeroHookFirstLaunch } catch { Write-DiagnosticSkip -Source "APP" -Context "First launch check" -Target "Settings" -ErrorRecord $_ }
    $Script:LaunchScanRunning = $true
    try {
        Update-AutoRunScriptCopy
        try {
            if ((Repair-NvTelemetryBlocks) -gt 0) {
                Add-Log -Badge "[FIXED] " -Message "NVIDIA telemetry is now blocked only for games. NVIDIA's LocalSystem Container service needs it too and kept restarting while it was blocked for everything." -BadgeColor "Green" -NoScroll -NoDiag
            }
        } catch { [void](Write-DiagnosticError -Source "NVIDIA" -Context "Change NVIDIA telemetry block" -Target "NvTelemetry" -ErrorRecord $_) }
        # Saved store games make launch about a second faster; a stale list is refreshed once the window is idle
        $cacheAge = Import-StoreGamesCache
        try { Update-Dashboard -Filter "ALL" -Progressive }
        finally { Stop-UiProgress }
        try { Repair-AutoBlockTaskTarget -Task $Script:ScanData.Task }
        catch { [void](Write-DiagnosticError -Source "TASK" -Context "Check Auto-Run target" -Target $TaskName -ErrorRecord $_) }
        Add-HookLog -Badge "[READY] " -Message "Choose a game from the list, or click 'Pick game window (3s)' and switch to the game. Then click 'Start watching' or 'Scan once'." -BadgeColor "Cyan"
        Write-DiagnosticLog -Level "INFO" -Source "APP" -Message "Window ready $($launchSw.ElapsedMilliseconds)ms after first paint (store games: $(if ($cacheAge -ge 0) { 'from cache' } else { 'scanned' }))."
        if ($cacheAge -gt $StoreCacheMaxHours) { Start-IdleStoreRefresh }
        $Script:LaunchScanRunning = $false
        # Opened the Live DLL Hooks tab while the launch scan was still running
        if ($MainTabs.SelectedIndex -eq 1 -and -not $Script:HookListLoaded) { Refresh-HookProcessList -SelectFirstSilently }
        # First launch ever: recommend Block Everything, unless something is already blocked (an older version was used)
        $alreadyBlocked = $Script:ScanData -and (@($Script:ScanData.Dlls | Where-Object { $_.IsBlocked }).Count -gt 0 -or
                                                  @($Script:ScanData.VulkanLayers | Where-Object { $_.IsDisabled }).Count -gt 0)
        if ($ShowWelcome -or ($firstLaunch -and -not $alreadyBlocked)) {
            try { Save-ZeroHookSetting -Name "WelcomeShown" -Value $true } catch { Write-DiagnosticSkip -Source "SETTINGS" -Context "Save welcome flag" -Target $SettingsFile -ErrorRecord $_ }
            Show-WelcomeWindow
        }
        Invoke-StartupUpdateCheck
    } catch {
        $Script:LaunchScanRunning = $false
        $errCtx = Write-DiagnosticError -Source "APP" -Context "Initial scan" -Target "Dashboard" -ErrorRecord $_ -ForceTrim
        Add-Log -Badge "[ERROR] " -Message "Initial scan failed: $errCtx" -BadgeColor "Red" -MsgColor "Red" -NoDiag
    }
})

[void]$Window.ShowDialog()
