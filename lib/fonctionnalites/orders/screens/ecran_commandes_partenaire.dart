import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../donnees/orders_providers.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../global/ui/notificateur.dart';
import '../../../global/ui/format_montant.dart';
import '../../../global/widgets/liste_paginee.dart';
import '../metier_domaine/orders_models.dart';

/// Repli pour une ancienne réponse sans `transitions_possibles` : les
/// transitions côté partenaire d'avant le parcours raccourci.
/// Clé = statut courant, valeur = liste (statut cible, libellé du bouton).
const _actionsPartenaire = <String, List<(String, String)>>{
  'nouvelle': [('acceptee', 'Accepter'), ('refusee', 'Refuser')],
  'acceptee': [('en_preparation', 'Mettre en préparation')],
  'en_preparation': [('prete', 'Marquer prête')],
  'prete': [('en_livraison', 'En livraison'), ('livree', 'Livrée')],
  'en_livraison': [('livree', 'Livrée')],
};

/// Boutons d'action d'une commande reçue : ceux que le serveur expose
/// (`transitions_possibles`), sinon la table de repli. Le refus demande
/// toujours un motif ; une autre action, seulement si le serveur l'exige.
List<TransitionCommande> actionsPartenaire(Commande c) =>
    c.transitionsPossibles ??
    [
      for (final (cible, libelle)
          in _actionsPartenaire[c.statut] ?? const <(String, String)>[])
        TransitionCommande(action: cible, libelle: libelle),
    ];

/// Actions qui font sortir la commande de son parcours (bouton de contour
/// rouge plutôt que bouton plein).
const _actionsNegatives = {'refusee', 'annulee', 'expiree'};

/// Commandes reçues par le partenaire connecté.
class EcranCommandesPartenaire extends ConsumerWidget {
  const EcranCommandesPartenaire({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(commandesPartenaireProvider());

    return Scaffold(
      appBar: AppBar(title: const Text('Commandes reçues')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Erreur(
          onRetry: () => ref.invalidate(commandesPartenaireProvider()),
        ),
        data: (commandes) {
          if (commandes.isEmpty) return const _Vide();
          return RefreshIndicator(
            onRefresh: () async =>
                ref.invalidate(commandesPartenaireProvider()),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxWidth =
                    constraints.maxWidth > 700 ? 700.0 : constraints.maxWidth;
                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: ListePaginee<Commande>(
                      premiere: commandes,
                      identifiant: (c) => c.id,
                      charger: (page) => ref
                          .read(ordersRepositoryProvider)
                          .pageCommandesPartenaire(page: page),
                      builder: (context, etat) => ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: etat.elements.length + 1,
                        separatorBuilder: (_, i) => const SizedBox(height: 12),
                        itemBuilder: (context, i) {
                          if (i == etat.elements.length) return etat.pied;
                          etat.approche(i);
                          return _CarteCommandeRecue(
                            commande: etat.elements[i],
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _CarteCommandeRecue extends ConsumerStatefulWidget {
  const _CarteCommandeRecue({required this.commande});
  final Commande commande;

  @override
  ConsumerState<_CarteCommandeRecue> createState() =>
      _CarteCommandeRecueState();
}

class _CarteCommandeRecueState extends ConsumerState<_CarteCommandeRecue> {
  bool _occupe = false;

  Future<void> _transition(
    String cible,
    String libelle, {
    bool motifObligatoire = false,
  }) async {
    if (_occupe) return;
    final messenger = ScaffoldMessenger.of(context);

    // Le refus demande un motif ; une autre action, si le serveur l'exige.
    String? motif;
    if (cible == 'refusee' || motifObligatoire) {
      motif = cible == 'refusee'
          ? await _demanderMotif()
          : await _demanderMotif(titre: 'Motif', confirmer: libelle);
      if (motif == null) return; // annulé
    }

    setState(() => _occupe = true);
    try {
      await ref.read(ordersRepositoryProvider).transition(
            commandeId: widget.commande.id,
            statut: cible,
            raisonRefus: motif,
          );
      ref.invalidate(commandesPartenaireProvider());
      messenger.showSnackBar(
        Notificateur.snackSucces('Commande mise à jour : $libelle.'),
      );
    } catch (_) {
      messenger.showSnackBar(
        Notificateur.snackErreur('Action impossible.'),
      );
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  Future<void> _commanderLivreur() async {
    if (_occupe) return;
    setState(() => _occupe = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final reponse = await ref
          .read(ordersRepositoryProvider)
          .commanderLivreur(widget.commande.id);
      ref.invalidate(commandesPartenaireProvider());
      final assigne = reponse['assigne'] == true;
      if (assigne) {
        messenger.showSnackBar(
          Notificateur.snackSucces('Livreur trouve, en route vers vous.'),
        );
      } else if (mounted) {
        final msg = (reponse['message'] as String?) ??
            'Aucun livreur disponible pour l\'instant.';
        await _dialogueAucunLivreur(msg);
      }
    } catch (_) {
      messenger.showSnackBar(
        Notificateur.snackErreur('Impossible de commander un livreur.'),
      );
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  Future<void> _dialogueAucunLivreur(String message) async {
    final tel = widget.commande.clientTelephone;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Aucun livreur'),
        content: Text('$message\n\nVous pouvez appeler le client en attendant.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fermer'),
          ),
          if (tel.isNotEmpty)
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _appelerClient(tel);
              },
              icon: const Icon(Icons.phone_outlined),
              label: const Text('Appeler le client'),
            ),
        ],
      ),
    );
  }

  Future<void> _appelerClient(String numero) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri(scheme: 'tel', path: numero);
    if (!await launchUrl(uri)) {
      messenger.showSnackBar(
        Notificateur.snackErreur('Impossible de lancer l\'appel.'),
      );
    }
  }

  Future<String?> _demanderMotif({
    String titre = 'Motif du refus',
    String confirmer = 'Refuser',
  }) {
    final controleur = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titre),
        content: TextField(
          controller: controleur,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Ex : article indisponible',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controleur.text.trim()),
            child: Text(confirmer),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = widget.commande;
    var actions = actionsPartenaire(c);
    // Commande en livraison + prete : le pont livreur remplace les
    // transitions manuelles (en_livraison / livree sont pilotes par la course).
    final bool proposerLivreur =
        c.statut == 'prete' && c.modeLivraison == 'livraison';
    if (proposerLivreur) {
      actions = const <TransitionCommande>[];
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(c.numero, style: theme.textTheme.titleMedium),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    c.statutLibelle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('Client : ${c.clientNom}',
                style: theme.textTheme.bodyMedium),
            Text(c.modeLivraisonLibelle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                )),
            const Divider(height: 20),

            // Les articles commandés.
            for (final l in c.lignes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${l.nomArticle} ×${formatQuantite(l.quantite)}'),
                          if (l.varianteNom.isNotEmpty)
                            Text(l.varianteNom,
                                style: theme.textTheme.bodySmall),
                          if (l.noteSpeciale.isNotEmpty)
                            Text('Note : ${l.noteSpeciale}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontStyle: FontStyle.italic,
                                )),
                        ],
                      ),
                    ),
                    Text(formatMontant(l.prixLigne)),
                  ],
                ),
              ),

            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Total', style: theme.textTheme.titleSmall),
                Text(formatMontant(c.total),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    )),
              ],
            ),

            if (proposerLivreur) ...[
              const SizedBox(height: 12),
              if (_occupe)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else
                FilledButton.icon(
                  onPressed: _commanderLivreur,
                  icon: const Icon(Icons.delivery_dining_outlined),
                  label: const Text('Commander un livreur'),
                ),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 12),
              if (_occupe)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in actions)
                      if (_actionsNegatives.contains(a.action))
                        OutlinedButton(
                          onPressed: () => _transition(
                            a.action,
                            _libelle(a),
                            motifObligatoire: a.commentaireObligatoire,
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: theme.colorScheme.error,
                          ),
                          child: Text(_libelle(a)),
                        )
                      else
                        FilledButton(
                          onPressed: () => _transition(
                            a.action,
                            _libelle(a),
                            motifObligatoire: a.commentaireObligatoire,
                          ),
                          child: Text(_libelle(a)),
                        ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Libellé du bouton : celui du serveur, sinon le statut cible.
String _libelle(TransitionCommande a) =>
    a.libelle.isNotEmpty ? a.libelle : libelleStatutCommande(a.action);

class _Vide extends StatelessWidget {
  const _Vide();
  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        SizedBox(
          height: MediaQuery.of(context).size.height * 0.7,
          child: const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Aucune commande reçue pour le moment.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Erreur extends StatelessWidget {
  const _Erreur({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Impossible de charger les commandes.'),
          const SizedBox(height: 8),
          FilledButton(onPressed: onRetry, child: const Text('Réessayer')),
        ],
      ),
    );
  }
}
