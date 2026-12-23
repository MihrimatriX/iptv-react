final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);
const _foldFrom = 'çğıöşüâîû';
const _foldTo = 'cgiosuaiu';

/// Forgiving search key: lowercase, Turkish accents dropped (ü→u, ı→i),
/// spaces/punctuation removed so "tv 8" finds "TV8". Mirrors foldForSearch()
/// in packages/core/src/search.ts.
String foldForSearch(String text) {
  final out = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    final i = _foldFrom.indexOf(char);
    if (i >= 0) {
      out.write(_foldTo[i]);
    } else if (_letterOrDigit.hasMatch(char)) {
      // Also drops the combining dot left by 'İ'.toLowerCase().
      out.write(char);
    }
  }
  return out.toString();
}

const _sortFrom = 'çğıöşü';
const _sortTo = 'cghosu'; // ı sorts before i, so right after h

final _digits = RegExp(r'\d+');

/// Key that puts names in Turkish alphabetical order; plain comparison files
/// "Çocuk" after "Zeka" and "Kanal 10" before "Kanal 2".
String turkishSortKey(String name) {
  final lower = name
      .replaceAll('I', 'ı')
      .replaceAll('İ', 'i')
      .toLowerCase()
      .replaceAllMapped(_digits, (match) => match[0]!.padLeft(8, '0'));
  final out = StringBuffer();
  for (final char in lower.split('')) {
    final i = _sortFrom.indexOf(char);
    // '~' comes after every ASCII letter: c < cz < ç < d.
    out.write(i < 0 ? char : '${_sortTo[i]}~');
  }
  return out.toString();
}

/// Sorts [items] by [nameOf] in Turkish alphabetical order.
void sortByName<T extends Object>(
  List<T> items,
  String Function(T item) nameOf,
) {
  // Keys once per item, not once per comparison.
  final keys = Map<T, String>.identity();
  for (final item in items) {
    keys[item] = turkishSortKey(nameOf(item));
  }
  items.sort((a, b) => keys[a]!.compareTo(keys[b]!));
}

/// Folded names memoized per item: re-folding every title on each keystroke
/// made typing laggy on catalogs with tens of thousands of entries.
final _keys = Expando<String>();

List<T> searchByName<T extends Object>(
  Iterable<T> items,
  String query,
  String Function(T item) nameOf,
) {
  final needle = foldForSearch(query);
  if (needle.isEmpty) return const [];
  return [
    for (final item in items)
      if ((_keys[item] ??= foldForSearch(nameOf(item))).contains(needle)) item,
  ];
}
