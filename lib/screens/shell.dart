import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../config.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'admin_screen.dart';
import 'community_screen.dart';
import 'events_screen.dart';
import 'home_screen.dart';
import 'me_screen.dart';
import 'membership_screen.dart';
import 'pay_screen.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A link like https://app.shetribe.in/?pay=1 opens the Tribe Brew (\u20b9499) payment
    // screen: her unfinished payment if she has one, otherwise a new one.
    if (kIsWeb && !Config.isDemo && Uri.base.queryParameters['pay'] != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPayLink());
    }
  }

  Future<void> _openPayLink() async {
    if (!mounted) return;
    final app = context.read<AppState>();
    final nav = Navigator.of(context);
    void open(String id) =>
        nav.push(MaterialPageRoute<void>(builder: (_) => PayScreen(paymentId: id)));

    final existing = app.openMembershipPayment('cafe');
    if (existing != null) {
      open(existing.id);
      return;
    }
    final awaiting = app.payments.where((p) => p.status == 'awaiting').toList();
    if (awaiting.isNotEmpty) {
      awaiting.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      open(awaiting.first.id);
      return;
    }
    if (app.isMember && app.membership?.planCode == 'cafe') {
      app.setTab(1);
      snack(context, 'You already have Tribe Brew. Your seat is under Events.');
      return;
    }
    if (!app.plans.any((p) => p.code == 'cafe')) {
      app.setTab(1);
      return;
    }
    try {
      final pay = await app.requestMembershipPayment('cafe');
      if (mounted) open(pay.id);
    } catch (e) {
      if (!mounted) return;
      app.setTab(1);
      snack(context, errorText(e));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Refresh when the user comes back from the payment page.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<AppState>().refresh();
    }
  }

  // (outline icon, filled icon, label, logical tab number). The logical number is what
  // AppState.tab stores, so archived sections can be hidden without renumbering the rest.
  static const _allItems = <(IconData, IconData, String, int)>[
    (Icons.home_outlined, Icons.home, 'Home', 0),
    (Icons.event_outlined, Icons.event, 'Events', 1),
    (Icons.groups_outlined, Icons.groups, 'Community', 2),
    (Icons.workspace_premium_outlined, Icons.workspace_premium, 'Membership', 3),
    (Icons.person_outline, Icons.person, 'Me', 4),
  ];
  static const _adminItem =
      (Icons.verified_outlined, Icons.verified, 'Payments', 5);

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final items = [
      for (final it in _allItems)
        if ((it.$4 != 2 || Config.showCommunity) && (it.$4 != 3 || Config.showMembership)) it,
      if (app.isAdmin) _adminItem,
    ];
    // Where the current logical tab sits among the visible items (Home if it is hidden).
    final found = items.indexWhere((it) => it.$4 == app.tab);
    final index = found < 0 ? 0 : found;
    void select(int i) => app.setTab(items[i].$4);
    final pages = <Widget>[
      for (final it in items)
        switch (it.$4) {
          0 => const HomeScreen(),
          1 => const EventsScreen(),
          2 => const CommunityScreen(),
          3 => const MembershipScreen(),
          4 => const MeScreen(),
          _ => const AdminScreen(),
        },
    ];

    final body = Column(
      children: [
        if (Config.isDemo)
          Container(
            width: double.infinity,
            color: Brand.plum,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
            child: SafeArea(
              bottom: false,
              child: Text(
                'Demo mode: sample data, payments are simulated',
                textAlign: TextAlign.center,
                style: Brand.body(13, color: Brand.cream, weight: FontWeight.w600),
              ),
            ),
          ),
        Expanded(child: IndexedStack(index: index, children: pages)),
      ],
    );

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 720;
      final extended = c.maxWidth >= 1100;

      if (!wide) {
        return Scaffold(
          body: body,
          bottomNavigationBar: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: select,
            // With the extra admin tab there are six items, which are too many
            // to label on a phone, so only the selected one shows its label.
            labelBehavior: items.length > 5
                ? NavigationDestinationLabelBehavior.onlyShowSelected
                : NavigationDestinationLabelBehavior.alwaysShow,
            destinations: [
              for (final it in items)
                NavigationDestination(
                  icon: it.$3 == 'Payments' && app.pending.isNotEmpty
                      ? Badge(label: Text('${app.pending.length}'), child: Icon(it.$1))
                      : Icon(it.$1),
                  selectedIcon: Icon(it.$2, color: Brand.accent),
                  label: it.$3 == 'Membership' ? 'Plans' : it.$3,
                ),
            ],
          ),
        );
      }

      return Scaffold(
        body: Row(
          children: [
            SafeArea(
              child: NavigationRail(
                backgroundColor: Brand.card,
                extended: extended,
                selectedIndex: index,
                onDestinationSelected: select,
                labelType:
                    extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                indicatorColor: Brand.blush,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Image.asset('assets/mark.png', height: 56),
                ),
                destinations: [
                  for (final it in items)
                    NavigationRailDestination(
                      icon: it.$3 == 'Payments' && app.pending.isNotEmpty
                          ? Badge(label: Text('${app.pending.length}'), child: Icon(it.$1))
                          : Icon(it.$1),
                      selectedIcon: Icon(it.$2, color: Brand.accent),
                      label: Text(it.$3),
                    ),
                ],
              ),
            ),
            const VerticalDivider(width: 1, color: Brand.cardLine),
            Expanded(child: body),
          ],
        ),
      );
    });
  }
}
