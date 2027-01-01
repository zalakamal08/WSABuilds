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

## How to use

You need Windows 11 x64, Python 3.8 or newer, 7-Zip, and about 10 GB of free space.

1. Download [the KernelSU build](https://github.com/MustardChef/WSABuilds/releases/download/Windows_11_2407.40000.4.0_LTS_7_HOTFIX_1/WSA_2407.40000.4.0_x64_Release-Nightly-with-KernelSU-v2.1.2-MindTheGapps-13.0-RemovedAmazon.7z).
   SHA-256: `c723c4ccdd03ec7afd7f38eab6c75dfbaff432272912ea9dad2f24d3c0fc1bae`
2. Extract it to a permanent folder, such as `C:\WSA`. Windows runs WSA from there, so do not delete it later.
3. If WSA is already installed, back up your data and shut WSA down.
4. Run `python patch_wsa.py C:\WSA --check`, then `python patch_wsa.py C:\WSA`.
5. Run `Run.bat` in that folder.
6. Install the [KernelSU 2.1.2 manager](https://github.com/tiann/KernelSU/releases/tag/v2.1.2) to manage root.

To undo it, shut WSA down and restore the two `.bak` files.

## What was tested

On one PC: Windows 11 Pro 25H2, build 26200.9711, AMD Ryzen 5 7535HS, January 2027.

- Boots, and works again after a full WSA restart
- KernelSU root (`uid=0`) with SELinux enforcing
- Play Store sign-in, Chrome, Firefox, and a photo with Open Camera
- VLC arm64-v8a and armeabi-v7a start with the patched libraries loaded (playback not tested)

Not tested: the unpatched build on the same PC, other PCs, long-term use, and games.

Editing `WsaClient.exe` invalidates its Microsoft signature, so antivirus software may flag it.

## Credits

- [MustardChef/WSABuilds](https://github.com/MustardChef/WSABuilds) for the build
- [wesmar/WSAPatch](https://github.com/wesmar/WSAPatch) (MIT) for the `WsaClient.exe` analysis and byte changes
- [Vvamp/Libhoudini-hpe-14-timebomb-patch](https://github.com/Vvamp/Libhoudini-hpe-14-timebomb-patch) for the `libhoudini` byte changes
