/// Whether a link is a whole playlist rather than one episode (NEXT-TASKS N17): a YouTube playlist
/// (`youtube.com/playlist?list=…`, also on music.youtube.com), a SoundCloud set (`soundcloud.com/<user>/sets/…`) or a
/// Spotify playlist, album or show. Such a clip has no start or end time and shows «قائمة تشغيل» instead of its length.
/// A video link that also carries `&list=` (watch?v=…&list=…) is that one video. The server has the same rule
/// (`Playlists.java`).
library;

final _playlist = RegExp(
  r'^(?:https?://)?(?:(?:www|m|music)[.])?(?:'
  r'youtube[.]com/playlist/?[?](?:[^#]*&)?list=[^&#]+'
  r'|soundcloud[.]com/[^/?#]+/sets/[^/?#]+'
  r'|open[.]spotify[.]com/(?:intl-[a-z]{2}(?:-[a-z]{2})?/)?(?:playlist|album|show)/[^/?#]+)',
  caseSensitive: false,
);

/// The label the apps show for a playlist.
const playlistLabel = 'قائمة تشغيل';

bool isPlaylistLink(String? url) => url != null && _playlist.hasMatch(url.trim());

/// The main link (the video link, else the audio one) is a playlist.
bool mainIsPlaylist(String? url, String? audioUrl) {
  final main = (url != null && url.trim().isNotEmpty) ? url : audioUrl;
  return isPlaylistLink(main);
}
