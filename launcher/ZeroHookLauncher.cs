// ZeroHook Launcher - Minimal GPL-3.0 host for ZeroHook.ps1
// Copyright (C) 2026 GS-ZeroHook and contributors
// SPDX-License-Identifier: GPL-3.0-only
//
// ZeroHook is free software: you can redistribute it and/or modify it under the terms of the GNU General Public
// License, version 3, as published by the Free Software Foundation. It is distributed in the hope that it will be
// useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A
// PARTICULAR PURPOSE. See the GNU General Public License for more details: the LICENSE file at
// https://github.com/GS-ZeroHook/ZeroHook, or https://www.gnu.org/licenses/gpl-3.0.html

using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Globalization;
using System.IO;
using System.Management.Automation;
using System.Management.Automation.Host;
using System.Management.Automation.Runspaces;
using System.Resources;
using System.Security;
using System.Text;
using System.Threading;

namespace ZeroHook
{
    internal static class Program
    {
        private static readonly HashSet<string> ValueParams = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "ForUser",
            "DataDir"
        };

        private static readonly HashSet<string> SwitchParams = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "AutoBlock",
            "DebugLog",
            "RgbTest",
            "ReapplyLaunchers",
            "ShowWelcome",
            "ShowAllApps",
            "AfterUpdate",
            "UserIsAdmin"
        };

        [STAThread]
        private static int Main(string[] args)
        {
            bool headless = IsHeadlessArgs(args);
            try
            {
                string scriptText = Properties.Resources.MainScript;
                if (string.IsNullOrEmpty(scriptText))
                {
                    ReportFatal("ZeroHook could not load its script resource.", headless);
                    return 1;
                }

                var host = new ZeroHookHost();
                InitialSessionState iss = InitialSessionState.CreateDefault();
                using (Runspace runspace = RunspaceFactory.CreateRunspace(host, iss))
                {
                    runspace.ApartmentState = ApartmentState.STA;
                    runspace.ThreadOptions = PSThreadOptions.UseCurrentThread;
                    runspace.Open();

                    using (PowerShell ps = PowerShell.Create())
                    {
                        ps.Runspace = runspace;
                        ps.AddScript(scriptText, false);
                        BindArguments(ps, args);
                        ps.Invoke();

                        if (ps.HadErrors && !host.ExitRequested && ps.Streams.Error.Count > 0)
                        {
                            var sb = new StringBuilder();
                            foreach (ErrorRecord err in ps.Streams.Error)
                            {
                                sb.AppendLine(err.ToString());
                            }
                            WriteHostErrorLog(sb.ToString());
                        }
                    }
                }

                return host.ExitCode;
            }
            catch (Exception ex)
            {
                WriteHostErrorLog(ex.ToString());
                ReportFatal("ZeroHook failed to start: " + ex.Message, headless);
                return 1;
            }
        }

        private static bool IsHeadlessArgs(string[] args)
        {
            if (args == null) return false;
            foreach (string raw in args)
            {
                if (string.IsNullOrEmpty(raw)) continue;
                string token = raw.TrimStart('-', '/');
                int colon = token.IndexOf(':');
                if (colon > 0) token = token.Substring(0, colon);
                if (token.Equals("AutoBlock", StringComparison.OrdinalIgnoreCase) ||
                    token.Equals("RgbTest", StringComparison.OrdinalIgnoreCase) ||
                    token.Equals("ReapplyLaunchers", StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }
            }
            return false;
        }

        private static void BindArguments(PowerShell ps, string[] args)
        {
            if (args == null || args.Length == 0) return;

            for (int i = 0; i < args.Length; i++)
            {
                string raw = args[i];
                if (string.IsNullOrEmpty(raw)) continue;
                if (raw[0] != '-' && raw[0] != '/') continue;

                string body = raw.Substring(1);
                string name = body;
                string inlineVal = null;
                int colon = body.IndexOf(':');
                if (colon > 0)
                {
                    name = body.Substring(0, colon);
                    inlineVal = body.Substring(colon + 1);
                }

                if (SwitchParams.Contains(name))
                {
                    bool sw = true;
                    if (inlineVal != null)
                    {
                        string v = inlineVal.Trim().TrimStart('$');
                        if (v.Equals("false", StringComparison.OrdinalIgnoreCase) || v == "0")
                        {
                            sw = false;
                        }
                    }
                    ps.AddParameter(name, sw);
                }
                else if (ValueParams.Contains(name))
                {
                    string val = inlineVal;
                    if (val == null && i + 1 < args.Length)
                    {
                        val = args[++i];
                    }
                    ps.AddParameter(name, val ?? string.Empty);
                }
            }
        }

        private static void WriteHostErrorLog(string text)
        {
            try
            {
                string dir = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "ZeroHook", "Logs");
                Directory.CreateDirectory(dir);
                string path = Path.Combine(dir, "zerohook-launcher-error.log");
                using (var sw = new StreamWriter(path, true, Encoding.UTF8))
                {
                    sw.WriteLine("[" + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "]");
                    sw.WriteLine(text);
                }
            }
            catch
            {
            }
        }

        private static void ReportFatal(string message, bool headless)
        {
            if (headless) return;
            try
            {
                System.Windows.MessageBox.Show(
                    message,
                    "ZeroHook",
                    System.Windows.MessageBoxButton.OK,
                    System.Windows.MessageBoxImage.Error);
            }
            catch
            {
            }
        }
    }

    namespace Properties
    {
        internal static class Resources
        {
            private static ResourceManager _resourceManager;

            internal static ResourceManager ResourceManager
            {
                get
                {
                    if (_resourceManager == null)
                    {
                        _resourceManager = new ResourceManager(
                            "ZeroHook.Properties.Resources",
                            typeof(Resources).Assembly);
                    }
                    return _resourceManager;
                }
            }

            internal static string MainScript
            {
                get { return ResourceManager.GetString("MainScript", CultureInfo.InvariantCulture); }
            }
        }
    }

    internal sealed class ZeroHookHost : PSHost
    {
        private readonly Guid _instanceId = Guid.NewGuid();
        private readonly ZeroHookHostUI _ui = new ZeroHookHostUI();
        private readonly Version _version = typeof(ZeroHookHost).Assembly.GetName().Version;

        public int ExitCode { get; private set; }
        public bool ExitRequested { get; private set; }

        public override CultureInfo CurrentCulture { get { return CultureInfo.CurrentCulture; } }
        public override CultureInfo CurrentUICulture { get { return CultureInfo.CurrentUICulture; } }
        public override Guid InstanceId { get { return _instanceId; } }
        public override string Name { get { return "ZeroHook"; } }
        public override PSHostUserInterface UI { get { return _ui; } }
        public override Version Version { get { return _version; } }

        public override void EnterNestedPrompt() { }
        public override void ExitNestedPrompt() { }
        public override void NotifyBeginApplication() { }
        public override void NotifyEndApplication() { }

        public override void SetShouldExit(int exitCode)
        {
            ExitCode = exitCode;
            ExitRequested = true;
        }
    }

    internal sealed class ZeroHookHostUI : PSHostUserInterface
    {
        private readonly ZeroHookRawUI _rawUi = new ZeroHookRawUI();

        public override PSHostRawUserInterface RawUI { get { return _rawUi; } }

        public override Dictionary<string, PSObject> Prompt(string caption, string message, Collection<FieldDescription> descriptions)
        {
            return new Dictionary<string, PSObject>();
        }

        public override int PromptForChoice(string caption, string message, Collection<ChoiceDescription> choices, int defaultChoice)
        {
            return defaultChoice;
        }

        public override PSCredential PromptForCredential(string caption, string message, string userName, string targetName)
        {
            return null;
        }

        public override PSCredential PromptForCredential(string caption, string message, string userName, string targetName, PSCredentialTypes allowedCredentialTypes, PSCredentialUIOptions options)
        {
            return null;
        }

        public override string ReadLine() { return string.Empty; }
        public override SecureString ReadLineAsSecureString() { return new SecureString(); }
        public override void Write(string value) { }
        public override void Write(ConsoleColor foregroundColor, ConsoleColor backgroundColor, string value) { }
        public override void WriteDebugLine(string message) { }
        public override void WriteErrorLine(string value) { }
        public override void WriteLine() { }
        public override void WriteLine(string value) { }
        public override void WriteLine(ConsoleColor foregroundColor, ConsoleColor backgroundColor, string value) { }
        public override void WriteProgress(long sourceId, ProgressRecord record) { }
        public override void WriteVerboseLine(string message) { }
        public override void WriteWarningLine(string message) { }
    }

    internal sealed class ZeroHookRawUI : PSHostRawUserInterface
    {
        private Size _bufferSize = new Size(120, 3000);
        private Size _windowSize = new Size(120, 40);
        private Coordinates _cursorPosition = new Coordinates(0, 0);
        private Coordinates _windowPosition = new Coordinates(0, 0);
        private string _windowTitle = "ZeroHook";

        public override ConsoleColor BackgroundColor { get { return ConsoleColor.Black; } set { } }
        public override Size BufferSize { get { return _bufferSize; } set { _bufferSize = value; } }
        public override Coordinates CursorPosition { get { return _cursorPosition; } set { _cursorPosition = value; } }
        public override int CursorSize { get { return 25; } set { } }
        public override ConsoleColor ForegroundColor { get { return ConsoleColor.Gray; } set { } }
        public override bool KeyAvailable { get { return false; } }
        public override Size MaxPhysicalWindowSize { get { return _windowSize; } }
        public override Size MaxWindowSize { get { return _windowSize; } }
        public override Coordinates WindowPosition { get { return _windowPosition; } set { _windowPosition = value; } }
        public override Size WindowSize { get { return _windowSize; } set { _windowSize = value; } }
        public override string WindowTitle { get { return _windowTitle; } set { _windowTitle = value; } }

        public override void FlushInputBuffer() { }
        public override BufferCell[,] GetBufferContents(Rectangle rectangle) { return new BufferCell[0, 0]; }
        public override KeyInfo ReadKey(ReadKeyOptions options) { return new KeyInfo(); }
        public override void ScrollBufferContents(Rectangle source, Coordinates destination, Rectangle clip, BufferCell fill) { }
        public override void SetBufferContents(Coordinates origin, BufferCell[,] contents) { }
        public override void SetBufferContents(Rectangle rectangle, BufferCell fill) { }
    }
}
