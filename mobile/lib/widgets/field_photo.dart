import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../repositories/operator_repository.dart';
import '../repositories/seeded_operator_repository.dart';

class FieldPhoto extends StatefulWidget {
  const FieldPhoto({
    super.key,
    required this.path,
    required this.repository,
    this.onLoaded,
  });
  final String path;
  final OperatorRepository repository;
  final VoidCallback? onLoaded;

  @override
  State<FieldPhoto> createState() => _FieldPhotoState();
}

class _FieldPhotoState extends State<FieldPhoto> {
  ImageProvider? _image;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = widget.repository;
    setState(() {
      _failed = false;
      _image = null;
    });
    try {
      final ImageProvider image;
      if (repo is SeededOperatorRepository) {
        final bytes = await repo.readPhoto(widget.path);
        if (bytes == null) throw StateError('Missing demo photo');
        image = MemoryImage(bytes);
      } else {
        final url = await repo.getSignedPhotoUrl(widget.path);
        if (url == null) throw StateError('Photo unavailable');
        image = NetworkImage(url);
      }
      if (!mounted) return;
      var failed = false;
      await precacheImage(image, context, onError: (_, _) => failed = true);
      if (!mounted) return;
      setState(() {
        _failed = failed;
        _image = image;
      });
      if (!failed) widget.onLoaded?.call();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (_failed) {
      return OutlinedButton.icon(
        onPressed: _load,
        icon: const Icon(Icons.refresh),
        label: Text(
          s.t('Photo unavailable · Retry', 'फोटो नहीं मिली · फिर कोशिश करें'),
        ),
      );
    }
    if (_image == null) return const Center(child: CircularProgressIndicator());
    return Image(
      image: _image!,
      height: 220,
      width: double.infinity,
      fit: BoxFit.contain,
    );
  }
}
