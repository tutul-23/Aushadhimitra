import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// Contract-identical normalisation:
/// lowercase -> Unicode NFKD -> drop combining marks ->
/// replace every char not in [a-z0-9] with a space -> collapse spaces -> trim.
String normalizeText(String input) {
  var s = input.toLowerCase();
  s = unorm.nfkd(s);
  s = s.replaceAll(RegExp(r'[\u0300-\u036f]'), '');
  s = s.replaceAll(RegExp(r'[^a-z0-9]'), ' ');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return s;
}
