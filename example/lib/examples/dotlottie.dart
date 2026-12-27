import 'package:collection/collection.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: Scaffold(body: Example()));
  }
}

//---- example
class Example extends StatelessWidget {
  const Example({super.key});

  @override
  Widget build(BuildContext context) {
    return Lottie.asset('assets/cat.lottie', decoder: customDecoder);
  }
}

Future<LottieComposition?> customDecoder(List<int> bytes) {
  return LottieComposition.decodeZip(
    bytes,
    filePicker: (files) {
      // The animations are in "a/" in dotLottie 2.0, "animations/" in 1.0.
      return files.firstWhereOrNull(
        (f) =>
            (f.name.startsWith('a/') || f.name.startsWith('animations/')) &&
            f.name.endsWith('.json'),
      );
    },
  );
}

//----
