import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/application/fitcheck_controller.dart';
import 'package:jhumka_gira_re/core/config.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/presentation/screens/confirm_inventory_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/error_text.dart';
import 'package:jhumka_gira_re/presentation/widgets/motion.dart';
import 'package:jhumka_gira_re/presentation/widgets/photo_picker.dart';

/// F4 step 1: one fitcheck photo (camera, required) and up to 5 item photos.
class FitcheckScreen extends ConsumerStatefulWidget {
  const FitcheckScreen({super.key});

  @override
  ConsumerState<FitcheckScreen> createState() => _FitcheckScreenState();
}

class _FitcheckScreenState extends ConsumerState<FitcheckScreen> {
  @override
  void initState() {
    super.initState();
    // Open the camera straight away: Start trip -> shutter -> Tag -> Start.
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeFitcheck());
  }

  Future<void> _takeFitcheck() async {
    final path = await ref.read(photoPickerProvider)(PhotoSource.camera);
    if (path != null && mounted) {
      ref.read(fitcheckControllerProvider.notifier).setFitcheckPhoto(path);
    }
  }

  Future<void> _addItemPhoto(PhotoSource source) async {
    final path = await ref.read(photoPickerProvider)(source);
    if (path == null || !mounted) return;
    final added = ref
        .read(fitcheckControllerProvider.notifier)
        .addItemPhoto(path);
    if (added case Err(:final error)) showError(context, error);
  }

  Future<void> _tag() async {
    final notifier = ref.read(fitcheckControllerProvider.notifier);
    final result = await notifier.tag();
    if (!mounted) return;
    final phase = ref.read(fitcheckControllerProvider).phase;
    if (phase == FitcheckPhase.review) {
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const ConfirmInventoryScreen(),
          ),
        ),
      );
    } else if (result case Err(:final error)) {
      showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(fitcheckControllerProvider);
    final busy = state.phase == FitcheckPhase.tagging;
    final fitcheck = state.fitcheckPhoto;
    return Scaffold(
      appBar: AppBar(title: const Text('Fitcheck')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'One photo of your outfit before you head out. We pick out the '
            'small things you could lose (jewellery, watch, glasses, keys, '
            'wallet, bag) and skip clothes and your phone.',
          ),
          const SizedBox(height: 16),
          AspectRatio(
            aspectRatio: 3 / 4,
            child: InkWell(
              onTap: busy ? null : _takeFitcheck,
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Shimmer(
                  active: busy,
                  child: fitcheck == null
                      ? const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.photo_camera, size: 48),
                              Text('Take fitcheck photo'),
                            ],
                          ),
                        )
                      : Image.file(
                          File(fitcheck),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const Center(child: Text('Fitcheck photo taken')),
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Item photos (optional, up to ${AppConfig.maxItemPhotos})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, path) in state.itemPhotos.indexed)
                InputChip(
                  avatar: const Icon(Icons.image),
                  label: Text('Item ${i + 1}'),
                  tooltip: path,
                  onDeleted: busy
                      ? null
                      : () => ref
                            .read(fitcheckControllerProvider.notifier)
                            .removeItemPhoto(i),
                ),
              ActionChip(
                avatar: const Icon(Icons.photo_camera),
                label: const Text('Camera'),
                onPressed: busy
                    ? null
                    : () => _addItemPhoto(PhotoSource.camera),
              ),
              ActionChip(
                avatar: const Icon(Icons.photo_library),
                label: const Text('Gallery'),
                onPressed: busy
                    ? null
                    : () => _addItemPhoto(PhotoSource.gallery),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: fitcheck == null || busy || state.tagged ? null : _tag,
            icon: busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome),
            label: Text(busy ? 'Tagging...' : 'Tag my items'),
          ),
        ),
      ),
    );
  }
}
