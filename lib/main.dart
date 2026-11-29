import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:sodium/sodium.dart';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models/tv_channel.dart';
import 'services/m3u_parser.dart';

const bg = Color(0xFF050505);
const panel = Color(0xFF121212);
const yellow = Color(0xFFFFD429);
const muted = Color(0xFF999999);
const defaultPlaylist = 'https://iptv-org.github.io/iptv/index.m3u';
const defaultOwner = 'nirmaldustih-source';
const defaultRepository = 'Remort_Tv';
const vault = FlutterSecureStorage();
const requestTimeout = Duration(seconds: 25);
const maxSession = Duration(hours: 6);
late final Sodium sodium;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  sodium = await SodiumInit.init();
  runApp(const RemortTvApp());
}

class RemortTvApp extends StatelessWidget {
  const RemortTvApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Remort TV',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: bg,
          colorScheme: ThemeData.dark().colorScheme.copyWith(
                primary: yellow,
                secondary: yellow,
                surface: panel,
              ),
          appBarTheme: const AppBarTheme(
            backgroundColor: bg,
            foregroundColor: Colors.white,
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xFF1C1C1C),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFF303030)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: yellow),
            ),
          ),
        ),
        home: const HomePage(),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final search = TextEditingController();
  final httpClient = http.Client();

  List<TvChannel> channels = [];
  Set<String> favourites = {};

  String playlist = defaultPlaylist;
  String youtube = '';
  String owner = defaultOwner;
  String repository = defaultRepository;
  String currentChannelName = '';
  String currentChannelUrl = '';
  String backendMessage = 'STREAM STOPPED';
  String error = '';
  DateTime? endsAt;
  DateTime? lastActionAt;
  String lastAction = '';

  bool enabled = false;
  bool loading = false;
  bool favOnly = false;
  bool autoCutoff = false;
  bool remoteBusy = false;
  bool checkingStatus = false;
  bool autoStopRequested = false;

  int cutoff = 60;
  Timer? tickTimer;
  Timer? statusTimer;

  @override
  void initState() {
    super.initState();
    unawaited(restore());
    tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      final deadline = endsAt;
      if (enabled &&
          deadline != null &&
          !DateTime.now().isBefore(deadline) &&
          !autoStopRequested &&
          !remoteBusy) {
        autoStopRequested = true;
        unawaited(toggleEnabled(false, automatic: true));
      }
    });
    statusTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      unawaited(refreshRemoteStatus(silent: true));
    });
  }

  @override
  void dispose() {
    search.dispose();
    httpClient.close();
    tickTimer?.cancel();
    statusTimer?.cancel();
    super.dispose();
  }

  Future<void> restore() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      playlist = p.getString('playlist') ?? defaultPlaylist;
      youtube = p.getString('youtube') ?? '';
      owner = p.getString('githubOwner') ?? defaultOwner;
      repository = p.getString('githubRepository') ?? defaultRepository;
      enabled = p.getBool('enabled') ?? false;
      autoCutoff = p.getBool('autoCutoff') ?? false;
      cutoff = p.getInt('cutoff') ?? 60;
      favourites = (p.getStringList('favourites') ?? <String>[]).toSet();
      currentChannelName = p.getString('currentChannelName') ?? '';
      currentChannelUrl = p.getString('currentChannelUrl') ?? '';
      final epoch = p.getInt('endsAt');
      endsAt = epoch == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(epoch * 1000);
      final last = p.getInt('lastActionAt');
      lastActionAt = last == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(last);
      lastAction = p.getString('lastAction') ?? '';
      backendMessage = enabled
          ? (currentChannelName.isEmpty
              ? 'STARTING STANDBY'
              : 'CONNECTING TO CHANNEL')
          : 'STREAM STOPPED';
    });
    await loadPlaylist(showMessage: false);
    await refreshRemoteStatus(silent: true);
  }

  Future<void> loadPlaylist({bool showMessage = true}) async {
    final uri = Uri.tryParse(playlist.trim());
    if (uri == null ||
        !const ['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      if (mounted) setState(() => error = 'Settings වල නිවැරදි M3U URL එකක් දාන්න.');
      return;
    }
    if (mounted) {
      setState(() {
        loading = true;
        error = '';
      });
    }
    try {
      final response = await httpClient
          .get(uri, headers: const {
            'User-Agent': 'RemortTV/2.0',
            'Accept': '*/*',
          })
          .timeout(const Duration(seconds: 75));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('HTTP ' + response.statusCode.toString());
      }
      final parsed = M3uParser.parse(response.body);
      if (parsed.isEmpty) throw Exception('Channels හමු වුණේ නැහැ');
      if (mounted) setState(() => channels = parsed);
    } catch (e) {
      if (mounted) {
        setState(() => error =
            'Playlist load වුණේ නැහැ. Internet හෝ URL එක පරීක්ෂා කරන්න.\n' +
                e.toString());
        if (showMessage) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Playlist load කරන්න බැරි වුණා.')),
          );
        }
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<String> _token() async => (await vault.read(key: 'githubToken') ?? '').trim();

  Uri _workflowDispatchUri() => Uri.parse(
        'https://api.github.com/repos/' +
            Uri.encodeComponent(owner) +
            '/' +
            Uri.encodeComponent(repository) +
            '/actions/workflows/stream-control.yml/dispatches',
      );

  Uri _workflowRunsUri() => Uri.parse(
        'https://api.github.com/repos/' +
            Uri.encodeComponent(owner) +
            '/' +
            Uri.encodeComponent(repository) +
            '/actions/workflows/stream-control.yml/runs?per_page=1',
      );

  Uri _workflowJobsUri(int runId) => Uri.parse(
        'https://api.github.com/repos/' +
            Uri.encodeComponent(owner) +
            '/' +
            Uri.encodeComponent(repository) +
            '/actions/runs/' +
            runId.toString() +
            '/jobs?per_page=10',
      );

  Future<bool> _isOutputStepRunning(int runId, String token) async {
    try {
      final response = await httpClient.get(
        _workflowJobsUri(runId),
        headers: {
          'Accept': 'application/vnd.github+json',
          'Authorization': 'Bearer ' + token,
          'X-GitHub-Api-Version': '2022-11-28',
        },
      ).timeout(requestTimeout);
      if (response.statusCode != 200) return false;
      final decoded = jsonDecode(response.body);
      final jobs = decoded is Map<String, dynamic> ? decoded['jobs'] : null;
      if (jobs is! List || jobs.isEmpty) return false;
      for (final rawJob in jobs) {
        if (rawJob is! Map) continue;
        final steps = rawJob['steps'];
        if (steps is! List) continue;
        for (final rawStep in steps) {
          if (rawStep is! Map) continue;
          if (rawStep['name'] == 'Stream standby slate or selected authorized channel' &&
              rawStep['status'] == 'in_progress') {
            return true;
          }
        }
      }
    } catch (_) {
      // Status polling is best-effort; the underlying workflow can still run.
    }
    return false;
  }

  Future<String?> _failedWorkflowStepName(int runId, String token) async {
    try {
      final response = await httpClient.get(
        _workflowJobsUri(runId),
        headers: {
          'Accept': 'application/vnd.github+json',
          'Authorization': 'Bearer ' + token,
          'X-GitHub-Api-Version': '2022-11-28',
        },
      ).timeout(requestTimeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      final jobs = decoded is Map<String, dynamic> ? decoded['jobs'] : null;
      if (jobs is! List) return null;
      for (final rawJob in jobs) {
        if (rawJob is! Map) continue;
        final steps = rawJob['steps'];
        if (steps is! List) continue;
        for (final rawStep in steps) {
          if (rawStep is Map && rawStep['conclusion'] == 'failure') {
            return rawStep['name']?.toString();
          }
        }
      }
    } catch (_) {
      // The run details page remains available when this status lookup fails.
    }
    return null;
  }

  Future<void> _persistRemoteState() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('enabled', enabled);
    await p.setString('currentChannelName', currentChannelName);
    await p.setString('currentChannelUrl', currentChannelUrl);
    if (endsAt == null) {
      await p.remove('endsAt');
    } else {
      await p.setInt('endsAt', endsAt!.millisecondsSinceEpoch ~/ 1000);
    }
    final actionTime = lastActionAt;
    if (actionTime != null) {
      await p.setInt('lastActionAt', actionTime.millisecondsSinceEpoch);
    }
    await p.setString('lastAction', lastAction);
  }

  Future<void> _dispatchRemote({
    required String action,
    String sourceUrl = '',
  }) async {
    final token = await _token();
    if (token.isEmpty) {
      throw Exception('Settings වල GitHub Fine-grained Token එක save කරන්න.');
    }
    final response = await httpClient
        .post(
          _workflowDispatchUri(),
          headers: {
            'Accept': 'application/vnd.github+json',
            'Authorization': 'Bearer ' + token,
            'X-GitHub-Api-Version': '2022-11-28',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'ref': 'main',
            'inputs': {
              'action': action,
              'source_url': sourceUrl,
              'ends_at': endsAt == null
                  ? ''
                  : (endsAt!.millisecondsSinceEpoch ~/ 1000).toString(),
            },
          }),
        )
        .timeout(requestTimeout);
    if (response.statusCode != 204) {
      throw Exception(
        'GitHub returned HTTP ' +
            response.statusCode.toString() +
            '. Token permissions, repository name, and Actions settings පරීක්ෂා කරන්න.',
      );
    }
  }

  Future<void> toggleEnabled(bool value, {bool automatic = false}) async {
    if (remoteBusy || value == enabled) return;

    if (value) {
      final token = await _token();
      if (token.isEmpty) {
        _notice('මුලින් Settings → GitHub Actions Control එක සකස් කරන්න.');
        return;
      }
      final start = DateTime.now();
      final duration = autoCutoff ? Duration(minutes: cutoff) : maxSession;
      setState(() {
        remoteBusy = true;
        enabled = true;
        currentChannelName = '';
        currentChannelUrl = '';
        endsAt = start.add(duration);
        lastActionAt = start;
        lastAction = 'standby';
        backendMessage = 'CONNECTING TO TELEGRAM';
        error = '';
        autoStopRequested = false;
      });
      await _persistRemoteState();
      try {
        await _dispatchRemote(action: 'standby');
        if (!mounted) return;
        setState(() {
          remoteBusy = false;
          backendMessage = 'STARTING STANDBY';
        });
        _notice('Standby request එක GitHub වෙත යැව්වා. Telegram Live connection එක ආරම්භ වෙමින්.');
        unawaited(refreshRemoteStatus(silent: true));
      } catch (e) {
        if (!mounted) return;
        setState(() {
          remoteBusy = false;
          enabled = false;
          endsAt = null;
          backendMessage = 'CONTROL ERROR';
          error = e.toString();
        });
        await _persistRemoteState();
        _notice('Stream ආරම්භ කළ නොහැකි වුණා: ' + e.toString());
      }
      return;
    }

    if (!enabled) return;
    final previousAction = currentChannelUrl.isEmpty ? 'standby' : 'stream';
    setState(() {
      remoteBusy = true;
      lastAction = 'stop';
      lastActionAt = DateTime.now();
      backendMessage = automatic ? 'AUTO-STOPPING' : 'STOPPING STREAM';
    });
    await _persistRemoteState();
    try {
      await _dispatchRemote(action: 'stop');
      if (!mounted) return;
      setState(() {
        enabled = false;
        remoteBusy = false;
        currentChannelName = '';
        currentChannelUrl = '';
        endsAt = null;
        backendMessage = 'STREAM STOPPED';
        error = '';
        autoStopRequested = false;
        lastActionAt = DateTime.now();
        lastAction = 'stop';
      });
      await _persistRemoteState();
      if (!automatic) _notice('Stream stop request එක යැව්වා.');
      unawaited(refreshRemoteStatus(silent: true));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        remoteBusy = false;
        lastAction = previousAction;
        backendMessage = 'STOP FAILED';
        error = e.toString();
      });
      await _persistRemoteState();
      if (automatic) autoStopRequested = false;
      _notice('Stop request එක යවන්න බැරි වුණා: ' + e.toString());
    }
  }

  Future<void> play(TvChannel channel) async {
    if (!enabled || remoteBusy) return;
    final uri = Uri.tryParse(channel.url.trim());
    if (uri == null ||
        !const ['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      _notice('මේ channel එකේ URL එක HTTP/HTTPS stream එකක් නෙවෙයි.');
      return;
    }
    final previousName = currentChannelName;
    final previousUrl = currentChannelUrl;
    setState(() {
      remoteBusy = true;
      currentChannelName = channel.name;
      currentChannelUrl = channel.url;
      backendMessage = 'SWITCHING CHANNEL';
      error = '';
      lastActionAt = DateTime.now();
      lastAction = 'stream';
    });
    await _persistRemoteState();
    try {
      await _dispatchRemote(action: 'stream', sourceUrl: channel.url);
      if (!mounted) return;
      setState(() {
        remoteBusy = false;
        backendMessage = 'CONNECTING TO ' + channel.name.toUpperCase();
      });
      _notice(channel.name + ' Telegram Live වෙත යැවීමට request කළා.');
      unawaited(refreshRemoteStatus(silent: true));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        remoteBusy = false;
        currentChannelName = previousName;
        currentChannelUrl = previousUrl;
        backendMessage = 'CHANNEL SWITCH FAILED';
        error = e.toString();
      });
      await _persistRemoteState();
      _notice('Channel මාරු කළ නොහැකි වුණා: ' + e.toString());
    }
  }

  Future<void> refreshRemoteStatus({bool silent = true}) async {
    if (checkingStatus || !mounted) return;
    final token = await _token();
    if (token.isEmpty) return;
    checkingStatus = true;
    try {
      final response = await httpClient
          .get(
            _workflowRunsUri(),
            headers: {
              'Accept': 'application/vnd.github+json',
              'Authorization': 'Bearer ' + token,
              'X-GitHub-Api-Version': '2022-11-28',
            },
          )
          .timeout(requestTimeout);
      if (response.statusCode != 200) {
        if (!silent && mounted) {
          _notice('GitHub status check HTTP ' + response.statusCode.toString());
        }
        return;
      }
      final decoded = jsonDecode(response.body);
      final rawRuns = decoded is Map<String, dynamic>
          ? decoded['workflow_runs']
          : null;
      if (rawRuns is! List || rawRuns.isEmpty) return;
      final run = Map<String, dynamic>.from(rawRuns.first as Map);
      final createdText = run['created_at']?.toString();
      final createdAt = createdText == null ? null : DateTime.tryParse(createdText);
      final last = lastActionAt;
      if (createdAt != null &&
          last != null &&
          createdAt.isBefore(last.subtract(const Duration(seconds: 5)))) {
        // Do not let the previous channel's still-running job make the new
        // channel look live while GitHub is still creating the new run.
        return;
      }
      final status = run['status']?.toString() ?? '';
      final conclusion = run['conclusion']?.toString() ?? '';
      if (status == 'queued' || status == 'in_progress' || status == 'requested') {
        if (!mounted) return;
        if (lastAction == 'stop') {
          if (!remoteBusy) setState(() => backendMessage = 'STOPPING STREAM');
          return;
        }
        var outputStepRunning = false;
        final runId = run['id'];
        if (runId is int && status == 'in_progress') {
          outputStepRunning = await _isOutputStepRunning(runId, token);
        }
        if (!mounted) return;
        if (!remoteBusy) {
          setState(() {
            enabled = true;
            if (outputStepRunning) {
              backendMessage = currentChannelName.isEmpty
                  ? 'TELEGRAM STANDBY ACTIVE'
                  : 'NOW STREAMING';
            } else {
              backendMessage = currentChannelName.isEmpty
                  ? 'PREPARING TELEGRAM STANDBY'
                  : 'CONNECTING TO CHANNEL';
            }
            error = '';
          });
          await _persistRemoteState();
        }
      } else if (status == 'completed' && !remoteBusy && mounted) {
        final runId = run['id'];
        String? failedStep;
        if (conclusion != 'success' && runId is int) {
          failedStep = await _failedWorkflowStepName(runId, token);
        }
        if (!mounted) return;
        setState(() {
          if (enabled) {
            enabled = false;
            endsAt = null;
            currentChannelName = '';
            currentChannelUrl = '';
          }
          if (conclusion == 'success') {
            backendMessage = backendMessage == 'STREAM ENDED'
                ? 'STREAM ENDED'
                : 'STREAM STOPPED';
            error = '';
            lastAction = 'stop';
          } else {
            // Keep failures visible; do not overwrite them as "STOPPED" on the next poll.
            backendMessage = 'STREAM ERROR';
            error = failedStep == null
                ? 'GitHub workflow failed. Open Actions run details for the reason.'
                : 'GitHub workflow failed at: ' + failedStep +
                    '. Open Actions run details for the reason.';
          }
        });
        await _persistRemoteState();
      }
    } catch (e) {
      if (!silent && mounted) _notice('Status check failed: ' + e.toString());
    } finally {
      checkingStatus = false;
    }
  }

  Future<void> toggleFavourite(TvChannel channel) async {
    final next = {...favourites};
    if (!next.add(channel.id)) next.remove(channel.id);
    final p = await SharedPreferences.getInstance();
    await p.setStringList('favourites', next.toList());
    if (mounted) setState(() => favourites = next);
  }

  Future<void> openSettings() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SettingsPage(
          playlist: playlist,
          youtube: youtube,
          autoCutoff: autoCutoff,
          cutoff: cutoff,
          githubOwner: owner,
          githubRepository: repository,
        ),
      ),
    );
    if (changed == true && mounted) await restore();
  }

  Future<void> openYoutube() async {
    final uri = Uri.tryParse(youtube.trim());
    if (uri == null ||
        !const ['https', 'http'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      _notice('Settings වල YouTube Live viewer link එක save කරන්න.');
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
  }

  String _two(int number) => number.toString().padLeft(2, '0');

  String get countdown {
    final deadline = endsAt;
    if (!enabled || deadline == null) return '--:--:--';
    final seconds = deadline.difference(DateTime.now()).inSeconds;
    if (seconds <= 0) return '00:00:00';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    return _two(hours) + ':' + _two(minutes) + ':' + _two(secs);
  }

  @override
  Widget build(BuildContext context) {
    final q = search.text.toLowerCase().trim();
    final visible = channels
        .where((c) =>
            (!favOnly || favourites.contains(c.id)) &&
            (q.isEmpty ||
                c.name.toLowerCase().contains(q) ||
                c.group.toLowerCase().contains(q)))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.live_tv_rounded, color: yellow, size: 32),
            SizedBox(width: 9),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('REMORT TV',
                    style: TextStyle(
                        fontWeight: FontWeight.w900, letterSpacing: 1.1)),
                Text('REMOTE STREAM CONTROL',
                    style: TextStyle(
                        color: muted, fontSize: 9, letterSpacing: 1.2)),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: openSettings,
            icon: const Icon(Icons.settings_outlined, color: yellow),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(14, 5, 14, 12),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                    color: enabled ? yellow : const Color(0xFF292929)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(
                        enabled
                            ? (currentChannelName.isEmpty
                                ? Icons.hourglass_top_rounded
                                : Icons.sensors_rounded)
                            : Icons.power_settings_new_rounded,
                        color: enabled ? yellow : muted,
                        size: 30,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              enabled
                                  ? (currentChannelName.isEmpty
                                      ? 'STREAM STANDBY'
                                      : 'NOW STREAMING')
                                  : 'STREAM STOPPED',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 15),
                            ),
                            Text(
                              currentChannelName.isEmpty
                                  ? (enabled
                                      ? 'Telegram standby screen is requested'
                                      : 'Turn ON to start the remote stream')
                                  : currentChannelName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: muted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: enabled,
                        activeColor: yellow,
                        onChanged: remoteBusy ? null : toggleEnabled,
                      ),
                    ],
                  ),
                  if (enabled) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.timer_outlined,
                            color: yellow, size: 18),
                        const SizedBox(width: 7),
                        const Text('AUTO STOP IN',
                            style: TextStyle(
                                color: muted,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1)),
                        const Spacer(),
                        Text(
                          countdown,
                          style: const TextStyle(
                              color: yellow,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2),
                        ),
                      ],
                    ),
                  ],
                  if (remoteBusy) ...[
                    const SizedBox(height: 10),
                    const LinearProgressIndicator(
                        color: yellow, backgroundColor: Color(0xFF303030)),
                  ],
                  if (error.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(error,
                          style: const TextStyle(
                              color: Color(0xFFFF8A80), fontSize: 11)),
                    ),
                  ],
                  if (enabled && backendMessage.isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(backendMessage,
                          style: const TextStyle(
                              color: yellow,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5)),
                    ),
                  ],
                ],
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: OutlinedButton.icon(
                  onPressed: loading ? null : () => loadPlaylist(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('RELOAD PLAYLIST'),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 3),
              child: TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Search channels or categories',
                  prefixIcon: Icon(Icons.search, color: yellow),
                  isDense: true,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Text(
                    channels.length.toString() + ' CHANNELS',
                    style: const TextStyle(
                        color: muted,
                        fontSize: 11,
                        fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  FilterChip(
                    label: const Text('FAVOURITES'),
                    selected: favOnly,
                    onSelected: (v) => setState(() => favOnly = v),
                    selectedColor: const Color(0xFF4A3C00),
                    checkmarkColor: yellow,
                  ),
                ],
              ),
            ),
            Expanded(
              child: loading && channels.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(color: yellow))
                  : error.isNotEmpty && channels.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(error,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: muted)),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed: () => loadPlaylist(),
                                  child: const Text('TRY AGAIN'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : visible.isEmpty
                          ? const Center(
                              child: Text('No channels found',
                                  style: TextStyle(color: muted)))
                          : ListView.separated(
                              padding: const EdgeInsets.all(12),
                              itemCount: visible.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 5),
                              itemBuilder: (_, i) {
                                final c = visible[i];
                                final fav = favourites.contains(c.id);
                                final selected = c.url == currentChannelUrl;
                                return Container(
                                  decoration: BoxDecoration(
                                    color: panel,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: selected
                                          ? yellow
                                          : const Color(0xFF222222),
                                    ),
                                  ),
                                  child: ListTile(
                                    enabled: enabled && !remoteBusy,
                                    onTap: enabled && !remoteBusy
                                        ? () => play(c)
                                        : null,
                                    leading: CircleAvatar(
                                      backgroundColor:
                                          const Color(0xFF242424),
                                      child: Icon(
                                        selected
                                            ? Icons.sensors_rounded
                                            : Icons.live_tv_outlined,
                                        color: selected ? yellow : muted,
                                      ),
                                    ),
                                    title: Text(
                                      c.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                    subtitle: Text(
                                      selected ? 'SELECTED FOR STREAM · ' + c.group : c.group,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: selected ? yellow : muted,
                                          fontSize: 11),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          onPressed: () => toggleFavourite(c),
                                          icon: Icon(
                                            fav
                                                ? Icons.star
                                                : Icons.star_border,
                                            color: fav ? yellow : muted,
                                          ),
                                        ),
                                        Icon(
                                          selected
                                              ? Icons.graphic_eq_rounded
                                              : (enabled
                                                  ? Icons.play_circle_outline
                                                  : Icons.lock_outline),
                                          color: selected || enabled
                                              ? yellow
                                              : muted,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.playlist,
    required this.youtube,
    required this.autoCutoff,
    required this.cutoff,
    required this.githubOwner,
    required this.githubRepository,
  });

  final String playlist;
  final String youtube;
  final bool autoCutoff;
  final int cutoff;
  final String githubOwner;
  final String githubRepository;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController playlist;
  late final TextEditingController youtube;
  late final TextEditingController githubOwner;
  late final TextEditingController githubRepository;
  late final TextEditingController githubToken;
  late final TextEditingController telegramRtmpUrl;
  late final TextEditingController telegramStreamKey;
  late final TextEditingController authorizedHosts;

  late bool autoCutoff;
  late int cutoff;
  bool showToken = false;
  bool showStreamKey = false;
  bool saving = false;
  bool tokenLoaded = false;

  @override
  void initState() {
    super.initState();
    playlist = TextEditingController(text: widget.playlist);
    youtube = TextEditingController(text: widget.youtube);
    githubOwner = TextEditingController(text: widget.githubOwner);
    githubRepository = TextEditingController(text: widget.githubRepository);
    githubToken = TextEditingController();
    telegramRtmpUrl = TextEditingController();
    telegramStreamKey = TextEditingController();
    authorizedHosts = TextEditingController();
    autoCutoff = widget.autoCutoff;
    cutoff = widget.cutoff;
    unawaited(_loadToken());
  }

  Future<void> _loadToken() async {
    try {
      githubToken.text = await vault.read(key: 'githubToken') ?? '';
      telegramRtmpUrl.text = await vault.read(key: 'telegramRtmpUrl') ?? '';
      telegramStreamKey.text = await vault.read(key: 'telegramStreamKey') ?? '';
      authorizedHosts.text = await vault.read(key: 'authorizedSourceHosts') ?? '';
    } catch (_) {
      githubToken.text = '';
    } finally {
      if (mounted) setState(() => tokenLoaded = true);
    }
  }

  void message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value), duration: const Duration(seconds: 4)),
    );
  }

  Future<void> save() async {
    final u = Uri.tryParse(playlist.text.trim());
    if (u == null ||
        !const ['http', 'https'].contains(u.scheme) ||
        u.host.isEmpty) {
      message('නිවැරදි HTTP/HTTPS M3U URL එකක් දාන්න.');
      return;
    }
    final rtmp = telegramRtmpUrl.text.trim();
    final streamKey = telegramStreamKey.text.trim();
    final rtmpUri = Uri.tryParse(rtmp);
    if (rtmpUri == null ||
        !const ['rtmp', 'rtmps'].contains(rtmpUri.scheme) ||
        rtmpUri.host.isEmpty ||
        streamKey.isEmpty) {
      message('Telegram RTMP Server URL සහ Stream Key දෙකම දාන්න.');
      return;
    }
    final hosts = authorizedHosts.text.trim();
    if (hosts.isEmpty) {
      message('අවසර ඇති source hostnames එකතු කරන්න.');
      return;
    }
    final token = githubToken.text.trim();
    if (token.isEmpty) {
      message('GitHub token එක අවශ්‍යයි. Actions සහ Secrets Read/Write permissions දෙන්න.');
      return;
    }
    if (githubOwner.text.trim().isEmpty ||
        githubRepository.text.trim().isEmpty) {
      message('GitHub owner සහ repository name දාන්න.');
      return;
    }

    setState(() => saving = true);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('playlist', u.toString());
      await p.setString('youtube', yt);
      await p.setString('githubOwner', githubOwner.text.trim());
      await p.setString('githubRepository', githubRepository.text.trim());
      await p.setBool('autoCutoff', autoCutoff);
      await p.setInt('cutoff', cutoff);

      await vault.write(key: 'githubToken', value: token);
      await vault.write(key: 'telegramRtmpUrl', value: rtmp);
      await vault.write(key: 'telegramStreamKey', value: streamKey);
      await vault.write(key: 'authorizedSourceHosts', value: hosts);
      await _syncGitHubSecrets(token, {
        'TELEGRAM_RTMP_URL': rtmp,
        'TELEGRAM_STREAM_KEY': streamKey,
        'AUTHORIZED_SOURCE_HOSTS': hosts,
      });
      if (mounted) {
        message('Telegram settings encrypted ලෙස save සහ sync කළා.');
        Navigator.pop(context, true);
      }
    } catch (e) {
      message('Save failed: ' + e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _syncGitHubSecrets(String token, Map<String, String> values) async {
    final base = 'https://api.github.com/repos/' +
        Uri.encodeComponent(githubOwner.text.trim()) + '/' +
        Uri.encodeComponent(githubRepository.text.trim()) + '/actions/secrets';
    final headers = {
      'Accept': 'application/vnd.github+json',
      'Authorization': 'Bearer ' + token,
      'X-GitHub-Api-Version': '2022-11-28',
      'Content-Type': 'application/json',
    };
    final keyResponse = await http.get(
      Uri.parse(base + '/public-key'),
      headers: headers,
    ).timeout(requestTimeout);
    if (keyResponse.statusCode != 200) {
      throw Exception('GitHub Secrets access failed (HTTP ' +
          keyResponse.statusCode.toString() +
          '). Token එකට Actions සහ Secrets Read/Write permissions දෙන්න.');
    }
    final keyData = jsonDecode(keyResponse.body) as Map<String, dynamic>;
    final publicKey = base64.decode(keyData['key'] as String);
    final keyId = keyData['key_id'] as String;
    for (final entry in values.entries) {
      final encrypted = sodium.crypto.box.seal(
        message: Uint8List.fromList(utf8.encode(entry.value)),
        publicKey: publicKey,
      );
      final response = await http.put(
        Uri.parse(base + '/' + Uri.encodeComponent(entry.key)),
        headers: headers,
        body: jsonEncode({
          'encrypted_value': base64.encode(encrypted),
          'key_id': keyId,
        }),
      ).timeout(requestTimeout);
      if (response.statusCode != 201 && response.statusCode != 204) {
        throw Exception('Could not save ' + entry.key +
            ' to GitHub Secrets (HTTP ' + response.statusCode.toString() + ').');
      }
    }
  }

  @override
  void dispose() {
    playlist.dispose();
    youtube.dispose();
    githubOwner.dispose();
    githubRepository.dispose();
    githubToken.dispose();
    telegramRtmpUrl.dispose();
    telegramStreamKey.dispose();
    authorizedHosts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('SETTINGS')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const _Header('PLAYLIST'),
            TextField(
              controller: playlist,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'M3U playlist URL',
                prefixIcon: Icon(Icons.link, color: yellow),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Channel rows are sent to the remote workflow when selected. Only stream sources you have permission to retransmit.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            const SizedBox(height: 24),
            const _Header('TELEGRAM LIVE CONNECTION'),
            TextField(
              controller: telegramRtmpUrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Telegram RTMP Server URL',
                prefixIcon: Icon(Icons.link, color: yellow),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: telegramStreamKey,
              obscureText: !showStreamKey,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Telegram Stream Key',
                prefixIcon: const Icon(Icons.key, color: yellow),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => showStreamKey = !showStreamKey),
                  icon: Icon(showStreamKey ? Icons.visibility_off : Icons.visibility),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: authorizedHosts,
              minLines: 2,
              maxLines: 3,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Authorized source hosts (comma-separated)',
                hintText: 'streams.example.com, cdn.example.net',
                prefixIcon: Icon(Icons.verified_user_outlined, color: yellow),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'ඔයාට නැවත විකාශනය කිරීමට අයිතිය ඇති source වල hostname පමණක් දාන්න. RTMP URL සහ key phone එකේ secure storage එකේ තබා encrypted ලෙස GitHub Secrets වෙත sync කරනවා.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            const SizedBox(height: 24),
            const _Header('STREAM AUTO-STOP'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: autoCutoff,
              activeColor: yellow,
              title: const Text('Auto-stop stream'),
              subtitle: const Text('The backend also enforces this deadline.',
                  style: TextStyle(color: muted)),
              onChanged: (v) => setState(() => autoCutoff = v),
            ),
            if (autoCutoff)
              DropdownButtonFormField<int>(
                value: cutoff,
                decoration: const InputDecoration(labelText: 'Stop after'),
                items: const [
                  DropdownMenuItem(value: 30, child: Text('30 minutes')),
                  DropdownMenuItem(value: 60, child: Text('1 hour')),
                  DropdownMenuItem(value: 120, child: Text('2 hours')),
                  DropdownMenuItem(value: 180, child: Text('3 hours')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => cutoff = v);
                },
              ),
            const SizedBox(height: 24),
            const _Header('GITHUB REMOTE CONTROL'),
            TextField(
              controller: githubOwner,
              decoration: const InputDecoration(
                labelText: 'GitHub owner',
                prefixIcon: Icon(Icons.person_outline, color: yellow),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: githubRepository,
              decoration: const InputDecoration(
                labelText: 'Repository name',
                prefixIcon: Icon(Icons.folder_outlined, color: yellow),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: githubToken,
              obscureText: !showToken,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Fine-grained GitHub token (Actions read/write)',
                prefixIcon: const Icon(Icons.key, color: yellow),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => showToken = !showToken),
                  icon: Icon(
                      showToken ? Icons.visibility_off : Icons.visibility),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Token එක phone එකේ secure storage එකේ තබනවා. Repo එකට පමණක් සීමා කළ token එකක් භාවිතා කරන්න; Actions: Read and write සහ Secrets: Read and write permissions දෙන්න. Telegram credentials encrypted ලෙස save කරයි.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: saving || !tokenLoaded ? null : save,
              icon: const Icon(Icons.save),
              label: Text(saving ? 'SAVING...' : 'SAVE SETTINGS'),
              style: FilledButton.styleFrom(
                backgroundColor: yellow,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 15),
              ),
            ),
          ],
        ),
      );
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          text,
          style: const TextStyle(
            color: yellow,
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
          ),
        ),
      );
}
