import 'package:anishka/data/repositories/anime_catalog_repository.dart';
import 'package:anishka/data/repositories/anime_details_repository.dart';
import 'package:anishka/data/repositories/anime_playback_repository.dart';

/// Complete application data contract for the composition root.
///
/// Feature view models depend on one of the smaller contracts instead of this
/// aggregate interface. The concrete repository can still be injected once
/// through [AnimeRepository] at the application boundary.
abstract interface class AnimeRepository
    implements
        AnimeCatalogRepository,
        AnimeDetailsRepository,
        AnimePlaybackRepository {}
