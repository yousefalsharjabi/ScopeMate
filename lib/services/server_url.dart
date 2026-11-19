/// Turns whatever the user typed in Settings into a clean server base, e.g.
///   "slide-ai.me.workers.dev/analyze"  ->  "https://slide-ai.me.workers.dev"
/// Returns null when nothing usable was entered.
String? serverBase(String raw) {
  var u = raw.trim();
  if (u.isEmpty) return null;
  if (!u.startsWith('http://') && !u.startsWith('https://')) {
    u = 'https://$u';
  }
  final uri = Uri.tryParse(u);
  if (uri == null || uri.host.isEmpty) return null;
  return uri.origin;
}
