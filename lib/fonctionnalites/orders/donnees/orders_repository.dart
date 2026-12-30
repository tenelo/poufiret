import 'package:dio/dio.dart';

import '../../../global/config/env.dart';
import '../../../global/json/page_suite.dart';
import '../metier_domaine/orders_models.dart';

class OrdersRepository {
  final Dio _dio;

  OrdersRepository({required Dio dio}) : _dio = dio;

  // ── Paniers ────────────────────────────────────────────────────────

  /// GET /orders/paniers/ — mes paniers (un par partenaire).
  Future<List<Panier>> paniers() async {
    final r = await _dio.get('${Env.apiPrefix}/orders/paniers/');
    return (r.data as List)
        .cast<Map<String, dynamic>>()
        .map(Panier.fromJson)
        .toList();
  }

  /// POST /orders/paniers/ajouter/ — ajoute une ligne, renvoie le panier à jour.
  ///
  /// Un plat de menu du jour s'ajoute par [ligneMenuId] (à la place de
  /// [articleId] + [varianteId]) ; [optionIds] = options choisies, dont le
  /// serveur valide les bornes min / max.
  Future<Panier> ajouterLigne({
    int? articleId,

    /// Entière, ou décimale par pas de 0,5 pour un article au kilo.
    required num quantite,
    int? varianteId,
    int? ligneMenuId,
    List<int>? optionIds,
    List<int>? supplementIds,
    String? noteSpeciale,
  }) async {
    assert(articleId != null || ligneMenuId != null);
    final r = await _dio.post(
      '${Env.apiPrefix}/orders/paniers/ajouter/',
      data: {
        if (ligneMenuId != null)
          'ligne_menu': ligneMenuId
        else ...{
          'article': articleId,
          if (varianteId != null) 'variante_id': varianteId,
        },
        'quantite': quantite,
        if (optionIds != null && optionIds.isNotEmpty) 'option_ids': optionIds,
        if (supplementIds != null) 'supplement_ids': supplementIds,
        if (noteSpeciale != null) 'note_speciale': noteSpeciale,
      },
    );
    return Panier.fromJson(r.data as Map<String, dynamic>);
  }

  /// PATCH /orders/lignes/<id>/ — modifie quantité et/ou note.
  Future<Panier> modifierLigne({
    required int ligneId,
    num? quantite,
    String? noteSpeciale,
  }) async {
    final r = await _dio.patch(
      '${Env.apiPrefix}/orders/lignes/$ligneId/',
      data: {
        if (quantite != null) 'quantite': quantite,
        if (noteSpeciale != null) 'note_speciale': noteSpeciale,
      },
    );
    // Peut renvoyer le panier, ou un message si le panier devient vide.
    final data = r.data;
    if (data is Map<String, dynamic> && data.containsKey('id')) {
      return Panier.fromJson(data);
    }
    return const Panier(id: -1); // panier vidé/supprimé (sentinelle)
  }

  /// DELETE /orders/lignes/<id>/ — retire une ligne.
  Future<Panier?> supprimerLigne(int ligneId) async {
    final r = await _dio.delete('${Env.apiPrefix}/orders/lignes/$ligneId/');
    final data = r.data;
    if (data is Map<String, dynamic> && data.containsKey('id')) {
      return Panier.fromJson(data);
    }
    return null; // panier vide et supprimé
  }

  /// DELETE /orders/paniers/<id>/ — vide un panier entier.
  Future<void> viderPanier(int panierId) async {
    await _dio.delete('${Env.apiPrefix}/orders/paniers/$panierId/');
  }

  // ── Commandes ──────────────────────────────────────────────────────

  /// POST /orders/paniers/<id>/valider/ — transforme un panier en commande.
  Future<Commande> validerPanier({
    required int panierId,
    String modeLivraison = 'emporter',
    int? adresseId,
    String modePaiement = 'cash',
    String? notesClient,
    int fraisLivraison = 0,
    double? latitude,
    double? longitude,
  }) async {
    final r = await _dio.post(
      '${Env.apiPrefix}/orders/paniers/$panierId/valider/',
      data: {
        'mode_livraison': modeLivraison,
        if (adresseId != null) 'adresse': adresseId,
        'mode_paiement': modePaiement,
        if (notesClient != null) 'notes_client': notesClient,
        'frais_livraison': fraisLivraison,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      },
    );
    return Commande.fromJson(r.data as Map<String, dynamic>);
  }

  /// GET /orders/commandes/ — mes commandes. Filtres optionnels : statut,
  /// recherche [q] (référence, produit, partenaire), dates [du] / [au]
  /// au format AAAA-MM-JJ.
  Future<List<Commande>> commandes({
    String? statut,
    String? q,
    String? du,
    String? au,
  }) async =>
      (await pageCommandes(statut: statut, q: q, du: du, au: au)).elements;

  /// Une page de [commandes] (`?page=&page_size=`).
  Future<PageSuite<Commande>> pageCommandes({
    int page = 1,
    String? statut,
    String? q,
    String? du,
    String? au,
  }) async {
    final r = await _dio.get(
      '${Env.apiPrefix}/orders/commandes/',
      queryParameters: {
        'page': page,
        'page_size': taillePageListe,
        if (statut != null) 'statut': statut,
        if (q != null && q.isNotEmpty) 'q': q,
        if (du != null) 'du': du,
        if (au != null) 'au': au,
      },
    );
    return PageSuite.depuis(r.data, Commande.fromJson);
  }

/// GET /orders/commandes/partenaire/ — commandes reçues par le partenaire.
  Future<List<Commande>> commandesPartenaire({String? statut}) async =>
      (await pageCommandesPartenaire(statut: statut)).elements;

  /// Une page de [commandesPartenaire] (`?page=&page_size=`).
  Future<PageSuite<Commande>> pageCommandesPartenaire({
    int page = 1,
    String? statut,
  }) async {
    final r = await _dio.get(
      '${Env.apiPrefix}/orders/commandes/partenaire/',
      queryParameters: {
        'page': page,
        'page_size': taillePageListe,
        if (statut != null) 'statut': statut,
      },
    );
    return PageSuite.depuis(r.data, Commande.fromJson);
  }

  /// GET /orders/commandes/<id>/ — détail d'une commande.
  Future<Commande> commandeDetail(int id) async {
    final r = await _dio.get('${Env.apiPrefix}/orders/commandes/$id/');
    return Commande.fromJson(r.data as Map<String, dynamic>);
  }

  /// POST /orders/commandes/<id>/transition/ — change le statut.
  /// Côté client : annuler une commande encore "nouvelle".
  Future<Commande> transition({
    required int commandeId,
    required String statut,
    String? raisonRefus,
  }) async {
    final r = await _dio.post(
      '${Env.apiPrefix}/orders/commandes/$commandeId/transition/',
      data: {
        'statut': statut,
        if (raisonRefus != null) 'raison_refus': raisonRefus,
      },
    );
    return Commande.fromJson(r.data as Map<String, dynamic>);
  }

  /// POST /orders/commandes/<id>/livreur/ — le partenaire commande un
  /// livreur pour une commande prete en mode livraison.
  /// Retourne {course, commande_statut, assigne, message?}.
  Future<Map<String, dynamic>> commanderLivreur(int commandeId) async {
    final r = await _dio.post(
      '${Env.apiPrefix}/orders/commandes/$commandeId/livreur/',
    );
    return r.data as Map<String, dynamic>;
  }
}
