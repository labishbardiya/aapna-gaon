part of 'main.dart';

// Routes such as dialogs and report forms use Navigator. These visits track
// the views that share the home scaffold and its phone/tablet navigation.
class _Visit {
  // PageStorage should retain only an offset key, never the report list.
  final serviceKey = GlobalKey<_Services>();
  final scrollKey = UniqueKey();
  final int tab;
  final String? section;
  final GlobalKey<_RollLookupState>? voterKey;
  final bool admin;
  _Visit(this.tab, {this.section})
    : admin = api.admin != null,
      voterKey = section == 'voter' ? GlobalKey<_RollLookupState>() : null;
  String? filter;
  int? area;
  bool onlyMine = false,
      popular = false,
      more = false,
      failed = false,
      newItems = false;
  String search = '';
  List items = [];
}
