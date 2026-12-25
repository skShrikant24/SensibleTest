import 'package:flutter/material.dart';
import 'package:grabitt/utils/constants.dart';

class ToastMessage {
  static void _showToast({
    required BuildContext context,
    required String msg,
    required Color backgroundColor,
    required IconData icon,
    Color textColor = Colors.white,
    String? actionText,
    VoidCallback? onActionTap,
  }) {
    // Guard: if the context has no overlay (e.g. called during dispose), skip.
    final overlayState = Overlay.of(context, rootOverlay: true);
    late OverlayEntry overlayEntry;
    bool removed = false;

    void safeRemove() {
      // Prevent double-remove — both the timer and action tap call onDismiss.
      if (removed) return;
      removed = true;
      // overlayEntry.mounted is true only while inserted into an overlay.
      if (overlayEntry.mounted) {
        overlayEntry.remove();
      }
    }

    overlayEntry = OverlayEntry(
      builder: (context) => _BottomToastWidget(
        msg: msg,
        backgroundColor: backgroundColor,
        icon: icon,
        textColor: textColor,
        actionText: actionText,
        onActionTap: onActionTap,
        onDismiss: safeRemove,
      ),
    );

    overlayState.insert(overlayEntry);
  }

  /// ✅ Success
  static void success({
    required BuildContext context,
    required String msg,
    String? actionText,
    VoidCallback? onActionTap,
  }) {
    _showToast(
      context: context,
      msg: msg,
      backgroundColor: Colors.green.shade600,
      icon: Icons.check_circle,
      actionText: actionText,
      onActionTap: onActionTap,
    );
  }

  /// ❌ Error
  static void error({
    required BuildContext context,
    required String msg,
  }) {
    _showToast(
      context: context,
      msg: msg,
      backgroundColor: Colors.red.shade600,
      icon: Icons.error,
    );
  }

  /// ⚠️ Warning
  static void warning({
    required BuildContext context,
    required String msg,
  }) {
    _showToast(
      context: context,
      msg: msg,
      backgroundColor: Colors.orange.shade700,
      icon: Icons.warning_amber_rounded,
    );
  }

  /// ℹ️ Info
  static void info({
    required BuildContext context,
    required String msg,
  }) {
    _showToast(
      context: context,
      msg: msg,
      backgroundColor: Colors.blue.shade600,
      icon: Icons.info,
    );
  }

  /// 🔔 Normal
  static void normal({
    required BuildContext context,
    required String msg,
  }) {
    _showToast(
      context: context,
      msg: msg,
      backgroundColor: Colors.grey.shade800,
      icon: Icons.notifications,
    );
  }
}

class _BottomToastWidget extends StatefulWidget {
  final String msg;
  final Color backgroundColor;
  final IconData icon;
  final Color textColor;
  final VoidCallback onDismiss;
  final String? actionText;
  final VoidCallback? onActionTap;

  const _BottomToastWidget({
    required this.msg,
    required this.backgroundColor,
    required this.icon,
    required this.textColor,
    required this.onDismiss,
    this.actionText,
    this.onActionTap,
  });

  @override
  State<_BottomToastWidget> createState() => _BottomToastWidgetState();
}

class _BottomToastWidgetState extends State<_BottomToastWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 1),
      end: const Offset(0, 0),
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    ));

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeIn,
    );

    _controller.forward();

    Future.delayed(const Duration(seconds: 4), () async {
      // Widget may have been disposed by the time delay fires.
      if (!mounted) {
        widget.onDismiss();
        return;
      }
      await _controller.reverse();
      widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      bottom: MediaQuery.of(context).padding.bottom + 30,
      left: 20,
      right: 20,
      child: SlideTransition(
        position: _slideAnimation,
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              decoration: BoxDecoration(
                color: widget.backgroundColor,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 10,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Icon(widget.icon, color: widget.textColor),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.msg,
                      style: TextStyle(
                        color: widget.textColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (widget.actionText != null)
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () async {
                          if (!mounted) return;
                          await _controller.reverse();
                          widget.onDismiss();
                          widget.onActionTap?.call();
                        },
                        child: Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: Text(
                            widget.actionText!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared card decoration used across checkout widgets.
BoxDecoration checkoutCardDecoration() {
  return BoxDecoration(
    color: StoreProfileTheme.surface,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: StoreProfileTheme.border, width: 0.5),
    boxShadow: [
      BoxShadow(
        color: StoreProfileTheme.border.withValues(alpha: 0.12),
        blurRadius: 10,
        offset: const Offset(0, 5),
      ),
    ],
  );
}
