// Which site a link is on, its Arabic name, and which field it belongs in. Plain Dart (no widgets), so forms, the
// sheet import and messages all use the same rules.
import '../app/link_sites.dart';
import '../models/models.dart';
import 'playlists.dart';

/// The Arabic name of a site from its short name ([ClipLink.site]); a site we have no name for keeps its domain.
String siteName(String site) => switch (site) {
      'youtube' => 'يوتيوب',
      'youtube-music' => 'يوتيوب ميوزك',
      'soundcloud' => 'ساوند كلاود',
      'spotify' => 'سبوتيفاي',
      'apple-podcasts' => 'بودكاست آبل',
      'anghami' => 'أنغامي',
      'facebook' => 'فيسبوك',
      'instagram' => 'إنستغرام',
      'tiktok' => 'تيك توك',
      'x' => 'إكس',
      'vimeo' => 'فيميو',
      _ => site,
    };

/// Whether [siteName] knows this site (otherwise it is a domain, written left to right).
bool isNamedSite(String site) => siteName(site) != site;

/// The short name of a site from its domain, the same names the server sends: music.youtube.com is
/// youtube-music, open.spotify.com is spotify. Any other domain stays as it is.
String siteOfHost(String host) {
  const names = [
    ('music.youtube.com', 'youtube-music'),
    ('youtube.com', 'youtube'),
    ('soundcloud.com', 'soundcloud'),
    ('spotify.com', 'spotify'),
    ('podcasts.apple.com', 'apple-podcasts'),
    ('anghami.com', 'anghami'),
    ('facebook.com', 'facebook'),
    ('instagram.com', 'instagram'),
    ('tiktok.com', 'tiktok'),
    ('x.com', 'x'),
    ('vimeo.com', 'vimeo'),
  ];
  for (final (domain, name) in names) {
    if (host == domain || host.endsWith('.$domain')) return name;
  }
  return host;
}

/// The accepted sites for one field, in Arabic, e.g. "يوتيوب أو فيسبوك أو إنستغرام أو تيك توك"; null when any
/// site is accepted.
String? sitesText(LinkKind kind, [LinkSites? sites]) {
  final s = sites ?? linkSites.value;
  final hosts = kind == LinkKind.audio ? s.audio : s.video;
  if (hosts.isEmpty || hosts.contains('*')) return null;
  return {for (final h in hosts) siteName(siteOfHost(h))}.join(' أو ');
}

/// The accepted sites for one field, short (N17): "يوتيوب، فيسبوك، إنستغرام، تيك توك"; null when any site is accepted.
String? sitesShort(LinkKind kind, [LinkSites? sites]) {
  final s = sites ?? linkSites.value;
  final hosts = kind == LinkKind.audio ? s.audio : s.video;
  if (hosts.isEmpty || hosts.contains('*')) return null;
  return {for (final h in hosts) siteName(siteOfHost(h))}.join('، ');
}

/// Under a link field once its link is on a site we take for that field (N17): «✓ يوتيوب», or «✓ قائمة تشغيل من
/// يوتيوب» for a whole playlist. Null while there is no link, or when it is not one for this field.
String? siteFound(String link, LinkKind kind, [LinkSites? sites]) {
  final text = link.trim();
  final host = text.isEmpty ? null : LinkSites.hostOf(text);
  if (host == null || !(sites ?? linkSites.value).kindsOf(text).contains(kind)) return null;
  final site = siteOfHost(host);
  final name = isNamedSite(site) ? siteName(site) : host;
  return isPlaylistLink(text) ? '✓ $playlistLabel من $name' : '✓ $name';
}

/// A link from a site we take in neither field: the sites we take for [kind], short (N17). Null otherwise (the server
/// has the last word).
String? siteRefusedMessage(String link, LinkKind kind, [LinkSites? sites]) {
  final s = sites ?? linkSites.value;
  final text = link.trim();
  final host = text.isEmpty ? null : LinkSites.hostOf(text);
  if (host == null || s.kindsOf(text).isNotEmpty) return null;
  final list = sitesShort(kind, s);
  return list == null ? null : 'لا نأخذ روابط هذا الموقع. نأخذ: $list.';
}

/// Why a link does not belong in the [kind] field, or null when it may (the server has the last word).
/// Only says so when the link is clearly of the other kind: a site in neither list is left to the server.
String? wrongFieldMessage(String link, LinkKind kind, [LinkSites? sites]) {
  final kinds = (sites ?? linkSites.value).kindsOf(link);
  if (kinds.isEmpty || kinds.contains(kind)) return null;
  final host = LinkSites.hostOf(link)!;
  final site = siteOfHost(host);
  final name = isNamedSite(site) ? siteName(site) : host;
  return kind == LinkKind.video
      ? 'هذا رابط سمعي من $name: ضعه في خانة الرابط السمعي.'
      : 'هذا رابط فيديو من $name: ضعه في خانة رابط الفيديو.';
}

