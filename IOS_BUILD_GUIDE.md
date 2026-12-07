# Hướng dẫn Build & Phát hành iOS từ máy Windows (Không cần máy Mac)

Dự án **DocSnap** đã cấu hình sẵn cả **GitHub Actions** (kiểm chứng & tạo file `.ipa` unsigned miễn phí) và **Codemagic** (ký số & đẩy trực tiếp lên TestFlight / App Store).

---

## Bước 1: Đẩy mã nguồn lên GitHub

1. Tạo một repository mới trên GitHub (ví dụ: `docsnap-scanner`, có thể chọn **Private**).
2. Mở PowerShell tại `d:\AI` và chạy:

```powershell
cd d:\AI
git config user.name "Ten Cua Ban"
git config user.email "email@example.com"
git add .
git commit -m "Initial DocSnap v1.0 (Android ML Kit + iOS VisionKit)"
git remote add origin https://github.com/<USERNAME>/<REPO_NAME>.git
git push -u origin main
```

---

## Cách A: Kiểm tra build iOS & tải `.ipa` miễn phí bằng GitHub Actions

Ngay sau khi `git push`, mở tab **Actions** trên GitHub:
- Workflow **`iOS CI Build (macOS)`** sẽ tự chạy trên máy `macos-15`.
- Nó tự chạy `flutter analyze`, `flutter test`, biên dịch toàn bộ code Swift (`AppDelegate.swift` + VisionKit + Vision + CoreImage + PDFKit) bằng Xcode và đóng gói artifact **`docsnap-ios-unsigned-ipa`** (`DocSnap-unsigned.ipa`).
- Bạn có thể tải `DocSnap-unsigned.ipa` về để cài thử lên iPhone cá nhân qua **Sideloadly** hoặc **AltStore** trên Windows.

---

## Cách B: Ký số & đẩy lên TestFlight / App Store bằng Codemagic (Khuyên dùng khi ra mắt)

> Yêu cầu: Tài khoản **Apple Developer Program** (\$99/năm).

1. Đăng nhập [codemagic.io](https://codemagic.io) bằng tài khoản GitHub và chọn repository `docsnap-scanner`.
2. Vào **Teams -> Integrations -> Developer Portal (App Store Connect)**:
   - Tạo **App Store Connect API Key** tại `appstoreconnect.apple.com -> Users and Access -> Integrations -> App Store Connect API` (quyền `App Manager`).
   - Tải file `.p8`, nhập **Issuer ID**, **Key ID**, đặt tên integration là `codemagic` (khớp với `codemagic.yaml`).
3. Tạo app mới trên App Store Connect với **Bundle ID**: `com.docscan.docsnap` (hoặc đổi `PRODUCT_BUNDLE_IDENTIFIER` trong `ios/Runner.xcodeproj/project.pbxproj` và `codemagic.yaml` theo tên bạn muốn).
4. Trên Codemagic, chọn workflow **`DocSnap iOS (TestFlight / App Store)`** -> bấm **Start new build**.
5. Codemagic sẽ tự tạo certificate/provisioning profile, build `.ipa` đã ký và đẩy thẳng lên **TestFlight** để bạn mở trên iPhone test thật rồi gửi duyệt App Store!
