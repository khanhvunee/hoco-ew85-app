# Hoco EW85 Controller (Android & iOS)

Ứng dụng điều khiển tai nghe **Hoco EW85** (chipset **JieLi AC7003**, Bluetooth 5.4) qua giao thức **BLE RCSP** (`AE00 / AE01 / AE02`) kèm xác thực SAFER+ E1.

## Tính năng chính
- **Pop-up Kết nối nhanh (AirPods-style)**: Tự động phát hiện quảng bá BLE (`JLTwsAdv`) khi mở nắp hộp sạc, hiển thị % pin Tai Trái / Tai Phải / Hộp sạc và chuyển nhanh ANC.
- **Kiểm soát tiếng ồn (ANC)**: Chống ồn chủ động (`ANC`), Xuyên âm (`Transparency`), Tắt (`Normal`) + thanh chỉnh mức độ trái/phải + tùy chọn fallback vendor `AA F0 D7`.
- **Equalizer 10 dải tần**: 7 chế độ có sẵn (`Bình thường`, `Pop`, `Rock`, `Jazz`, `Cổ điển`, `Bass Boost`, `Tùy chỉnh`) với đồ thị đường cong đáp tuyến mượt và lưu preset tùy chỉnh.
- **Tùy chỉnh cảm ứng (Touch Controls)**: Gán chức năng cho từng tai (Trái / Phải) ở các thao tác Chạm 1 lần, Chạm 2 lần, Chạm 3 lần, Nhấn giữ.
- **Tính năng thông minh**: Chế độ chơi game (Low Latency), Âm thanh không gian (Spatial Audio), Phát hiện đeo tai (In-Ear Detect), Chọn kênh Micro.
- **Tiện ích thiết bị**: Tìm tai nghe (`Find My EW85`), Đổi tên Bluetooth, Đèn LED theo trạng thái, Ngôn ngữ tai nghe, Khởi động lại, Chế độ Demo & **BLE RCSP Console** debug HEX trực tiếp.

## Tải file cài đặt (Build trên GitHub Actions)
Vào tab **Actions** trên GitHub repository này → chọn workflow run mới nhất → tải về ở mục **Artifacts**:
- `Hoco-EW85-Android-APK` (`Hoco-EW85-Android.apk`): Cài trực tiếp lên Android.
- `Hoco-EW85-iOS-IPA` (`Hoco-EW85-iOS-unsigned.ipa`): File IPA chưa ký — cài lên iPhone bằng **AltStore**, **SideStore**, **Sideloadly**, hoặc **TrollStore** (hoặc ký bằng chứng chỉ Apple Developer của bạn).
