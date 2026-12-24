import 'package:flutter/widgets.dart';
import 'package:rakatain/l10n/gen/app_localizations.dart';

export 'package:rakatain/l10n/gen/app_localizations.dart';

extension LocalizedContext on BuildContext {
  AppLocalizations get l => AppLocalizations.of(this);
}
