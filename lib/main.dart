import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'data/app_store.dart';
import 'data/persistence.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore(await SharedPrefsStore.open(),
      siteOrigin: kIsWeb ? Uri.base : null);
  await store.load();
  store.discoverSiteCoach();
  runApp(PracticeLabApp(store: store));
}
