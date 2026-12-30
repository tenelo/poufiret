import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../fonctionnalites/analytics/donnees/analytics_providers.dart';
import 'package:poufiret/fonctionnalites/chat/screens/ecran_conversations.dart';

import '../../fonctionnalites/auth/screens/auth_notifier.dart';
import '../../fonctionnalites/auth/widgets/mur_inscription.dart';
import '../../fonctionnalites/chat/donnees/chat_providers.dart';
import '../config/config.dart';
import 'destinations.dart';
import '../../fonctionnalites/catalogue/screens/ecran_categories.dart';
import '../../fonctionnalites/publicites/screens/ecran_publicites.dart';
import '../../fonctionnalites/livraison/screens/ecran_livraison.dart';
import '../../fonctionnalites/map/screens/ecran_map.dart';

/// Onglets réservés aux comptes connectés : Messages, Livraison, Map
/// (Accueil et Pubs restent libres).
const ongletsProteges = {2, 3, 4};

/// Coquille principale : héberge les onglets et bascule entre
/// barre basse (mobile) et rail latéral (tablette / web) selon la largeur.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;

  static const _pages = [
    EcranCategories(),
    EcranPublicites(),
    EcranConversations(),
    EcranLivraison(),
    EcranMap(),
  ];

  // Onglets construits paresseusement : seul l'accueil existe au lancement.
  // Un onglet est construit a sa premiere visite puis conserve (IndexedStack)
  // pour garder son etat. Evite ainsi, au demarrage, les requetes des autres
  // onglets, le GPS et la creation de la vue Google Maps.
  final List<bool> _visites = [true, false, false, false, false];

  static const int _indexMessages = 2;
  static const int _indexLivraison = 3;

  /// Onglet touché : un onglet protégé demande d'abord la connexion, puis
  /// s'ouvre une fois connecté.
  Future<void> _onTap(int i) async {
    if (ongletsProteges.contains(i) && !await exigerConnexion(context)) {
      return;
    }
    if (!mounted) return;
    _ouvrir(i);
  }

  void _ouvrir(int i) {
    // Trace la consultation du service livraison (fire-and-forget, silencieux).
    if (i == _indexLivraison && i != _index) {
      ref.read(analyticsRepositoryProvider).enregistrerVueServiceLivraison();
    }
    // Conversations : affichees depuis le cache, rafraichies a chaque
    // ouverture de l'onglet (le temps reel reste sur WebSocket).
    if (i == _indexMessages && i != _index) {
      ref.invalidate(conversationsProvider);
    }
    setState(() {
      _index = i;
      _visites[i] = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Déconnexion sur un onglet protégé : retour à l'accueil.
    ref.listen(authProvider, (_, etat) {
      if (etat.hasValue &&
          etat.value == null &&
          ongletsProteges.contains(_index)) {
        setState(() => _index = 0);
      }
    });
    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 600;
        final extended = constraints.maxWidth >= 1024;
        // Le bandeau publicitaire est desormais gere globalement par
        // CouchePublicites, a la racine de l'application : il reste
        // visible sur les ecrans pousses par-dessus la coquille.
        final body = IndexedStack(
          index: _index,
          children: [
            for (var i = 0; i < _pages.length; i++)
              _visites[i] ? _pages[i] : const SizedBox.shrink(),
          ],
        );

        if (useRail) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: _onTap,
                  extended: extended,
                  labelType: extended ? null : NavigationRailLabelType.all,
                  destinations: [
                    for (final d in kDestinations)
                      NavigationRailDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selectedIcon),
                        label: Text(d.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1, thickness: 1),
                Expanded(child: body),
              ],
            ),
          );
        }

        // Barre basse flottante, détachée des bords (voir _BarreFlottante).
        return Scaffold(
          body: body,
          bottomNavigationBar: SafeArea(
            top: false,
            // Evite que la barre basse chevauche le bandeau hors-ligne.
            minimum: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: _BarreFlottante(index: _index, onTap: _onTap),
            ),
          ),
        );
      },
    );
  }
}

/// Barre basse flottante : l'onglet actif s'élargit en capsule bleue (icône et
/// nom côte à côte), les autres montrent l'icône au-dessus du nom.
class _BarreFlottante extends StatelessWidget {
  const _BarreFlottante({required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Config.couleurSurface,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: Config.couleurBordure),
        boxShadow: [
          BoxShadow(
            color: Config.couleurPrimaireFoncee.withValues(alpha: 0.16),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < kDestinations.length; i++)
                  _OngletFlottant(
                    destination: kDestinations[i],
                    actif: i == index,
                    onTap: () => onTap(i),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OngletFlottant extends StatelessWidget {
  const _OngletFlottant({
    required this.destination,
    required this.actif,
    required this.onTap,
  });

  final AppDestination destination;
  final bool actif;
  final VoidCallback onTap;

  static const _duree = Duration(milliseconds: 280);

  @override
  Widget build(BuildContext context) {
    final couleur = actif ? Colors.white : Config.couleurTexteSecondaire;
    final icone = Icon(
      actif ? destination.selectedIcon : destination.icon,
      size: 23,
      color: couleur,
    );
    final nom = Text(
      destination.label,
      maxLines: 1,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: couleur,
        fontSize: actif ? 13 : 10.5,
        fontWeight: actif ? FontWeight.w600 : FontWeight.w500,
      ),
    );
    // La largeur est une part (flex) de la rangée : le total ne déborde
    // jamais, même en changeant d'onglet pendant l'animation.
    return TweenAnimationBuilder<double>(
      tween: Tween(end: actif ? 1.8 : 1.0),
      duration: _duree,
      curve: Curves.easeOutCubic,
      builder: (context, part, enfant) =>
          Expanded(flex: (part * 1000).round(), child: enfant!),
      child: Semantics(
        button: true,
        selected: actif,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(25),
          child: AnimatedContainer(
            duration: _duree,
            curve: Curves.easeOutCubic,
            alignment: Alignment.center,
            padding: EdgeInsets.symmetric(horizontal: actif ? 10 : 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(25),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                // Même dégradé que l'en-tête de connexion.
                colors: [
                  const Color(0xFF2563C0).withValues(alpha: actif ? 1 : 0),
                  Config.couleurPrimaireFoncee.withValues(
                    alpha: actif ? 1 : 0,
                  ),
                ],
              ),
            ),
            // Rétrécit au lieu de déborder (petits écrans, grande police).
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: actif
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [icone, const SizedBox(width: 6), nom],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [icone, const SizedBox(height: 2), nom],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
