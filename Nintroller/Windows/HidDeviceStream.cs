using System;
using System.Diagnostics;
using System.IO;
using Microsoft.Win32.SafeHandles;
using System.Runtime.InteropServices;
using System.ComponentModel;
using System.Threading;
using System.Threading.Tasks;

namespace NintrollerLib
{
    using static NintrollerLib.NativeImports;

    public class HidDeviceStream : Stream
    {
        private string m_path;
        private FileShare m_sharingMode;
        private SafeFileHandle m_handle;


        public override bool CanRead => InputLength > 0;
        public override bool CanWrite => OutputLength > 0;
        public override bool CanSeek => false;
        public override long Length => throw new NotSupportedException();
        public override long Position
        {
            get => throw new NotSupportedException();
            set => throw new NotSupportedException();
        }

        public int InputLength { get; private set; }
        public int OutputLength { get; private set; }

        public bool UseHidD { get; set; }

        private HidDeviceStream() { }

        public HidDeviceStream(string path, FileShare sharingMode = FileShare.ReadWrite)
        {
            if (string.IsNullOrWhiteSpace(path))
            {
                throw new ArgumentNullException(nameof(path));
            }

            int result = Initialize(path, sharingMode);
            if (result != (int)Win32Error.Success)
            {
                throw new Win32Exception(result);
            }
        }

        public static bool TryCreate(string path, out HidDeviceStream stream, FileShare sharingMode = FileShare.ReadWrite)
        {
            stream = new HidDeviceStream();
            int result = stream.Initialize(path, sharingMode);
            if (result != (int)Win32Error.Success)
            {
                stream = null;
                return false;
            }

            return true;
        }

        private int Initialize(string path, FileShare sharingMode)
        {
            int result;
            m_path = path;
            m_sharingMode = sharingMode;
            if (!OpenDevice(path, out var handle, sharingMode))
            {
                return Marshal.GetLastWin32Error();
            }

            using (handle)
            {
                if (!HidD_GetPreparsedData(handle, out var hidData))
                {
                    result = Marshal.GetLastWin32Error();
                    Debug.WriteLine($"Could not get preparsed data for {path}: {new Win32Exception(result).Message} ({result})");
                    return result;
                }

                using (hidData)
                {
                    if (hidData == null || hidData.IsInvalid)
                    {
                        Debug.WriteLine($"Preparsed data handle is invalid for {path}");
                        return (int)Win32Error.InvalidHandle;
                    }

                    result = HidP_GetCaps(hidData, out var caps);
                    if (result < 0) // HRESULT, not Win32 error
                    {
                        Debug.WriteLine($"Could not get HID capabilities for {path}: {new Win32Exception(result).Message} ({result})");
                        return result;
                    }

                    InputLength = caps.InputReportByteLength;
                    OutputLength = caps.OutputReportByteLength;
                }
            }


            return (int)Win32Error.Success;
        }

        private static bool OpenDevice(string path, out SafeFileHandle handle, FileShare sharingMode = FileShare.ReadWrite)
        {
            handle = CreateFile(path, FileAccess.ReadWrite, sharingMode, IntPtr.Zero, FileMode.Open, EFileAttributes.Overlapped, IntPtr.Zero);
            bool result = handle != null && !handle.IsInvalid;
            Debug.WriteLineIf(!result, $"Could not create file for path {path}: {new Win32Exception(Marshal.GetLastWin32Error()).Message} ({Marshal.GetLastWin32Error()})");
            return result;
        }

        public bool Open()
        {
            if (m_handle != null && !m_handle.IsInvalid)
                return true;

            return OpenDevice(m_path, out m_handle, m_sharingMode);
        }

        private void VerifyArguments(byte[] buffer, int offset, int count)
        {
            if (m_handle == null)
                throw new ObjectDisposedException(nameof(m_handle));

            if (buffer == null)
                throw new ArgumentNullException(nameof(buffer));

            if (offset < 0)
                throw new ArgumentOutOfRangeException($"Offset must not be negative! Got {offset}", nameof(offset));

            if (count < 0)
                throw new ArgumentOutOfRangeException($"Count must not be negative! Got {count}", nameof(count));

            if ((buffer.Length - offset) < count)
                throw new ArgumentException($"Buffer is too small for the given count! Must be at least {count}, got {buffer.Length}", $"{nameof(buffer)}, {nameof(count)}");
        }

        public override int Read(byte[] buffer, int offset, int count)
        {
            return ReadInternal(buffer, offset, count, CancellationToken.None);
        }

        public override Task<int> ReadAsync(byte[] buffer, int offset, int count, CancellationToken token)
        {
            return Task.Run(() => {
                return ReadInternal(buffer, offset, count, token);
            });
        }

        private int ReadInternal(byte[] buffer, int offset, int count, CancellationToken token)
        {
            VerifyArguments(buffer, offset, count);
            if (buffer.Length < 1 || count < 1)
                return 0;

            var handle = m_handle ?? throw new ObjectDisposedException(nameof(HidDeviceStream));
            var report = new byte[InputLength];
            int bytesRead;
            if (UseHidD)
            {
                if (!HidD_GetInputReport(handle, report, (uint)report.Length))
                    throw new Win32Exception(Marshal.GetLastWin32Error());
                bytesRead = report.Length;
            }
            else
            {
                bytesRead = Transfer(handle, report, false, token);
            }

            int copied = Math.Min(bytesRead, count);
            Array.Copy(report, 0, buffer, offset, copied);
            return copied;
        }

        public override void Write(byte[] buffer, int offset, int count)
        {
            WriteInternal(buffer, offset, count, CancellationToken.None);
        }

        public override Task WriteAsync(byte[] buffer, int offset, int count, CancellationToken token)
        {
            return Task.Run(() => {
                WriteInternal(buffer, offset, count, token);
            });
        }

        private void WriteInternal(byte[] buffer, int offset, int count, CancellationToken token)
        {
            VerifyArguments(buffer, offset, count);
            if (buffer.Length < 1 || count < 1)
                return;

            var handle = m_handle ?? throw new ObjectDisposedException(nameof(HidDeviceStream));
            var report = new byte[OutputLength];
            Array.Copy(buffer, offset, report, 0, Math.Min(report.Length, count));
            if (UseHidD)
            {
                if (!HidD_SetOutputReport(handle, report, (uint)report.Length))
                    throw new Win32Exception(Marshal.GetLastWin32Error());
            }
            else
            {
                Transfer(handle, report, true, token);
            }
        }

        private static int Transfer(SafeFileHandle handle, byte[] report, bool write, CancellationToken token)
        {
            using (var completed = new EventWaitHandle(false, EventResetMode.ManualReset))
            {
                bool handleHeld = false;
                var pinnedReport = default(GCHandle);
                IntPtr request = IntPtr.Zero;
                try
                {
                    handle.DangerousAddRef(ref handleHeld);
                    IntPtr file = handle.DangerousGetHandle();
                    pinnedReport = GCHandle.Alloc(report, GCHandleType.Pinned);
                    IntPtr buffer = pinnedReport.AddrOfPinnedObject();
                    request = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(NativeOverlapped)));
                    Marshal.StructureToPtr(new NativeOverlapped
                    {
                        EventHandle = completed.SafeWaitHandle.DangerousGetHandle()
                    }, request, false);

                    uint transferred;
                    bool success = write
                        ? WriteFile(file, buffer, (uint)report.Length, out transferred, request)
                        : ReadFile(file, buffer, (uint)report.Length, out transferred, request);
                    if (success)
                        return (int)transferred;

                    int error = Marshal.GetLastWin32Error();
                    if (error != (int)Win32Error.IoPending)
                        throw new Win32Exception(error);

                    // CancelIoEx only requests cancellation. Windows still owns the buffer and request until completion.
                    using (token.Register(() => CancelIoEx(file, request)))
                    {
                        if (GetOverlappedResult(file, request, out transferred, true))
                            return (int)transferred;

                        error = Marshal.GetLastWin32Error();
                        if (error == (int)Win32Error.OperationAborted && token.IsCancellationRequested)
                            return 0;

                        throw new Win32Exception(error);
                    }
                }
                finally
                {
                    Marshal.FreeHGlobal(request);
                    if (pinnedReport.IsAllocated)
                        pinnedReport.Free();
                    if (handleHeld)
                        handle.DangerousRelease();
                }
            }
        }

        public override void Flush() { }

        public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();
        public override void SetLength(long value) => throw new NotSupportedException();

        protected override void Dispose(bool disposing)
        {
            base.Dispose(disposing);

            if (disposing)
            {
                m_handle?.Close();
            }

            m_handle = null;
        }
    }
}
