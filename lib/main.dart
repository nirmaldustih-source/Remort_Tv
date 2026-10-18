import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models/tv_channel.dart';
import 'services/m3u_parser.dart';

const bg = Color(0xFF050505), panel = Color(0xFF121212), yellow = Color(0xFFFFD429), muted = Color(0xFF999999);
const defaultPlaylist = 'https://iptv-org.github.io/iptv/index.m3u';
const vault = FlutterSecureStorage();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const RemortTvApp());
}
class RemortTvApp extends StatelessWidget {
  const RemortTvApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    title: 'Remort TV', debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: ThemeData.dark().colorScheme.copyWith(primary: yellow, secondary: yellow, surface: panel),
      appBarTheme: const AppBarTheme(backgroundColor: bg, foregroundColor: Colors.white),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: const Color(0xFF1C1C1C),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF303030))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: yellow))),
    ), home: const HomePage());
}
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  final search = TextEditingController();
  List<TvChannel> channels = [];
  Set<String> favourites = {};
  String playlist = defaultPlaylist, youtube = '', error = '';
  bool enabled = false, loading = false, favOnly = false, autoCutoff = false;
  int cutoff = 60;
  @override void initState() { super.initState(); unawaited(restore()); }
  @override void dispose() { search.dispose(); super.dispose(); }
  Future<void> restore() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      playlist = p.getString('playlist') ?? defaultPlaylist;
      youtube = p.getString('youtube') ?? '';
      enabled = p.getBool('enabled') ?? false;
      autoCutoff = p.getBool('autoCutoff') ?? false;
      cutoff = p.getInt('cutoff') ?? 60;
      favourites = (p.getStringList('favourites') ?? []).toSet();
    });
    await loadPlaylist(showMessage: false);
  }
  Future<void> loadPlaylist({bool showMessage = true}) async {
    final uri = Uri.tryParse(playlist.trim());
    if (uri == null || !['http', 'https'].contains(uri.scheme) || uri.host.isEmpty) {
      setState(() => error = 'Settings වල නිවැරදි M3U URL එකක් දාන්න.'); return;
    }
    setState(() { loading = true; error = ''; });
    try {
      final response = await http.get(uri, headers: const {'User-Agent':'RemortTV/1.0','Accept':'*/*'}).timeout(const Duration(seconds: 75));
      if (response.statusCode < 200 || response.statusCode >= 300) throw Exception('HTTP ' + response.statusCode.toString());
      final parsed = M3uParser.parse(response.body);
      if (parsed.isEmpty) throw Exception('Channels හමු වුණේ නැහැ');
      if (mounted) setState(() => channels = parsed);
    } catch (e) {
      if (mounted) {
        setState(() => error = 'Playlist load වුණේ නැහැ. Internet හෝ URL එක පරීක්ෂා කරන්න.\\n' + e.toString());
        if (showMessage) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Playlist load කරන්න බැරි වුණා.')));
      }
    } finally { if (mounted) setState(() => loading = false); }
  }
  Future<void> toggleEnabled(bool value) async {
    final p = await SharedPreferences.getInstance(); await p.setBool('enabled', value);
    if (mounted) setState(() => enabled = value);
    if (value && channels.isEmpty) await loadPlaylist();
  }
  Future<void> toggleFavourite(TvChannel c) async {
    final next = {...favourites}; if (!next.add(c.id)) next.remove(c.id);
    final p = await SharedPreferences.getInstance(); await p.setStringList('favourites', next.toList());
    if (mounted) setState(() => favourites = next);
  }
  Future<void> openSettings() async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => SettingsPage(
      playlist: playlist, youtube: youtube, autoCutoff: autoCutoff, cutoff: cutoff)));
    if (changed == true && mounted) await restore();
  }
  Future<void> openYoutube() async {
    final uri = Uri.tryParse(youtube.trim());
    if (uri == null || !['https','http'].contains(uri.scheme)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Settings වල YouTube Live link එක save කරන්න.'))); return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  Future<void> play(TvChannel c) async {
    if (!enabled) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerPage(channel: c, minutes: autoCutoff ? cutoff : 0)));
  }
  @override Widget build(BuildContext context) {
    final q = search.text.toLowerCase().trim();
    final visible = channels.where((c) => (!favOnly || favourites.contains(c.id)) &&
      (q.isEmpty || c.name.toLowerCase().contains(q) || c.group.toLowerCase().contains(q))).toList();
    return Scaffold(appBar: AppBar(title: const Row(children: [
      Icon(Icons.live_tv_rounded, color: yellow, size: 32), SizedBox(width: 9),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('REMORT TV', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.1)),
        Text('PERSONAL STREAM PLAYER', style: TextStyle(color: muted, fontSize: 9, letterSpacing: 1.2)),
      ])]), actions: [IconButton(onPressed: openSettings, icon: const Icon(Icons.settings_outlined, color: yellow))]),
      body: SafeArea(child: Column(children: [
        Container(margin: const EdgeInsets.fromLTRB(14, 5, 14, 12), padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: enabled ? yellow : const Color(0xFF292929))),
          child: Row(children: [
            Icon(enabled ? Icons.power_settings_new : Icons.lock_outline, color: enabled ? yellow : muted, size: 30), const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(enabled ? 'PLAYER ENABLED' : 'PLAYER LOCKED', style: const TextStyle(fontWeight: FontWeight.w900)),
              Text(enabled ? 'Channel controls are active' : 'Turn ON to select a channel', style: const TextStyle(color: muted, fontSize: 11)),
            ])), Switch(value: enabled, activeColor: yellow, onChanged: toggleEnabled),
          ])),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Row(children: [
          Expanded(child: FilledButton.icon(onPressed: openYoutube, icon: const Icon(Icons.smart_display), label: const Text('YOUTUBE LIVE'),
            style: FilledButton.styleFrom(backgroundColor: yellow, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 13)))),
          const SizedBox(width: 8), OutlinedButton.icon(onPressed: loading ? null : () => loadPlaylist(), icon: const Icon(Icons.refresh), label: const Text('RELOAD')),
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 3), child: TextField(controller: search, onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'Search channels or categories', prefixIcon: Icon(Icons.search, color: yellow), isDense: true))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Row(children: [
          Text(channels.length.toString() + ' CHANNELS', style: const TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.bold)),
          const Spacer(), FilterChip(label: const Text('FAVOURITES'), selected: favOnly, onSelected: (v) => setState(() => favOnly = v),
            selectedColor: const Color(0xFF4A3C00), checkmarkColor: yellow),
        ])),
        Expanded(child: loading && channels.isEmpty ? const Center(child: CircularProgressIndicator(color: yellow))
          : error.isNotEmpty && channels.isEmpty ? Center(child: Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(error, textAlign: TextAlign.center, style: const TextStyle(color: muted)), const SizedBox(height: 12),
            FilledButton(onPressed: () => loadPlaylist(), child: const Text('TRY AGAIN')),
          ])))
          : visible.isEmpty ? const Center(child: Text('No channels found', style: TextStyle(color: muted)))
          : ListView.separated(padding: const EdgeInsets.all(12), itemCount: visible.length, separatorBuilder: (_, __) => const SizedBox(height: 5),
            itemBuilder: (_, i) {
              final c = visible[i]; final fav = favourites.contains(c.id);
              return Container(decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14)),
                child: ListTile(enabled: enabled, onTap: () => play(c),
                  leading: const CircleAvatar(backgroundColor: Color(0xFF242424), child: Icon(Icons.live_tv_outlined, color: yellow)),
                  title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(c.group, style: const TextStyle(color: muted, fontSize: 12)),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(onPressed: () => toggleFavourite(c), icon: Icon(fav ? Icons.star : Icons.star_border, color: fav ? yellow : muted)),
                    Icon(enabled ? Icons.play_circle_outline : Icons.lock_outline, color: enabled ? yellow : muted),
                  ])));
            })),
      ])));
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.playlist, required this.youtube, required this.autoCutoff, required this.cutoff});
  final String playlist, youtube; final bool autoCutoff; final int cutoff;
  @override State<SettingsPage> createState() => _SettingsPageState();
}
class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController playlist, youtube, rtmp, streamKey;
  late bool autoCutoff; late int cutoff;
  bool showKey = false, saving = false;
  @override void initState() {
    super.initState(); playlist = TextEditingController(text: widget.playlist); youtube = TextEditingController(text: widget.youtube);
    rtmp = TextEditingController(); streamKey = TextEditingController(); autoCutoff = widget.autoCutoff; cutoff = widget.cutoff;
    unawaited(loadSecrets());
  }
  Future<void> loadSecrets() async {
    rtmp.text = await vault.read(key:'rtmpEndpoint') ?? '';
    streamKey.text = await vault.read(key:'youtubeStreamKey') ?? '';
    if (mounted) setState(() {});
  }
  void message(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  Future<void> save() async {
    final u = Uri.tryParse(playlist.text.trim());
    if (u == null || !['http','https'].contains(u.scheme) || u.host.isEmpty) { message('නිවැරදි HTTP/HTTPS M3U URL එකක් දාන්න.'); return; }
    final yt = youtube.text.trim();
    if (yt.isNotEmpty) { final v = Uri.tryParse(yt); if (v == null || !['http','https'].contains(v.scheme) || v.host.isEmpty) { message('YouTube URL එක වැරදියි.'); return; } }
    setState(() => saving = true);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('playlist', u.toString()); await p.setString('youtube', yt);
      await p.setBool('autoCutoff', autoCutoff); await p.setInt('cutoff', cutoff);
      await vault.write(key:'rtmpEndpoint', value:rtmp.text.trim());
      await vault.write(key:'youtubeStreamKey', value:streamKey.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) { message('Save failed: ' + e.toString()); }
    finally { if (mounted) setState(() => saving = false); }
  }
  @override void dispose() { playlist.dispose(); youtube.dispose(); rtmp.dispose(); streamKey.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('SETTINGS')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const _Header('PLAYLIST'),
      TextField(controller: playlist, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText:'M3U playlist URL', prefixIcon:Icon(Icons.link, color:yellow))),
      const SizedBox(height:8), const Text('Channels play locally on this device.', style:TextStyle(color:muted,fontSize:12)),
      const SizedBox(height:24), const _Header('YOUTUBE LIVE SHORTCUT'),
      TextField(controller:youtube, keyboardType:TextInputType.url, decoration:const InputDecoration(labelText:'Private or unlisted Live URL',prefixIcon:Icon(Icons.smart_display,color:yellow))),
      const SizedBox(height:8), const Text('This only opens your saved URL. It does not send or relay video.',style:TextStyle(color:muted,fontSize:12)),
      const SizedBox(height:24), const _Header('PLAYBACK AUTO-CUTOFF'),
      SwitchListTile(contentPadding:EdgeInsets.zero,value:autoCutoff,activeColor:yellow,title:const Text('Auto-stop playback'),
        subtitle:const Text('OFF means manual stop',style:TextStyle(color:muted)),onChanged:(v)=>setState(()=>autoCutoff=v)),
      if(autoCutoff) DropdownButtonFormField<int>(value:cutoff,decoration:const InputDecoration(labelText:'Stop after'),
        items:const [DropdownMenuItem(value:30,child:Text('30 minutes')),DropdownMenuItem(value:60,child:Text('1 hour')),DropdownMenuItem(value:120,child:Text('2 hours')),DropdownMenuItem(value:180,child:Text('3 hours'))],
        onChanged:(v){if(v!=null)setState(()=>cutoff=v);}),
      const SizedBox(height:24), const _Header('RTMP DETAILS — SECURE STORAGE'),
      TextField(controller:rtmp,keyboardType:TextInputType.url,decoration:const InputDecoration(labelText:'RTMP endpoint (optional)',prefixIcon:Icon(Icons.dns_outlined,color:yellow))),
      const SizedBox(height:10), TextField(controller:streamKey,obscureText:!showKey,decoration:InputDecoration(labelText:'Stream key (optional)',prefixIcon:const Icon(Icons.key,color:yellow),
        suffixIcon:IconButton(onPressed:()=>setState(()=>showKey=!showKey),icon:Icon(showKey?Icons.visibility_off:Icons.visibility)))),
      const SizedBox(height:8), const Text('Saved securely for reference only; this app does not rebroadcast video. Never share the stream key.',style:TextStyle(color:muted,fontSize:12)),
      const SizedBox(height:28), FilledButton.icon(onPressed:saving?null:save,icon:const Icon(Icons.save),label:Text(saving?'SAVING...':'SAVE SETTINGS'),
        style:FilledButton.styleFrom(backgroundColor:yellow,foregroundColor:Colors.black,padding:const EdgeInsets.symmetric(vertical:15))),
    ]));
}
class _Header extends StatelessWidget {
  const _Header(this.text); final String text;
  @override Widget build(BuildContext context) => Padding(padding:const EdgeInsets.only(bottom:10),
    child:Text(text,style:const TextStyle(color:yellow,fontWeight:FontWeight.w900,letterSpacing:1)));
}
class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key,required this.channel,required this.minutes});
  final TvChannel channel; final int minutes;
  @override State<PlayerPage> createState()=>_PlayerPageState();
}
class _PlayerPageState extends State<PlayerPage> {
  late final Player player; late final VideoController controller; Timer? timer;
  bool opening=true; String? error;
  @override void initState() {
    super.initState(); player=Player(); controller=VideoController(player); unawaited(start());
    if(widget.minutes>0) timer=Timer(Duration(minutes:widget.minutes),() async { await player.stop(); if(mounted) Navigator.pop(context); });
  }
  Future<void> start() async {
    try { await player.open(Media(widget.channel.url)); }
    catch(e) { if(mounted)setState(()=>error=e.toString()); }
    finally { if(mounted)setState(()=>opening=false); }
  }
  @override void dispose(){timer?.cancel();unawaited(player.dispose());super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.channel.name,maxLines:1,overflow:TextOverflow.ellipsis)),
    body:Column(children:[
      const Spacer(), AspectRatio(aspectRatio:16/9,child:Stack(fit:StackFit.expand,children:[
        ColoredBox(color:Colors.black,child:Video(controller:controller,fit:BoxFit.contain)),
        if(opening) const Center(child:CircularProgressIndicator(color:yellow)),
        if(error!=null) Container(color:Colors.black87,alignment:Alignment.center,padding:const EdgeInsets.all(18),child:Text('Playback error\\n'+error!,textAlign:TextAlign.center)),
      ])),
      const SizedBox(height:18),Text(widget.channel.name,style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
      const SizedBox(height:5),Text(widget.channel.group,style:const TextStyle(color:muted)),
      const SizedBox(height:24),Padding(padding:const EdgeInsets.symmetric(horizontal:24),child:OutlinedButton.icon(
        onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.stop_circle_outlined),label:const Text('STOP PLAYBACK'),
        style:OutlinedButton.styleFrom(foregroundColor:yellow,minimumSize:const Size.fromHeight(48),side:const BorderSide(color:yellow)))),
      const Spacer(),
    ]));
}
