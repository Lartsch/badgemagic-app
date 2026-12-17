import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:badgemagic/communication/completed_state.dart';
import 'package:badgemagic/communication/ng_command_state.dart';
import 'package:badgemagic/models/speed.dart';
import 'package:badgemagic/storage/badge_loader_helper.dart';
import 'package:badgemagic/others/converters.dart';
import 'package:badgemagic/others/custom_fx.dart';
import 'package:badgemagic/others/emoji_text_resolver.dart';
import 'package:badgemagic/others/globals.dart';
import 'package:badgemagic/others/image_utils.dart';
import 'package:badge_fx/pixel_text.dart';
import 'package:badgemagic/others/toast_utils.dart';
import 'package:badgemagic/badge_effect/flash_effect.dart';
import 'package:badgemagic/badge_effect/invert_led_effect.dart';
import 'package:badgemagic/badge_effect/marquee_effect.dart';
import 'package:badgemagic/constants.dart';
import 'package:badgemagic/main.dart';
import 'package:badgemagic/providers/animation_badge_provider.dart';
import 'package:badgemagic/providers/badge_message_provider.dart'
    hide modeValueMap, speedMap;
import 'package:badgemagic/providers/badge_scan_provider.dart';
import 'package:badgemagic/providers/firmware_update_usb.dart';
import 'package:badgemagic/providers/inline_image_provider.dart';
import 'package:badgemagic/providers/next_gen_provider.dart';
import 'package:badgemagic/providers/saved_badge_provider.dart';
import 'package:badgemagic/providers/speed_dial_provider.dart';
import 'package:badgemagic/others/localization_service.dart';
import 'package:badgemagic/theme/app_radius.dart';
import 'package:badgemagic/view/widgets/vector_view.dart';
import 'package:badgemagic/view/widgets/badge_control_tab_bar.dart';
import 'package:badgemagic/view/widgets/badge_control_tab_view.dart';
import 'package:badgemagic/view/widgets/badge_text_input_field.dart';
import 'package:badgemagic/view/widgets/firmware_update_dialog.dart';
import 'package:badgemagic/view/widgets/ble_progress_dialog.dart';
import 'package:badgemagic/view/widgets/ble_progress_dialog_controller.dart';
import 'package:badgemagic/view/widgets/common_scaffold_widget.dart';
import 'package:badgemagic/view/widgets/save_badge_dialog.dart';
import 'package:badgemagic/view/widgets/animated_badge.dart';
import 'package:badgemagic/view/widgets/special_animation_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_ble/universal_ble.dart';
import '../providers/firmware_update_ble.dart';

import '../models/hardware_variant.dart';
import '../providers/usb_transfer_provider.dart';

class HomeScreen extends StatefulWidget {
  final String? savedBadgeFilename;

  const HomeScreen({super.key, this.savedBadgeFilename});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with
        TickerProviderStateMixin,
        AutomaticKeepAliveClientMixin,
        WidgetsBindingObserver {
  static const double _badgePreviewMaxWidth = 560;

  late final TabController _tabController;
  late final AnimationBadgeProvider animationProvider;
  late final SpeedDialProvider speedDialProvider;
  final BadgeMessageProvider badgeData = BadgeMessageProvider();
  final ImageUtils imageUtils = ImageUtils();
  final InlineImageProvider inlineImageProvider =
      GetIt.instance<InlineImageProvider>();
  final TextEditingController inlineImageController =
      GetIt.instance.get<InlineImageProvider>().getController();

  final l10n = GetIt.instance.get<LocalizationService>().l10n;

  final Converters _converters = Converters();
  final GlobalKey _textFieldKey = GlobalKey();

  bool isPrefixIconClicked = false;
  bool isDialInteracting = false;
  String? _selectedGifPath;
  String? _selectedFxId;
  String previousText = '';
  String _cachedText = '';
  String errorVal = "";
  late final ScrollController _vectorScrollController;
  final FirmwareUpdateService _updateService = FirmwareUpdateService();

  static const _textKey = 'badge_text';
  static const _speedKey = 'badge_speed';
  static const _transitionKey = 'badge_transition';
  static const _effectsKey = 'badge_effects';
  static const _customFxKey = 'badge_custom_fx';
  static const _customFxRotateKey = 'badge_custom_fx_rotate180';
  static const _customFxRecommendedSpeedKey =
      'badge_custom_fx_recommended_speed';
  bool _hasCheckedThisSession = false;

  Timer? _debounceTimer;

  /// Debounces re-generating the active text-based custom effect while the
  /// user types (each keystroke = a fresh 120-frame generation).
  Timer? _textFxRefreshTimer;
  int _textFxRefreshSeq = 0;
  // F3 live overflow warning (red symbol -> popup on the input bar):
  // message text, and a seq guarding the async recompute against
  // faster keystrokes.
  String? _textOverflowMsg;
  int _textOverflowSeq = 0;

  static const _hardwareVariantKey = 'firmware_hardware_variant';

  @override
  void initState() {
    super.initState();
    _vectorScrollController = ScrollController();
    WidgetsBinding.instance.addObserver(this);
    inlineImageController.addListener(handleTextChange);
    _setPortraitOrientation();
    animationProvider = context.read<AnimationBadgeProvider>();
    speedDialProvider = context.read<SpeedDialProvider>();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _startImageCaching();
      await loadPreferences();

      final usbPrefs = await SharedPreferences.getInstance();
      if ((usbPrefs.getBool('usb_transfer_enabled') ?? false) && mounted) {
        await context.read<UsbTransferProvider>().startUsbMonitoring();
      }

      if (!mounted) return;
      inlineImageProvider.setContext(context);

      if (widget.savedBadgeFilename != null) {
        await _loadBadgeDataFromDisk(widget.savedBadgeFilename!);
      }

      inlineImageController.addListener(_debouncedSavePreferences);
      animationProvider.addListener(_debouncedSavePreferences);
      speedDialProvider.addListener(_debouncedSavePreferences);
    });
    _tabController = TabController(length: 5, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _initiateFirmwareCheck();
    });
  }

  Future<void> _initiateFirmwareCheck() async {
    final prefs = await SharedPreferences.getInstance();
    final variant =
        HardwareVariantX.fromName(prefs.getString(_hardwareVariantKey));
    if (variant == null) return;
    final bool autoCheck = await autocheckFirmwareUpdates();
    if (!autoCheck) return;
    final flasher = WchUsbIspFlasher();
    final updateInfo = await flasher.checkForUpdates(variant);
    if (updateInfo == null) return;
    final String? version = updateInfo['version'] as String?;
    if (version == null) return;
    final bool shouldSkip =
        prefs.getBool('skip_firmware_version_$version') ?? false;

    if (mounted && !shouldSkip && !_hasCheckedThisSession) {
      _hasCheckedThisSession = true;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return FirmwareUpdateDialog(
            releaseAssets: updateInfo['assets'] ?? [],
            service: _updateService,
            version: version,
            date: updateInfo['date'] as String? ?? '',
            downloadUrl: updateInfo['downloadUrl'] as String? ?? '',
          );
        },
      );
    }
  }

  Future<void> loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();

    final text = prefs.getString(_textKey);
    final speed = prefs.getInt(_speedKey);
    final transition = prefs.getInt(_transitionKey);
    final effects = prefs.getStringList(_effectsKey);
    animationProvider
        .setCustomFxRotate180(prefs.getBool(_customFxRotateKey) ?? false);
    // Recommended speed stays on unless the user turned it off before -
    // the default (fresh install AND existing users) is the catalog's
    // per-effect recommended value.
    animationProvider.setCustomFxUseRecommendedSpeed(
        prefs.getBool(_customFxRecommendedSpeedKey) ?? true);
    if (text != null) {
      inlineImageController.text = text;
    }
    if (speed != null) {
      speedDialProvider.setDialValue(speed);
    }
    if (transition != null) {
      animationProvider.setAnimationMode(animationMap[transition]);
    }
    final storedCustomFxId = prefs.getString(_customFxKey);
    final CustomFx? storedFx = storedCustomFxId == null
        ? null
        : customFxById(storedCustomFxId);
    if (storedFx != null) {
      try {
        // Text-based effects must come back with the user's saved text,
        // not their built-in default - with `<<id>>` emoji/clipart ids
        // resolved into renderable glyphs first.
        final GeneratedCustomFx generated = await generateCustomFx(storedFx,
            text: text == null ? null : await EmojiTextResolver.expand(text));
        animationProvider.playCustomFx(
          id: storedFx.id,
          generated: generated,
          previewIntervalMs: customFxPreviewIntervalMs(storedFx.defaultSpeed),
          manualIntervalMs:
              customFxPreviewIntervalMs(speedDialProvider.getOuterValue()),
        );
        _selectedFxId = storedFx.id;
      } catch (e) {
        debugPrint('Failed to restore custom FX ${storedFx.id}: $e');
      }
    }
    if (effects != null) {
      animationProvider.removeEffect(effectMap[0]);
      animationProvider.removeEffect(effectMap[1]);
      animationProvider.removeEffect(effectMap[2]);
      for (final effect in effects) {
        switch (effect) {
          case 'invert':
            animationProvider.addEffect(effectMap[0]);
            break;
          case 'flash':
            animationProvider.addEffect(effectMap[1]);
            break;
          case 'marquee':
            animationProvider.addEffect(effectMap[2]);
            break;
        }
      }
    }
    animationProvider.badgeAnimation(
      inlineImageController.text,
      _converters,
      animationProvider.isEffectActive(InvertLEDEffect()),
    );
  }

  Future<void> savePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_textKey, inlineImageController.text);
    await prefs.setInt(
      _speedKey,
      speedDialProvider.getOuterValue(),
    );
    await prefs.setInt(
      _transitionKey,
      animationProvider.getAnimationIndex() ?? 0,
    );
    final effects = <String>[];
    if (animationProvider.isEffectActive(InvertLEDEffect())) {
      effects.add('invert');
    }
    if (animationProvider.isEffectActive(FlashEffect())) {
      effects.add('flash');
    }
    if (animationProvider.isEffectActive(MarqueeEffect())) {
      effects.add('marquee');
    }
    await prefs.setStringList(_effectsKey, effects);
    final String? activeCustomFxId = animationProvider.customFxId;
    if (activeCustomFxId != null) {
      await prefs.setString(_customFxKey, activeCustomFxId);
    } else {
      await prefs.remove(_customFxKey);
    }
    await prefs.setBool(
        _customFxRotateKey, animationProvider.customFxRotate180);
    await prefs.setBool(_customFxRecommendedSpeedKey,
        animationProvider.customFxUseRecommendedSpeed);
  }

  Future<void> _loadBadgeDataFromDisk(String badgeFilename) async {
    try {
      final (badgeText, badgeData, savedData) =
          await BadgeLoaderHelper.loadBadgeDataAndText(badgeFilename);

      inlineImageController.text = badgeText;

      animationProvider.removeEffect(effectMap[0]);
      animationProvider.removeEffect(effectMap[1]);
      animationProvider.removeEffect(effectMap[2]);

      final message = badgeData.messages[0];
      if (message.flash) {
        animationProvider.addEffect(effectMap[1]);
      }
      if (message.marquee) {
        animationProvider.addEffect(effectMap[2]);
      }
      if (savedData != null &&
          savedData['messages'] is List &&
          (savedData['messages'] as List).isNotEmpty &&
          savedData['messages'][0]['invert'] == true) {
        animationProvider.addEffect(effectMap[0]);
      }

      int modeValue = BadgeLoaderHelper.parseAnimationMode(message.mode);
      animationProvider.setAnimationMode(animationMap[modeValue]);

      try {
        int speedDialValue = Speed.getIntValue(message.speed);
        speedDialProvider.setDialValue(speedDialValue);
      } catch (e) {
        speedDialProvider.setDialValue(1);
      }

      ToastUtils().showToast(
          "${l10n.editingBadge}: ${badgeFilename.substring(0, badgeFilename.length - 5)}");
    } catch (e, st) {
      debugPrint("Failed to load badge data: $e\n$st");
      ToastUtils().showToast(l10n.failedToLoadBadgeData);
    }
  }

  void _setPortraitOrientation() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  Future<void> _startImageCaching() async {
    if (!inlineImageProvider.isCacheInitialized) {
      await inlineImageProvider.generateImageCache();
      setState(() {
        inlineImageProvider.isCacheInitialized = true;
      });
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _textFxRefreshTimer?.cancel();
    _vectorScrollController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    inlineImageController.removeListener(handleTextChange);
    inlineImageController.removeListener(_debouncedSavePreferences);
    animationProvider.removeListener(_debouncedSavePreferences);
    speedDialProvider.removeListener(_debouncedSavePreferences);
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      if (inlineImageController.text.trim().isEmpty &&
          _cachedText.trim().isNotEmpty) {
        inlineImageController.text = _cachedText;
      }
      if (!animationProvider.isCustomFxActive) {
        animationProvider.badgeAnimation(
          inlineImageController.text,
          _converters,
          animationProvider.isEffectActive(InvertLEDEffect()),
        );
      }
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.paused) {
      _cachedText = inlineImageController.text;
      animationProvider.stopAnimation();
    } else if (state == AppLifecycleState.inactive) {
      animationProvider.stopAnimation();
    }
  }

  Future<void> _handleGifSelected(String assetPath) async {
    if (_selectedGifPath == assetPath && animationProvider.isGifActive) {
      animationProvider.stopAllAnimations();
      animationProvider.badgeAnimation(
        inlineImageController.text,
        _converters,
        animationProvider.isEffectActive(InvertLEDEffect()),
      );
      setState(() => _selectedGifPath = null);
      return;
    }
    if (inlineImageController.text.trim().isNotEmpty) {
      final shouldSwitch = await showSpecialAnimationDialog(
        context,
        inlineImageController.text.trim(),
      );
      if (shouldSwitch != true) return;
      if (!mounted) return;
      inlineImageController.clear();
    }
    try {
      final ByteData bytes = await rootBundle.load(assetPath);
      final frames = imageUtils.decodeGifFramesToBool(
        bytes.buffer.asUint8List(),
      );
      if (frames.isEmpty) return;
      animationProvider.playGif(frames);
      setState(() => _selectedGifPath = assetPath);
    } catch (e) {
      debugPrint('Failed to load GIF: $assetPath -> $e');
    }
  }

  Future<void> _handleCustomFxSelected(CustomFx fx) async {
    // Tap on the active tile: toggle it off.
    if (_selectedFxId == fx.id && animationProvider.isCustomFxActive) {
      animationProvider.stopAllAnimations();
      animationProvider.badgeAnimation(
        inlineImageController.text,
        _converters,
        animationProvider.isEffectActive(InvertLEDEffect()),
      );
      setState(() => _selectedFxId = null);
      unawaited(_updateTextWarning());
      return;
    }
    final String typed = inlineImageController.text;
    // Text-based effects CONSUME whatever text is typed (clamped to their
    // pixel budget) - never ask to leave it behind and never clear it.
    // All other effects replace the text behind explicit confirmation
    // (same as GIFs / presets).
    if (typed.trim().isNotEmpty && !fx.text) {
      final shouldSwitch = await showSpecialAnimationDialog(
        context,
        typed.trim(),
      );
      if (shouldSwitch != true) return;
      if (!mounted) return;
      inlineImageController.clear();
    }
    try {
      // Expand FIRST: it also installs the live glyph registry (selected
      // font + clipart) main-side, so the crop info below measures what
      // the effect will really draw - real px, no character estimates.
      final String? expanded =
          fx.text ? await EmojiTextResolver.expand(typed) : null;
      final GeneratedCustomFx generated =
          await generateCustomFx(fx, text: expanded);
      if (!mounted) return;
      animationProvider.playCustomFx(
        id: fx.id,
        generated: generated,
        previewIntervalMs: customFxPreviewIntervalMs(fx.defaultSpeed),
        manualIntervalMs:
            customFxPreviewIntervalMs(speedDialProvider.getOuterValue()),
      );
      setState(() => _selectedFxId = fx.id);
      // raw text, NOT `expanded`: _updateTextWarning expands itself and
      // must see what the user actually typed (expand() is idempotent but
      // double-expansion is wasted work and muddies the contract).
      unawaited(_updateTextWarning(fx.text ? typed : null));
    } catch (e) {
      debugPrint('Failed to load custom FX: ${fx.id} -> $e');
    }
  }

  /// Debounced: re-renders the active text-based effect with the freshly
  /// typed text, keeping the selection (and the top preview) alive.
  /// F3 live text-overflow warning - replaces toasts (user 2026-12-17).
  /// Recomputes [textCropInfo] for the SELECTED [TEXT] effect against the
  /// live glyph registry and drives the red symbol + popup on the input
  /// bar. Shares the preview's trigger: called from [handleTextChange]
  /// (the same listener that re-renders the preview), on effect
  /// selection/deselection and on font switches.
  Future<void> _updateTextWarning([String? rawText]) async {
    final int seq = ++_textOverflowSeq;
    final CustomFx? fx = _selectedFxId == null
        ? null
        : customFxById(_selectedFxId!);
    String? msg;
    if (fx != null && fx.text && animationProvider.isCustomFxActive) {
      final String raw = rawText ?? inlineImageController.text;
      if (raw.trim().isNotEmpty) {
        try {
          final String expanded = await EmojiTextResolver.expand(raw);
          final (int, int, String)? crop =
              textCropInfo(fx.id, expanded);
          if (crop != null) {
            msg = l10n.customFxTextCropped(crop.$1.toString(),
                crop.$2.toString(), fx.name, crop.$3);
          }
        } catch (_) {
          msg = null; // never warn on a measurement hiccup
        }
      }
    }
    if (!mounted || seq != _textOverflowSeq) return;
    if (msg != _textOverflowMsg) {
      setState(() => _textOverflowMsg = msg);
    }
  }

  void _scheduleTextFxRefresh(String text) {
    _textFxRefreshTimer?.cancel();
    final int seq = ++_textFxRefreshSeq;
    _textFxRefreshTimer = Timer(const Duration(milliseconds: 400), () async {
      if (!mounted || seq != _textFxRefreshSeq) return;
      final String? activeId = _selectedFxId;
      final CustomFx? fx = activeId == null ? null : customFxById(activeId);
      if (fx == null || !fx.text || !animationProvider.isCustomFxActive) {
        return;
      }
      try {
        final GeneratedCustomFx generated = await generateCustomFx(fx,
            text: await EmojiTextResolver.expand(text));
        if (!mounted || seq != _textFxRefreshSeq) return;
        animationProvider.playCustomFx(
          id: fx.id,
          generated: generated,
          previewIntervalMs: customFxPreviewIntervalMs(fx.defaultSpeed),
          manualIntervalMs:
              customFxPreviewIntervalMs(speedDialProvider.getOuterValue()),
        );
        setState(() {});
      } catch (e) {
        debugPrint('Failed to refresh custom FX text: ${fx.id} -> $e');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    InlineImageProvider inlineImageProvider =
        Provider.of<InlineImageProvider>(context);

    return ValueListenableBuilder<Locale?>(
      valueListenable: appLocale,
      builder: (context, _, __) {
        return DefaultTabController(
          length: 5,
          child: CommonScaffold(
            index: 0,
            title: l10n.appTitle,
            scaffoldKey: const Key(homeScreenTitleKey),
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, layoutConstraints) {
                  // Branch on the UN-keyboarded height: on Android the
                  // soft keyboard squeezes the body below 650, which
                  // used to flip this branch -> rebuild the tab subtree
                  // -> destroy the search TextField's element -> the
                  // keyboard closed the instant it opened. Adding the
                  // bottom view-inset back restores the idle height, so
                  // the choice only reacts to real window changes.
                  final double keyboard =
                      MediaQuery.viewInsetsOf(context).bottom;
                  final bool isHeightConstrained =
                      layoutConstraints.maxHeight + keyboard < 650;

                  final badgePreview = Center(
                    child: ConstrainedBox(
                      constraints:
                          const BoxConstraints(maxWidth: _badgePreviewMaxWidth),
                      child: const AnimationBadge(),
                    ),
                  );
                  final textField = BadgeTextInputField(
                    key: _textFieldKey,
                    controller: inlineImageController,
                    onPrefixToggle: () {
                      setState(() {
                        isPrefixIconClicked = !isPrefixIconClicked;
                      });
                    },
                    onFontChanged: () {
                      unawaited(_updateTextWarning());
                      if (animationProvider.isCustomFxActive) {
                        // A RUNNING [T] effect must re-render in the new
                        // font (used to early-return -> nothing happened),
                        // AND the stock source grid must follow too or a
                        // later mode switch shows the old-font render.
                        _scheduleTextFxRefresh(inlineImageController.text);
                        animationProvider.primeNewGrid(
                            inlineImageController.text,
                            _converters,
                            animationProvider
                                .isEffectActive(InvertLEDEffect()));
                        return;
                      }
                      animationProvider.badgeAnimation(
                        inlineImageController.text,
                        _converters,
                        animationProvider.isEffectActive(InvertLEDEffect()),
                      );
                    },
                    overflowMessage: _textOverflowMsg,
                  );
                  final clipartPicker = AnimatedSize(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                    child: Visibility(
                      visible: isPrefixIconClicked,
                      child: Container(
                        height: isPrefixIconClicked ? 225.h : 0,
                        decoration: BoxDecoration(
                          borderRadius:
                              BorderRadius.circular(AppRadius.medium.r),
                          color: colorSurfaceMuted,
                        ),
                        margin: EdgeInsets.symmetric(
                            horizontal: 15.w, vertical: 8.h),
                        padding: EdgeInsets.symmetric(
                            vertical: 10.h, horizontal: 10.w),
                        child: Scrollbar(
                          controller: _vectorScrollController,
                          thumbVisibility: true,
                          trackVisibility: true,
                          thickness: 4.0,
                          radius: const Radius.circular(AppRadius.medium),
                          child: VectorGridView(
                              controller: _vectorScrollController),
                        ),
                      ),
                    ),
                  );
                  final tabBar = BadgeControlTabBar(
                    controller: _tabController,
                  );
                  final dialTabView = BadgeControlTabView(
                    controller: _tabController,
                    onDialInteracting: (interacting) {
                      setState(() {
                        isDialInteracting = interacting;
                      });
                    },
                    onGifSelected: _handleGifSelected,
                    selectedGifPath: _selectedGifPath,
                    onFxSelected: _handleCustomFxSelected,
                    selectedFxId: _selectedFxId,
                  );
                  Widget actionButton({
                    required String label,
                    required bool primary,
                    required Future<void> Function() onTap,
                  }) {
                    final double height = math.min(50.h, 54.0);
                    return SizedBox(
                      height: height,
                      child: FilledButton.tonal(
                        onPressed: onTap,
                        style: FilledButton.styleFrom(
                          backgroundColor: colorSurfaceMuted,
                          foregroundColor: colorTextStrong,
                          elevation: 0,
                          textStyle: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.medium.r),
                          ),
                        ),
                        child: Text(label),
                      ),
                    );
                  }

                  final actionButtons = Consumer<AnimationBadgeProvider>(
                      builder: (context, animationProvider, _) {
                    final isSpecial =
                        animationProvider.isSpecialAnimationSelected() ||
                            animationProvider.isGifActive;
                    final device = animationProvider.ngDevice;

                    final scanProvider = context.watch<BadgeScanProvider>();
                    final isStreamingFeatureEnabled =
                        scanProvider.isStreamingEnabled;

                    Future<void> sendNgCmd(List<int> cmd, String msg) async {
                      if (device == null) return;
                      try {
                        final state =
                            NgCommandState(device: device, command: cmd);
                        final res = await state.process();
                        // NormalBleState folds failures into a failed
                        // CompletedState instead of returning null, so a
                        // bare `res != null` logged success even when the
                        // command was rejected by the badge.
                        if (res is CompletedState && res.isSuccess) {
                          debugPrint(msg);
                        } else if (res is CompletedState) {
                          ToastUtils().showErrorToast(res.message);
                        }
                      } catch (e) {
                        ToastUtils().showErrorToast(
                            e.toString().replaceAll("Exception: ", ""));
                      }
                    }

                    if (animationProvider.isNgConnected && device != null) {
                      return Card(
                          elevation: 8,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14.r)),
                          color: Colors.white,
                          child: Padding(
                            padding: EdgeInsets.all(12.w),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isStreamingFeatureEnabled)
                                  Card(
                                    color: animationProvider.isStreaming
                                        ? colorPrimary.withOpacity(0.05)
                                        : Colors.grey[100],
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(10.r)),
                                    child: SwitchListTile(
                                      secondary: Icon(
                                        animationProvider.isStreaming
                                            ? Icons.live_tv
                                            : Icons.tv_off,
                                        color: animationProvider.isStreaming
                                            ? colorPrimary
                                            : mdGrey400,
                                      ),
                                      title: Text(
                                        l10n.liveMirroring,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13),
                                      ),
                                      subtitle: Text(
                                        l10n.liveMirroringSubtitle,
                                        style: const TextStyle(fontSize: 10),
                                      ),
                                      value: animationProvider.isStreaming,
                                      activeColor: colorPrimary,
                                      onChanged: (bool value) async {
                                        if (value) {
                                          await animationProvider
                                              .startLiveStreaming();
                                        } else {
                                          await animationProvider
                                              .stopLiveStreaming();
                                        }
                                      },
                                    ),
                                  ),
                                SizedBox(height: 8.h),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            style: IconButton.styleFrom(
                                              backgroundColor: Colors.red[400],
                                              foregroundColor: Colors.white,
                                              padding: EdgeInsets.all(12.w),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          12.r)),
                                            ),
                                            onPressed: () async {
                                              await animationProvider
                                                  .stopLiveStreaming();
                                              await sendNgCmd(
                                                  NgCommand.powerOff(),
                                                  "Power Off sent");
                                              animationProvider
                                                  .setNgConnected(false);
                                              await UniversalBle.disconnect(
                                                  device.deviceId);
                                            },
                                            icon: const Icon(
                                                Icons.power_settings_new),
                                          ),
                                          SizedBox(height: 4.h),
                                          Text(
                                            textAlign: TextAlign.center,
                                            l10n.powerOff,
                                            style: TextStyle(
                                                fontSize: 11.sp,
                                                fontWeight: FontWeight.w500,
                                                color: Colors.red[400]),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(width: 8.w),
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            style: IconButton.styleFrom(
                                              backgroundColor: mdGrey400,
                                              foregroundColor: Colors.black,
                                              padding: EdgeInsets.all(12.w),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          12.r)),
                                            ),
                                            onPressed: () async {
                                              await animationProvider
                                                  .stopLiveStreaming();
                                              animationProvider
                                                  .setNgConnected(false);
                                              await UniversalBle.disconnect(
                                                  device.deviceId);
                                              ToastUtils()
                                                  .showToast(l10n.disconnected);
                                            },
                                            icon: const Icon(
                                                Icons.bluetooth_disabled),
                                          ),
                                          SizedBox(height: 4.h),
                                          Text(
                                            textAlign: TextAlign.center,
                                            l10n.disconnect,
                                            style: TextStyle(
                                                fontSize: 11.sp,
                                                fontWeight: FontWeight.w500,
                                                color: Colors.black87),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(width: 8.w),
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            style: IconButton.styleFrom(
                                              foregroundColor:
                                                  animationProvider.isStreaming
                                                      ? Colors.red
                                                      : colorAccent,
                                              padding: EdgeInsets.all(12.w),
                                              side: BorderSide(
                                                color: animationProvider
                                                        .isStreaming
                                                    ? Colors.red
                                                    : colorAccent,
                                                width: 1.5.w,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          12.r)),
                                            ),
                                            onPressed: () =>
                                                _showMoreOptionsBottomSheet(
                                                    context, device, sendNgCmd),
                                            icon: const Icon(Icons
                                                .drive_file_rename_outline),
                                          ),
                                          SizedBox(height: 4.h),
                                          Text(
                                            textAlign: TextAlign.center,
                                            l10n.renameBadge,
                                            style: TextStyle(
                                              fontSize: 11.sp,
                                              fontWeight: FontWeight.w500,
                                              color:
                                                  animationProvider.isStreaming
                                                      ? Colors.red
                                                      : colorAccent,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(height: 8.h),
                                StatefulBuilder(
                                  builder: (context, setSliderState) {
                                    return Row(
                                      children: [
                                        SizedBox(width: 8.w),
                                        Icon(Icons.wb_sunny,
                                            color: colorPrimary, size: 18.sp),
                                        SizedBox(width: 8.w),
                                        Expanded(
                                          child: Slider(
                                            value: animationProvider
                                                .ngBrightness
                                                .toDouble(),
                                            min: 0,
                                            max: 3,
                                            divisions: 3,
                                            activeColor: colorPrimary,
                                            onChanged: (double newValue) {
                                              setSliderState(() {
                                                animationProvider
                                                    .setNgBrightness(
                                                        newValue.toInt());
                                              });
                                            },
                                            onChangeEnd: (double finalValue) =>
                                                sendNgCmd(
                                                    NgCommand.setBrightness(
                                                        finalValue.toInt()),
                                                    "Brightness updated"),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                          ));
                    }

                    return Row(
                      children: [
                        if (!isSpecial) ...[
                          Expanded(
                            child: actionButton(
                              label: l10n.save,
                              primary: false,
                              onTap: _handleSave,
                            ),
                          ),
                          SizedBox(width: 24.w),
                        ],
                        Expanded(
                          child: actionButton(
                            label: l10n.transferButton,
                            primary: true,
                            onTap: () async {
                              final prefs =
                                  await SharedPreferences.getInstance();
                              final isUsbEnabled =
                                  prefs.getBool('usb_transfer_enabled') ??
                                      false;

                              if (!context.mounted) return;

                              if (isUsbEnabled) {
                                _showTransferBottomSheet(context);
                              } else {
                                final finalState = await _showBleTransferDialog(
                                    context, inlineImageProvider);
                                if (finalState != null &&
                                    finalState.isSuccess &&
                                    finalState.isNextGen) {
                                  animationProvider.setNgConnected(true,
                                      manager: badgeData.deviceManager,
                                      device: badgeData
                                          .deviceManager?.connectedDevice);
                                }
                              }
                            },
                          ),
                        ),
                      ],
                    );
                  });

                  final buttonBar = Padding(
                    padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 12.h),
                    child: actionButtons,
                  );

                  // The fill layout (tab view expands into every spare
                  // pixel) needs room - gate it on HEIGHT, not on the
                  // phone width check: wide desktop windows with
                  // height >= 650 used to fall into the scroll branch
                  // below, which pins the tab box to 240..380px and
                  // leaves the rest of the window dead.
                  if (!isHeightConstrained) {
                    return Column(
                      children: [
                        badgePreview,
                        textField,
                        clipartPicker,
                        tabBar,
                        Expanded(child: dialTabView),
                        buttonBar,
                      ],
                    );
                  }

                  return Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          physics: isDialInteracting
                              ? const NeverScrollableScrollPhysics()
                              : const AlwaysScrollableScrollPhysics(),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              badgePreview,
                              textField,
                              clipartPicker,
                              tabBar,
                              SizedBox(
                                height: (ScreenUtil().screenHeight * 0.33)
                                    .clamp(240.0, 380.0),
                                child: dialTabView,
                              ),
                            ],
                          ),
                        ),
                      ),
                      buttonBar,
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleSave() async {
    final l10n = GetIt.instance.get<LocalizationService>().l10n;
    if (inlineImageController.text.trim().isEmpty) {
      ToastUtils().showToast(l10n.pleaseEnterMessage);
      return;
    }

    if (widget.savedBadgeFilename != null) {
      SavedBadgeProvider savedBadgeProvider = SavedBadgeProvider();
      String baseFilename = widget.savedBadgeFilename!;
      if (baseFilename.endsWith('.json')) {
        baseFilename = baseFilename.substring(0, baseFilename.length - 5);
      }

      await savedBadgeProvider.updateBadgeData(
        baseFilename,
        inlineImageController.text,
        animationProvider.isEffectActive(FlashEffect()),
        animationProvider.isEffectActive(MarqueeEffect()),
        animationProvider.isEffectActive(InvertLEDEffect()),
        speedDialProvider.getOuterValue(),
        animationProvider.getAnimationIndex() ?? 1,
      );

      ToastUtils().showToast(l10n.badgeUpdatedSuccessfully);
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/savedBadge',
        (route) => false,
      );
    } else {
      showDialog(
        context: context,
        builder: (context) {
          return SaveBadgeDialog(
            speed: speedDialProvider,
            animationProvider: animationProvider,
            textController: inlineImageController,
            isInverse: animationProvider.isEffectActive(InvertLEDEffect()),
          );
        },
      );
    }
  }

  Future<CompletedState?> _showBleTransferDialog(
      BuildContext context, InlineImageProvider inlineImageProvider) async {
    final bleDialogController = GetIt.instance<BleDialogController>();
    final l10n = GetIt.instance.get<LocalizationService>().l10n;
    bleDialogController.update(
        BleDialogStatus.searching, l10n.searchingDeviceBLE);

    // The dialog can already be dismissed when an error surfaces (Cancel was
    // pressed, or the OK button raced us), so remember its life instead of
    // blindly popping whatever is on top after the delay.
    bool dialogOpen = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return ValueListenableBuilder<BleDialogStatus>(
          valueListenable: bleDialogController.status,
          builder: (context, status, _) {
            return ValueListenableBuilder<double>(
              valueListenable: bleDialogController.progress,
              builder: (context, progress, _) {
                return ValueListenableBuilder<String>(
                  valueListenable: bleDialogController.message,
                  builder: (context, message, _) {
                    return BleProgressDialog(
                      status: status,
                      progress: progress,
                      message: message,
                    );
                  },
                );
              },
            );
          },
        );
      },
    ).whenComplete(() => dialogOpen = false);

    try {
      return await animationProvider.handleAnimationTransfer(
        badgeData: badgeData,
        inlineImageProvider: inlineImageProvider,
        speedDialProvider: speedDialProvider,
        flash: animationProvider.isEffectActive(FlashEffect()),
        marquee: animationProvider.isEffectActive(MarqueeEffect()),
        invert: animationProvider.isEffectActive(InvertLEDEffect()),
        context: context,
      );
    } catch (error) {
      bleDialogController.update(
        BleDialogStatus.error,
        l10n.unknownError,
      );
      await Future.delayed(const Duration(milliseconds: 2000));
      if (context.mounted && dialogOpen) {
        Navigator.of(context).pop();
      }
    }
    return null;
  }

  Future<void> _sendViaUsb(UsbTransferProvider usbProvider) async {
    final l10n = GetIt.instance.get<LocalizationService>().l10n;
    final int aniIndex = animationProvider.getAnimationIndex() ?? 0;

    List<int>? generatedData;
    if (animationProvider.isGifActive ||
        animationProvider.isCustomFxActive ||
        aniIndex >= 9) {
      generatedData = await animationProvider.generateAnimationUsbPayload(
        badgeData,
        speedDialProvider.getOuterValue(),
      );
      if (generatedData == null || generatedData.isEmpty) {
        ToastUtils().showErrorToast(l10n.couldNotGenerateAnimationData);
        return;
      }
    } else {
      generatedData = await animationProvider.generateLegacyPayload(
        text: inlineImageController.text,
        flash: animationProvider.isEffectActive(FlashEffect()),
        marquee: animationProvider.isEffectActive(MarqueeEffect()),
        invert: animationProvider.isEffectActive(InvertLEDEffect()),
        speed: speedDialProvider.getOuterValue(),
        badgeData: badgeData,
      );
      if (generatedData == null || generatedData.isEmpty) {
        ToastUtils().showErrorToast(l10n.pleaseEnterMessage);
        return;
      }
    }

    try {
      ToastUtils().showToast(l10n.searchingUsbBadge);
      bool connected = false;
      const int maxAttempts = 40;
      for (int attempt = 0; attempt < maxAttempts; attempt++) {
        connected = await usbProvider.connectHid(silent: true);
        if (connected) break;
        if (attempt < maxAttempts - 1) {
          await Future.delayed(const Duration(milliseconds: 300));
        }
      }

      if (!connected) {
        ToastUtils().showErrorToast(l10n.noUsbBadgeFound);
        return;
      }

      final success = await usbProvider.writeBytes(generatedData, silent: true);
      if (success) {
        ToastUtils().showToast(l10n.usbTransferSuccess);
      } else {
        ToastUtils().showErrorToast(l10n.usbTransferFailed);
      }
    } catch (e) {
      debugPrint("Error USB: $e");
      ToastUtils().showErrorToast(l10n.usbTransferError);
    }
  }

  void _showTransferBottomSheet(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.large.r)),
      ),
      builder: (bottomSheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.only(
                top: 20.h,
                bottom:
                    MediaQuery.of(bottomSheetContext).viewInsets.bottom + 20.h,
                left: 16.w,
                right: 16.w,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40.w,
                    height: 4.h,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(AppRadius.small.r),
                    ),
                  ),
                  SizedBox(height: 16.h),
                  Text(
                    "Choose Transfer Method",
                    style: TextStyle(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  SizedBox(height: 20.h),
                  Consumer<UsbTransferProvider>(
                    builder: (context, usbProvider, _) {
                      Widget option({
                        required String label,
                        required IconData icon,
                        required Color color,
                        required Future<void> Function() onTap,
                      }) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: onTap,
                              child: Container(
                                width: 56.w,
                                height: 56.w,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: color.withOpacity(0.1),
                                  border: Border.all(color: color, width: 2),
                                ),
                                child: Icon(icon, size: 24.w, color: color),
                              ),
                            ),
                            SizedBox(height: 6.h),
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 12.sp,
                                fontWeight: FontWeight.w600,
                                color: Colors.black87,
                              ),
                            ),
                          ],
                        );
                      }

                      final bool supportsUsb = Platform.isAndroid ||
                          Platform.isWindows ||
                          Platform.isLinux ||
                          Platform.isMacOS;

                      return Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 24.w,
                        runSpacing: 16.h,
                        children: [
                          option(
                            label: "Bluetooth",
                            icon: Icons.bluetooth,
                            color: colorAccent,
                            onTap: () async {
                              Navigator.pop(bottomSheetContext);
                              _showBleTransferDialog(
                                  context, inlineImageProvider);
                            },
                          ),
                          if (supportsUsb)
                            option(
                              label: "USB HID",
                              icon: Icons.usb,
                              color: colorAccent,
                              onTap: () async {
                                Navigator.pop(bottomSheetContext);
                                await _sendViaUsb(usbProvider);
                              },
                            ),
                        ],
                      );
                    },
                  ),
                  SizedBox(height: 8.h),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _debouncedSavePreferences() {
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      savePreferences();
    });
  }

  void _showMoreOptionsBottomSheet(BuildContext context, BleDevice device,
      Function(List<int>, String) sendCmd) {
    final animProvider =
        Provider.of<AnimationBadgeProvider>(context, listen: false);
    final badgeScanProvider =
        Provider.of<BadgeScanProvider>(context, listen: false);
    final TextEditingController nameController =
        TextEditingController(text: animProvider.ngDeviceName);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16.r))),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 16.w,
              right: 16.w,
              top: 16.h),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.renameBadge,
                  style:
                      TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold)),
              SizedBox(height: 16.h),
              Text.rich(
                TextSpan(
                  text: l10n.currentName,
                  style: TextStyle(fontSize: 11.sp, color: Colors.black),
                  children: [
                    TextSpan(
                      text: animProvider.ngDeviceName,
                      style: TextStyle(
                          fontSize: 11.sp,
                          color: Colors.red,
                          fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 16.h),
              TextField(
                controller: nameController,
                maxLength: 20,
                decoration: InputDecoration(
                  labelText: l10n.renameBadge,
                ),
              ),
              SizedBox(height: 24.h),
              Center(
                child: SizedBox(
                  width: MediaQuery.of(context).size.width * 0.7,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                        backgroundColor: colorPrimary,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: 10.h),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8.r))),
                    onPressed: () async {
                      final newName = nameController.text.trim();
                      FocusScope.of(context).unfocus();

                      showDialog(
                        context: context,
                        barrierDismissible: false,
                        builder: (BuildContext dialogContext) {
                          return PopScope(
                            canPop: false,
                            child: AlertDialog(
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10.r)),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: EdgeInsets.all(4.w),
                                    child: SizedBox(
                                      width: 40.w,
                                      height: 40.w,
                                      child: CircularProgressIndicator(
                                        color: colorPrimary,
                                        strokeWidth: 3.5.w,
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: 20.h),
                                  Text(
                                    l10n.savingAndRebooting,
                                    style: TextStyle(
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );

                      try {
                        if (newName.isNotEmpty &&
                            newName != animProvider.ngDeviceName) {
                          await sendCmd(
                              NgCommand.setBleName(newName), l10n.nameApplied);
                          animProvider.setNgDeviceName(newName);

                          await sendCmd(NgCommand.saveCfg(), l10n.savedToFlash);
                          await sendCmd(NgCommand.powerOff(), l10n.turnOff);
                          await UniversalBle.disconnect(device.deviceId);

                          badgeScanProvider.addBadgeName(newName);

                          animProvider.setNgConnected(false);
                        }
                      } catch (e) {
                        debugPrint("Error during save sequence: $e");
                      } finally {
                        if (context.mounted) {
                          Navigator.of(context, rootNavigator: true).pop();
                          Navigator.pop(context);
                        }
                      }
                    },
                    icon: const Icon(Icons.save),
                    label: Text(l10n.saveFlashAndReboot),
                  ),
                ),
              ),
              SizedBox(height: 24.h),
            ],
          ),
        );
      },
    );
  }

  void handleTextChange() {
    // A selected text-based custom effect stays selected while its text
    // changes - it *is* the consumer of the typed text. Crucially, NOTHING
    // below may call `badgeAnimation(non-empty)` in that state: it would
    // `clearCustomFx()` and kill the effect the refresh is about to
    // regenerate.
    final currentText = inlineImageController.text;
    final String? activeId = _selectedFxId;
    final CustomFx? activeFx =
        activeId == null ? null : customFxById(activeId);
    final bool keepTextFx = activeFx != null &&
        activeFx.text &&
        animationProvider.isCustomFxActive;

    // Live warning follows the SAME text-change trigger (fires even when
    // no [T] effect is active - the symbol must clear itself).
    unawaited(_updateTextWarning(currentText));

    if (keepTextFx && currentText != previousText) {
      _scheduleTextFxRefresh(currentText);
      // Also prime the stock SOURCE grid: the mode switch reveals it
      // verbatim, and badgeAnimation() can't run here (it would clear
      // the very effect we just scheduled).
      animationProvider.primeNewGrid(currentText, _converters,
          animationProvider.isEffectActive(InvertLEDEffect()));
    }

    if (animationProvider.isStreaming) {
      if (!keepTextFx) {
        animationProvider.badgeAnimation(
          inlineImageController.text,
          _converters,
          animationProvider.isEffectActive(InvertLEDEffect()),
        );
      }
      setState(() {});
      return;
    }

    if (animationProvider.isNgConnected) {
      _debounceTimer?.cancel();
      _debounceTimer = Timer(const Duration(milliseconds: 500), () async {
        await animationProvider.sendDirectLegacyUpdate(
          text: inlineImageController.text,
          badgeData: badgeData,
          flash: animationProvider.isEffectActive(FlashEffect()),
          marquee: animationProvider.isEffectActive(MarqueeEffect()),
          invert: animationProvider.isEffectActive(InvertLEDEffect()),
          speed: speedDialProvider.getOuterValue(),
        );
      });
    }

    if (currentText != previousText) {
      if (currentText.isNotEmpty && _selectedGifPath != null) {
        _selectedGifPath = null;
      }
      if (currentText.isNotEmpty && _selectedFxId != null && !keepTextFx) {
        _selectedFxId = null;
      }
      if (animationProvider.isSpecialAnimationSelected() &&
          currentText.isNotEmpty &&
          !keepTextFx) {
        animationProvider.resetToTextAnimation();
      }
      final selection = inlineImageController.selection;
      if (previousText.length > currentText.length) {
        final deletionIndex = selection.baseOffset;
        final regex = RegExp(r'<<\d+>>');
        final matches = regex.allMatches(previousText);

        bool placeholderDeleted = false;
        for (final match in matches) {
          if (deletionIndex > match.start && deletionIndex < match.end) {
            inlineImageController.text =
                previousText.replaceRange(match.start, match.end, '');
            inlineImageController.selection =
                TextSelection.collapsed(offset: match.start);
            placeholderDeleted = true;
            break;
          }
        }
        if (!placeholderDeleted) {
          previousText = inlineImageController.text;
        }
      } else {
        previousText = currentText;
      }

      if (!keepTextFx) {
        animationProvider.badgeAnimation(
          inlineImageController.text,
          _converters,
          animationProvider.isEffectActive(InvertLEDEffect()),
        );
      }

      setState(() {});
    }
  }

  @override
  bool get wantKeepAlive => true;
}
