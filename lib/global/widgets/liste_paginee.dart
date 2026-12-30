import 'package:flutter/material.dart';

import '../errors/api_exception.dart';
import '../json/page_suite.dart';

/// Pages chargées, transmises au constructeur d'une [ListePaginee].
class EtatListePaginee<T> {
  const EtatListePaginee({
    required this.elements,
    required this.aSuite,
    required this.chargement,
    required this.erreur,
    required this.chargerSuite,
  });

  /// Éléments de toutes les pages déjà chargées, sans doublon.
  final List<T> elements;
  final bool aSuite;
  final bool chargement;
  final Object? erreur;

  /// Page suivante (ou nouvel essai après une erreur).
  final VoidCallback chargerSuite;

  /// À appeler à la construction de l'élément [index] : charge la suite à
  /// l'approche du bas.
  void approche(int index) {
    if (aSuite && !chargement && erreur == null && index >= elements.length - 4) {
      WidgetsBinding.instance.addPostFrameCallback((_) => chargerSuite());
    }
  }

  /// Bas de liste : indicateur, erreur avec « Réessayer », ou rien.
  Widget get pied {
    final e = erreur;
    if (e != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              messageErreurApi(e, repli: 'Impossible de charger la suite.'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: chargerSuite,
              child: const Text('Réessayer'),
            ),
          ],
        ),
      );
    }
    if (!chargement) return const SizedBox.shrink();
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

/// Liste dont la [premiere] page vient d'un provider (cache compris) et dont
/// les pages suivantes se chargent à la demande.
///
/// Quand le provider renvoie une nouvelle première page (rafraîchissement,
/// commande mise à jour…), les pages déjà ouvertes sont relues à leur tour :
/// l'utilisateur garde sa place dans la liste.
class ListePaginee<T> extends StatefulWidget {
  const ListePaginee({
    super.key,
    required this.premiere,
    required this.charger,
    required this.identifiant,
    required this.builder,
  });

  final List<T> premiere;

  /// Lit la page demandée (2, 3…).
  final Future<PageSuite<T>> Function(int page) charger;
  final Object Function(T element) identifiant;
  final Widget Function(BuildContext context, EtatListePaginee<T> etat) builder;

  @override
  State<ListePaginee<T>> createState() => _ListePagineeState<T>();
}

class _ListePagineeState<T> extends State<ListePaginee<T>> {
  List<T> _suite = [];
  int _pages = 1;
  bool _aSuite = false;
  bool _chargement = false;
  Object? _erreur;

  /// Change à chaque nouvelle première page : une réponse d'avant est ignorée.
  int _generation = 0;

  /// Une page pleine laisse supposer une suite ; la page suivante dira
  /// (`next`) s'il y en a encore.
  bool get _premierePleine => widget.premiere.length >= taillePageListe;

  @override
  void initState() {
    super.initState();
    _aSuite = _premierePleine;
  }

  @override
  void didUpdateWidget(ListePaginee<T> ancien) {
    super.didUpdateWidget(ancien);
    if (identical(widget.premiere, ancien.premiere)) return;
    _generation++;
    _chargement = false;
    _erreur = null;
    if (_premierePleine && _pages > 1) {
      _relire(_pages);
      return;
    }
    _suite = [];
    _pages = 1;
    _aSuite = _premierePleine;
  }

  /// Relit les pages 2 à [jusqua] ; l'ancienne suite reste affichée pendant
  /// ce temps.
  Future<void> _relire(int jusqua) async {
    final generation = _generation;
    _chargement = true;
    final suite = <T>[];
    var pages = 1;
    var aSuite = true;
    Object? erreur;
    try {
      while (aSuite && pages < jusqua) {
        final recu = await widget.charger(pages + 1);
        if (!mounted || generation != _generation) return;
        suite.addAll(recu.elements);
        aSuite = recu.aSuite;
        pages++;
      }
    } catch (e) {
      erreur = e;
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _suite = suite;
      _pages = pages;
      _aSuite = aSuite;
      _erreur = erreur;
      _chargement = false;
    });
  }

  Future<void> _chargerSuite() async {
    if (!mounted || _chargement || !_aSuite) return;
    final generation = _generation;
    final page = _pages + 1;
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final recu = await widget.charger(page);
      if (!mounted || generation != _generation) return;
      final avant = _elements().length;
      setState(() {
        _suite = [..._suite, ...recu.elements];
        _pages = page;
        // Rien de neuf : on s'arrête (serveur sans pagination).
        _aSuite = recu.aSuite && _elements().length > avant;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _erreur = e;
        _chargement = false;
      });
    }
  }

  /// Première page puis suite, sans doublon (un nouvel élément en tête
  /// décale les pages du serveur).
  List<T> _elements() {
    final vus = <Object>{};
    return [
      for (final e in [...widget.premiere, ..._suite])
        if (vus.add(widget.identifiant(e))) e,
    ];
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    EtatListePaginee(
      elements: _elements(),
      aSuite: _aSuite,
      chargement: _chargement,
      erreur: _erreur,
      chargerSuite: _chargerSuite,
    ),
  );
}
