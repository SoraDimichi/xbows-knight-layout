# xbows-knight-layout

One PowerShell script that writes a key layout into the memory of an X-Bows Knight 86Key keyboard. It replaces the X-BOWS Driver app.

> Tested on 2026-12-26 with one keyboard: Knight 86Key, USB ID `1EA7:0907`, model `656801808`. The keyboard accepted all packets. Not tested yet: if the keyboard keeps the layout after a USB disconnect. See [Limits](#limits).

## The problem

X-BOWS Driver 5.0.0.15 is the Windows app for this keyboard. On my PC, the app freezes and does not start with Windows.

This is a problem because the app keeps the main layout in the "Driver Layer". This layer works only while the app runs. Without the app, the keyboard has the factory layout.

## The solution

The script sends the layout to the keyboard over USB. It writes to the **base layer**. The keyboard uses this layer without any software, so the app is not necessary.

The script also writes black light programs to the base layer. It does not change Custom Layers 1 to 3.

## Use

You need:

- Windows 10 or 11. The script uses Windows PowerShell 5.1, which is part of Windows.
- An X-Bows Knight 86Key with USB ID `1EA7:0907`.

Steps:

1. Close X-BOWS Driver. The app locks the keyboard, so the script cannot open it at the same time. The processes of the app are `CMS.exe` and `CMSEngine.exe`.
2. Change `$map` in `xbows-base-layer.ps1` to your layout. The file contains my layout.
3. Run the script and wait for the text `Done.`:

   ```powershell
   powershell -ExecutionPolicy Bypass -File xbows-base-layer.ps1
   ```

4. Press a key. If the keyboard shows light, press Fn+F5 one time. See [Backlight](#backlight).
5. Disconnect the keyboard and connect it again. Test the layout.
6. Uninstall X-BOWS Driver. If you keep the app, it can start with Windows and activate the Driver Layer again.

## The layout in the script

| Key | Sends |
|---|---|
| Caps Lock | Esc |
| H | ' |
| J | H |
| K | J |
| L | K |
| ; | L |
| ' | ; |
| middle Ctrl | Delete |
| middle Shift | Backspace |
| right Space | Enter |
| Esc, Backspace, Enter, middle Backspace, middle Enter | nothing, the key is disabled |

All other keys keep their factory function.

## Change the layout

Each line in `$map` is one key:

```powershell
62  = 0x02002900  # Caps Lock        -> Esc
```

- The left side is the slot number of the key. It is the `LogicCode` in [keymap.js](https://github.com/pixeltris/GK6X/blob/master/Build/Data/device/656801808/data/keymap.js) of GK6X.
- The right side is the code that the key sends: `0x02000000` + USB HID usage * `0x100`. For example, the HID usage of Esc is `0x29`, so the code is `0x02002900`. [KeyValues.cs](https://github.com/pixeltris/GK6X/blob/master/GK6X/KeyValues.cs) of GK6X contains a list of codes.
- The code `0x02000000` disables the key.

To undo the layout, delete all lines inside `$map` and run the script again. All keys then get their factory function.

## What I did

### 1. Find the protocol

The keyboard uses the same platform as the GK6X keyboards (GK61, GK64, GK84). Two open-source projects describe the USB protocol: [GK6X](https://github.com/pixeltris/GK6X) and [xbows-driver](https://github.com/jlquinn/xbows-driver). GK6X can also write to the base layer. X-BOWS Driver cannot do this.

### 2. Read the layout from the app

The app saves its profiles in `%APPDATA%\X-BOWS-CMS\Account\0\Devices\656801808\*.cmf`. The files are encrypted. [CMFile.cs](https://github.com/pixeltris/GK6X/blob/master/GK6X/CMFile.cs) of GK6X contains the algorithm. The decrypted profile is JSON.

I compared my profile with the default profile of the app. The result was 15 changed keys. These are the 15 lines in `$map`.

### 3. Write the script

The keyboard has a vendor HID interface (`MI_01`). The script sends packets of 64 bytes to this interface. It waits for a reply to each packet.

| Packet | Count | Function |
|---|---|---|
| `01 08` | 1 | Read the model ID. The script stops if it is not `656801808`. |
| `01 09` | 1 | Read the size of the key table. The script stops if it is not 120 slots. |
| `21 01 01` | 1 | Erase the key table of the base layer. |
| `22 01` | 9 | Write 120 key codes of 4 bytes. `FFFFFFFF` is the factory function. |
| `21 01 06` | 1 | Erase the light table of the base layer. |
| `27 01` | 11 | Write five light programs. All five use the color black. |
| `0B 01` | 1 | Activate the base layer. |

Format of a packet:

| Byte | Content |
|---|---|
| 0 | Command. |
| 1 | Layer or subcommand. Layer 1 is the base layer. |
| 2-3 | Offset of the data, low byte first. For command `21`, byte 2 is the table type. |
| 4 | Length of the data for command `22`. |
| 5 | Length of the data for command `27`. |
| 6-7 | CRC-16, low byte first. Polynomial `0x1021`, start value `0xFFFF`. Both bytes are 0 during the calculation. |
| 8-63 | Data. |

### 4. Test before the first write

- I tested the CRC calculation with 33 captured packets from the xbows-driver documentation. All 33 were correct.
- I ran the script with a simulated keyboard. I compared the 25 packets with packets from a second program, which uses the GK6X algorithm. All bytes were equal.

### 5. Write to the keyboard

The keyboard replied to all 25 packets. After that, only a key press started a light. This was the reactive light. See [Backlight](#backlight).

## Backlight

| Keys | Function | Effect of the script |
|---|---|---|
| Fn+F5 | Light modes 1 to 5: background light | All five modes are black. |
| Fn+F6 | Light modes 6 to 9: reactive light on a key press | None. These modes are fixed in the firmware. |
| Fn+F8 | Backlight on or off | None. |

If the keyboard shows light on a key press, a reactive mode is active. Press Fn+F5 one time to change to a black mode.

The script replaces the five factory light programs of the base layer. The keyboard reset in X-BOWS Driver writes them again.

## Limits

- The script supports only the Knight 86Key with model ID `656801808`. For a different model it stops before it writes.
- The [X-Bows guide](https://www.7day.nl/ergowerken/xbows/handleiding-driver.pdf) says that the base layer is "not programmable". One GK6X user has a different keyboard that [loses the base layer after a disconnect](https://github.com/pixeltris/GK6X/issues/215). Do step 5 before you uninstall the app.
- If your keyboard loses the base layer, use Custom Layer 1. It has the layer number 2 in the protocol, and Fn+F10 activates it. I did not test this.
- GK6X v1.22 has the command `map base`. Do not use it to write only the base layer. A wrong comparison in `TryParseLayer` ([Program.cs](https://github.com/pixeltris/GK6X/blob/master/GK6X/Program.cs)) ignores the layer name, so the command writes all layers. I found this in the source code. I did not run the command.
- The script writes to the memory of the keyboard. Use it at your own risk.

## Credits

- [GK6X](https://github.com/pixeltris/GK6X) by pixeltris: protocol, profile format and key codes.
- [xbows-driver](https://github.com/jlquinn/xbows-driver) by jlquinn: packets captured from X-BOWS Driver.

This project has no connection to X-Bows.

## License

[MIT](LICENSE)
