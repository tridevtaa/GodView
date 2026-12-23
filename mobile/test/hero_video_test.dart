import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/widgets/hero_home.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

// A pretend player that the "phone" can pause, freeze or break.
class _Player extends VideoPlayerPlatform {
  var events = StreamController<VideoEvent>();
  int opened = 0, plays = 0;
  bool playing = false, frozen = false;
  int at = 0;

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    events = StreamController<VideoEvent>();
    events.add(VideoEvent(eventType: VideoEventType.initialized, duration: const Duration(seconds: 100), size: const Size(16, 9)));
    return ++opened;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events.stream;
  @override
  Future<void> play(int playerId) async {
    plays++;
    playing = true;
    frozen = false;
  }

  @override
  Future<void> pause(int playerId) async => playing = false;
  @override
  Future<Duration> getPosition(int playerId) async => Duration(milliseconds: playing && !frozen ? at += 100 : at);
  @override
  Future<void> dispose(int playerId) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> seekTo(int playerId, Duration position) async {}
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();

  // The phone stops it by itself, as for a call or a locked screen.
  void stopped() {
    playing = false;
    events.add(VideoEvent(eventType: VideoEventType.isPlayingStateUpdate, isPlaying: false));
  }
}

void main() {
  late _Player player;

  Future<void> open(WidgetTester tester) async {
    player = _Player();
    VideoPlayerPlatform.instance = player;
    await tester.pumpWidget(const MaterialApp(home: HeroVideo()));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(player.playing, isTrue);
  }

  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 45; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void phone(WidgetTester tester, List<AppLifecycleState> states) => states.forEach(tester.binding.handleAppLifecycleStateChanged);

  testWidgets('starts again after the phone pauses it', (tester) async {
    await open(tester);
    player.stopped();
    await wait(tester);
    expect(player.playing, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('starts again after the phone pauses it on the way out of the app', (tester) async {
    await open(tester);
    player.stopped();
    await tester.pump();
    phone(tester, [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
    await wait(tester);
    expect(player.playing, isFalse, reason: 'stays paused while the app is away');
    phone(tester, [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pump(const Duration(milliseconds: 50));
    expect(player.playing, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a frozen film is started again, a broken one is opened again', (tester) async {
    await open(tester);
    final before = player.plays;
    player.frozen = true;
    await wait(tester);
    expect(player.plays, greaterThan(before));
    expect(player.frozen, isFalse);
    player.events.addError(PlatformException(code: 'x', message: 'media services were reset'));
    await wait(tester);
    expect(player.opened, 2);
    expect(player.playing, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('stays paused under another screen', (tester) async {
    await open(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())));
    await wait(tester);
    expect(player.playing, isFalse);
    nav.pop();
    await wait(tester);
    expect(player.playing, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
