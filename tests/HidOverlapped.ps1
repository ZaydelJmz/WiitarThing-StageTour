# Run in Windows PowerShell after a Release build.
$ErrorActionPreference = 'Stop'
$binary = Resolve-Path (Join-Path $PSScriptRoot '../WiitarThing/bin/Release/net48/Nintroller.dll')
[void][Reflection.Assembly]::LoadFrom($binary.Path)
$transfer = [NintrollerLib.HidDeviceStream].GetMethod('Transfer', [Reflection.BindingFlags]'Static, NonPublic')
$native = [NintrollerLib.HidDeviceStream].Assembly.GetType('NintrollerLib.NativeImports')
$createFile = $native.GetMethod('CreateFile')
$overlapped = [Enum]::Parse($native.GetNestedType('EFileAttributes'), 'Overlapped')
$name = 'WiitarThing-HID-' + [Guid]::NewGuid().ToString('N')
$server = [IO.Pipes.NamedPipeServerStream]::new($name, 'InOut', 1, 'Byte', 'None', 4096, 4096)
try {
    $handle = $createFile.Invoke($null, @("\\.\pipe\$name", [IO.FileAccess]::ReadWrite,
        [IO.FileShare]::ReadWrite, [IntPtr]::Zero, [IO.FileMode]::Open, $overlapped, [IntPtr]::Zero))
    try {
        if ($handle.IsInvalid) { throw 'Could not open the native test pipe.' }
        $server.WaitForConnection()
        $report = [byte[]]::new(8)
        foreach ($iteration in 1..100) {
            $timeout = [Threading.CancellationTokenSource]::new(5)
            try {
                $bytes = $transfer.Invoke($null, @($handle, $report, $false, $timeout.Token))
                if ($bytes -ne 0) { throw "Unexpected data on cancelled read $iteration." }
            } finally {
                $timeout.Dispose()
            }
        }
        $server.WriteByte(0x35)
        $bytes = $transfer.Invoke($null, @($handle, $report, $false, [Threading.CancellationToken]::None))
        if ($bytes -ne 1 -or $report[0] -ne 0x35) { throw 'Read after cancellation failed.' }
        $bytes = $transfer.Invoke($null, @($handle, [byte[]]@(0x15), $true, [Threading.CancellationToken]::None))
        if ($bytes -ne 1 -or $server.ReadByte() -ne 0x15) { throw 'Write after cancellation failed.' }
    } finally {
        $handle.Dispose()
    }
} finally {
    $server.Dispose()
}
'OK: 100 pending reads cancelled and drained, followed by a successful read and write.'
