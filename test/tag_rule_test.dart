import 'package:flutter_test/flutter_test.dart';
import 'package:gestor_multimedia_rrm/models/media_item.dart';
import 'package:gestor_multimedia_rrm/models/tag_rule.dart';

void main() {
  group('extrasFor', () {
    test('vaporeon añade franquicia y etiqueta normal', () {
      const rule = TagRule('vaporeon', [
        TagEntry('pokemon', TagKind.franchise),
        TagEntry('eeveelution', TagKind.normal),
      ]);

      final extras = extrasFor(rule, 'vaporeon');

      expect(extras.map((e) => e.name), ['pokemon', 'eeveelution']);
      expect(extras.map((e) => e.kind), [TagKind.franchise, TagKind.normal]);
    });

    test('excluye el origen y no repite etiquetas', () {
      const rule = TagRule('vaporeon', [
        TagEntry('vaporeon', TagKind.character),
        TagEntry('pokemon', TagKind.franchise),
        TagEntry('pokemon', TagKind.franchise),
        TagEntry('', TagKind.normal),
      ]);

      final extras = extrasFor(rule, 'VAPOREON');

      expect(extras.map((e) => e.name), ['pokemon']);
    });

    test('sin regla no añade nada', () {
      expect(extrasFor(null, 'vaporeon'), isEmpty);
    });

    test('la regla se aplica una sola vez (sin recursión)', () {
      const vaporeon = TagRule('vaporeon', [
        TagEntry('pokemon', TagKind.franchise),
      ]);
      const pokemon = TagRule('pokemon', [
        TagEntry('vaporeon', TagKind.character),
      ]);

      final first = extrasFor(vaporeon, 'vaporeon');
      final second = extrasFor(pokemon, first.first.name);

      expect(first.map((e) => e.name), ['pokemon']);
      expect(second.map((e) => e.name), ['vaporeon']);
    });
  });

  group('TagRule JSON', () {
    test('round-trip conserva nombres y tipos', () {
      const rule = TagRule('vaporeon', [
        TagEntry('pokemon', TagKind.franchise),
        TagEntry('eeveelution'),
      ]);

      final decoded = TagRule.fromJson(rule.toJson());

      expect(decoded, isNotNull);
      expect(decoded!.source, 'vaporeon');
      expect(decoded.extras.map((e) => e.name), ['pokemon', 'eeveelution']);
      expect(decoded.extras.first.kind, TagKind.franchise);
      expect(decoded.extras.last.kind, TagKind.normal);
    });
  });
}
