# Run in Windows PowerShell after a Release build, with Stage Tour closed.
$ErrorActionPreference = 'Stop'
if (Get-Process StageTour,WiitarThing -ErrorAction SilentlyContinue) { throw 'Close Stage Tour and WiitarThing before testing.' }
$bin = Join-Path $PSScriptRoot '../WiitarThing/bin/Release/net48'
Add-Type -AssemblyName PresentationFramework
foreach ($name in 'Nefarius.ViGEm.Client.dll', 'Nintroller.dll', 'WiitarThing.exe') {
    [void][Reflection.Assembly]::LoadFrom((Resolve-Path (Join-Path $bin $name)).Path)
}
Add-Type @'
using System.Runtime.InteropServices;
public static class PadReader {
    [StructLayout(LayoutKind.Sequential)]
    public struct State {
        public uint packet;
        public ushort buttons;
        public byte lt, rt;
        public short lx, ly, rx, ry;
    }
    [DllImport("xinput1_4.dll")]
    public static extern uint XInputGetState(uint slot, out State state);
}
'@
function Read-Pad([int]$slot) {
    $state = New-Object PadReader+State
    if ([PadReader]::XInputGetState($slot, [ref]$state) -eq 0) { $state }
}
$freeSlots = @(0..3 | Where-Object { $null -eq (Read-Pad $_) })
if (!$freeSlots.Count) { throw 'A free XInput slot is required.' }
$app = New-Object WiitarThing.App
[System.Windows.Application]::ResourceAssembly = [WiitarThing.App].Assembly
$app.InitializeComponent()
$device = [NintrollerLib.Nintroller]::new($null)
if ($null -ne $device.GetConfig()) { throw 'Unexpected config before the first controller report.' }
$device.StopReading()
if ($null -ne $device.GetConfig()) { throw 'Unexpected config after disconnecting during Sync.' }
$guitar = [NintrollerLib.Guitar]::new((New-Object NintrollerLib.Wiimote))
$privateFields = [Reflection.BindingFlags]'Instance, NonPublic'
$controllerState = $device.GetType().GetField('_state', $privateFields)
$controllerType = $device.GetType().GetField('_currentType', $privateFields)
$prefs = [WiitarThing.UserPrefs]::new()
$prefs.devicePrefs = New-Object 'System.Collections.Generic.List[WiitarThing.Property]'
$prefs.GetType().GetField('_instance', [Reflection.BindingFlags]'Static, NonPublic').SetValue($null, $prefs)
$path = 'test-wiimote'
$deviceControl = [WiitarThing.DeviceControl]::new($device, $path)
$deviceControl.RefreshState()
$devicePrefs = $deviceControl.GetType().GetField('properties', $privateFields).GetValue($deviceControl)
$prefs.AddDevicePref($devicePrefs)
$controllerState.SetValue($device, $guitar)
$controllerType.SetValue($device, [NintrollerLib.ControllerType]::Guitar)
$deviceControl.RefreshState()
if ($device.GetConfig().JoyDigitalThreshold -ne 80) {
    throw 'The first guitar connection did not load the default calibration.'
}
$saved = $device.GetConfig().GetClone()
$saved.JoyDigitalThreshold = 62
$device.SetConfig($saved)
$deviceControl.SaveControllerConfig()
$controllerState.SetValue($device, [NintrollerLib.Guitar]::new((New-Object NintrollerLib.Wiimote)))
$deviceControl.RefreshState()
if ($device.GetConfig().JoyDigitalThreshold -ne 62) {
    throw 'Reconnecting the guitar did not restore its saved calibration.'
}
'OK: fresh Wiimote refresh, first guitar calibration and reconnect.'
$config = [NintrollerLib.ControllerConfig+GuitarConfig]::new()
$config.InitDefaults()
$guitar.SetConfig($config)
# Wii extension report: centred stick, untouched strip, idle bar, released buttons.
$packet = [byte[]]@([byte][NintrollerLib.InputReport]::BtnsAccExt,0,0,128,128,160,160,32,15,16,255,255)
$guitar.Update($device, $packet, 100000)
if ($guitar.WhammyLow -ne -1 -or $guitar.WhammyHigh -ne 0) { throw 'Whammy moved before calibration.' }
$packet[9] = 27
$guitar.Update($device, $packet, 100000)
if ($guitar.WhammyHigh -ne 1 -or $guitar.WhammyLow -ne 0) { throw 'Whammy did not reach full travel.' }
$holder = New-Object WiitarThing.Holders.XInputHolder ([NintrollerLib.ControllerType]::Wiimote)
$players = @($holder)
try {
    if (!$holder.ConnectXInput(0)) { throw 'Could not connect to ViGEmBus.' }
    $holder.ClearAllMappings()
    $holder.AddMapping([NintrollerLib.ControllerType]::Guitar)
    $deadline = [DateTime]::UtcNow.AddSeconds(5)
    do {
        $slots = @($freeSlots | Where-Object { $null -ne (Read-Pad $_) })
        if ($slots.Count -eq 1) { break }
        Start-Sleep -Milliseconds 50
    } while ([DateTime]::UtcNow -lt $deadline)
    if ($slots.Count -ne 1) { throw 'Could not identify the new virtual controller.' }
    function Check-Report($buttons, $rx, $ry) {
        $holder.Update()
        $limit = [DateTime]::UtcNow.AddSeconds(1)
        do {
            $s = Read-Pad $slots[0]
            if ($s -and $s.buttons -eq $buttons -and $s.rx -eq $rx -and $s.ry -eq $ry) { return }
            Start-Sleep -Milliseconds 5
        } while ([DateTime]::UtcNow -lt $limit)
        throw "Unexpected report for buttons=$buttons, whammy=$rx, tilt=$ry."
    }
    $masks = [ordered]@{gtrG=0x1000; gtrR=0x2000; gtrY=0x8000; gtrB=0x4000; gtrO=0x100;
        gtrUP=1; gtrDOWN=2; gtrSTART=16; gtrSELECT=32}
    foreach ($key in $masks.Keys) {
        $holder.SetValue($key, $true)
        Check-Report $masks[$key] 0 0
        $holder.SetValue($key, $false)
        Check-Report 0 0 0
    }
    foreach ($key in 'gtrG','gtrO','gtrUP') { $holder.SetValue($key, $true) }
    $holder.SetValue('gtrWHAMMYLOW', [float]-1)
    Check-Report 0x1101 -32767 0
    $holder.SetValue('gtrUP', $false)
    $holder.SetValue('gtrDOWN', $true)
    $holder.SetValue('gtrWHAMMYLOW', [float]0)
    $holder.SetValue('gtrWHAMMYHIGH', [float]1)
    $holder.SetValue('gtrTILTHIGH', [float]1)
    Check-Report 0x1102 32767 32767
    'OK: five frets, strum, Start, Select, releases, chord, whammy and tilt via Windows XInput.'

    $frets = 'gtrG','gtrR','gtrY','gtrB'
    $holder.ClearAllValues()
    for ($i = 0; $i -lt $freeSlots.Count; $i++) {
        if ($i -gt 0) {
            $next = [WiitarThing.Holders.XInputHolder]::new([NintrollerLib.ControllerType]::Guitar)
            if (!$next.ConnectXInput($i)) { throw "Could not connect player $($i + 1)." }
            $players += $next
        }
        $players[$i].SetValue($frets[$i], $true)
        $players[$i].Update()
        for ($active = 0; $active -le $i; $active++) {
            foreach ($pressed in $true,$false) {
                # GH World Tour's dedicated Star Power bar is the active-low B- bit.
                $packet[10] = if ($pressed) { 0xEF } else { 0xFF }
                $guitar.Update($device, $packet, 100000)
                if ($guitar.Select -ne $pressed) { throw 'Unexpected Star Power button decoding.' }
                $players[$active].SetValue('gtrSELECT', $guitar.Select)
                $players[$active].Update()
                $expected = for ($j = 0; $j -le $i; $j++) {
                    $mask = $masks[$frets[$j]]
                    if ($pressed -and $j -eq $active) { $mask += 32 }
                    $mask
                }
                $deadline = [DateTime]::UtcNow.AddSeconds(10)
                do {
                    # Like DeviceControl's timer, keep submitting while Windows enumerates a new pad.
                    foreach ($player in $players) { $player.Update() }
                    $actual = foreach ($slot in $freeSlots) {
                        $pad = Read-Pad $slot
                        if ($pad) { $pad.buttons }
                    }
                    $match = (@($actual | Sort-Object) -join ',') -eq (@($expected | Sort-Object) -join ',')
                    if (!$match) { Start-Sleep -Milliseconds 10 }
                } until ($match -or [DateTime]::UtcNow -ge $deadline)
                if (!$match) { throw "Player isolation failed with $($i + 1) guitars: expected [$expected], read [$actual]." }
            }
        }
        "OK: $($i + 1) virtual guitar(s), independent frets and Star Power presses/releases."
    }
} finally {
    foreach ($player in $players) { $player.Close() }
    $app.Shutdown()
}
