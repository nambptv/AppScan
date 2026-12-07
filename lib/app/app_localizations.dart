import 'package:material_ui/material_ui.dart';

class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  static const supportedLocales = [
    Locale('vi'),
    Locale('en'),
  ];

  static AppLocalizations of(BuildContext context) {
    final locale = Localizations.localeOf(context);
    return AppLocalizations(locale);
  }

  bool get isVi => locale.languageCode == 'vi';

  String t(String key) {
    final map = isVi ? _vi : _en;
    return map[key] ?? _en[key] ?? key;
  }

  String pagesCount(int count) {
    if (isVi) return '$count trang';
    return count == 1 ? '1 page' : '$count pages';
  }

  String selectedCount(int count) {
    if (isVi) return 'Đã chọn $count';
    return '$count selected';
  }

  static const Map<String, String> _vi = {
    'appName': 'DocSnap',
    'documentsTitle': 'Tài liệu',
    'searchHint': 'Tìm kiếm tài liệu PDF...',
    'emptyTitle': 'Chưa có tài liệu nào',
    'emptySubtitle': 'Nhấn nút Quét để chụp tài liệu hoặc nhập ảnh từ thư viện.\n100% dữ liệu lưu offline trên máy bạn.',
    'scanCamera': 'Quét tài liệu',
    'importGallery': 'Nhập từ thư viện',
    'settings': 'Cài đặt',
    'selectMultiple': 'Chọn nhiều để chia sẻ Wi-Fi',
    'wifiShare': 'Chia sẻ Wi-Fi LAN',
    'share': 'Chia sẻ',
    'saveToDevice': 'Lưu vào máy',
    'rename': 'Đổi tên',
    'delete': 'Xóa',
    'cancel': 'Hủy',
    'save': 'Lưu',
    'exportPdf': 'Xuất PDF',
    'exportingPdf': 'Đang tối ưu & xuất PDF...',
    'reviewTitle': 'Chỉnh sửa & Xem trước',
    'filterOriginal': 'Ảnh gốc',
    'filterContrast': 'Tăng tương phản',
    'filterBw': 'Trắng đen',
    'rotate': 'Xoay 90°',
    'addPage': 'Thêm trang',
    'reorderPages': 'Sắp xếp trang',
    'deletePage': 'Xóa trang',
    'applyAllPages': 'Áp dụng tất cả',
    'documentName': 'Tên tài liệu',
    'pdfQuality': 'Chất lượng PDF',
    'qualityLow': 'Nhỏ gọn',
    'qualityMedium': 'Cân bằng',
    'qualityHigh': 'Sắc nét',
    'paperSize': 'Khổ giấy',
    'paperA4': 'Chuẩn A4',
    'paperAuto': 'Tự động theo ảnh',
    'savedToDeviceMsg': 'Đã lưu tại',
    'deleteConfirmTitle': 'Xóa tài liệu?',
    'deleteConfirmMsg': 'File PDF sẽ bị xóa vĩnh viễn khỏi máy.',
    'wifiTitle': 'Chia sẻ qua mạng nội bộ (Wi-Fi)',
    'wifiDesc': 'Mở trình duyệt trên máy tính hoặc điện thoại cùng mạng Wi-Fi, quét mã QR hoặc nhập địa chỉ bên dưới. 100% offline, không qua internet.',
    'wifiStarting': 'Đang khởi chạy máy chủ nội bộ...',
    'wifiErrorNoNetwork': 'Không tìm thấy địa chỉ Wi-Fi nội bộ. Hãy kết nối Wi-Fi và thử lại.',
    'wifiPinToggle': 'Bảo vệ bằng mã PIN 4 số',
    'wifiPinLabel': 'Mã PIN truy cập',
    'wifiAutoStopHint': 'Máy chủ sẽ tự động tắt khi bạn đóng màn hình này.',
    'wifiCopyLink': 'Sao chép link',
    'wifiCopied': 'Đã sao chép địa chỉ LAN',
    'settingsLanguage': 'Ngôn ngữ',
    'settingsTheme': 'Giao diện',
    'settingsDefaults': 'Mặc định khi xuất PDF',
    'langSystem': 'Theo hệ thống',
    'langVi': 'Tiếng Việt',
    'langEn': 'English',
    'themeSystem': 'Theo hệ thống',
    'themeLight': 'Sáng',
    'themeDark': 'Tối',
    'privacyBadge': '100% Offline • Không thu thập dữ liệu',
    'versionLabel': 'Phiên bản',
    'scanError': 'Không thể mở máy quét',
    'processing': 'Đang xử lý ảnh...',
    'noResults': 'Không tìm thấy tài liệu phù hợp',
    'discardTitle': 'Hủy phiên quét?',
    'discardMsg': 'Các trang chưa xuất PDF sẽ bị xóa khỏi bộ nhớ tạm.',
    'discard': 'Hủy bỏ',
  };

  static const Map<String, String> _en = {
    'appName': 'DocSnap',
    'documentsTitle': 'Documents',
    'searchHint': 'Search PDF documents...',
    'emptyTitle': 'No documents yet',
    'emptySubtitle': 'Tap Scan to capture documents or import images from your gallery.\n100% offline — stored locally on your device.',
    'scanCamera': 'Scan Document',
    'importGallery': 'Import from Gallery',
    'settings': 'Settings',
    'selectMultiple': 'Select for Wi-Fi Transfer',
    'wifiShare': 'Wi-Fi LAN Transfer',
    'share': 'Share',
    'saveToDevice': 'Save to Device',
    'rename': 'Rename',
    'delete': 'Delete',
    'cancel': 'Cancel',
    'save': 'Save',
    'exportPdf': 'Export PDF',
    'exportingPdf': 'Optimizing & exporting PDF...',
    'reviewTitle': 'Review & Edit',
    'filterOriginal': 'Original',
    'filterContrast': 'High Contrast',
    'filterBw': 'Black & White',
    'rotate': 'Rotate 90°',
    'addPage': 'Add Page',
    'reorderPages': 'Reorder Pages',
    'deletePage': 'Delete Page',
    'applyAllPages': 'Apply to All',
    'documentName': 'Document name',
    'pdfQuality': 'PDF Quality',
    'qualityLow': 'Compact',
    'qualityMedium': 'Balanced',
    'qualityHigh': 'High Sharpness',
    'paperSize': 'Paper Size',
    'paperA4': 'Standard A4',
    'paperAuto': 'Fit to Image',
    'savedToDeviceMsg': 'Saved to',
    'deleteConfirmTitle': 'Delete document?',
    'deleteConfirmMsg': 'This PDF file will be permanently removed from your device.',
    'wifiTitle': 'Local Wi-Fi LAN Transfer',
    'wifiDesc': 'Open a browser on any PC or phone on the same Wi-Fi network, scan the QR code or enter the address below. 100% offline.',
    'wifiStarting': 'Starting local server...',
    'wifiErrorNoNetwork': 'Local Wi-Fi IP not found. Please connect to Wi-Fi and try again.',
    'wifiPinToggle': 'Protect with 4-digit PIN',
    'wifiPinLabel': 'Access PIN',
    'wifiAutoStopHint': 'The local server stops automatically when you close this screen.',
    'wifiCopyLink': 'Copy link',
    'wifiCopied': 'LAN link copied',
    'settingsLanguage': 'Language',
    'settingsTheme': 'Appearance',
    'settingsDefaults': 'Default PDF Export',
    'langSystem': 'System Default',
    'langVi': 'Tiếng Việt',
    'langEn': 'English',
    'themeSystem': 'System',
    'themeLight': 'Light',
    'themeDark': 'Dark',
    'privacyBadge': '100% Offline • Zero Data Collected',
    'versionLabel': 'Version',
    'scanError': 'Unable to open scanner',
    'processing': 'Processing image...',
    'noResults': 'No matching documents',
    'discardTitle': 'Discard scan session?',
    'discardMsg': 'Unexported pages will be removed from temporary cache.',
    'discard': 'Discard',
  };
}
