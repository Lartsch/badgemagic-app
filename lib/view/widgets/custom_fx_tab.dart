import 'package:badgemagic/badge_animation/custom/custom_fx_catalog.dart';
import 'package:badgemagic/constants.dart';
import 'package:badgemagic/others/localization_service.dart';
import 'package:badgemagic/providers/animation_badge_provider.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';

/// Catalog tab listing all bundled custom animations.
///
/// Tiles are simple name cards (3 per row) grouped by category (Landscape /
/// Portrait). Tapping a tile selects the effect - playback itself is shown
/// by the badge preview at the top of the app window, so tiles carry no
/// per-item preview. Text-consuming effects are marked with a `[T]` prefix.
class CustomFxTab extends StatefulWidget {
  final ValueChanged<CustomFx>? onFxSelected;
  final String? selectedFxId;

  const CustomFxTab({
    super.key,
    this.onFxSelected,
    this.selectedFxId,
  });

  @override
  State<CustomFxTab> createState() => _CustomFxTabState();
}

class _FxListItem {
  final String? header;
  final List<CustomFx>? effects;

  const _FxListItem.header(this.header) : effects = null;
  const _FxListItem.row(this.effects) : header = null;
}

class _CustomFxTabState extends State<CustomFxTab> {
  static const int _itemsPerRow = 3;

  late final List<_FxListItem> _items;

  @override
  void initState() {
    super.initState();
    _items = <_FxListItem>[];
    String? lastCategory;
    final List<CustomFx> buffer = <CustomFx>[];
    for (final CustomFx fx in customFxList) {
      if (fx.category != lastCategory) {
        lastCategory = fx.category;
        // Flush pending tiles first so a category switch never strands or
        // mixes entries inside a row.
        if (buffer.isNotEmpty) {
          _items.add(_FxListItem.row(List<CustomFx>.of(buffer)));
          buffer.clear();
        }
        _items.add(_FxListItem.header(fx.category));
      }
      buffer.add(fx);
      if (buffer.length == _itemsPerRow) {
        _items.add(_FxListItem.row(List<CustomFx>.of(buffer)));
        buffer.clear();
      }
    }
    if (buffer.isNotEmpty) {
      _items.add(_FxListItem.row(List<CustomFx>.of(buffer)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = GetIt.instance.get<LocalizationService>().l10n;
    return Column(
      children: [
        Consumer<AnimationBadgeProvider>(
          builder: (context, prov, _) {
            return SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 6.w),
              title: Text(
                l10n.rotate180,
                style: TextStyle(fontSize: 12.sp, color: colorOnSurface),
              ),
              value: prov.customFxRotate180,
              onChanged: prov.setCustomFxRotate180,
            );
          },
        ),
        // Single entry point for the at-a-glance notes (speed, Effects/
        // Transition scope, [T] text effects, ...) - details live in a
        // dialog so the tile grid stays compact.
        Padding(
          padding: EdgeInsets.fromLTRB(6.w, 0, 6.w, 2.h),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _showCustomFxHelp(context),
              icon: Icon(Icons.help_outline, size: 15.sp),
              label: Text(
                l10n.customFxHelp,
                style: TextStyle(fontSize: 10.sp),
              ),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.symmetric(horizontal: 8.w),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.only(bottom: 12.h),
            itemCount: _items.length,
            itemBuilder: (BuildContext context, int index) {
              final _FxListItem item = _items[index];
              if (item.header != null) {
                return Padding(
                  padding: EdgeInsets.fromLTRB(6.w, 10.h, 6.w, 2.h),
                  child: Text(
                    item.header!,
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w700,
                      color: colorOnSurface,
                      letterSpacing: 0.3,
                    ),
                  ),
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final CustomFx fx in item.effects!)
                    Expanded(
                      child: CustomFxTile(
                        fx: fx,
                        selected: widget.selectedFxId == fx.id,
                        onTap: () => widget.onFxSelected?.call(fx),
                      ),
                    ),
                  // Under-filled rows: invisible spacers so every real tile
                  // keeps exactly its 1/N slot instead of stretching to
                  // fill the remaining width.
                  for (int i = item.effects!.length;
                      i < _itemsPerRow;
                      i++)
                    const Expanded(child: SizedBox()),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class CustomFxTile extends StatelessWidget {
  final CustomFx fx;
  final bool selected;
  final VoidCallback onTap;

  const CustomFxTile({
    super.key,
    required this.fx,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // The provider is the source of truth for activity; `selected` carries
    // which tile owns it.
    return Consumer<AnimationBadgeProvider>(
      builder: (context, prov, _) {
        final bool isSelected =
            selected && prov.isCustomFxActive && prov.customFxId == fx.id;
        // Identical box for EVERY tile - no caption/second line, so a
        // short or [T]-marked name cannot change the grid geometry.
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 3.h),
          child: SizedBox(
            height: 46.h,
            child: Card(
              elevation: 3,
              clipBehavior: Clip.antiAlias,
              color: isSelected ? colorPrimaryDark : drawerHeaderTitle,
              child: InkWell(
                onTap: onTap,
                child: Center(
                  child: Text(
                    fx.text ? '[T] ${fx.name}' : fx.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10.sp,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? colorOnPrimary : colorOnSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
/// Popup holding the at-a-glance notes for the custom-animation tab
/// (speed dial scope, Effects/Transition disclaimer, `[T]` text effects,
/// tap-to-preview behavior, rotate-180) - kept off the list so the tile
/// grid stays compact.
Future<void> _showCustomFxHelp(BuildContext context) async {
  final l10n = GetIt.instance.get<LocalizationService>().l10n;
  final List<(IconData, String)> bullets = <(IconData, String)>[
    (Icons.speed_outlined, l10n.customFxHelpSpeed),
    (Icons.block, l10n.customFxHelpTabs),
    (Icons.keyboard_outlined, l10n.customFxHelpText),
    (Icons.touch_app_outlined, l10n.customFxHelpTap),
    (Icons.rotate_90_degrees_cw_outlined, l10n.customFxHelpRotate),
  ];
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.customFxHelpTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (IconData icon, String text) in bullets)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 16, color: colorOnSurface),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(text, style: const TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.ok),
        ),
      ],
    ),
  );
}
