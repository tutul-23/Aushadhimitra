/// UI labels in English, Hindi, and Kannada (hi/kn labels marked for native-speaker review).
class AppStrings {
  static String t(String lang, String key) {
    final map = switch (lang) {
      'hi' => _hi,
      'kn' => _kn,
      _ => _en,
    };
    return map[key] ?? _en[key] ?? key;
  }

  static const Map<String, String> _en = {
    'app_title': 'AushadhiMitra',
    'subtitle': 'Voice-Based Medicine & Interaction Guide',
    'scan_camera': 'Scan Medicine Label (Camera)',
    'scan_gallery': 'Pick Strip Photo (Gallery)',
    'search_hint':
        'Enter brand name or paste OCR strip text (e.g. Dolo 500, PAN 40)',
    'find_medicine': 'Find Medicine',
    'my_medicines': 'My Medicines',
    'check_multiple': 'Check 2–3+ Medicines Together',
    'browse_dataset': 'View Full Dataset (300 Medicines)',
    'language_label': 'Language',
    'quick_examples':
        'Sample medicines from the 300-medicine database (tap to test):',
    'confirm_title': 'Confirm Medicine',
    'is_this': 'Is this your medicine?',
    'which_med': 'Which medicine is this?',
    'not_found_title': 'Not in database',
    'not_found_body':
        'No matching medicine was found in the local database. Please check the brand spelling or consult a pharmacist.',
    'confirm_btn': 'Yes, Confirm',
    'other_matches': 'Other possible matches',
    'composition_title': 'What is in this medicine',
    'molecule_label': 'Active ingredient',
    'strength_label': 'Strength',
    'form_label': 'Form',
    'interaction_title': 'Side Effects & Interaction Check',
    'no_interactions_saved':
        'No known interactions found with your saved medicines (60 curated pairs checked).',
    'no_saved_yet':
        'Save medicines to My Medicines to automatically check for interactions when scanning new ones.',
    'speak_replay': 'Speak / Replay',
    'stop_speaking': 'Pause / Stop',
    'speech_rate': 'Voice Speed',
    'slow': 'Slow',
    'normal': 'Normal',
    'fast': 'Fast',
    'save_to_list': 'Save to My Medicines',
    'saved_in_list': 'Saved in My Medicines',
    'saved_snackbar': 'Saved to My Medicine List',
    'sources': 'Source',
    'purpose': 'Why Take It (Purpose)',
    'timing': 'Dosage & Timing',
    'precautions': 'Features & Precautions',
    'warning_signs': 'Warning Signs & Side Effects',
    'interactions_heading': 'Interaction Warnings Across Your List',
    'speak_interactions': 'Speak Warnings',
    'saved_on_device': 'Saved on this device only (private, no login).',
    'add_two_prompt':
        'Save 2 or more medicines (e.g. Aspirin + Warfarin or Amlodipine + Sildenafil) to check interactions.',
    'no_pair_interactions':
        'No known interactions found among your saved medicines.',
    'unverified_banner':
        'DRAFT / UNVERIFIED DATA — FOR INFORMATIONAL DEMO ONLY',
    'batch_eval': 'Batch Eval',
  };

  // Needs native Hindi speaker review before release.
  static const Map<String, String> _hi = {
    'app_title': 'औषधिमित्र',
    'subtitle': 'आवाज़-आधारित दवा और इंटरैक्शन मार्गदर्शिका',
    'scan_camera': 'दवा का लेबल स्कैन करें (कैमरा)',
    'scan_gallery': 'पत्ते की फोटो चुनें (गैलरी)',
    'search_hint': 'ब्रांड नाम या OCR टेक्स्ट लिखें (जैसे Dolo 500, PAN 40)',
    'find_medicine': 'दवा खोजें',
    'my_medicines': 'मेरी दवाइयाँ',
    'check_multiple': '2–3+ दवाइयाँ एक साथ जांचें',
    'browse_dataset': 'पूरा डेटासेट देखें (300 दवाइयाँ)',
    'language_label': 'भाषा',
    'quick_examples': '300-दवा डेटाबेस के नमूने (जांचने के लिए टैप करें):',
    'confirm_title': 'दवा की पुष्टि करें',
    'is_this': 'क्या यह आपकी दवा है?',
    'which_med': 'यह कौन सी दवा है?',
    'not_found_title': 'डेटाबेस में नहीं मिला',
    'not_found_body':
        'स्थानीय डेटाबेस में कोई मिलती-जुलती दवा नहीं मिली। कृपया नाम जांचें या फार्मासिस्ट से सलाह लें।',
    'confirm_btn': 'हाँ, पुष्टि करें',
    'other_matches': 'अन्य संभावित विकल्प',
    'composition_title': 'इस दवा में क्या है (सामग्री)',
    'molecule_label': 'सक्रिय घटक',
    'strength_label': 'मात्रा',
    'form_label': 'रूप',
    'interaction_title': 'दुष्प्रभाव और इंटरैक्शन जांच',
    'no_interactions_saved':
        'आपकी सहेजी गई दवाओं के साथ कोई ज्ञात इंटरैक्शन नहीं मिला (60 जोड़े जांचे गए)।',
    'no_saved_yet':
        'नई दवाएं स्कैन करते समय स्वतः जांच के लिए अपनी दवाएं सूची में सहेजें।',
    'speak_replay': 'सुनें / दोबारा चलाएं',
    'stop_speaking': 'रोकें',
    'speech_rate': 'आवाज़ की गति',
    'slow': 'धीमी',
    'normal': 'सामान्य',
    'fast': 'तेज़',
    'save_to_list': 'मेरी दवाइयों में सहेजें',
    'saved_in_list': 'सूची में सहेजा गया',
    'saved_snackbar': 'मेरी दवा सूची में सहेजा गया',
    'sources': 'स्रोत',
    'purpose': 'क्यों लें (उद्देश्य)',
    'timing': 'खुराक और समय',
    'precautions': 'विशेषताएं और सावधानियां',
    'warning_signs': 'चेतावनी के संकेत और दुष्प्रभाव',
    'interactions_heading': 'आपकी दवाइयों के बीच इंटरैक्शन चेतावनी',
    'speak_interactions': 'चेतावनी सुनें',
    'saved_on_device': 'केवल इसी डिवाइस पर सहेजा गया (निजी, बिना लॉगिन)।',
    'add_two_prompt':
        'इंटरैक्शन जांचने के लिए 2 या अधिक दवाएं जोड़ें (जैसे Aspirin + Warfarin)।',
    'no_pair_interactions':
        'आपकी सहेजी गई दवाओं के बीच कोई ज्ञात इंटरैक्शन नहीं मिला।',
    'unverified_banner': 'ड्राफ्ट / असत्यापित डेटा — केवल जानकारी डेमो के लिए',
    'batch_eval': 'बैच मूल्यांकन',
  };

  // Needs native Kannada speaker review before release.
  static const Map<String, String> _kn = {
    'app_title': 'ಔಷಧಿಮಿತ್ರ',
    'subtitle': 'ಧ್ವನಿ ಆಧಾರಿತ ಔಷಧ ಮತ್ತು ಪರಸ್ಪರ ಕ್ರಿಯೆ ಮಾರ್ಗದರ್ಶಿ',
    'scan_camera': 'ಔಷಧ ಲೇಬಲ್ ಸ್ಕ್ಯಾನ್ ಮಾಡಿ (ಕ್ಯಾಮೆರಾ)',
    'scan_gallery': 'ಫೋಟೋ ಆಯ್ಕೆಮಾಡಿ (ಗ್ಯಾಲರಿ)',
    'search_hint':
        'ಬ್ರ್ಯಾಂಡ್ ಹೆಸರು ಅಥವಾ OCR ಪಠ್ಯ ನಮೂದಿಸಿ (ಉದಾ. Dolo 500, PAN 40)',
    'find_medicine': 'ಔಷಧ ಹುಡುಕಿ',
    'my_medicines': 'ನನ್ನ ಔಷಧಿಗಳು',
    'check_multiple': '2–3+ ಔಷಧಿಗಳನ್ನು ಒಟ್ಟಿಗೆ ಪರಿಶೀಲಿಸಿ',
    'browse_dataset': 'ಪೂರ್ಣ ಡೇಟಾಸೆಟ್ ನೋಡಿ (300 ಔಷಧಿಗಳು)',
    'language_label': 'ಭಾಷೆ',
    'quick_examples': '300 ಔಷಧ ಡೇಟಾಬೇಸ್‌ನ ಮಾದರಿಗಳು (ಪರೀಕ್ಷಿಸಲು ಟ್ಯಾಪ್ ಮಾಡಿ):',
    'confirm_title': 'ಔಷಧವನ್ನು ದೃಢೀಕರಿಸಿ',
    'is_this': 'ಇದು ನಿಮ್ಮ ಔಷಧವೇ?',
    'which_med': 'ಇದು ಯಾವ ಔಷಧ?',
    'not_found_title': 'ಡೇಟಾಬೇಸ್‌ನಲ್ಲಿ ಕಂಡುಬಂದಿಲ್ಲ',
    'not_found_body':
        'ಸ್ಥಳೀಯ ಡೇಟಾಬೇಸ್‌ನಲ್ಲಿ ಹೊಂದಾಣಿಕೆಯಾಗುವ ಔಷಧ ಕಂಡುಬಂದಿಲ್ಲ. ಹೆಸರನ್ನು ಪರಿಶೀಲಿಸಿ ಅಥವಾ ಔಷಧಿಕಾರರನ್ನು ಸಂಪರ್ಕಿಸಿ.',
    'confirm_btn': 'ಹೌದು, ದೃಢೀಕರಿಸಿ',
    'other_matches': 'ಇತರ ಸಂಭಾವ್ಯ ಆಯ್ಕೆಗಳು',
    'composition_title': 'ಈ ಔಷಧದಲ್ಲಿ ಏನಿದೆ (ಘಟಕಾಂಶ)',
    'molecule_label': 'ಸಕ್ರಿಯ ಘಟಕ',
    'strength_label': 'ಪ್ರಮಾಣ',
    'form_label': 'ರೂಪ',
    'interaction_title': 'ಅಡ್ಡಪರಿಣಾಮಗಳು ಮತ್ತು ಪರಸ್ಪರ ಕ್ರಿಯೆ ಪರಿಶೀಲನೆ',
    'no_interactions_saved':
        'ನಿಮ್ಮ ಉಳಿಸಿದ ಔಷಧಿಗಳೊಂದಿಗೆ ಯಾವುದೇ ತಿಳಿದಿರುವ ಪರಸ್ಪರ ಕ್ರಿಯೆ ಕಂಡುಬಂದಿಲ್ಲ.',
    'no_saved_yet':
        'ಹೊಸ ಔಷಧಿಗಳನ್ನು ಪರಿಶೀಲಿಸಲು ನಿಮ್ಮ ಔಷಧಿಗಳನ್ನು ಪಟ್ಟಿಗೆ ಉಳಿಸಿ.',
    'speak_replay': 'ಆಲಿಸಿ / ಮರುಪ್ಲೇ',
    'stop_speaking': 'ನಿಲ್ಲಿಸಿ',
    'speech_rate': 'ಧ್ವನಿ ವೇಗ',
    'slow': 'ನಿಧಾನ',
    'normal': 'ಸಾಮಾನ್ಯ',
    'fast': 'ವೇಗ',
    'save_to_list': 'ನನ್ನ ಔಷಧಿಗಳಿಗೆ ಉಳಿಸಿ',
    'saved_in_list': 'ಪಟ್ಟಿಯಲ್ಲಿ ಉಳಿಸಲಾಗಿದೆ',
    'saved_snackbar': 'ನನ್ನ ಔಷಧ ಪಟ್ಟಿಗೆ ಉಳಿಸಲಾಗಿದೆ',
    'sources': 'ಮೂಲ',
    'purpose': 'ಏಕೆ ತೆಗೆದುಕೊಳ್ಳಬೇಕು (ಉದ್ದೇಶ)',
    'timing': 'ಸೇವನೆ ಮತ್ತು ಸಮಯ',
    'precautions': 'ವೈಶಿಷ್ಟ್ಯಗಳು ಮತ್ತು ಮುನ್ನೆಚ್ಚರಿಕೆಗಳು',
    'warning_signs': 'ಎಚ್ಚರಿಕೆ ಚಿಹ್ನೆಗಳು ಮತ್ತು ಅಡ್ಡಪರಿಣಾಮಗಳು',
    'interactions_heading': 'ನಿಮ್ಮ ಔಷಧಿಗಳ ನಡುವಿನ ಪರಸ್ಪರ ಕ್ರಿಯೆ ಎಚ್ಚರಿಕೆಗಳು',
    'speak_interactions': 'ಎಚ್ಚರಿಕೆ ಆಲಿಸಿ',
    'saved_on_device': 'ಈ ಸಾಧನದಲ್ಲಿ ಮಾತ್ರ ಉಳಿಸಲಾಗಿದೆ.',
    'add_two_prompt':
        'ಪರಸ್ಪರ ಕ್ರಿಯೆಗಳನ್ನು ಪರಿಶೀಲಿಸಲು 2 ಅಥವಾ ಹೆಚ್ಚು ಔಷಧಿಗಳನ್ನು ಉಳಿಸಿ.',
    'no_pair_interactions':
        'ನಿಮ್ಮ ಉಳಿಸಿದ ಔಷಧಿಗಳ ನಡುವೆ ಯಾವುದೇ ತಿಳಿದಿರುವ ಪರಸ್ಪರ ಕ್ರಿಯೆ ಕಂಡುಬಂದಿಲ್ಲ.',
    'unverified_banner': 'ಕರಡು / ಪರಿಶೀಲಿಸದ ಡೇಟಾ — ಮಾಹಿತಿ ಡೆಮೊಗಾಗಿ ಮಾತ್ರ',
    'batch_eval': 'ಬ್ಯಾಚ್ ಮೌಲ್ಯಮಾಪನ',
  };
}
