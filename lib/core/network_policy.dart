/// Where the app may send requests that carry a secret (proxy key, API key).
///
/// The proxy is something the user runs themselves, usually on a PC on the
/// same Wi-Fi, so plain `http` is allowed for local addresses only. Any
/// remote host must use `https`, otherwise the key and the data would cross
/// the internet in clear text.
bool isPrivateHost(String host) {
  final h = host.toLowerCase();
  if (h.isEmpty) return false;
  if (h == 'localhost' || h.endsWith('.localhost')) return true;
  if (h.endsWith('.local')) return true; // mDNS names such as my-pc.local
  if (h == '::1' || h == '[::1]') return true;
  if (!h.contains('.') && !h.contains(':')) return true; // single-label name

  final parts = h.split('.');
  if (parts.length == 4) {
    final n = parts.map(int.tryParse).toList();
    if (n.any((v) => v == null || v < 0 || v > 255)) return false;
    final a = n[0]!, b = n[1]!;
    if (a == 10) return true; // 10.0.0.0/8, includes the emulator's 10.0.2.2
    if (a == 127) return true; // loopback
    if (a == 192 && b == 168) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    if (a == 169 && b == 254) return true; // link-local
  }
  return false;
}

/// Null when [uri] is acceptable, otherwise a short reason to show the user.
String? transportProblem(Uri uri) {
  if (!uri.hasScheme || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return 'Use an http:// or https:// address.';
  }
  if (uri.host.isEmpty) return 'The address has no host name.';
  if (uri.scheme == 'https') return null;
  if (isPrivateHost(uri.host)) return null;
  return 'Remote servers must use https://. Plain http:// is only allowed '
      'for your own computer or local network.';
}
