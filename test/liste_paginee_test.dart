import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poufiret/fonctionnalites/orders/donnees/orders_providers.dart';
import 'package:poufiret/fonctionnalites/orders/donnees/orders_repository.dart';
import 'package:poufiret/fonctionnalites/orders/metier_domaine/orders_models.dart';
import 'package:poufiret/fonctionnalites/orders/screens/ecran_commandes.dart';
import 'package:poufiret/global/json/page_suite.dart';
import 'package:poufiret/global/widgets/liste_paginee.dart';

List<int> _plage(int debut, int fin) => [
  for (var i = debut; i <= fin; i++) i,
];

/// Serveur de commandes : [total] commandes, 20 par page.
class _FauxServeur extends OrdersRepository {
  _FauxServeur(this.total) : super(dio: Dio());

  final int total;
  final pages = <int>[];

  @override
  Future<PageSuite<Commande>> pageCommandes({
    int page = 1,
    String? statut,
    String? q,
    String? du,
    String? au,
  }) async {
    pages.add(page);
    final debut = (page - 1) * taillePageListe;
    final fin = (debut + taillePageListe).clamp(0, total);
    return PageSuite([
      for (var i = debut + 1; i <= fin; i++)
        Commande(id: i, statut: 'livree', numero: 'TCH-$i'),
    ], aSuite: fin < total);
  }
}

void main() {
  group('PageSuite', () {
    test('réponse paginée ou liste simple', () {
      final page = PageSuite.depuis({
        'next': 'x',
        'results': [
          {'n': 1},
        ],
      }, (j) => j['n'] as int);
      expect(page.elements, [1]);
      expect(page.aSuite, isTrue);

      final simple = PageSuite.depuis([
        {'n': 1},
        {'n': 2},
      ], (j) => j['n'] as int);
      expect(simple.elements, [1, 2]);
      expect(simple.aSuite, isFalse);
    });
  });

  group('ListePaginee', () {
    late EtatListePaginee<int> etat;

    Future<void> monter(
      WidgetTester tester,
      List<int> premiere,
      Future<PageSuite<int>> Function(int) charger,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ListePaginee<int>(
            premiere: premiere,
            identifiant: (n) => n,
            charger: charger,
            builder: (_, e) {
              etat = e;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('première page incomplète : pas de suite', (tester) async {
      await monter(tester, _plage(1, 5), (_) async => throw StateError(''));
      expect(etat.elements, _plage(1, 5));
      expect(etat.aSuite, isFalse);
    });

    testWidgets('page 2 ajoutée sans doublon, puis fin', (tester) async {
      await monter(
        tester,
        _plage(1, 20),
        (_) async => PageSuite(_plage(20, 25)),
      );
      expect(etat.aSuite, isTrue);
      etat.chargerSuite();
      await tester.pumpAndSettle();
      expect(etat.elements, _plage(1, 25));
      expect(etat.aSuite, isFalse);
    });

    testWidgets('erreur, puis nouvel essai', (tester) async {
      var panne = true;
      await monter(tester, _plage(1, 20), (_) async {
        if (panne) throw StateError('panne');
        return PageSuite(_plage(21, 22));
      });
      etat.chargerSuite();
      await tester.pumpAndSettle();
      expect(etat.erreur, isNotNull);
      expect(etat.elements, _plage(1, 20));
      panne = false;
      etat.chargerSuite();
      await tester.pumpAndSettle();
      expect(etat.erreur, isNull);
      expect(etat.elements, _plage(1, 22));
    });

    testWidgets('nouvelle première page : la suite est relue', (tester) async {
      Future<PageSuite<int>> charger(int page) async =>
          PageSuite(_plage(21, 30));
      await monter(tester, _plage(1, 20), charger);
      etat.chargerSuite();
      await tester.pumpAndSettle();
      expect(etat.elements.length, 30);
      await monter(tester, _plage(1, 20), charger);
      expect(etat.elements, _plage(1, 30));
    });
  });

  testWidgets('Mes commandes : tout est atteint en défilant', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final serveur = _FauxServeur(45);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ordersRepositoryProvider.overrideWithValue(serveur)],
        child: const MaterialApp(home: EcranCommandes()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('TCH-1'), findsOneWidget);
    expect(serveur.pages, [1]);

    await tester.scrollUntilVisible(
      find.text('TCH-45'),
      400,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('TCH-45'), findsOneWidget);
    expect(serveur.pages, [1, 2, 3]);
  });
}
