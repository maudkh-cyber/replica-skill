import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/studio/private_video_export.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('maker_stars/private_video_test');
  const account = 'a0000000-0000-4000-8000-000000000001';
  late Directory root;
  late File video;
  late File audio;
  late bool active;
  late int calls;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('ms_video_test_');
    video = await File('${root.path}/input.mp4').writeAsBytes([1, 2]);
    audio = await File('${root.path}/input.m4a').writeAsBytes([3, 4]);
    active = true;
    calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        calls++;
        if (call.method == 'export') {
          final args = call.arguments as Map;
          expect(args['account'], account);
          expect(args.keys, unorderedEquals(['account', 'job']));
          final dir = Directory('${root.path}/maker_stars_video/$account/${args['job']}');
          expect(await File('${dir.path}/video.mp4').readAsBytes(), [1, 2]);
          expect(await File('${dir.path}/audio.m4a').readAsBytes(), [3, 4]);
          await File('${dir.path}/clip.mp4').writeAsBytes([5]);
          return 'clip.mp4';
        }
        return true;
      });
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null);
    await root.delete(recursive: true);
  });
  PrivateVideoExport service({bool enabled = true, String userId = account}) =>
      PrivateVideoExport(userId: userId, isCurrentUser: () => active,
        channel: channel, tempProvider: () async => root, enabled: enabled);

  test('disabled or invalid account never invokes native export', () async {
    await expectLater(service(enabled: false).export(video: video, audio: audio),
      throwsStateError);
    await expectLater(service(userId: '../other').export(video: video, audio: audio),
      throwsStateError);
    expect(calls, 0);
  });
  test('inactive session refuses export', () async {
    active = false;
    await expectLater(service().export(video: video, audio: audio), throwsStateError);
    expect(calls, 0);
  });
  test('mock bridge receives IDs only and original files are preserved', () async {
    final clip = await service().export(video: video, audio: audio);
    expect(await clip.readAsBytes(), [5]);
    expect(await video.readAsBytes(), [1, 2]);
    expect(await audio.readAsBytes(), [3, 4]);
    expect(await clip.parent.list().length, 1);
    expect(calls, 1);
  });
}
