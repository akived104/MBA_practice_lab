import 'package:flutter/material.dart';

import 'app.dart';
import 'data/app_store.dart';
import 'data/persistence.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore(await SharedPrefsStore.open());
  await store.load();
  runApp(PracticeLabApp(store: store));
}
