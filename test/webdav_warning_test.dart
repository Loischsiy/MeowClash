import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meowclash/l10n/l10n.dart';
import 'package:meowclash/models/models.dart';
import 'package:meowclash/state.dart';
import 'package:meowclash/views/backup_and_recovery.dart';

import 'performance_test_support.dart';

void main() {
  testWidgets('HTTP WebDAV credentials need confirmation before saving',
      (tester) async {
    final strings = await AppLocalizations.load(const Locale('en'));
    initializePerformanceState();
    const account =
        DAV(uri: 'http://example.org', user: 'test', password: 'test');
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        navigatorKey: globalState.navigatorKey,
        home: const Scaffold(body: SizedBox()),
      ),
    ));
    final dialog = globalState.showCommonDialog<void>(
      child: const WebDAVFormDialog(dav: account),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.save));
    await tester.pumpAndSettle();
    expect(find.text(strings.webDavHttpWarning, findRichText: true),
        findsOneWidget);
    expect(globalState.config.dav, isNull);
    await tester.tap(find.text(strings.cancel));
    await tester.pumpAndSettle();
    expect(globalState.config.dav, isNull);
    expect(find.byType(WebDAVFormDialog), findsOneWidget);
    await tester.enterText(
        find.byType(TextFormField).first, 'https://example.org');
    await tester.tap(find.text(strings.save));
    await tester.pumpAndSettle();
    await dialog;
    expect(globalState.config.dav?.uri, 'https://example.org');
  });
}
