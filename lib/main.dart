import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'ui/screens/studio_screen.dart';
import 'ui/theme/nbs_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const NoteBlockStudioMobileApp());
}

class NoteBlockStudioMobileApp extends StatelessWidget {
  const NoteBlockStudioMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Note Block Studio Mobile',
      debugShowCheckedModeBanner: false,
      theme: NbsTheme.darkTheme(),
      home: const StudioScreen(),
    );
  }
}
