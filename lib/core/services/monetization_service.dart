/// Abstraction layer for v1.1+ monetization (Google AdMob + Pro IAP).
/// In v1.0, DocSnap runs 100% free & ad-free using [NoOpMonetizationService].
abstract class MonetizationService {
  bool get isPro;
  bool get shouldShowBanner;

  Future<void> initialize();

  /// Hook invoked after a PDF export finishes.
  /// Always safe to call offline (must never block user workflow).
  Future<void> onPdfExportCompleted();
}

class NoOpMonetizationService implements MonetizationService {
  @override
  bool get isPro => true;

  @override
  bool get shouldShowBanner => false;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> onPdfExportCompleted() async {}
}
