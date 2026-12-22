import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/dashboard_screen.dart';
import 'screens/history_screen.dart';
import 'screens/profiles_screen.dart';
import 'screens/settings_screen.dart';
import 'state/app_controller.dart';
import 'theme/app_theme.dart';
import 'widgets/ios_motion.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  runApp(const AkilliCicekApp());
}

class AkilliCicekApp extends StatefulWidget {
  const AkilliCicekApp({super.key, this.controller});

  final AppController? controller;

  @override
  State<AkilliCicekApp> createState() => _AkilliCicekAppState();
}

class _AkilliCicekAppState extends State<AkilliCicekApp> {
  late final AppController _controller;
  late final bool _ownsController;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? AppController();
    _controller.initialize();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _selectTab(int index) {
    if (_currentIndex == index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Akıllı Çiçek',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      scrollBehavior: const BouncingScrollBehavior(),
      home: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (_controller.isLoading && _controller.snapshot == null) {
            return const Scaffold(
              body: Center(
                child: CircularProgressIndicator(
                  color: AppColors.leafGreen,
                  strokeWidth: 2.6,
                ),
              ),
            );
          }

          final reduceMotion = MediaQuery.disableAnimationsOf(context);
          final unread = _controller.unreadAlertCount;

          final navItems = [
            const IslandNavItem(
              label: 'Durum',
              icon: Icons.spa_outlined,
              selectedIcon: Icons.spa_rounded,
            ),
            const IslandNavItem(
              label: 'Profiller',
              icon: Icons.local_florist_outlined,
              selectedIcon: Icons.local_florist_rounded,
            ),
            const IslandNavItem(
              label: 'Geçmiş',
              icon: Icons.show_chart_rounded,
              selectedIcon: Icons.show_chart_rounded,
            ),
            IslandNavItem(
              label: 'Ayarlar',
              icon: Icons.tune_outlined,
              selectedIcon: Icons.tune_rounded,
              showBadge: unread > 0,
            ),
          ];

          final pages = [
            DashboardScreen(
              controller: _controller,
              onOpenHistory: () => _selectTab(2),
              onOpenProfiles: () => _selectTab(1),
              onOpenSettings: () => _selectTab(3),
            ),
            ProfilesScreen(controller: _controller),
            HistoryScreen(controller: _controller),
            SettingsScreen(controller: _controller),
          ];

          final pageStage = _SmoothTabStack(
            currentIndex: _currentIndex,
            reduceMotion: reduceMotion,
            children: pages,
          );

          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 760;

                if (wide) {
                  return Scaffold(
                    body: Row(
                      children: [
                        SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
                            child: _FloatingVerticalRail(
                              items: navItems,
                              currentIndex: _currentIndex,
                              onSelect: _selectTab,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 880),
                              child: SafeArea(child: pageStage),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
                final keyboardOpen = keyboardInset > 0;
                final dockDuration = reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 220);

                return Scaffold(
                  // Prevent the floating bottom nav island from lifting with the soft keyboard
                  resizeToAvoidBottomInset: false,
                  body: Stack(
                    children: [
                      SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: EdgeInsets.only(bottom: keyboardInset),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 640),
                              child: pageStage,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 100,
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            opacity: keyboardOpen ? 0.0 : 1.0,
                            duration: dockDuration,
                            curve: Curves.easeOutCubic,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    AppColors.canvas.withValues(alpha: 0.0),
                                    AppColors.canvas.withValues(alpha: 0.88),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 14,
                        child: SafeArea(
                          top: false,
                          child: IgnorePointer(
                            ignoring: keyboardOpen,
                            child: AnimatedSlide(
                              offset: keyboardOpen
                                  ? const Offset(0, 1.4)
                                  : Offset.zero,
                              duration: dockDuration,
                              curve: Curves.easeOutCubic,
                              child: AnimatedOpacity(
                                opacity: keyboardOpen ? 0.0 : 1.0,
                                duration: reduceMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 180),
                                curve: Curves.easeOutCubic,
                                child: Center(
                                  child: RepaintBoundary(
                                    child: FloatingNavIsland(
                                      items: navItems,
                                      currentIndex: _currentIndex,
                                      onSelect: _selectTab,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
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

/// Preserves scroll position and form state across all tabs with an
/// artifact-free fade + subtle directional slide on the active tab only.
class _SmoothTabStack extends StatefulWidget {
  const _SmoothTabStack({
    required this.currentIndex,
    required this.reduceMotion,
    required this.children,
  });

  final int currentIndex;
  final bool reduceMotion;
  final List<Widget> children;

  @override
  State<_SmoothTabStack> createState() => _SmoothTabStackState();
}

class _SmoothTabStackState extends State<_SmoothTabStack>
    with SingleTickerProviderStateMixin {
  static const _animDuration = Duration(milliseconds: 170);

  late final AnimationController _ctrl;
  late final Animation<double> _curve;
  double _direction = 1.0;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: _animDuration,
      value: 1.0,
    );
    _curve = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
  }

  @override
  void didUpdateWidget(covariant _SmoothTabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _direction = widget.currentIndex > oldWidget.currentIndex ? 1.0 : -1.0;
      if (widget.reduceMotion) {
        _ctrl.value = 1.0;
      } else {
        _ctrl.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fadeAnim = Tween<double>(begin: 0.35, end: 1.0).animate(_curve);
    final slideAnim = Tween<Offset>(
      begin: Offset(_direction * 0.03, 0),
      end: Offset.zero,
    ).animate(_curve);

    return Stack(
      fit: StackFit.expand,
      children: List.generate(widget.children.length, (i) {
        final active = i == widget.currentIndex;
        final child = RepaintBoundary(child: widget.children[i]);

        return Offstage(
          offstage: !active,
          child: TickerMode(
            enabled: active,
            child: FadeTransition(
              opacity: active ? fadeAnim : kAlwaysCompleteAnimation,
              child: SlideTransition(
                position: active
                    ? slideAnim
                    : const AlwaysStoppedAnimation<Offset>(Offset.zero),
                child: child,
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _FloatingVerticalRail extends StatelessWidget {
  const _FloatingVerticalRail({
    required this.items,
    required this.currentIndex,
    required this.onSelect,
  });

  final List<IslandNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      child: Container(
        width: 92,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xF20F1C15),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.14),
          ),
          boxShadow: AppShadows.island,
        ),
        child: Column(
          children: [
            const SizedBox(height: 6),
            const Icon(
              Icons.eco_rounded,
              color: AppColors.sproutLime,
              size: 26,
            ),
            const SizedBox(height: 20),
            ...List.generate(items.length, (i) {
              final item = items[i];
              final selected = i == currentIndex;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TactilePress(
                  onTap: () {
                    if (i != currentIndex) {
                      HapticFeedback.selectionClick();
                      onSelect(i);
                    }
                  },
                  child: AnimatedContainer(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(
                      vertical: 11,
                      horizontal: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.14)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(
                              selected ? item.selectedIcon : item.icon,
                              color: selected
                                  ? AppColors.sproutLime
                                  : AppColors.textOnDarkMuted,
                              size: 22,
                            ),
                            if (item.showBadge)
                              Positioned(
                                right: -4,
                                top: -2,
                                child: Container(
                                  width: 7,
                                  height: 7,
                                  decoration: const BoxDecoration(
                                    color: AppColors.alertRed,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: selected
                                ? AppColors.textOnDark
                                : AppColors.textOnDarkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
