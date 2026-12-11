import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/studio/private_video_import.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('maker_stars/private_video_picker_test');
  const account = 'a0000000-0000-4000-8000-000000000001';
  late Directory root;
  late bool active;
  late int calls;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('ms_import_test_');
    root = Directory(await root.resolveSymbolicLinks());
    active = true;
    calls = 0;
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await root.delete(recursive: true);
  });
  PrivateVideoImport service({bool enabled = true}) => PrivateVideoImport(
    userId: account, isCurrentUser: () => active, enabled: enabled,
    channel: channel, tempProvider: () async => root);

  void mock({bool cancelled = false, bool logout = false}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        calls++;
        expect(call.method, 'pick');
        final args = call.arguments as Map;
        expect(args.keys, unorderedEquals(['account', 'job']));
        expect(args['account'], account);
        if (cancelled) return null;
        final folder = Directory(root.path + '/maker_stars_video_import/' +
            account + '/' + (args['job'] as String));
        await folder.create(recursive: true);
        await File(folder.path + '/video.mp4').writeAsBytes([1, 2, 3]);
        if (logout) active = false;
        return 'video.mp4';
      });
  }
  test('disabled import never invokes native picker', () async {
    mock();
    await expectLater(service(enabled: false).pick(), throwsStateError);
    expect(calls, 0);
  });
  test('cancelled selection returns no file', () async {
    mock(cancelled: true);
    expect(await service().pick(), isNull);
  });
  test('selected private copy is returned', () async {
    mock();
    final file = await service().pick();
    expect(await file!.readAsBytes(), [1, 2, 3]);
  });
  test('session change discards selected copy', () async {
    mock(logout: true);
    expect(await service().pick(), isNull);
    final folder = Directory(root.path + '/maker_stars_video_import/' + account);
    expect(await folder.list().isEmpty, isTrue);
  });
}
