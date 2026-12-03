import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models/shikimori_anime.dart';
import '../../core/repository/unified_repository.dart';
import '../../core/services/app_services.dart';
import '../../core/utils/description.dart';
import '../../core/utils/errors.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/app_page.dart';
import '../../ui/widgets/app_refresh.dart';
import 'widgets/catalog.dart';

/// Arguments passed to [RelatedScreen] through GoRouter `extra`.
class RelatedArgs {
  const RelatedArgs({required this.items, this.title});

  final List<ShikimoriAnime> items;
  final String? title;
}

/// Full list of related releases, opened from the details rail.
class RelatedScreen extends StatefulWidget {
  const RelatedScreen({super.key, this.items, this.shikimoriId, this.title});

  final List<ShikimoriAnime>? items;
  final int? shikimoriId;
  final String? title;

  @override
  State<RelatedScreen> createState() => _RelatedScreenState();
}

class _RelatedScreenState extends State<RelatedScreen> {
  late final UnifiedRepository _repository;
  List<ShikimoriAnime> _items = const [];
  bool _loading = false;
  String? _error;
  String? _animeTitle;

  @override
  void initState() {
    super.initState();
    _repository = context.read<AppServices>().repository;
    _items = widget.items ?? const [];
    _animeTitle = widget.title;
    if (_items.isEmpty && widget.shikimoriId != null) _load();
  }

  Future<void> _load({bool refresh = false}) async {
    final id = widget.shikimoriId;
    if (id == null || id <= 0) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final anime = await _repository.getAnimeWithSources(id, refresh: refresh);
      if (!mounted) return;
      setState(() {
        _items = anime.related;
        _animeTitle ??= anime.displayTitle;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _open(ShikimoriAnime anime) {
    context.push('/anime/shikimori/${anime.id}', extra: anime);
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      onBack: _back,
      child: SkeletonRegion(
        child: SafeArea(
          bottom: false,
          child: AppRefresh(
            onRefresh: () => _load(refresh: true),
            child: RelatedCatalog(
              animeId: widget.shikimoriId,
              title: _animeTitle,
              items: _items,
              loading: _loading,
              error: _error,
              onRetry: () => _load(refresh: true),
              onOpen: _open,
              loadDescription: _loadDescription,
            ),
          ),
        ),
      ),
    );
  }

  Future<String?> _loadDescription(ShikimoriAnime anime) async {
    final details = await _repository.getShikimoriDetails(anime.id);
    final cleaned = cleanAnimeDescription(details.descriptionText);
    if (cleaned.isEmpty) return null;
    return cleaned.length > 200 ? '${cleaned.substring(0, 200)}…' : cleaned;
  }
}
