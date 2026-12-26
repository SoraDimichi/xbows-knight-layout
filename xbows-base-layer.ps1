# Writes the layout below and black light programs into the base layer of an
# X-Bows Knight 86Key keyboard (USB 1EA7:0907). The layout then works without
# X-BOWS Driver. Close X-BOWS Driver before you run this script.
#
# Run:        powershell -ExecutionPolicy Bypass -File xbows-base-layer.ps1
# Undo keys:  delete the lines inside $map and run again. All keys get their factory function.
# Undo light: use the keyboard reset in X-BOWS Driver. It writes the factory light programs again.
# Light on a key press: press Fn+F5 once. Reactive effects (Fn+F6) are fixed in the firmware.
# Protocol:   https://github.com/pixeltris/GK6X
[CmdletBinding()] param()
$ErrorActionPreference = 'Stop'

# key slot = code to send. Code is 0x02000000 + USB HID usage * 0x100. 0x02000000 turns the key off.
$map = @{
    62  = 0x02002900  # Caps Lock        -> Esc
    17  = 0x02003400  # H                -> '
    19  = 0x02000B00  # J                -> H
    20  = 0x02000D00  # K                -> J
    21  = 0x02000E00  # L                -> K
    56  = 0x02000F00  # ;                -> L
    57  = 0x02003300  # '                -> ;
    114 = 0x02004C00  # middle Ctrl      -> Delete
    115 = 0x02002A00  # middle Shift     -> Backspace
    116 = 0x02002800  # right Space      -> Enter
    47  = 0x02000000  # Esc              -> off
    48  = 0x02000000  # Backspace        -> off
    46  = 0x02000000  # Enter            -> off
    112 = 0x02000000  # middle Backspace -> off
    113 = 0x02000000  # middle Enter     -> off
}

Add-Type -Namespace XBows -Name Native -MemberDefinition @'
[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern Microsoft.Win32.SafeHandles.SafeFileHandle CreateFile(string name, int access, int share, IntPtr security, int disposition, int flags, IntPtr template);
'@

$id = (Get-CimInstance Win32_PnPEntity | Where-Object DeviceID -like 'HID\VID_1EA7&PID_0907&MI_01\*').DeviceID
if (-not $id) { throw 'Keyboard not found.' }
$path = '\\?\' + $id.Replace('\', '#') + '#{4d1e55b2-f16f-11cf-88cb-001111000030}'
$handle = [XBows.Native]::CreateFile($path, 0xC0000000, 3, [IntPtr]::Zero, 3, 0x40000000, [IntPtr]::Zero)
if ($handle.IsInvalid) { throw 'Cannot open the keyboard. Close X-BOWS Driver first.' }
$hid = New-Object IO.FileStream($handle, [IO.FileAccess]::ReadWrite, 65, $true)

# Sends one 64-byte packet and returns the reply. Byte 0 of both buffers is the HID report ID.
function Send([int]$op, [int]$sub, [int]$b2 = 0, [int]$b3 = 0, [byte[]]$data = @()) {
    $p = New-Object byte[] 65
    $p[1] = $op; $p[2] = $sub; $p[3] = $b2; $p[4] = $b3
    $p[5 + ($op -eq 0x27)] = $data.Length  # command 0x27 has the length one byte later
    $data.CopyTo($p, 9)
    $crc = 0xFFFF  # CRC-16, polynomial 0x1021
    foreach ($x in $p[1..64]) {
        $crc = $crc -bxor ([int]$x -shl 8)
        foreach ($i in 1..8) { $crc = $crc -shl 1; if ($crc -band 0x10000) { $crc = $crc -bxor 0x11021 } }
    }
    $p[7] = $crc -band 0xFF; $p[8] = $crc -shr 8
    $hid.Write($p, 0, 65); $hid.Flush()
    do {
        $r = New-Object byte[] 65
        if (-not $hid.ReadAsync($r, 0, 65).Wait(3000)) { throw ('No reply to command 0x{0:X2}.' -f $op) }
    } until ($r[1] -eq $op)
    Write-Verbose ('sent {0}  reply {1}' -f [BitConverter]::ToString($p, 1, 16), [BitConverter]::ToString($r, 1, 24))
    $r
}

if ([BitConverter]::ToInt32([byte[]](Send 0x01 0x08), 9) -ne 656801808) { throw 'This is not a Knight 86Key. Nothing was written.' }
$size = Send 0x01 0x09
if ($size[9] * $size[10] -ne 120) { throw 'Unexpected key table size. Nothing was written.' }

$keys = [byte[]](,0xFF * 480)  # 120 slots * 4 bytes. FFFFFFFF = factory function
foreach ($slot in $map.Keys) { [BitConverter]::GetBytes([int]$map[$slot]).CopyTo($keys, 4 * $slot) }

# Light programs 1-5 (Fn+F5) all point to the same data: one frame with all keys, then its color, black.
$allKeys = (,0xFF * 16) + 0x0F + (,0 * 5)
$light = [byte[]]((,0xFF * 512) + (3, 0, 22, 0) + $allKeys + (0, 32) + $allKeys + (,0 * 8))
foreach ($i in 0..4) { [Buffer]::BlockCopy([int[]](512, 1, 538, 1), 0, $light, 16 * $i, 16) }

# Erases one table of layer 1 (base), then writes it in parts of 56 bytes.
function Write-Table([int]$op, [int]$type, [byte[]]$data) {
    $null = Send 0x21 1 $type
    for ($o = 0; $o -lt $data.Length; $o += 56) {
        $null = Send $op 1 ($o -band 0xFF) ($o -shr 8) $data[$o..([Math]::Min($o + 56, $data.Length) - 1)]
    }
}
Write-Table 0x22 1 $keys
Write-Table 0x27 6 $light
$null = Send 0x0B 1  # switch to the base layer
$hid.Close()
'Done. The layout is in the base layer and its light is off.'
