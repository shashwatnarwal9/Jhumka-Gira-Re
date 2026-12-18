import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';

/// FR-4.6: an item's source photo (the first one it appears in).
class ItemThumbnail extends ConsumerWidget {
  const ItemThumbnail({required this.item, this.size = 48, super.key});

  final Item item;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = item.sourcePhotoKeys.firstOrNull;
    final fallback = SizedBox.square(
      dimension: size,
      child: const Icon(Icons.diamond_outlined),
    );
    if (key == null) return fallback;
    final url = ref.watch(photoUrlProvider(key)).value;
    if (url == null) return fallback;
    final image = url.scheme == 'file'
        ? Image.file(
            File(url.toFilePath()),
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          )
        : Image.network(
            url.toString(),
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          );
    return ClipRRect(borderRadius: BorderRadius.circular(8), child: image);
  }
}
