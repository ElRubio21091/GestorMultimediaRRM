import 'media_item.dart';

/// Regla automática: al añadir [source] a mano, se añaden también [extras].
///
/// Se guarda en la BD como JSON en `tag_rules.extras_json` y en el backup como
/// parte del manifest. Los nombres van siempre normalizados (minúsculas).
class TagRule {
  const TagRule(this.source, this.extras);

  final String source;
  final List<TagEntry> extras;

  Map<String, Object?> toJson() => {
    'source': source,
    'extras': [for (final entry in extras) entry.toJson()],
  };

  static TagRule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final source = raw['source']?.toString().trim().toLowerCase() ?? '';
    if (source.isEmpty) return null;
    final rawExtras = raw['extras'];
    final extras = rawExtras is List
        ? rawExtras
              .map(TagEntry.fromJson)
              .where((e) => e.name.isNotEmpty)
              .toList()
        : <TagEntry>[];
    return TagRule(source, extras);
  }
}

/// Una etiqueta del catálogo con cuántas imágenes la usan.
class TagCatalogEntry {
  const TagCatalogEntry(this.name, this.kind, this.useCount);

  final String name;
  final TagKind kind;
  final int useCount;
}

/// Extras que debe añadir una regla, sin el origen, sin repetidos y en un
/// solo nivel (nunca se vuelven a disparar reglas de los extras).
List<TagEntry> extrasFor(TagRule? rule, String rawSource) {
  if (rule == null) return const <TagEntry>[];
  final seen = <String>{rawSource.trim().toLowerCase()};
  final result = <TagEntry>[];
  for (final extra in rule.extras) {
    if (extra.name.isEmpty || seen.contains(extra.name)) continue;
    seen.add(extra.name);
    result.add(extra);
  }
  return result;
}
