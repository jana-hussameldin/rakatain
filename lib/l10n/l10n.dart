import 'package:flutter/widgets.dart';
import 'package:rakatain/l10n/gen/app_localizations.dart';

export 'package:rakatain/l10n/gen/app_localizations.dart';

extension LocalizedContext on BuildContext {
  AppLocalizations get l => AppLocalizations.of(this);

  /// "n days ago" with the Arabic count agreement: today, yesterday, two
  /// days, 3 to 10 days, then 11 and more.
  String daysAgoText(int n) {
    if (n <= 0) return l.today;
    if (n == 1) return l.yesterday;
    if (n == 2) return l.twoDaysAgo;
    if (n <= 10) return l.daysAgo(n);
    return l.sinceDays(n);
  }
}
