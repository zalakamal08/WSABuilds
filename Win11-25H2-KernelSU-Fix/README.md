# KernelSU build fix for Windows 11 25H2

An unofficial patch for the WSABuilds **LTS 7 Hotfix 1 KernelSU** build (2407.40000.4.0, x64).
It is not made or supported by MustardChef. No Microsoft or Intel files are included here; the script
patches the copy you download from the official release.

## What it fixes

| Problem | Change |
|---|---|
| ARM apps hang or crash since 1 September 2026, because `libhoudini` has a built-in expiry date ([#793](https://github.com/MustardChef/WSABuilds/issues/793)) | 6 bytes in each of the 64-bit and 32-bit libraries inside `vendor.vhdx` |
| `WsaClient.exe` can crash with `0x80070005` after the July 2025 Windows updates ([#593](https://github.com/MustardChef/WSABuilds/issues/593)) | 3 bytes in `WsaClient.exe` |

LTS 8 already has the ARM fix but has no KernelSU version. If you are happy with Magisk, use LTS 8 instead.

## Easy install

You need Windows 11 x64, virtualization turned on in the BIOS, and 10 GB of free space on an NTFS drive.

1. Download `WSA-KernelSU-Installer.zip` from [Releases](https://github.com/zalakamal08/WSABuilds/releases/latest) and extract it.
2. Double-click `Install-WSA.cmd` and accept the administrator prompt.
3. It downloads the official build (about 640 MB), verifies it, patches it and installs it to `C:\WSA`. Keep that folder, because WSA runs from it.
4. In WSA, install the [KernelSU 2.1.2 manager](https://github.com/tiann/KernelSU/releases/tag/v2.1.2) APK to manage root.

If WSA is already installed, the installer stops without changing it. Back up your data and uninstall the old one first.
Windows may warn about the file because it is not signed. You can read both scripts before running them.
To use another folder, run `Install-WSA.cmd -Folder D:\WSA`.

## Using adb

Turn on Developer mode in the WSA settings, then run `adb connect 127.0.0.1:58526` and allow the prompt in WSA.

If you get "connection refused" while WSA is running with Developer mode on, Windows may have reserved port 58526 for
Hyper-V, WSL or Docker. The installer prevents this by reserving the port for WSA. If you installed WSA another way or
with v1.0, turn WSA off and run this once:

```
Install-WSA.cmd -FixAdbPort
```

If Windows is already holding the port, WSL and Docker may lose network for a few seconds while it is released.
To undo it, run this as administrator:
`netsh int ipv4 delete excludedportrange protocol=tcp startport=58526 numberofports=1`

## Manual install

1. Download [the KernelSU build](https://github.com/MustardChef/WSABuilds/releases/download/Windows_11_2407.40000.4.0_LTS_7_HOTFIX_1/WSA_2407.40000.4.0_x64_Release-Nightly-with-KernelSU-v2.1.2-MindTheGapps-13.0-RemovedAmazon.7z) and extract it to a permanent folder, such as `C:\WSA`.
   SHA-256: `c723c4ccdd03ec7afd7f38eab6c75dfbaff432272912ea9dad2f24d3c0fc1bae`
2. If WSA is already installed, back up your data and shut WSA down.
3. With Python 3.8 or newer, run `python patch_wsa.py C:\WSA --check`, then `python patch_wsa.py C:\WSA`.
4. Run `Run.bat` in that folder.

To undo the manual patch, shut WSA down and restore the two `.bak` files. To remove WSA, uninstall it in Windows Settings, then delete the folder.

## What was tested

On one PC: Windows 11 Pro 25H2, build 26200.9711, AMD Ryzen 5 7535HS, January 2027.

- Boots, and works again after a full WSA restart
- KernelSU root (`uid=0`) with SELinux enforcing
- Play Store sign-in, Chrome, Firefox, and a photo with Open Camera
- VLC arm64-v8a and armeabi-v7a start with the patched libraries loaded (playback not tested)

The installer's download, verification and patching were tested. Its final install step was not run end to end;
the tested WSA above was registered with the same Windows command.

Not tested: the unpatched build on the same PC, other PCs, long-term use, and games.

Editing `WsaClient.exe` invalidates its Microsoft signature, so antivirus software may flag it.

## Credits

- [MustardChef/WSABuilds](https://github.com/MustardChef/WSABuilds) for the build
- [wesmar/WSAPatch](https://github.com/wesmar/WSAPatch) (MIT) for the `WsaClient.exe` analysis and byte changes
- [Vvamp/Libhoudini-hpe-14-timebomb-patch](https://github.com/Vvamp/Libhoudini-hpe-14-timebomb-patch) for the `libhoudini` byte changes
