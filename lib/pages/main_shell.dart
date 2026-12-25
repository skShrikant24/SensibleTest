import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:grabitt/app_State/cart.dart';
import 'package:grabitt/l10n/app_localizations.dart';
import 'package:grabitt/pages/profile_page.dart';
import 'package:grabitt/pages/store_page.dart';
import 'package:grabitt/services/app_update_service.dart';
import 'package:grabitt/services/home_banner_service.dart';
import 'package:grabitt/utils/constants.dart';
import 'package:grabitt/widgets/home_banner_slider.dart';
import 'package:grabitt/widgets/update_popup.dart';
import 'package:url_launcher/url_launcher.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _index = 0;
  bool _hideBottomBar = false;
  bool _isDialogShowing = false;
  bool _isBannerShowing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _runStartupChecks();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _runStartupChecks();
  }

  // ---------------------------------------------------------------------------
  // Startup checks — orchestration only, no HTTP here
  // ---------------------------------------------------------------------------

  Future<void> _runStartupChecks() async {
    CartService.instance.syncCartFromServer();
    await _checkAppUpdate();
  }

  Future<void> _checkAppUpdate() async {
    final update = await AppUpdateService.instance.checkForUpdate();
    if (update == null || !mounted || _isDialogShowing) return;
    _isDialogShowing = true;
    _showUpdateDialog(update);
  }

  Future<void> _checkHomeBanner() async {
    if (_isBannerShowing) return;
    final banners = await HomeBannerService.instance.fetchIfDue();
    if (banners == null || !mounted) return;
    _showBannerDialog(banners);
  }

  // ---------------------------------------------------------------------------
  // Dialogs
  // ---------------------------------------------------------------------------

  void _showUpdateDialog(AppUpdateInfo update) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => UpdatePopup(
        latestVersion: update.latestVersion,
        onSkip: update.forceUpdate
            ? null
            : () async {
                await AppUpdateService.instance
                    .markSkipped(update.latestVersion);
                if (mounted) Navigator.pop(context);
              },
        onUpdate: () async {
          if (mounted) Navigator.pop(context);
          await _openStore(marketUri: update.marketUri, webUri: update.webUri);
        },
      ),
    ).then((_) async {
      _isDialogShowing = false;
      await _checkHomeBanner();
    });
  }

  void _showBannerDialog(List<HomeBannerModel> banners) {
    _isBannerShowing = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => HomeBannerPopup(
        banners: banners,
        onClose: () async {
          await HomeBannerService.instance.markSeenToday();
          _isBannerShowing = false;
          if (mounted) Navigator.pop(context);
        },
      ),
    ).then((_) => _isBannerShowing = false);
  }

  // ---------------------------------------------------------------------------
  // Store redirect
  // ---------------------------------------------------------------------------

  Future<void> _openStore({
    required String marketUri,
    required String webUri,
  }) async {
    try {
      if (Platform.isAndroid) {
        final market = Uri.parse(marketUri);
        final web = Uri.parse(webUri);
        if (await canLaunchUrl(market)) {
          await launchUrl(market, mode: LaunchMode.externalApplication);
        } else {
          await launchUrl(web, mode: LaunchMode.externalApplication);
        }
      } else if (Platform.isIOS) {
        await launchUrl(Uri.parse(webUri),
            mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final showBottomBar = _index != 0 || !_hideBottomBar;
    return Scaffold(
      extendBody: true,
      backgroundColor: const Color(0xFFF4F5F7),
      body: Stack(
        children: [
          Positioned.fill(
            child: IndexedStack(
              index: _index,
              children: [
                StorePage(
                  onSelectTab: (i) => setState(() => _index = i),
                  onScrollDirection: (scrollingDown) =>
                      setState(() => _hideBottomBar = scrollingDown),
                  isVisible: _index == 0,
                ),
                ProfilePage(
                  onSelectTab: (i) => setState(() => _index = i),
                  isVisible: _index == 1,
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOutCubic,
              offset: showBottomBar ? Offset.zero : const Offset(0, 1),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: _BottomBar(
                  index: _index,
                  onChanged: (i) => setState(() {
                    _index = i;
                    _hideBottomBar = false;
                  }),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bottom bar — pure UI, no logic
// ---------------------------------------------------------------------------

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final items = [
      _BarItem(
          icon: Icons.home_filled,
          inactive: Icons.home_outlined,
          label: l10n.store),
      _BarItem(
          icon: Icons.person_rounded,
          inactive: Icons.person_outline_rounded,
          label: l10n.profile),
    ];

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < items.length; i++)
              _BottomBarButton(
                item: items[i],
                selected: i == index,
                onTap: () => onChanged(i),
              ),
          ],
        ),
      ),
    );
  }
}

class _BarItem {
  const _BarItem(
      {required this.icon, required this.inactive, required this.label});

  final IconData icon;
  final IconData inactive;
  final String label;
}

class _BottomBarButton extends StatelessWidget {
  const _BottomBarButton(
      {required this.item, required this.selected, required this.onTap});

  final _BarItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? StoreProfileTheme.accentPink : Colors.grey[600]!;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    height: 36,
                    width: 46,
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFFFF0000).withValues(alpha: 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  Icon(selected ? item.icon : item.inactive,
                      color: color, size: 24),
                ],
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
