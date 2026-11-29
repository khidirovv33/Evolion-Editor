import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'home_screen.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const EvolionUxPrototype());
}

class EvolionUxPrototype extends StatelessWidget {
  const EvolionUxPrototype({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Evolion Editor · UX prototype',
      debugShowCheckedModeBanner: false,
      theme: Evo.theme(),
      home: const HomeScreen(),
    );
  }
}
