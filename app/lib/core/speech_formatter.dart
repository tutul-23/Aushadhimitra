/// Cleans clinical abbreviations and builds warm, natural spoken scripts.
String humanizeForSpeech(String raw, {String lang = 'en'}) {
  var s = raw.replaceAll('|', '. ').replaceAll(';', ', ');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  final mgWord = lang == 'hi'
      ? 'मिलीग्राम'
      : (lang == 'kn' ? 'ಮಿಲಿಗ್ರಾಂ' : 'milligrams');
  final mcgWord = lang == 'hi'
      ? 'माइक्रोग्राम'
      : (lang == 'kn' ? 'ಮೈಕ್ರೋಗ್ರಾಂ' : 'micrograms');
  final mlWord = lang == 'hi'
      ? 'मिलीलीटर'
      : (lang == 'kn' ? 'ಮಿಲಿಲೀಟರ್' : 'milliliters');
  final perWord = lang == 'hi'
      ? 'प्रति'
      : (lang == 'kn' ? 'ಪ್ರತಿ' : 'per');

  s = s.replaceAllMapped(
    RegExp(r'(\d+(?:\.\d+)?)\s*mg/ml\b', caseSensitive: false),
    (m) => '${m.group(1)} $mgWord $perWord $mlWord',
  );
  s = s.replaceAllMapped(
    RegExp(r'(\d+(?:\.\d+)?)\s*mg\b', caseSensitive: false),
    (m) => '${m.group(1)} $mgWord',
  );
  s = s.replaceAllMapped(
    RegExp(r'(\d+(?:\.\d+)?)\s*mcg\b', caseSensitive: false),
    (m) => '${m.group(1)} $mcgWord',
  );
  s = s.replaceAllMapped(
    RegExp(r'(\d+(?:\.\d+)?)\s*ml\b', caseSensitive: false),
    (m) => '${m.group(1)} $mlWord',
  );
  if (lang == 'en') {
    s = s.replaceAll(RegExp(r'\be\.g\.', caseSensitive: false), 'for example');
    s = s.replaceAll(RegExp(r'\bi\.e\.', caseSensitive: false), 'that is');
  }
  s = s.replaceAll(RegExp(r'\.\.\.$'), '.');
  return s.trim();
}

String buildHumanizedMedicineScript({
  required String lang,
  required String brandDisplay,
  required Map<String, dynamic>? medInfo,
  required List<String> interactionAlerts,
  required Map<String, dynamic> sections,
}) {
  final buf = StringBuffer();
  final mol = (medInfo?['molecule'] ?? '').toString();
  final rawStr = (medInfo?['strength'] ?? '').toString();
  final strength = (rawStr.isNotEmpty && rawStr != 'NA')
      ? humanizeForSpeech(rawStr, lang: lang)
      : '';
  final form = (medInfo?['form'] ?? '').toString();

  if (lang == 'hi') {
    buf.write('$brandDisplay के बारे में मुख्य जानकारी सुनिए। ');
    if (mol.isNotEmpty) {
      buf.write('इसमें सक्रिय घटक $mol');
      if (strength.isNotEmpty) buf.write(', $strength');
      if (form.isNotEmpty) buf.write(' $form');
      buf.write(' है। ');
    }
    for (final alert in interactionAlerts) {
      buf.write('महत्वपूर्ण चेतावनी: ${humanizeForSpeech(alert, lang: lang)} ');
    }
    final labels = {
      'purpose': 'इसे क्यों लिया जाता है। ',
      'timing': 'खुराक और सही समय। ',
      'precautions': 'ध्यान रखने योग्य सावधानियाँ। ',
      'warning_signs': 'चेतावनी के लक्षण। ',
    };
    for (final entry in labels.entries) {
      final items = sections[entry.key] as List<dynamic>? ?? [];
      if (items.isNotEmpty) {
        buf.write(entry.value);
        for (final item in items) {
          buf.write('${humanizeForSpeech((item as Map<String, dynamic>)["text"].toString(), lang: lang)} ');
        }
      }
    }
    buf.write('यह केवल जानकारी के लिए है। कृपया अपने डॉक्टर या फार्मासिस्ट से सलाह अवश्य लें।');
    return buf.toString();
  }

  if (lang == 'kn') {
    buf.write('$brandDisplay ಕುರಿತು ಪ್ರಮುಖ ಮಾಹಿತಿ ಇಲ್ಲಿದೆ. ');
    if (mol.isNotEmpty) {
      buf.write('ಇದರಲ್ಲಿ $mol');
      if (strength.isNotEmpty) buf.write(', $strength');
      if (form.isNotEmpty) buf.write(' $form');
      buf.write(' ಇದೆ. ');
    }
    for (final alert in interactionAlerts) {
      buf.write('ಮುಖ್ಯ ಎಚ್ಚರಿಕೆ: ${humanizeForSpeech(alert, lang: lang)} ');
    }
    final labels = {
      'purpose': 'ಇದನ್ನು ಏಕೆ ತೆಗೆದುಕೊಳ್ಳಬೇಕು. ',
      'timing': 'ಸೇವನೆಯ ವಿಧಾನ ಮತ್ತು ಸಮಯ. ',
      'precautions': 'ಮುಖ್ಯ ಮುನ್ನೆಚ್ಚರಿಕೆಗಳು. ',
      'warning_signs': 'ಗಮನಿಸಬೇಕಾದ ಎಚ್ಚರಿಕೆ ಚಿಹ್ನೆಗಳು. ',
    };
    for (final entry in labels.entries) {
      final items = sections[entry.key] as List<dynamic>? ?? [];
      if (items.isNotEmpty) {
        buf.write(entry.value);
        for (final item in items) {
          buf.write('${humanizeForSpeech((item as Map<String, dynamic>)["text"].toString(), lang: lang)} ');
        }
      }
    }
    buf.write('ಇದು ಕೇವಲ ಮಾಹಿತಿಗಾಗಿ ಮಾತ್ರ. ದಯವಿಟ್ಟು ನಿಮ್ಮ ವೈದ್ಯರು ಅಥವಾ ಔಷಧಿಕಾರರನ್ನು ಸಂಪರ್ಕಿಸಿ.');
    return buf.toString();
  }

  // English warm conversational guide
  buf.write("Here is your guide for $brandDisplay. ");
  if (mol.isNotEmpty) {
    buf.write('Its active ingredient is $mol');
    if (strength.isNotEmpty) buf.write(', $strength');
    if (form.isNotEmpty) buf.write(' $form');
    buf.write('. ');
  }
  for (final alert in interactionAlerts) {
    buf.write('Important interaction alert. ${humanizeForSpeech(alert)} ');
  }
  final labels = {
    'purpose': 'Why this medicine is used. ',
    'timing': 'How and when to take it. ',
    'precautions': 'Important precautions. ',
    'warning_signs': 'Warning signs to watch for. ',
  };
  for (final entry in labels.entries) {
    final items = sections[entry.key] as List<dynamic>? ?? [];
    if (items.isNotEmpty) {
      buf.write(entry.value);
      for (final item in items) {
        buf.write('${humanizeForSpeech((item as Map<String, dynamic>)["text"].toString())} ');
      }
    }
  }
  buf.write('Please remember, this is an informational guide only. Always confirm with your doctor or pharmacist.');
  return buf.toString();
}
