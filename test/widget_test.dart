import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresence/main.dart';
import 'package:mypresence/models/app_config.dart';
import 'package:mypresence/widgets/presence_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Beranda menampilkan tombol uji Tahap 1', (tester) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MyPresenceApp());
    await tester.pump();
    expect(find.text('MyPresence'), findsWidgets);
    expect(find.text('Uji: Playing Test'), findsOneWidget);
  });

  testWidgets('PresencePreview menampilkan tipe dan teks', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PresencePreview(
            payload: PresencePayload(
              type: PresenceType.watching,
              name: 'Film',
              details: 'Sedang menonton',
              state: 'Episode 1',
              startMillis: 0,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Menonton Film'), findsOneWidget);
    expect(find.text('Sedang menonton'), findsOneWidget);
    expect(find.text('Episode 1'), findsOneWidget);
  });
}
