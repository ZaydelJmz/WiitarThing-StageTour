# Run with Windows PowerShell -STA after a Release build, with four XInput slots free.
$ErrorActionPreference = 'Stop'
if (Get-Process StageTour,WiitarThing -ErrorAction SilentlyContinue) { throw 'Close Stage Tour and WiitarThing before testing.' }
$bin = Join-Path $PSScriptRoot '../WiitarThing/bin/Release/net48'
Add-Type -AssemblyName PresentationFramework
foreach ($name in 'Nefarius.ViGEm.Client.dll', 'Nintroller.dll', 'WiitarThing.exe') {
    [void][Reflection.Assembly]::LoadFrom((Resolve-Path (Join-Path $bin $name)).Path)
}
$instance = [Reflection.BindingFlags]'Instance, NonPublic'
$static = [Reflection.BindingFlags]'Static, NonPublic'
$app = New-Object WiitarThing.App
[System.Windows.Application]::ResourceAssembly = [WiitarThing.App].Assembly
$app.InitializeComponent()
$prefs = [WiitarThing.UserPrefs]::new()
$prefs.devicePrefs = New-Object 'System.Collections.Generic.List[WiitarThing.Property]'
[WiitarThing.UserPrefs].GetField('_instance', $static).SetValue($null, $prefs)
$prefsFile = [IO.Path]::GetTempFileName()
[WiitarThing.UserPrefs].GetProperty('DataPath').SetValue($null, $prefsFile)

# Give each real DeviceControl an isolated, duplex test pipe in place of the USB device.
$native = [NintrollerLib.HidDeviceStream].Assembly.GetType('NintrollerLib.NativeImports')
$createFile = $native.GetMethod('CreateFile')
$overlapped = [Enum]::Parse($native.GetNestedType('EFileAttributes'), 'Overlapped')
$pipes = @()
$devices = @()
$controls = @()
$slot = [WiitarThing.DeviceControl].GetField('targetXDevice', $instance)
$holder = [WiitarThing.DeviceControl].GetField('holder', $instance)
$auto = [WiitarThing.MainWindow].GetMethod('AutoConnect', $static)
function Connect-Queue([int[]]$indices, [int[]]$expected) {
    $queue = [WiitarThing.DeviceControl[]]$controls[$indices]
    $auto.Invoke($null, (, $queue))
    $actual = foreach ($control in $controls) { $slot.GetValue($control) + 1 }
    if (($actual -join ',') -ne ($expected -join ',')) {
        throw "Auto Connect expected [$expected], got [$actual]."
    }
}
try {
    foreach ($pref in 5,2,5,2,5,5,5,0,99) {
        $name = 'WiitarThing-' + [Guid]::NewGuid().ToString('N')
        $pipe = [IO.Pipes.NamedPipeServerStream]::new($name, 'InOut', 1, 'Byte', 'None', 4096, 4096)
        $pipes += $pipe
        $handle = $createFile.Invoke($null, @("\\.\pipe\$name", [IO.FileAccess]::ReadWrite,
            [IO.FileShare]::ReadWrite, [IntPtr]::Zero, [IO.FileMode]::Open, $overlapped, [IntPtr]::Zero))
        if ($handle.IsInvalid) { throw 'Could not open the test pipe.' }
        $pipe.WaitForConnection()
        $stream = [Activator]::CreateInstance([NintrollerLib.HidDeviceStream], $true)
        $stream.GetType().GetField('m_handle', $instance).SetValue($stream, $handle)
        $stream.GetType().GetProperty('InputLength').SetValue($stream, 22)
        $stream.GetType().GetProperty('OutputLength').SetValue($stream, 22)
        $device = [NintrollerLib.Nintroller]::new($stream, [NintrollerLib.ControllerType]::Wiimote)
        $devices += $device
        $control = [WiitarThing.DeviceControl]::new($device, $name)
        $controls += $control
        $control.RefreshState()
        $prop = $control.GetType().GetField('properties', $instance).GetValue($control)
        $prop.autoConnect = $true
        $prop.autoNum = $pref
        $prefs.AddDevicePref($prop)
    }

    # Zero in expected results means unassigned. An unreadable remote must leave its slot free.
    $devices[6].DataStream.GetType().GetProperty('InputLength').SetValue($devices[6].DataStream, 0)
    Connect-Queue @(1) @(0,2,0,0,0,0,0,0,0)
    Connect-Queue @(6,0,2,3,7,8) @(1,2,3,0,0,0,0,0,0)
    Connect-Queue @(4,5) @(1,2,3,0,4,0,0,0,0)
    Connect-Queue @(3,5) @(1,2,3,0,4,0,0,0,0)
    $duplicate = [WiitarThing.Holders.XInputHolder]::new()
    if ($duplicate.ConnectXInput(1)) { throw 'Replaced an occupied player.' }
    $duplicate.Close()
    $controls[1].Detatch()
    Connect-Queue @(5,3) @(1,0,3,2,4,0,0,0,0)
    $controls[2].Detatch()
    Connect-Queue @(5) @(1,0,0,2,4,3,0,0,0)
    'OK: fixed slots, gaps, failed and duplicate assignments, full queue and reuse after disconnect.'

    # Overlap the actual report and remapping methods without calling PowerShell on worker threads.
    Add-Type -ReferencedAssemblies ([NintrollerLib.Nintroller].Assembly.Location) -TypeDefinition @'
using System;
using System.Threading;
using System.Threading.Tasks;
using NintrollerLib;
public static class MappingStress {
    public static void Run(Action report, Action<ControllerType> change) {
        using (var start = new ManualResetEventSlim()) {
            var reader = Task.Run(() => {
                start.Set();
                for (int i = 0; i < 20000; i++) report();
            });
            start.Wait();
            for (int i = 0; i < 10000; i++)
                change(i % 2 == 0 ? ControllerType.Wiimote : ControllerType.Guitar);
            if (!reader.Wait(15000)) throw new TimeoutException("Report submission stalled.");
        }
    }
}
'@
    $pad = $holder.GetValue($controls[0])
    $report = $pad.GetType().GetMethod('Update').CreateDelegate([Action], $pad)
    $change = $pad.GetType().GetMethod('ChangeInstrument', $instance).CreateDelegate([Action[NintrollerLib.ControllerType]], $pad)
    $change.Invoke([NintrollerLib.ControllerType]::Guitar)
    $pad.SetValue('gtrSELECT', $true)
    if (!$pad.Values.ContainsKey('gtrSELECT')) { throw 'Missing initial guitar mapping.' }
    [MappingStress]::Run($report, $change)
    if ($pad.Values.Count -or !$pad.Mappings.ContainsKey('gtrSELECT')) { throw 'Stale button or missing final mapping.' }
    'OK: 20,000 reports and 10,000 instrument changes, with old button values cleared.'

    # Drums require a different virtual USB ID. The replacement must still own player 1.
    foreach ($type in 'Drums','Guitar') {
        $change.Invoke([NintrollerLib.ControllerType]$type)
        $report.Invoke()
        if ($duplicate.ConnectXInput(0)) { throw "Lost player 1 when switching to $type." }
    }
    'OK: player 1 retained across virtual controller replacement.'
} finally {
    foreach ($control in $controls) {
        if ($holder.GetValue($control)) { $control.Detatch() }
    }
    foreach ($device in $devices) { $device.Dispose() }
    foreach ($pipe in $pipes) { $pipe.Dispose() }
    $app.Shutdown()
    Remove-Item -LiteralPath $prefsFile
}
