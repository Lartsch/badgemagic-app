import 'package:badge_fx/custom_fx_catalog.dart';
import 'package:badgemagic/constants.dart';
import 'package:badgemagic/others/localization_service.dart';
import 'package:badgemagic/providers/animation_badge_provider.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';

/// Catalog tab listing all bundled custom animations.
///
/// Tiles are simple name cards grouped by category (Landscape /
/// Portrait) with the cards-per-row scaling on window width (3 phone
/// / 5 medium / 7 desktop / 9 huge, per user desktop-usability note).
/// Tapping a tile selects the effect - playback itself is shown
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
  // Tiles per row scale with window width (user: 3-across on desktop
  // was bad usability): phone 3, medium 5, desktop 7, huge 9.
  static int _perRowCount(double width) {
    if (width >= 1400) return 9;
    if (width >= 900) return 7;
    if (width >= 600) return 5;
    return 3;
  }

  int _perRow = 3;
  double _seenWidth = -1;
  List<_FxListItem> _items = <_FxListItem>[];
  String _query = '';

  @override
  void initState() {
    super.initState();
    _rebuildItems();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final double w = MediaQuery.sizeOf(context).width;
    if (w != _seenWidth) {
      _seenWidth = w;
      final int n = _perRowCount(w);
      if (n != _perRow) {
        _perRow = n;
      }
      _rebuildItems(); // re-chunk rows for the new width
    }
  }

  /// (Re)group [customFxList] into header/row items for the current
  /// [_query] - case-insensitive match over name AND id.
  void _rebuildItems() {
    _items = <_FxListItem>[];
    final String q = _query.trim().toLowerCase();
    String? lastCategory;
    final List<CustomFx> buffer = <CustomFx>[];
    for (final CustomFx fx in customFxList) {
      final bool match = q.isEmpty ||
          fx.name.toLowerCase().contains(q) ||
          fx.id.toLowerCase().contains(q);
      if (!match) continue;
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
      if (buffer.length == _perRow) {
        _items.add(_FxListItem.row(List<CustomFx>.of(buffer)));
        buffer.clear();
      }
    }
    if (buffer.isNotEmpty) {
      _items.add(_FxListItem.row(List<CustomFx>.of(buffer)));
    }
  }

  /// One flowing pair: `TEXT ⬜` hug each other; the PAIR sizes itself
  /// intrinsically (no flex -> no line-greedy child) so the parent
  /// Wrap can line up [pair][gap][pair][gap]... and only break before
  /// a pair that cannot fit the remaining space (user flow spec,
  /// ready for future toggles to join the line).
  Widget _compactSwitch(BuildContext context, String label,
      {required bool value, required ValueChanged<bool> onChanged}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(fontSize: 11.sp, color: colorOnSurface),
        ),
        SizedBox(width: 4),
        SizedBox(
          width: 44,
          height: 28,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Switch(value: value, onChanged: onChanged),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = GetIt.instance.get<LocalizationService>().l10n;
    return Column(
      children: [
        // Two compact toggles flowing as pairs (user: one pair right
        // after the other with a little extra gap, wrapping only when
        // the line runs out of horizontal space -> Wrap, not Row).
        // width: infinity pins the Wrap full-bleed: the root Column's
        // default crossAxis center would otherwise center the
        // shrink-wrapped block (user: rows must stay LEFT aligned).
        Padding(
          padding: EdgeInsets.fromLTRB(6.w, 0, 6.w, 2.h),
          child: Consumer<AnimationBadgeProvider>(
            builder: (context, prov, _) {
              return SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 12.w,
                  runSpacing: 4.h,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _compactSwitch(
                      context,
                      l10n.customFxRecommendedSpeed,
                      value: prov.customFxUseRecommendedSpeed,
                      onChanged: prov.setCustomFxUseRecommendedSpeed,
                    ),
                    _compactSwitch(
                      context,
                      l10n.rotate180,
                      value: prov.customFxRotate180,
                      onChanged: prov.setCustomFxRotate180,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        // Search: filters the catalog live by name or effect id; a
        // clear button pops back to the full list. Kept compact
        // (isDense + small type) so the tile grid keeps most of the
        // available height. The Help entry point shares THIS row
        // (user: its own row cost vertical height without value) -
        // pinned at the far RIGHT of the search bar (user follow-up).
        Padding(
          padding: EdgeInsets.fromLTRB(6.w, 2.h, 6.w, 4.h),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (String value) {
                    setState(() {
                      _query = value;
                      _rebuildItems();
                    });
                  },
                  style: TextStyle(fontSize: 12.sp, color: colorOnSurface),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l10n.customFxSearch,
                    hintStyle: TextStyle(fontSize: 12.sp),
                    prefixIcon: Icon(Icons.search, size: 14.sp),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: Icon(Icons.clear, size: 16.sp),
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              setState(() {
                                _query = '';
                                _rebuildItems();
                              });
                            },
                          ),
                    contentPadding:
                        EdgeInsets.symmetric(vertical: 2.h, horizontal: 8.w),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _showCustomFxHelp(context),
                icon: Icon(Icons.help_outline, size: 17.sp),
                tooltip: l10n.customFxHelp,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.only(left: 4.w),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                color: colorOnSurface,
              ),
            ],
          ),
        ),
        Expanded(
          child: _items.isEmpty
              ? Center(
                  child: Text(
                    l10n.customFxNoResults,
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: colorOnSurface,
                    ),
                  ),
                )
              : ListView.builder(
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
                        for (int i = item.effects!.length; i < _perRow; i++)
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
/// (recommended-speed switch vs dial scope, search filter,
/// Effects/Transition disclaimer, `[T]` text effects, tap-to-preview
/// behavior, rotate-180) - kept off the list so the tile grid stays
/// compact.
Future<void> _showCustomFxHelp(BuildContext context) async {
  final l10n = GetIt.instance.get<LocalizationService>().l10n;
  final List<(IconData, String)> bullets = <(IconData, String)>[
    (Icons.speed_outlined, l10n.customFxHelpSpeed),
    (Icons.search, l10n.customFxHelpSearch),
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
