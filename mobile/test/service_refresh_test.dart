import 'dart:async';
import 'dart:io';
import 'package:aapna_gaon/client.dart';
import 'package:aapna_gaon/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

class DelayedServices extends Client {
  DelayedServices(super.directory);
  final pending = <Completer<RowData>>[];
  final offsets = <int>[];
  @override
  Future<RowData> call(String action, [RowData fields = const {}]) {
    offsets.add(fields['offset'] as int);
    final request = Completer<RowData>();
    pending.add(request);
    return request.future;
  }
}

void main() {
  testWidgets('stale service replies and page overlaps keep the latest rows', (t) async {
    final dir = Directory.systemTemp.createTempSync();
    final client = DelayedServices(dir);
    api = client;
    hi = false;
    addTearDown(() {
      client.http.close(force: true);
      dir.deleteSync(recursive: true);
    });
    await t.pumpWidget(MaterialApp(home: Scaffold(
      body: Services(
        false, () {},
        onSelect: (_) {},
        back: () {},
        openWard: (_) {},
      ),
    )));
    final dynamic state = t.state(find.byType(Services));
    RowData row(int id) => {'id':id, 'title':'Item $id', 'detail':'Demo', 'kind':'notice'};
    final first = state.load('notice');
    state.leaveSection();
    final older = state.load('notice');
    final newest = state.load('notice');
    client.pending[2].complete({'items':List.generate(30,row)});
    await newest;
    client.pending[1].complete({'items':[row(400)]});
    client.pending[0].complete({'items':[row(500)]});
    await first;
    await older;
    expect(state.items.length,30);
    final attempt = state.load('notice',append:true);
    await state.load('notice',append:true);
    expect(client.pending.length,4);
    client.pending[3].completeError(const SocketException('offline'));
    await attempt;
    expect(state.more,true);
    final retry = state.load('notice',append:true);
    client.pending[4].complete({'items':[row(29),row(30)]});
    await retry;
    expect(client.offsets,[0,0,0,30,30]);
    expect(state.items.map((x)=>x['id']).toList(),List.generate(31,(i)=>i));
    expect(state.busy,false);
    await t.pump();
    expect(find.byIcon(Icons.refresh),findsNothing);
    final silent = state.refreshVisible();
    await state.refreshVisible();
    expect(client.pending.length,6);
    client.pending[5].complete({'items':List.generate(30,(i)=>row(i+100))});
    await t.pump();
    expect(client.offsets.last,30);
    client.pending[6].completeError(const SocketException('offline'));
    await silent;
    expect(state.items.first['id'],0);
    expect(state.items.last['id'],30);
    final recovered = state.refreshVisible();
    client.pending[7].complete({'items':[row(100)]});
    await recovered;
    expect(state.items.single['id'],100);
    await t.pumpWidget(const SizedBox());
  });
}
