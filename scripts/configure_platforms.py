#!/usr/bin/env python3
"""Configures Android and iOS native runner files after `flutter create`."""

from pathlib import Path
import re


def configure_android() -> None:
    manifest_path = Path("android/app/src/main/AndroidManifest.xml")
    if manifest_path.exists():
        content = manifest_path.read_text(encoding="utf-8")

        ble_permissions = """
    <!-- BLE permissions for Aether Audio (Android 12+ and legacy) -->
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN"
        android:usesPermissionFlags="neverForLocation" />
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
    <uses-feature android:name="android.hardware.bluetooth_le" android:required="true" />
"""
        if "android.permission.BLUETOOTH_SCAN" not in content:
            content = content.replace("<application", ble_permissions + "\n    <application", 1)

        content = re.sub(
            r'android:label="[^"]*"',
            'android:label="Aether"',
            content,
            count=1,
        )
        manifest_path.write_text(content, encoding="utf-8")
        print("Configured android/app/src/main/AndroidManifest.xml")

    for gradle_file in [
        Path("android/app/build.gradle.kts"),
        Path("android/app/build.gradle"),
    ]:
        if not gradle_file.exists():
            continue
        text = gradle_file.read_text(encoding="utf-8")
        text = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 23", text)
        text = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 23", text)
        gradle_file.write_text(text, encoding="utf-8")
        print(f"Configured {gradle_file}")


def configure_ios() -> None:
    plist_path = Path("ios/Runner/Info.plist")
    if plist_path.exists():
        content = plist_path.read_text(encoding="utf-8")
        ble_keys = """\t<key>NSBluetoothAlwaysUsageDescription</key>
\t<string>Aether cần quyền Bluetooth để tự động kết nối và điều khiển tai nghe của bạn.</string>
\t<key>NSBluetoothPeripheralUsageDescription</key>
\t<string>Aether cần quyền Bluetooth để giao tiếp với tai nghe của bạn.</string>
\t<key>UIBackgroundModes</key>
\t<array>
\t\t<string>bluetooth-central</string>
\t</array>
"""
        if "NSBluetoothAlwaysUsageDescription" not in content:
            content = content.replace("</dict>\n</plist>", ble_keys + "</dict>\n</plist>")

        for key_name in ("CFBundleDisplayName", "CFBundleName"):
            content = re.sub(
                rf"(<key>{key_name}</key>\s*<string>)[^<]*(</string>)",
                r"\g<1>Aether\g<2>",
                content,
            )
        plist_path.write_text(content, encoding="utf-8")
        print("Configured ios/Runner/Info.plist")

    podfile_path = Path("ios/Podfile")
    if podfile_path.exists():
        pod_text = podfile_path.read_text(encoding="utf-8")
        pod_text = re.sub(
            r"#\s*platform :ios,\s*'[^']+'",
            "platform :ios, '13.0'",
            pod_text,
        )
        if "platform :ios" not in pod_text:
            pod_text = "platform :ios, '13.0'\n" + pod_text
        podfile_path.write_text(pod_text, encoding="utf-8")
        print("Configured ios/Podfile")


if __name__ == "__main__":
    configure_android()
    configure_ios()
