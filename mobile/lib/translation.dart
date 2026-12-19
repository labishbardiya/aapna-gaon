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

  static final _identifier = RegExp(
    r'^(?:AB?[+-]|[BO][+-]|AG-[0-9]+)$',
    caseSensitive: false,
  );

  static bool needed(String text, bool hindi) {
    if (_identifier.hasMatch(text.trim())) return false;
    final devanagari = _hindi.allMatches(text).length;
    final latin = _latin.allMatches(text).length;
    return hindi ? latin > devanagari : devanagari > 0 && devanagari >= latin;
  }

  Future<String> get(String text, bool hindi) {
    if (!needed(text, hindi)) return Future.value(text);
    final key = (text, hindi);
    final cached = _entries.remove(key);
    if (cached != null) return _entries[key] = cached;
    if (_entries.length >= 256) _entries.remove(_entries.keys.first);
    late final Future<String> request;
    request = Future.sync(() => translate(text, hindi))
        .timeout(const Duration(seconds: 90))
        .then((result) {
          if (result.trim().isEmpty) throw StateError('Empty translation');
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
final _cache = TranslationCache((text, hindi) {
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
  return model.translateText(text);
});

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
