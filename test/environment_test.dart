// O que os widgets do documento encontram acima deles: tema, textos
// traduzidos, `Material`, `Overlay`, foco e chaves globais.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'support/build.dart';
import 'support/test_fonts.dart';

/// Textos do app, como o `TranslationResolver` do diagnox e do valvulas.
class _Texts {
  const _Texts(this.title);

  final String title;

  static _Texts? of(BuildContext context) => Localizations.of<_Texts>(context, _Texts);
}

class _TextsDelegate extends LocalizationsDelegate<_Texts> {
  const _TextsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<_Texts> load(Locale locale) async => _Texts(locale.countryCode == 'GB' ? 'Relatório' : 'Report');

  @override
  bool shouldReload(_TextsDelegate old) => false;
}

class _Scope extends InheritedWidget {
  const _Scope({required this.value, required super.child});

  final String value;

  static String? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Scope>()?.value;

  @override
  bool updateShouldNotify(_Scope oldWidget) => value != oldWidget.value;
}

class _InBuild extends StatelessWidget {
  const _InBuild(this.make);

  final Widget Function() make;

  @override
  Widget build(BuildContext context) => make();
}

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = [...await loadTestFonts(), await loadMaterialIcons()];
  });

  /// Monta um app na tela e devolve um `context` de dentro dele.
  Future<BuildContext> pumpApp(
    WidgetTester tester, {
    ThemeData? theme,
    List<Widget> children = const [],
    Locale locale = const Locale('en', 'US'),
  }) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? ThemeData(fontFamily: 'Montserrat'),
        locale: locale,
        supportedLocales: [locale],
        localizationsDelegates: const [
          _TextsDelegate(),
          DefaultMaterialLocalizations.delegate,
          DefaultWidgetsLocalizations.delegate,
        ],
        home: Scaffold(
          key: key,
          body: Column(children: children),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return key.currentContext!;
  }

  PdfDocument document(
    List<Widget> children, {
    BuildContext? context,
    ThemeData? theme,
    TextStyle? textStyle,
    TransitionBuilder? builder,
  }) => PdfDocument(
    context: context,
    theme: theme,
    textStyle: textStyle,
    builder: builder,
    fonts: fonts,
    pages: [MultiPage(format: const PdfPageFormat(300, 400), margin: EdgeInsets.zero, children: children)],
  );

  group('tema', () {
    testWidgets('com o context, o tema do app vale no PDF', (tester) async {
      final context = await pumpApp(
        tester,
        theme: ThemeData(
          fontFamily: 'Montserrat',
          primaryColor: const Color(0xFFFF0000),
          textTheme: const TextTheme(bodyMedium: TextStyle(fontSize: 13, color: Color(0xFF00FF00))),
        ),
      );
      TextStyle? style;
      Color? primary;
      final (result, pdf) = await buildDocument(
        tester,
        () => document(context: context, [
          Builder(
            builder: (c) {
              style = DefaultTextStyle.of(c).style;
              primary = Theme.of(c).primaryColor;
              return const Text('Olá');
            },
          ),
        ]),
      );
      expect(primary, const Color(0xFFFF0000));
      expect(style!.fontSize, 13);
      expect(style!.fontFamily, 'Montserrat');
      expect(pdf.pageContents.single, contains('0 1 0 rg /F1 13 Tf'));
      expect(result.warnings, isEmpty);
    });

    testWidgets('o tema do PdfDocument vale sobre o do app', (tester) async {
      final context = await pumpApp(tester, theme: ThemeData(primaryColor: const Color(0xFFFF0000)));
      Color? primary;
      await buildDocument(
        tester,
        () => document(
          context: context,
          theme: ThemeData(primaryColor: const Color(0xFF0000FF), fontFamily: 'Montserrat'),
          [
            Builder(
              builder: (c) {
                primary = Theme.of(c).primaryColor;
                return const Text('Olá');
              },
            ),
          ],
        ),
      );
      expect(primary, const Color(0xFF0000FF));
    });

    testWidgets('um Theme entre o app e o context também vale', (tester) async {
      late BuildContext inner;
      await pumpApp(
        tester,
        children: [
          Theme(
            data: ThemeData(primaryColor: const Color(0xFF00FF00), fontFamily: 'Montserrat'),
            child: IconTheme(
              data: const IconThemeData(color: Color(0xFF0000FF), size: 31),
              child: Builder(
                builder: (c) {
                  inner = c;
                  return const SizedBox();
                },
              ),
            ),
          ),
        ],
      );
      Color? primary;
      double? iconSize;
      await buildDocument(
        tester,
        () => document(context: inner, [
          Builder(
            builder: (c) {
              primary = Theme.of(c).primaryColor;
              iconSize = IconTheme.of(c).size;
              return const Text('Olá');
            },
          ),
        ]),
      );
      expect(primary, const Color(0xFF00FF00));
      expect(iconSize, 31);
    });

    testWidgets('o textStyle do documento completa o do tema', (tester) async {
      final context = await pumpApp(tester);
      TextStyle? style;
      await buildDocument(
        tester,
        () => document(context: context, textStyle: const TextStyle(fontSize: 9), [
          Builder(
            builder: (c) {
              style = DefaultTextStyle.of(c).style;
              return const Text('Olá');
            },
          ),
        ]),
      );
      expect(style!.fontSize, 9);
      expect(style!.fontFamily, 'Montserrat');
      expect(style!.letterSpacing, Theme.of(context).textTheme.bodyMedium!.letterSpacing);
    });

    testWidgets('sem tema, o textStyle só com a família mantém o padrão: 10, preto', (tester) async {
      TextStyle? style;
      final (_, pdf) = await buildDocument(
        tester,
        () => document(textStyle: const TextStyle(fontFamily: 'Montserrat'), [
          Builder(
            builder: (c) {
              style = DefaultTextStyle.of(c).style;
              return const Text('Olá');
            },
          ),
        ]),
      );
      expect(style!.fontSize, 10);
      expect(style!.color, const Color(0xFF000000));
      expect(style!.fontFamily, 'Montserrat');
      expect(pdf.pageContents.single, contains('0 0 0 rg /F1 10 Tf'));
    });

    testWidgets('sem tema, o texto e o ícone são pretos', (tester) async {
      final (_, pdf) = await buildDocument(
        tester,
        () => document([
          const Row(children: [Text('Olá'), Icon(Icons.check)]),
        ]),
      );
      final colors = RegExp(r'([\d.]+ [\d.]+ [\d.]+) rg').allMatches(pdf.pageContents.single).map((m) => m[1]).toSet();
      expect(colors, {'0 0 0'});
      expect(pdf.pageContents.single, isNot(contains(' gs')), reason: 'nada é translúcido');
    });

    testWidgets('tema escuro do app gera um aviso; o passado no documento, não', (tester) async {
      final dark = ThemeData(brightness: Brightness.dark, fontFamily: 'Montserrat');
      final context = await pumpApp(tester, theme: dark);
      final (inherited, _) = await buildDocument(tester, () => document(context: context, [const Text('a')]));
      expect(inherited.warnings.keys.single, contains('escuro'));
      final (chosen, _) = await buildDocument(tester, () => document(context: context, theme: dark, [const Text('a')]));
      expect(chosen.warnings, isEmpty);
    });

    testWidgets('o context tem de estar montado', (tester) async {
      final context = await pumpApp(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await expectLater(document(context: context, [const Text('a')]).build(), throwsAssertionError);
      });
    });

    testWidgets('a tela pode sair enquanto o PDF é gerado', (tester) async {
      final context = await pumpApp(tester, locale: const Locale('en', 'GB'));
      late PdfBuildResult result;
      await tester.runAsync(() async {
        final future = document(context: context, [
          FutureBuilder(
            future: Future<String>.delayed(const Duration(milliseconds: 30), () => 'pronto'),
            builder: (c, s) => Text('${s.data} ${_Texts.of(c)?.title}'),
          ),
        ]).buildWithReport();
        await tester.pumpWidget(const SizedBox());
        result = await future;
      });
      expect(result.pageCount, 1);
      expect(result.warnings, isEmpty);
    });
  });

  group('textos traduzidos', () {
    testWidgets('os do app chegam ao PDF, com o idioma', (tester) async {
      final context = await pumpApp(tester, locale: const Locale('en', 'GB'));
      String? title;
      Locale? locale;
      await buildDocument(
        tester,
        () => document(context: context, [
          Builder(
            builder: (c) {
              title = _Texts.of(c)?.title;
              locale = Localizations.localeOf(c);
              return Text(title ?? 'sem texto');
            },
          ),
        ]),
      );
      expect(title, 'Relatório');
      expect(locale, const Locale('en', 'GB'));
    });

    testWidgets('o app continua com os dele depois do PDF', (tester) async {
      final screen = GlobalKey();
      final context = await pumpApp(
        tester,
        locale: const Locale('en', 'GB'),
        children: [Builder(key: screen, builder: (c) => Text(_Texts.of(c)!.title))],
      );
      await buildDocument(tester, () => document(context: context, [const Text('a')]));
      screen.currentContext!.findAncestorStateOfType<State>();
      (screen.currentContext! as Element).markNeedsBuild();
      await tester.pump();
      expect(find.text('Relatório'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sem context, os do Flutter', (tester) async {
      String? ok;
      await buildDocument(
        tester,
        () => document([
          Builder(
            builder: (c) {
              ok = MaterialLocalizations.of(c).okButtonLabel;
              return Text(ok!);
            },
          ),
        ]),
      );
      expect(ok, 'OK');
    });
  });

  group('árvore', () {
    testWidgets('MediaQuery tem o tamanho da página', (tester) async {
      Size? size;
      double? density;
      bool? still;
      await buildDocument(
        tester,
        () => document([
          Builder(
            builder: (c) {
              size = MediaQuery.sizeOf(c);
              density = MediaQuery.devicePixelRatioOf(c);
              still = MediaQuery.disableAnimationsOf(c);
              return const Text('a');
            },
          ),
        ]),
      );
      expect(size, const Size(300, 400));
      // A variante de maior resolução das imagens, e sem animações.
      expect(density, 3);
      expect(still, isTrue);
    });

    testWidgets('o builder envolve o conteúdo e alcança o tema', (tester) async {
      final context = await pumpApp(tester, theme: ThemeData(primaryColor: const Color(0xFFFF0000)));
      String? value;
      Color? primary;
      await buildDocument(
        tester,
        () => document(
          context: context,
          textStyle: const TextStyle(fontFamily: 'Montserrat'),
          builder: (c, child) {
            primary = Theme.of(c).primaryColor;
            return _Scope(value: 'bloc', child: child!);
          },
          [
            Builder(
              builder: (c) {
                value = _Scope.of(c);
                return const Text('a');
              },
            ),
          ],
        ),
      );
      expect(value, 'bloc');
      expect(primary, const Color(0xFFFF0000));
    });

    testWidgets('um GlobalKey do PDF funciona dentro dele', (tester) async {
      final form = GlobalKey<FormState>();
      bool? valid;
      await buildDocument(
        tester,
        () => document([
          Form(
            key: form,
            child: FutureBuilder(
              future: Future<void>.value(),
              builder: (c, s) {
                if (s.connectionState == ConnectionState.done) valid = form.currentState?.mounted;
                return TextFormField(initialValue: 'campo');
              },
            ),
          ),
        ]),
      );
      expect(valid, isTrue);
      expect(form.currentState, isNull, reason: 'a árvore do PDF foi desmontada');
    });

    testWidgets('um GlobalKey que está na tela é recusado, e a tela não perde o widget', (tester) async {
      final key = GlobalKey();
      final context = await pumpApp(
        tester,
        children: [
          Builder(
            builder: (_) => Column(children: [Text('na tela', key: key)]),
          ),
        ],
      );
      await tester.runAsync(() async {
        await expectLater(
          document(context: context, [Text('no PDF', key: key)]).build(),
          throwsA(isA<PdfBuildException>().having((e) => e.message, 'mensagem', contains('GlobalKey'))),
        );
      });
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('na tela'), findsOneWidget);
      expect(key.currentContext, isNotNull);
      // O próximo PDF sai normalmente.
      await buildDocument(tester, () => document(context: context, [const Text('a')]));
    });

    testWidgets('um GlobalKey da tela dentro de um LayoutBuilder também é recusado', (tester) async {
      final key = GlobalKey();
      final context = await pumpApp(
        tester,
        children: [Builder(builder: (_) => Text('na tela', key: key))],
      );
      await tester.runAsync(() async {
        await expectLater(
          document(context: context, [LayoutBuilder(builder: (_, _) => Text('no PDF', key: key))]).build(),
          throwsA(isA<PdfBuildException>().having((e) => e.message, 'mensagem', contains('GlobalKey'))),
        );
      });
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('na tela'), findsOneWidget);
    });

    // A mesma instância em todo quadro: reconstruir os de cima não a refaz.
    for (final (name, wrap) in <(String, Widget Function(Widget))>[
      ('com vários filhos', (w) => Column(children: [const Text('outro'), w])),
      ('com um filho', (w) => Padding(padding: EdgeInsets.zero, child: w)),
      (
        'de tabela',
        (w) => _InBuild(
          () => Table(
            children: [
              TableRow(children: [w]),
            ],
          ),
        ),
      ),
      ('de ListTile', (w) => _InBuild(() => ListTile(title: w))),
    ]) {
      testWidgets('a tela não perde um widget guardado fora do build, num pai $name', (tester) async {
        final key = GlobalKey();
        final context = await pumpApp(tester, children: [wrap(Text('na tela', key: key))]);
        await tester.runAsync(() async {
          await expectLater(
            document(context: context, [Text('no PDF', key: key)]).build(),
            throwsA(isA<PdfBuildException>()),
          );
        });
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('na tela'), findsOneWidget);
        await buildDocument(tester, () => document(context: context, [const Text('a')]));
      });
    }

    testWidgets('um GlobalKey da tela que só aparece quando a página encolhe também é recusado', (tester) async {
      final key = GlobalKey();
      final context = await pumpApp(
        tester,
        children: [Builder(builder: (_) => Text('na tela', key: key))],
      );
      Object? error;
      await tester.runAsync(() async {
        final document = PdfDocument(
          context: context,
          pages: [
            SinglePage(
              format: const PdfPageFormat(300, 400),
              margin: EdgeInsets.zero,
              footer: (_) => const SizedBox(height: 50),
              child: LayoutBuilder(builder: (_, c) => c.maxHeight < 380 ? Text('no PDF', key: key) : const Text('a')),
            ),
          ],
        );
        try {
          await document.build();
        } on Object catch (e) {
          error = e;
        }
      });
      await tester.pump();
      expect(error, isA<PdfBuildException>().having((e) => e.message, 'mensagem', contains('GlobalKey')));
      expect(tester.takeException(), isNull);
      expect(find.text('na tela'), findsOneWidget);
    });

    testWidgets('autofocus no PDF não tira o foco da tela', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final context = await pumpApp(tester, children: [TextField(focusNode: focus)]);
      focus.requestFocus();
      await tester.pump();
      await buildDocument(tester, () => document(context: context, [const TextField(autofocus: true)]));
      await tester.pump();
      expect(focus.hasFocus, isTrue);
    });

    testWidgets('um widget do PDF que pede o foco não o tira da tela', (tester) async {
      final focus = FocusNode();
      final asked = FocusNode();
      addTearDown(focus.dispose);
      addTearDown(asked.dispose);
      final context = await pumpApp(tester, children: [TextField(focusNode: focus)]);
      focus.requestFocus();
      await tester.pump();
      var lost = false;
      focus.addListener(() => lost = lost || !focus.hasFocus);
      var took = false;
      asked.addListener(() => took = took || asked.hasFocus);
      await buildDocument(
        tester,
        () => document(context: context, [
          // Pede o foco com a árvore do PDF montada.
          FutureBuilder(
            future: Future<void>.delayed(const Duration(milliseconds: 5)),
            builder: (_, snapshot) {
              if (snapshot.connectionState == ConnectionState.done) asked.requestFocus();
              return Focus(focusNode: asked, child: const Text('a'));
            },
          ),
        ]),
      );
      await tester.pump();
      expect(took, isFalse);
      expect(lost, isFalse);
      expect(focus.hasFocus, isTrue);
    });

    testWidgets('dentro do documento, as animações estão paradas', (tester) async {
      bool? ticking;
      await buildDocument(
        tester,
        () => document([
          Builder(
            builder: (context) {
              ticking = TickerMode.valuesOf(context).enabled;
              return const Text('a');
            },
          ),
        ]),
      );
      expect(ticking, isFalse);
    });

    testWidgets('a tela continua viva durante a geração', (tester) async {
      final counter = ValueNotifier(0);
      addTearDown(counter.dispose);
      final context = await pumpApp(
        tester,
        children: [ValueListenableBuilder(valueListenable: counter, builder: (_, v, _) => Text('tela $v'))],
      );
      var builds = 0;
      await tester.runAsync(() async {
        final future = document(context: context, [
          Builder(
            builder: (_) {
              builds++;
              return const Text('PDF');
            },
          ),
          FutureBuilder(
            future: Future<String>.delayed(const Duration(milliseconds: 30), () => 'pronto'),
            builder: (_, s) => Text('${s.data}'),
          ),
        ]).build();
        counter.value = 1;
        await tester.pump();
        expect(find.text('tela 1'), findsOneWidget);
        await future;
      });
      expect(builds, 1, reason: 'o quadro da tela não reconstrói o PDF');
      counter.value = 2;
      await tester.pump();
      expect(find.text('tela 2'), findsOneWidget);
    });

    testWidgets('um widget trocado durante a geração é desmontado na hora', (tester) async {
      var disposed = 0;
      int? seen;
      await buildDocument(
        tester,
        () => document([
          FutureBuilder(
            future: Future<void>.delayed(const Duration(milliseconds: 5)),
            builder: (_, first) {
              if (first.connectionState != ConnectionState.done) return _Disposable(onDispose: () => disposed++);
              return FutureBuilder(
                future: Future<void>.delayed(const Duration(milliseconds: 5)),
                builder: (_, second) {
                  if (second.connectionState == ConnectionState.done) seen ??= disposed;
                  return const Text('a');
                },
              );
            },
          ),
        ]),
      );
      expect(seen, 1);
    });

    testWidgets('os widgets do PDF são desmontados no fim', (tester) async {
      var disposed = 0;
      await buildDocument(tester, () => document([_Disposable(onDispose: () => disposed++)]));
      expect(disposed, 1);
    });
  });
}

class _Disposable extends StatefulWidget {
  const _Disposable({required this.onDispose});

  final VoidCallback onDispose;

  @override
  State<_Disposable> createState() => _DisposableState();
}

class _DisposableState extends State<_Disposable> {
  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Text('a');
}
