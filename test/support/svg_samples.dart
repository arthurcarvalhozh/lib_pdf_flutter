import 'dart:convert';
import 'dart:io';

/// SVGs dos testes: um por recurso.
abstract final class SvgSamples {
  static const paths = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <path d="M10 50 C10 10 50 10 50 50 S90 90 90 50" fill="none" stroke="#d81b60" stroke-width="6" stroke-linecap="round"/>
  <path fill-rule="evenodd" fill="#1e88e5" d="M50 5 A20 20 0 1 1 49.9 5 Z M50 15 A10 10 0 1 1 49.9 15 Z"/>
  <path d="M10 70 L40 70 L25 95 Z" fill="#43a047" stroke="#000" stroke-width="2" stroke-linejoin="round"/>
  <rect x="55" y="68" width="35" height="24" rx="8" fill="#fdd835" fill-opacity="0.6"/>
  <line x1="5" y1="5" x2="30" y2="20" stroke="#5e35b1" stroke-width="3" stroke-dasharray="6 3"/>
</svg>''';

  static const gradients = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <defs>
    <linearGradient id="a" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#e53935"/><stop offset="0.5" stop-color="#fdd835"/><stop offset="1" stop-color="#1e88e5"/>
    </linearGradient>
    <radialGradient id="b" cx="0.4" cy="0.4" r="0.6">
      <stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#43a047"/>
    </radialGradient>
    <linearGradient id="c" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="#000000"/><stop offset="1" stop-color="#000000" stop-opacity="0"/>
    </linearGradient>
    <radialGradient id="d" gradientUnits="userSpaceOnUse" cx="75" cy="75" r="20" gradientTransform="matrix(1 0 0 0.6 0 30)">
      <stop offset="0" stop-color="#8e24aa"/><stop offset="1" stop-color="#fb8c00"/>
    </radialGradient>
  </defs>
  <rect x="5" y="5" width="40" height="40" rx="6" fill="url(#a)"/>
  <circle cx="75" cy="25" r="20" fill="url(#b)"/>
  <rect x="5" y="55" width="40" height="40" fill="url(#c)"/>
  <ellipse cx="75" cy="75" rx="20" ry="20" fill="url(#d)"/>
</svg>''';

  /// Recorte, máscara por luminosidade, máscara por alfa e grupo com
  /// opacidade (os dois círculos sobrepostos não podem aparecer um através do
  /// outro).
  static const layers = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <defs>
    <clipPath id="c"><circle cx="25" cy="25" r="18"/></clipPath>
    <mask id="m"><rect x="55" y="5" width="40" height="40" fill="#fff"/><circle cx="75" cy="25" r="10" fill="#000"/></mask>
    <linearGradient id="f" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#000"/></linearGradient>
    <mask id="g"><rect x="5" y="55" width="40" height="40" fill="url(#f)"/></mask>
  </defs>
  <rect x="5" y="5" width="40" height="40" fill="#1e88e5" clip-path="url(#c)"/>
  <rect x="55" y="5" width="40" height="40" fill="#e53935" mask="url(#m)"/>
  <rect x="5" y="55" width="40" height="40" fill="#43a047" mask="url(#g)"/>
  <g opacity="0.5"><circle cx="68" cy="75" r="14" fill="#000"/><circle cx="82" cy="75" r="14" fill="#fb8c00"/></g>
</svg>''';

  static const icon =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
      '<path d="M12 2 L22 20 H2 Z" fill="#000"/><circle cx="12" cy="15" r="2" fill="#fff" fill-opacity="0.5"/></svg>';

  static const text = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 160 60" font-family="Montserrat">
  <text x="5" y="20" font-size="14" fill="#1e88e5">Pressão</text>
  <text x="80" y="40" font-size="12" font-weight="bold" text-anchor="middle" fill="#e53935">10 bar</text>
  <text x="155" y="55" font-size="10" text-anchor="end" fill="#000">fim <tspan fill="#43a047">verde</tspan></text>
</svg>''';

  static const pattern = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <defs><pattern id="p" width="10" height="10" patternUnits="userSpaceOnUse"><circle cx="5" cy="5" r="3" fill="#e53935"/></pattern></defs>
  <rect x="5" y="5" width="90" height="90" fill="url(#p)"/>
</svg>''';

  static String withImage(String file) {
    final data = base64Encode(File(file).readAsBytesSync());
    final type = file.endsWith('.png') ? 'png' : 'jpeg';
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 64">'
        '<image width="96" height="64" href="data:image/$type;base64,$data"/>'
        '<circle cx="48" cy="32" r="12" fill="#ffffff"/></svg>';
  }
}
