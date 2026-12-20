import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/session.dart';
import '../core/widgets.dart';
import 'admin/activity_screen.dart';
import 'admin/audit_trail_screen.dart';
import 'admin/redemptions_screen.dart';
import 'admin/reports_screen.dart';
import 'admin/reward_policy_screen.dart';
import 'admin/users_screen.dart';
import 'categories_screen.dart';
import 'change_password_screen.dart';
import 'collector_home_screen.dart';
import 'dropoffs_screen.dart';
import 'home_placeholder.dart';
import 'items_screen.dart';
import 'map_screen.dart';
import 'messages_screen.dart';
import 'new_request_screen.dart';
import 'notifications_screen.dart';
import 'requests_list_screen.dart';
import 'wallet_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int index = 0;
  String? utilityPage;
  Timer? _refreshTimer;
  bool _accountMenuOpen = false;

  @override
  void initState() {
    super.initState();
    // Re-pull server state every 45s so web/admin changes appear live.
    _refreshTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      final session = context.read<Session>();
      session.offline; // touch for rebuild via notifyListeners
      // Trigger a light connectivity check + queued flush.
      session.api.ping().then((ok) {
        if (ok && session.offline.pendingCount > 0) {
          session.api.syncNow();
        }
        if (mounted) setState(() {});
      });
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final user = session.user!;
    final offline = session.offline;
    final tabs = _tabsFor(user.role);
    // Overflow menu only for the Android app on small screens; wider layouts
    // (tablets, desktop, the web build) keep the inline account controls.
    final smallScreen = MediaQuery.sizeOf(context).width < 600;
    final useOverflowMenu = !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        smallScreen;
    final destinations = tabs
        .map((t) => NavigationDestination(icon: t.icon, label: t.label))
        .toList();

    return PopScope(
      canPop: utilityPage == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && utilityPage != null) {
          setState(() => utilityPage = null);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          // The inline account block stacks the profile above its buttons,
          // so the bar needs extra height when the overflow menu is not used.
          toolbarHeight: useOverflowMenu ? null : 78,
          leading: utilityPage == null
              ? null
              : IconButton(
                  tooltip: 'Back to home',
                  onPressed: () => setState(() => utilityPage = null),
                  icon: const Icon(Icons.arrow_back),
                ),
          title: utilityPage == null
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/logo.png',
                      width: 36,
                      height: 36,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'EcoTrace · ${user.role[0]}${user.role.substring(1).toLowerCase()}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                )
              : Text(utilityPage == 'messages' ? 'Messages' : 'Notifications'),
          actions: [
            if (utilityPage == null) ...[
              if (offline.pendingCount > 0 || !offline.online)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: offline.online
                            ? const Color(0xFFE0F0FF)
                            : const Color(0xFFFFF4E0),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        offline.online
                            ? '${offline.pendingCount} pending'
                            : 'Offline',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: offline.online
                              ? const Color(0xFF14497F)
                              : const Color(0xFF7A5600),
                        ),
                      ),
                    ),
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.sync),
                tooltip: 'Sync now',
                onPressed: () async {
                  final s = context.read<Session>();
                  await s.api.syncNow();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          s.offline.online
                              ? 'Synced with server'
                              : 'Still offline — changes stay queued',
                        ),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                  if (mounted) setState(() {});
                },
              ),
              IconButton(
                icon: const Icon(Icons.notifications_outlined),
                tooltip: 'Notifications',
                onPressed: () => setState(() => utilityPage = 'notifications'),
              ),
              IconButton(
                icon: const Icon(Icons.forum_outlined),
                tooltip: 'Messages',
                onPressed: () => setState(() => utilityPage = 'messages'),
              ),
            ],
            _accountActions(user, useOverflowMenu, smallScreen),
          ],
        ),
        body: Column(
          children: [
            OfflineBanner(
              online: offline.online,
              pending: offline.pendingCount,
              syncing: offline.syncing,
            ),
            Expanded(
              child: switch (utilityPage) {
                'messages' => const MessagesScreen(showAppBar: false),
                'notifications' => const NotificationsScreen(showAppBar: false),
                _ => IndexedStack(
                  index: index,
                  children: tabs.map((t) => t.screen).toList(),
                ),
              },
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: kNav,
          selectedIndex: index,
          onDestinationSelected: (i) => setState(() {
            index = i;
            utilityPage = null;
          }),
          destinations: destinations,
        ),
      ),
    );
  }

  Widget _accountActions(AppUser user, bool overflowMenu, bool smallScreen) {
    if (overflowMenu) {
      return PopupMenuButton<String>(
        tooltip: 'Account options',
        icon: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.6, end: 1.0).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOut),
              ),
              child: child,
            ),
          ),
          child: Icon(
            _accountMenuOpen ? Icons.close : Icons.more_vert,
            key: ValueKey(_accountMenuOpen),
          ),
        ),
        onOpened: () => setState(() => _accountMenuOpen = true),
        onCanceled: () => setState(() => _accountMenuOpen = false),
        onSelected: (value) {
          setState(() => _accountMenuOpen = false);
          if (value == 'logout') _confirmLogout(context);
          if (value == 'password') _openChangePassword(context);
          if (value == 'theme') context.read<DarkMode>().toggle();
        },
        itemBuilder: (context) => [
          PopupMenuItem<String>(
            enabled: false,
            child: SizedBox(
              width: 190,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.fullName.isNotEmpty ? user.fullName : user.phone,
                    style: const TextStyle(
                      color: kInk,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(user.phone, style: const TextStyle(color: kMuted)),
                  Text(
                    '${user.role} · ${user.town}',
                    style: const TextStyle(color: kMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          PopupMenuItem<String>(
            value: 'theme',
            child: ListTile(
              leading: Icon(
                context.read<DarkMode>().value
                    ? Icons.light_mode
                    : Icons.dark_mode,
              ),
              title: Text(
                context.read<DarkMode>().value
                    ? 'Light mode'
                    : 'Dark mode',
              ),
            ),
          ),
          const PopupMenuDivider(),
          const PopupMenuItem<String>(
            value: 'password',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.key_outlined),
              title: Text('Change password'),
            ),
          ),
          const PopupMenuItem<String>(
            value: 'logout',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.logout),
              title: Text('Sign out'),
            ),
          ),
        ],
      );
    }

    return Center(
      child: Padding(
        padding: EdgeInsets.only(right: smallScreen ? 0 : 12),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: smallScreen ? 110 : 180),
            child: Text(
              user.fullName.isNotEmpty ? user.fullName : user.phone,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: kInk,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (!smallScreen)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                '${user.role} · ${user.town}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(color: kMuted, fontSize: 12),
              ),
            ),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () =>
                    context.read<DarkMode>().toggle(),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.dark_mode, size: 16),
                    SizedBox(width: 4),
                    Text('Theme'),
                  ],
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => _openChangePassword(context),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.key_outlined, size: 16),
                    SizedBox(width: 4),
                    Text('Password'),
                  ],
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => _confirmLogout(context),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.logout, size: 16),
                    SizedBox(width: 4),
                    Text('Sign out'),
                  ],
                ),
              ),
            ],
          ),
        ],
        ),
      ),
    );
  }

  void _openChangePassword(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final session = context.read<Session>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You will need to sign in again to continue.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok == true) await session.logout();
  }

  List<_Tab> _tabsFor(String role) {
    switch (role) {
      case 'COLLECTOR':
        return [
          _Tab(
            'Home',
            const Icon(Icons.home_outlined),
            CollectorHomeScreen(
              onBrowseAvailable: () => setState(() => index = 1),
              onOpenActivity: () => setState(() => index = 2),
              onOpenMap: () => setState(() => index = 4),
            ),
          ),
          _Tab(
            'Available',
            const Icon(Icons.search),
            const RequestsListScreen(scope: 'available'),
          ),
          _Tab(
            'Activity',
            const Icon(Icons.timeline),
            const RequestsListScreen(scope: 'all'),
          ),
          _Tab('Map', const Icon(Icons.map_outlined), const MapScreen()),
          _Tab(
            'More',
            const Icon(Icons.more_horiz),
            const MoreScreen(),
          ),
        ];
      case 'RECYCLER':
        return [
          _Tab(
            'Home',
            const Icon(Icons.home_outlined),
            RequestsListScreen(
              scope: 'incoming',
              placeholder: HomePlaceholder(
                title: 'No incoming shipments',
                subtitle:
                    'Consignments on their way to you appear here. Record '
                    'receipt, verify the contents and process them to release '
                    'consumer rewards.',
                actions: [
                  PlaceholderAction(
                    label: 'All tracked',
                    icon: Icons.recycling_outlined,
                    onTap: () => setState(() => index = 1),
                  ),
                  PlaceholderAction(
                    label: 'Map',
                    icon: Icons.map_outlined,
                    onTap: () => setState(() => index = 3),
                  ),
                ],
              ),
            ),
          ),
          _Tab(
            'All tracked',
            const Icon(Icons.recycling_outlined),
            const RequestsListScreen(scope: 'all'),
          ),
          _Tab(
            'Incoming',
            const Icon(Icons.sync_alt),
            const RequestsListScreen(scope: 'incoming'),
          ),
          _Tab('Map', const Icon(Icons.map_outlined), const MapScreen()),
          _Tab(
            'More',
            const Icon(Icons.more_horiz),
            const MoreScreen(),
          ),
        ];
      case 'ADMIN':
        return [
          _Tab('Home', const Icon(Icons.home_outlined), const ReportsScreen()),
          _Tab(
            'Requests',
            const Icon(Icons.list_alt),
            const RequestsListScreen(scope: 'all'),
          ),
          _Tab('Users', const Icon(Icons.people_outline), const UsersScreen()),
          _Tab(
            'Payouts',
            const Icon(Icons.payments_outlined),
            const RedemptionsScreen(),
          ),
          _Tab(
            'Categories',
            const Icon(Icons.category_outlined),
            const CategoriesScreen(),
          ),
          _Tab('Map', const Icon(Icons.map_outlined), const MapScreen()),
          _Tab(
            'More',
            const Icon(Icons.more_horiz),
            const MoreScreen(),
          ),
        ];
      default:
        return [
          _Tab(
            'Home',
            const Icon(Icons.home_outlined),
            RequestsListScreen(
              scope: 'mine',
              placeholder: HomePlaceholder(
                title: 'Welcome to EcoTrace',
                subtitle:
                    'Your old gadgets aren’t garbage — log what you '
                    'have, request a pickup or drop it off, and earn rewards '
                    'once it’s recycled.',
                actions: [
                  PlaceholderAction(
                    label: 'Log items',
                    icon: Icons.add_box_outlined,
                    onTap: () => setState(() => index = 1),
                  ),
                  PlaceholderAction(
                    label: 'Request pickup',
                    icon: Icons.local_shipping_outlined,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const NewRequestScreen(),
                      ),
                    ),
                  ),
                  PlaceholderAction(
                    label: 'Map',
                    icon: Icons.map_outlined,
                    onTap: () => setState(() => index = 4),
                  ),
                ],
              ),
            ),
          ),
          _Tab(
            'Log items',
            const Icon(Icons.add_box_outlined),
            const ItemsScreen(),
          ),
          _Tab(
            'Request pickup',
            const Icon(Icons.local_shipping_outlined),
            const NewRequestScreen(),
          ),
          _Tab(
            'Wallet',
            const Icon(Icons.account_balance_wallet_outlined),
            const WalletScreen(),
          ),
          _Tab('Map', const Icon(Icons.map_outlined), const MapScreen()),
          _Tab(
            'More',
            const Icon(Icons.more_horiz),
            const MoreScreen(),
          ),
        ];
    }
  }
}

class _Tab {
  final String label;
  final Icon icon;
  final Widget screen;
  const _Tab(this.label, this.icon, this.screen);
}

/// The "More" tab screen: a list of the admin tools that are kept in one
/// place instead of separate bottom nav buttons.
class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'More',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Features',
          style: TextStyle(color: kMuted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        ListTile(
          leading: const Icon(Icons.place_outlined),
          title: const Text('Drop-offs'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const DropOffsScreen(),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Admin tools',
          style: TextStyle(color: kMuted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        ListTile(
          leading: const Icon(Icons.timeline),
          title: const Text('Activity'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const ActivityScreen(),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.settings),
          title: const Text('Rewards policy'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const RewardPolicyScreen(),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.history),
          title: const Text('Audit trail'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const AuditTrailScreen(),
            ),
          ),
        ),
      ],
    );
  }
}
