/// Éléments par page des listes paginées (`?page_size=`).
const taillePageListe = 20;

/// Une page d'une liste paginée du serveur.
class PageSuite<T> {
  const PageSuite(this.elements, {this.aSuite = false});

  /// Réponse paginée `{count, next, previous, results}`, ou liste simple
  /// (serveur sans pagination) : elle est alors complète.
  factory PageSuite.depuis(
    Object? json,
    T Function(Map<String, dynamic>) decoder,
  ) {
    final paginee = json is Map;
    final brut = paginee ? json['results'] : json;
    return PageSuite([
      for (final e in brut as List? ?? const [])
        decoder(e as Map<String, dynamic>),
    ], aSuite: paginee && json['next'] != null);
  }

  final List<T> elements;

  /// Le serveur annonce une page suivante (`next`).
  final bool aSuite;
}
