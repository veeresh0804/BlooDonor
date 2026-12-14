import 'dart:convert';
import 'dart:js_interop';

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external _Blob(JSArray<JSString> parts, _BlobOptions options);
}

extension type _BlobOptions._(JSObject _) implements JSObject {
  external _BlobOptions({String type});
}

@JS('URL.createObjectURL')
external String _createObjectUrl(_Blob blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectUrl(String url);

Uri certificatePrintUrl(Map<dynamic, dynamic> record) {
  String field(String key) {
    final value = record[key];
    if (value is! String && value is! int) {
      throw const FormatException('Invalid certificate record');
    }
    return const HtmlEscape().convert(value.toString());
  }

  final details = {
    'Hospital': field('hospitalName'),
    'City': field('city'),
    'Donation date': field('donatedAt'),
    'Recorded blood group': field('bloodGroup'),
    'Donation type': field('donationType').replaceAll('_', ' '),
    'Units donated': field('units'),
    'Certificate ID': field('certificateId'),
  };
  final html =
      '''
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy"
      content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>BlooDonor donation certificate</title>
<style>
  body { color: #17212d; margin: 0 auto; padding: 24px; max-width: 680px;
         font: 16px/1.6 system-ui, sans-serif; }
  main { border: 2px solid #b91c32; padding: 24px; overflow-wrap: anywhere; }
  h1 { color: #881527; line-height: 1.2; }
  dt { font-weight: 700; }
  dd { margin: 0 0 10px; }
  @media print { aside { display: none; } }
</style>
<body>
<aside><p>Use your browser’s Print menu to print or save as PDF.</p></aside>
<main>
  <p>BlooDonor</p>
  <h1>Blood donation certificate</h1>
  <p>Presented to <strong dir="auto">${field('donorName')}</strong></p>
  <dl>
    ${details.entries.map((entry) => '<dt>${entry.key}</dt><dd dir="auto">${entry.value}</dd>').join('\n')}
  </dl>
</main>
</body>
</html>
''';
  return Uri.parse(
    _createObjectUrl(
      _Blob([html.toJS].toJS, _BlobOptions(type: 'text/html;charset=utf-8')),
    ),
  );
}

void releaseCertificatePrintUrl(Uri url) {
  if (url.scheme == 'blob') _revokeObjectUrl(url.toString());
}
