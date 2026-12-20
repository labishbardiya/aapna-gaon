import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

typedef _Key = (String, bool);

/// Device-only cache. Concurrent cards with identical text share one request.
class TranslationCache {
  TranslationCache(this.translate);
  final Future<String> Function(String, bool) translate;
  final _entries = <_Key, Future<String>>{};
  static final _latin = RegExp('[a-zA-Z]');
  static final _hindi = RegExp('[अ-हक़-य़]');

  // Preserve URLs, email addresses, references, blood groups and numbers.
  static const _protected =
      r'https?://\S+|www\.\S+|[\w.+-]+@[\w.-]+|\bAG-\d+|\b(?:AB?|[BO])[+-](?!\w)|\d[\d:./-]*';
  static final _boundaries = [
    RegExp('$_protected|[a-z]+|[\r\n]+', caseSensitive: false),
    RegExp('$_protected|[ऀ-ॣॱ-ॿ]+|[\r\n]+', caseSensitive: false),
  ];

  static Iterable<(int, int)> _parts(String text, bool hindi) sync* {
    var start = 0;
    final letters = hindi ? _latin : _hindi;
    for (final end in [..._boundaries[hindi ? 1 : 0].allMatches(text), null]) {
      final raw = text.substring(start, end?.start ?? text.length);
      final part = raw.trim();
      if (letters.hasMatch(part)) {
        final offset = start + raw.indexOf(part);
        yield (offset, offset + part.length);
      }
      if (end != null) start = end.end;
    }
  }

  static bool needed(String text, bool hindi) => _parts(text, hindi).isNotEmpty;

  Future<String> _translateParts(String text, bool hindi) async {
    final output = StringBuffer();
    var cursor = 0;
    for (final (start, end) in _parts(text, hindi)) {
      final part = text.substring(start, end);
      final value = (await translate(part, hindi)).trim();
      if (value.isEmpty) throw StateError('Empty translation');
      output
        ..write(text.substring(cursor, start))
        ..write(value);
      cursor = end;
    }
    return (output..write(text.substring(cursor))).toString();
  }

  Future<String> get(String text, bool hindi) {
    if (!needed(text, hindi)) return Future.value(text);
    final key = (text, hindi);
    final cached = _entries.remove(key);
    if (cached != null) return _entries[key] = cached;
    if (_entries.length >= 256) _entries.remove(_entries.keys.first);
    late final Future<String> request;
    request = _translateParts(text, hindi)
        .timeout(const Duration(minutes: 4))
        .then((result) {
          if (result == text) throw StateError('Unchanged translation');
          return result;
        })
        .catchError((Object error) {
          if (identical(_entries[key], request)) _entries.remove(key);
          return text;
        });
    return _entries[key] = request;
  }
}

final _models = <bool, OnDeviceTranslator>{};
final _cache = TranslationCache(translateOnDevice);

// Use complete phrases only. A partial match could reverse a notice's meaning.
String? civicTranslation(String text, bool hindi) {
  const phrases = {
    'स्कूल बंद रहेगा': 'School will be closed',
    'विद्यालय बंद रहेगा': 'The school will be closed',
    'पानी बंद रहेगा': 'Water supply will be interrupted',
    'पानी की आपूर्ति बंद रहेगी': 'Water supply will be suspended',
    'जलापूर्ति बंद रहेगी': 'Water supply will be unavailable',
    'बिजली बंद रहेगी': 'Power supply will be interrupted',
    'बिजली कटौती होगी': 'There will be a power cut',
  };
  const days = {'': '', 'आज ': ' today', 'कल ': ' tomorrow'};
  final normalized = text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  for (final day in days.entries) {
    for (final phrase in phrases.entries) {
      final en = phrase.value + day.value;
      final hi = day.key + phrase.key;
      final source = hindi ? en.toLowerCase() : hi;
      final target = hindi ? hi : en;
      if (normalized == source) return target;
      if (normalized == source + '.' || normalized == source + '।')
        return target + (hindi ? '।' : '.');
    }
  }
  return null;
}

Future<String> translateOnDevice(String text, bool hindi) async {
  final phrase = civicTranslation(text, hindi);
  if (phrase != null) return phrase;
  if (!Platform.isAndroid && !Platform.isIOS) return Future.value(text);
  final model = _models.putIfAbsent(
    hindi,
    () => OnDeviceTranslator(
      sourceLanguage: hindi
          ? TranslateLanguage.english
          : TranslateLanguage.hindi,
      targetLanguage: hindi
          ? TranslateLanguage.hindi
          : TranslateLanguage.english,
    ),
  );
  // ML Kit downloads missing language models and reuses them offline.
  try {
    return await model.translateText(text);
  } catch (_) {
    await Future<void>.delayed(const Duration(seconds: 2));
    return model.translateText(text);
  }
}

class PublishedText extends StatelessWidget {
  const PublishedText(
    this.text, {
    required this.hindi,
    this.prefix = "",
    this.style,
    this.maxLines,
    this.overflow,
    this.selectable = false,
    this.allowOriginal = false,
    this.cache,
    super.key,
  });
  final String text, prefix;
  final bool hindi, selectable, allowOriginal;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TranslationCache? cache;
  Widget render(String value) => selectable
      ? SelectableText(value, style: style)
      : Text(
          prefix + value,
          style: style,
          maxLines: maxLines,
          overflow: overflow,
        );
  @override
  Widget build(BuildContext context) {
    if (!TranslationCache.needed(text, hindi)) return render(text);
    final store = cache ?? _cache;
    return _Result(this, store, key: ValueKey((text, hindi)));
  }
}

class _Result extends StatefulWidget {
  const _Result(this.source, this.store, {super.key});
  final PublishedText source;
  final TranslationCache store;
  @override
  State<_Result> createState() => _ResultState();
}

class _ResultState extends State<_Result> {
  bool original = false;
  late Future<String> request = load();
  Future<String> load() =>
      widget.store.get(widget.source.text, widget.source.hindi);
  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    final text = source.text;
    final hindi = source.hindi;
    return FutureBuilder<String>(
      future: request,
      builder: (context, snapshot) {
        final value = snapshot.data ?? text;
        if (!source.allowOriginal) return source.render(value);
        final pending = snapshot.connectionState != ConnectionState.done;
        final unchanged = value == text;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            source.render(original ? text : value),
            if (pending)
              Text(
                hindi ? 'अनुवाद हो रहा है…' : 'Translating…',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              TextButton(
                onPressed: () => setState(() {
                  if (unchanged) {
                    request = load();
                  } else {
                    original = !original;
                  }
                }),
                child: Text(
                  unchanged
                      ? (hindi
                            ? 'मूल पाठ · फिर अनुवाद करें'
                            : 'Original · Retry translation')
                      : original
                      ? (hindi ? 'अनुवाद देखें' : 'Show translation')
                      : (hindi
                            ? 'मशीन अनुवाद · मूल देखें'
                            : 'Machine translation · Show original'),
                ),
              ),
          ],
        );
      },
    );
  }
}
