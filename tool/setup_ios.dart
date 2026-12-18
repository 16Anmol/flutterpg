// iOS project setup for LexNLand — runs on Windows, no Mac needed.
//
//   1. flutter create --platforms=ios --org com.lexnland .
//   2. dart run tool/setup_ios.dart
//
// Safe to run again (every step checks before changing). Codemagic runs it
// before every iOS build too.
//
// What it does:
//   • bundle id  com.lexnland.lexnland → com.lexnland.app (same as Android)
//   • minimum iOS 13 (Firebase needs it) in the Xcode project and Podfile
//   • Info.plist: permission texts for camera / photos / mic / location
//     (Apple rejects apps without them), app name, export-compliance flag,
//     UPI app schemes for Razorpay, the Firebase URL scheme for Google/Apple
//     sign-in
//   • Runner.entitlements with "Sign in with Apple"
import 'dart:io';

const bundleId = 'com.lexnland.app';
const minIos = '13.0';

void main() {
  final ios = Directory('ios');
  if (!ios.existsSync()) {
    _fail('No ios/ folder. Run first:\n'
        '  flutter create --platforms=ios --org com.lexnland .');
  }
  _pbxproj();
  _podfile();
  _entitlements();
  _infoPlist();
  stdout.writeln('\n✅ iOS project ready. Commit the ios/ folder.');
}

// ── Xcode project ────────────────────────────────────────────────────────
void _pbxproj() {
  final f = File('ios/Runner.xcodeproj/project.pbxproj');
  var s = f.readAsStringSync();
  final before = s;

  // Bundle id (keep the tests target as a sub-id).
  s = s.replaceAllMapped(
      RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);'), (m) {
    final v = m.group(1)!.trim();
    return v.endsWith('RunnerTests')
        ? 'PRODUCT_BUNDLE_IDENTIFIER = $bundleId.RunnerTests;'
        : 'PRODUCT_BUNDLE_IDENTIFIER = $bundleId;';
  });

  s = s.replaceAll(RegExp(r'IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;'),
      'IPHONEOS_DEPLOYMENT_TARGET = $minIos;');

  // Entitlements on the Runner target's build configs (the ones with the
  // plain bundle id, not RunnerTests).
  if (!s.contains('CODE_SIGN_ENTITLEMENTS')) {
    s = s.replaceAllMapped(
        RegExp(r'(\n(\s*)PRODUCT_BUNDLE_IDENTIFIER = ' +
            RegExp.escape(bundleId) +
            r';)'),
        (m) =>
            '\n${m.group(2)}CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;${m.group(1)}');
  }

  if (s != before) {
    f.writeAsStringSync(s);
    _ok('Xcode project: bundle id $bundleId, iOS $minIos, entitlements');
  } else {
    _ok('Xcode project already set');
  }
}

// ── Podfile ──────────────────────────────────────────────────────────────
void _podfile() {
  final f = File('ios/Podfile');
  if (!f.existsSync()) {
    _ok('No Podfile yet (created on first build) — Xcode setting covers it');
    return;
  }
  var s = f.readAsStringSync();
  final next = s.replaceFirst(
      RegExp(r"^#?\s*platform :ios, '[\d.]+'", multiLine: true),
      "platform :ios, '$minIos'");
  if (next != s) {
    f.writeAsStringSync(next);
    _ok('Podfile: platform :ios, $minIos');
  } else {
    _ok('Podfile already set');
  }
}

// ── Sign in with Apple capability ────────────────────────────────────────
void _entitlements() {
  final f = File('ios/Runner/Runner.entitlements');
  if (f.existsSync() &&
      f.readAsStringSync().contains('com.apple.developer.applesignin')) {
    _ok('Entitlements already set');
    return;
  }
  f.writeAsStringSync('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.developer.applesignin</key>
	<array>
		<string>Default</string>
	</array>
</dict>
</plist>
''');
  _ok('Runner.entitlements: Sign in with Apple');
}

// ── Info.plist ───────────────────────────────────────────────────────────
void _infoPlist() {
  final f = File('ios/Runner/Info.plist');
  var s = f.readAsStringSync();
  final adds = StringBuffer();

  void addString(String key, String value) {
    if (s.contains('<key>$key</key>')) return;
    adds.writeln('\t<key>$key</key>\n\t<string>$value</string>');
  }

  // Apple rejects the build if an API is used without its purpose string.
  addString('NSCameraUsageDescription',
      'LexNLand uses the camera to photograph your plot and its documents.');
  addString('NSPhotoLibraryUsageDescription',
      'LexNLand needs your photos to attach plot pictures and legal documents.');
  addString('NSPhotoLibraryAddUsageDescription',
      'LexNLand saves documents your lawyer sends you to your photos.');
  addString('NSMicrophoneUsageDescription',
      'LexNLand uses the microphone to record voice messages in chat.');
  addString('NSLocationWhenInUseUsageDescription',
      'LexNLand uses your location to show plots near you and to pin your plot on the map.');

  if (!s.contains('<key>ITSAppUsesNonExemptEncryption</key>')) {
    // Only standard HTTPS → no export-compliance paperwork per build.
    adds.writeln('\t<key>ITSAppUsesNonExemptEncryption</key>\n\t<false/>');
  }

  // Razorpay opens UPI apps — iOS must be told which ones it may query.
  if (!s.contains('<key>LSApplicationQueriesSchemes</key>')) {
    adds.writeln('\t<key>LSApplicationQueriesSchemes</key>\n\t<array>');
    for (final scheme in [
      'tez', 'phonepe', 'paytmmp', 'credpay', 'bhim', 'mobikwik',
      'upi', 'https', 'tel', 'mailto',
    ]) {
      adds.writeln('\t\t<string>$scheme</string>');
    }
    adds.writeln('\t</array>');
  }

  // Firebase OAuth (Google / Apple via signInWithProvider) returns to the app
  // through a URL scheme built from the iOS app id.
  final scheme = _firebaseUrlScheme();
  if (scheme != null && !s.contains(scheme)) {
    adds.writeln('\t<key>CFBundleURLTypes</key>\n\t<array>\n\t\t<dict>\n'
        '\t\t\t<key>CFBundleTypeRole</key>\n\t\t\t<string>Editor</string>\n'
        '\t\t\t<key>CFBundleURLSchemes</key>\n\t\t\t<array>\n'
        '\t\t\t\t<string>$scheme</string>\n\t\t\t</array>\n\t\t</dict>\n\t</array>');
  }

  // App name under the icon.
  s = s.replaceFirstMapped(
      RegExp(r'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)'),
      (m) => '${m.group(1)}LexNLand${m.group(2)}');

  if (adds.isEmpty) {
    f.writeAsStringSync(s);
    _ok('Info.plist already set');
    return;
  }
  final i = s.lastIndexOf('</dict>');
  s = '${s.substring(0, i)}${adds.toString()}${s.substring(i)}';
  f.writeAsStringSync(s);
  _ok('Info.plist: permissions, UPI schemes, export flag'
      '${scheme != null ? ', Firebase URL scheme' : ''}');
}

/// "app-1-756869712541-ios-abc123" from the iOS appId in firebase_options.dart
String? _firebaseUrlScheme() {
  final f = File('lib/firebase_options.dart');
  if (!f.existsSync()) return null;
  final s = f.readAsStringSync();
  final iosBlock = RegExp(r'FirebaseOptions ios = FirebaseOptions\(([\s\S]*?)\);')
      .firstMatch(s)
      ?.group(1);
  final appId =
      RegExp(r"appId:\s*'([^']+)'").firstMatch(iosBlock ?? '')?.group(1);
  if (appId == null || !appId.contains(':ios:')) {
    stdout.writeln('⚠️  lib/firebase_options.dart has no iOS app id yet '
        '(it still uses the web one).\n'
        '   Add an iOS app with bundle id $bundleId in the Firebase console, run\n'
        '   "flutterfire configure", then run this script again.');
    return null;
  }
  return 'app-${appId.replaceAll(':', '-')}';
}

void _ok(String m) => stdout.writeln('✔ $m');
Never _fail(String m) {
  stderr.writeln('✖ $m');
  exit(1);
}
