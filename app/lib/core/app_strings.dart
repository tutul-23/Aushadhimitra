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

  static String tf(String lang, String key, Map<String, Object> vars) {
    var out = t(lang, key);
    vars.forEach((k, v) {
      out = out.replaceAll('{$k}', v.toString());
    });
    return out;
  }

  static const Map<String, String> _en = {
    'app_title': 'AushadhiMitra',
    'draft_badge': 'DRAFT DATA',
    'draft_badge_debug': 'DRAFT / UNVERIFIED DATA',
    'disclaimer':
        'Informational aid only. Not a substitute for a doctor or pharmacist.',
    'subtitle': 'Voice-Based Medicine & Interaction Guide',
    'hero_desc':
        'Scan any medicine strip or search by name to hear its composition, purpose, dosage timing, and interaction warnings in English, Hindi, or Kannada.',
    'hero_pill_meds': '{n} Medicines',
    'hero_pill_inters': '{n} Interaction Pairs',
    'hero_pill_private': 'On-Device OCR • Private',
    'scan_camera_title': 'Scan with Camera',
    'scan_camera_sub': 'Live camera strip or prescription scan',
    'scan_gallery_title': 'Upload Strip Photo',
    'scan_gallery_sub': 'Choose a medicine photo from your device',
    'or_search': 'OR SEARCH BY BRAND / OCR TEXT',
    'search_hint': 'e.g. Dolo 500, Azithral, PAN 40, Warfarin',
    'find_medicine': 'Find Medicine',
    'try_sample_ocr': 'Try Sample OCR ("DOLO 500 IP...")',
    'instant_demo_inter': 'Instant Demo: Aspirin + Warfarin',
    'my_medicines': 'My Medicines',
    'check_multiple': 'Check 2–3+ Medicines Together',
    'browse_dataset': 'View Full Dataset (300 Medicines)',
    'see_all_300': 'See All 300',
    'language_label': 'Language',
    'quick_examples':
        'Sample medicines from the 300-medicine database (tap to test):',
    'cat_all': 'All',
    'cat_fever': 'Fever & Pain',
    'cat_heart': 'Heart & BP',
    'cat_diabetes': 'Diabetes',
    'cat_abx': 'Antibiotics & Gastro',
    'confirm_title': 'Confirm Medicine',
    'search_query_label': 'Search query: "{q}"',
    'back_to_search': 'Back to Search',
    'match_pct': '{pct}% match',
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
    'mode_label': 'Mode: {mode}',
    'interaction_title': 'Side Effects & Interaction Check',
    'no_interactions_saved':
        'No known interactions found with your saved medicines (60 curated pairs checked).',
    'no_saved_yet':
        'Save medicines to My Medicines to automatically check for interactions when scanning new ones.',
    'speak_replay': 'Speak / Replay',
    'speaking_now': 'Speaking...',
    'stop_speaking': 'Pause / Stop',
    'speech_rate': 'Voice Speed',
    'voice_label': 'Voice: {name}',
    'slow': 'Slow',
    'normal': 'Normal',
    'fast': 'Fast',
    'save_to_list': 'Save to My Medicines',
    'saved_in_list': 'Saved in My Medicines',
    'saved_snackbar': 'Saved to My Medicine List',
    'sources': 'Source',
    'source_label': 'Source: {id}',
    'source_ids_label': 'Source IDs: {ids}',
    'close_btn': 'Close',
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
    'add_together_title': 'Add Medicines You Take Together',
    'add_together_sub':
        'Type one medicine at a time or enter 2–4 separated by commas (e.g. "Ecosprin 75, Warfarin, Atorva") to check interactions and duplicate ingredients.',
    'add_together_hint': 'e.g. Ecosprin 75, Warfarin, Atorva',
    'add_btn': 'Add',
    'preset_2drug': '2-Drug: Aspirin + Warfarin',
    'preset_3drug': '3-Drug: Atorvastatin + Fluconazole + Colchicine',
    'preset_clear': '3-Drug Clear: Dolo 500 + PAN 40 + Metformin',
    'pairs_screened': '{n} medicines • {pairs} pairs screened against 60 curated pairs',
    'dup_ingredient':
        'DUPLICATE INGREDIENT: {mol} appears in {count} medicines in your list. Taking multiple brands of the same ingredient may cause double dosing.',
    'clear_all': 'Clear All',
    'no_meds_added':
        'No medicines added yet. Type above or tap a preset regimen to test multi-medicine screening.',
    'tab_meds': 'Medicines ({n})',
    'tab_inters': 'Interaction Pairs ({n})',
    'sev_all': 'ALL',
    'sev_major': 'MAJOR',
    'sev_moderate': 'MODERATE',
    'filter_meds_hint':
        'Filter by brand, molecule, or form (e.g. Dolo, Paracetamol, tablet)...',
    'filter_inters_hint':
        'Filter interactions (e.g. warfarin, aspirin, atorvastatin)...',
    'showing_meds':
        'Showing {shown} of {total} medicines (tap any entry to view full guidance)',
    'showing_inters':
        'Showing {shown} of {total} curated interaction pairs',
    'brands_prefix': 'Brands: {brands}',
    'batch_eval': 'Batch Eval',
  };

  // Needs native Hindi speaker review before release.
  static const Map<String, String> _hi = {
    'app_title': 'औषधिमित्र',
    'draft_badge': 'ड्राफ्ट डेटा',
    'draft_badge_debug': 'ड्राफ्ट / असत्यापित डेटा',
    'disclaimer':
        'केवल जानकारी सहायता। यह डॉक्टर या फार्मासिस्ट का विकल्प नहीं है।',
    'subtitle': 'आवाज़-आधारित दवा और इंटरैक्शन मार्गदर्शिका',
    'hero_desc':
        'किसी भी दवा के पत्ते को स्कैन करें या नाम से खोजें और अंग्रेज़ी, हिंदी या कन्नड़ में उसकी सामग्री, उद्देश्य, खुराक का समय और इंटरैक्शन चेतावनी सुनें।',
    'hero_pill_meds': '{n} दवाइयाँ',
    'hero_pill_inters': '{n} इंटरैक्शन जोड़े',
    'hero_pill_private': 'ऑन-डिवाइस OCR • निजी',
    'scan_camera_title': 'कैमरे से स्कैन करें',
    'scan_camera_sub': 'लाइव कैमरे से पत्ते या पर्चे को स्कैन करें',
    'scan_gallery_title': 'दवा की फोटो अपलोड करें',
    'scan_gallery_sub': 'अपने डिवाइस से दवा के पत्ते की फोटो चुनें',
    'or_search': 'या ब्रांड नाम / OCR टेक्स्ट से खोजें',
    'search_hint': 'जैसे Dolo 500, Azithral, PAN 40, Warfarin',
    'find_medicine': 'दवा खोजें',
    'try_sample_ocr': 'नमूना OCR आज़माएं ("DOLO 500 IP...")',
    'instant_demo_inter': 'त्वरित डेमो: Aspirin + Warfarin',
    'my_medicines': 'मेरी दवाइयाँ',
    'check_multiple': '2–3+ दवाइयाँ एक साथ जांचें',
    'browse_dataset': 'पूरा डेटासेट देखें (300 दवाइयाँ)',
    'see_all_300': 'सभी 300 देखें',
    'language_label': 'भाषा',
    'quick_examples': '300-दवा डेटाबेस के नमूने (जांचने के लिए टैप करें):',
    'cat_all': 'सभी',
    'cat_fever': 'बुखार और दर्द',
    'cat_heart': 'हृदय और बीपी',
    'cat_diabetes': 'मधुमेह',
    'cat_abx': 'एंटीबायोटिक और पेट',
    'confirm_title': 'दवा की पुष्टि करें',
    'search_query_label': 'खोज शब्द: "{q}"',
    'back_to_search': 'खोज पर वापस जाएं',
    'match_pct': '{pct}% मिलान',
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
    'mode_label': 'मोड: {mode}',
    'interaction_title': 'दुष्प्रभाव और इंटरैक्शन जांच',
    'no_interactions_saved':
        'आपकी सहेजी गई दवाओं के साथ कोई ज्ञात इंटरैक्शन नहीं मिला (60 जोड़े जांचे गए)।',
    'no_saved_yet':
        'नई दवाएं स्कैन करते समय स्वतः जांच के लिए अपनी दवाएं सूची में सहेजें।',
    'speak_replay': 'सुनें / दोबारा चलाएं',
    'speaking_now': 'बोल रहा है...',
    'stop_speaking': 'रोकें',
    'speech_rate': 'आवाज़ की गति',
    'voice_label': 'आवाज़: {name}',
    'slow': 'धीमी',
    'normal': 'सामान्य',
    'fast': 'तेज़',
    'save_to_list': 'मेरी दवाइयों में सहेजें',
    'saved_in_list': 'सूची में सहेजा गया',
    'saved_snackbar': 'मेरी दवा सूची में सहेजा गया',
    'sources': 'स्रोत',
    'source_label': 'स्रोत: {id}',
    'source_ids_label': 'स्रोत आईडी: {ids}',
    'close_btn': 'बंद करें',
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
    'add_together_title': 'एक साथ ली जाने वाली दवाइयाँ जोड़ें',
    'add_together_sub':
        'एक-एक करके दवा चुनें या कॉमा से अलग करके 2–4 दवाएं लिखें (जैसे "Ecosprin 75, Warfarin, Atorva") ताकि इंटरैक्शन और समान घटक जांचे जा सकें।',
    'add_together_hint': 'जैसे Ecosprin 75, Warfarin, Atorva',
    'add_btn': 'जोड़ें',
    'preset_2drug': '2-दवा: Aspirin + Warfarin',
    'preset_3drug': '3-दवा: Atorvastatin + Fluconazole + Colchicine',
    'preset_clear': '3-दवा सुरक्षित: Dolo 500 + PAN 40 + Metformin',
    'pairs_screened': '{n} दवाइयाँ • {pairs} जोड़ों की 60 मानक इंटरैक्शन जोड़ों से जांच हुई',
    'dup_ingredient':
        'समान घटक चेतावनी: {mol} आपकी सूची की {count} दवाओं में मौजूद है। एक ही घटक के अलग ब्रांड साथ लेने से अधिक खुराक हो सकती है।',
    'clear_all': 'सभी हटाएं',
    'no_meds_added':
        'अभी कोई दवा नहीं जोड़ी गई है। ऊपर नाम लिखें या नीचे दिए नमूना विकल्प चुनें।',
    'tab_meds': 'दवाइयाँ ({n})',
    'tab_inters': 'इंटरैक्शन जोड़े ({n})',
    'sev_all': 'सभी',
    'sev_major': 'प्रमुख',
    'sev_moderate': 'मध्यम',
    'filter_meds_hint':
        'ब्रांड, सक्रिय घटक या रूप से फ़िल्टर करें (जैसे Dolo, Paracetamol, tablet)...',
    'filter_inters_hint':
        'इंटरैक्शन फ़िल्टर करें (जैसे warfarin, aspirin, atorvastatin)...',
    'showing_meds':
        '{total} में से {shown} दवाइयाँ दिखाई जा रही हैं (पूरी जानकारी के लिए टैप करें)',
    'showing_inters':
        '{total} में से {shown} इंटरैक्शन जोड़े दिखाए जा रहे हैं',
    'brands_prefix': 'ब्रांड: {brands}',
    'batch_eval': 'बैच मूल्यांकन',
  };

  // Needs native Kannada speaker review before release.
  static const Map<String, String> _kn = {
    'app_title': 'ಔಷಧಿಮಿತ್ರ',
    'draft_badge': 'ಕರಡು ಡೇಟಾ',
    'draft_badge_debug': 'ಕರಡು / ಪರಿಶೀಲಿಸದ ಡೇಟಾ',
    'disclaimer':
        'ಮಾಹಿತಿ ಸಹಾಯಕ್ಕಾಗಿ ಮಾತ್ರ. ಇದು ವೈದ್ಯರು ಅಥವಾ ಔಷಧಿಕಾರರಿಗೆ ಪರ್ಯಾಯವಲ್ಲ.',
    'subtitle': 'ಧ್ವನಿ ಆಧಾರಿತ ಔಷಧ ಮತ್ತು ಪರಸ್ಪರ ಕ್ರಿಯೆ ಮಾರ್ಗದರ್ಶಿ',
    'hero_desc':
        'ಯಾವುದೇ ಔಷಧ ಸ್ಟ್ರಿಪ್ ಅನ್ನು ಸ್ಕ್ಯಾನ್ ಮಾಡಿ ಅಥವಾ ಹೆಸರಿನಿಂದ ಹುಡುಕಿ, ಅದರ ಘಟಕಾಂಶ, ಉದ್ದೇಶ, ಸೇವನೆ ಸಮಯ ಮತ್ತು ಪರಸ್ಪರ ಕ್ರಿಯೆ ಎಚ್ಚರಿಕೆಗಳನ್ನು ಇಂಗ್ಲಿಷ್, ಹಿಂದಿ ಅಥವಾ ಕನ್ನಡದಲ್ಲಿ ಕೇಳಿ.',
    'hero_pill_meds': '{n} ಔಷಧಿಗಳು',
    'hero_pill_inters': '{n} ಪರಸ್ಪರ ಕ್ರಿಯೆ ಜೋಡಿಗಳು',
    'hero_pill_private': 'ಸಾಧನದಲ್ಲಿ OCR • ಖಾಸಗಿ',
    'scan_camera_title': 'ಕ್ಯಾಮೆರಾದಿಂದ ಸ್ಕ್ಯಾನ್ ಮಾಡಿ',
    'scan_camera_sub': 'ಲೈವ್ ಕ್ಯಾಮೆರಾ ಸ್ಟ್ರಿಪ್ ಅಥವಾ ಪ್ರಿಸ್ಕ್ರಿಪ್ಷನ್ ಸ್ಕ್ಯಾನ್',
    'scan_gallery_title': 'ಸ್ಟ್ರಿಪ್ ಫೋಟೋ ಅಪ್‌ಲೋಡ್ ಮಾಡಿ',
    'scan_gallery_sub': 'ನಿಮ್ಮ ಸಾಧನದಿಂದ ಔಷಧ ಫೋಟೋ ಆಯ್ಕೆಮಾಡಿ',
    'or_search': 'ಅಥವಾ ಬ್ರ್ಯಾಂಡ್ / OCR ಪಠ್ಯದಿಂದ ಹುಡುಕಿ',
    'search_hint': 'ಉದಾ. Dolo 500, Azithral, PAN 40, Warfarin',
    'find_medicine': 'ಔಷಧ ಹುಡುಕಿ',
    'try_sample_ocr': 'ಮಾದರಿ OCR ಪ್ರಯತ್ನಿಸಿ ("DOLO 500 IP...")',
    'instant_demo_inter': 'ತ್ವರಿತ ಡೆಮೊ: Aspirin + Warfarin',
    'my_medicines': 'ನನ್ನ ಔಷಧಿಗಳು',
    'check_multiple': '2–3+ ಔಷಧಿಗಳನ್ನು ಒಟ್ಟಿಗೆ ಪರಿಶೀಲಿಸಿ',
    'browse_dataset': 'ಪೂರ್ಣ ಡೇಟಾಸೆಟ್ ನೋಡಿ (300 ಔಷಧಿಗಳು)',
    'see_all_300': 'ಎಲ್ಲಾ 300 ನೋಡಿ',
    'language_label': 'ಭಾಷೆ',
    'quick_examples': '300 ಔಷಧ ಡೇಟಾಬೇಸ್‌ನ ಮಾದರಿಗಳು (ಪರೀಕ್ಷಿಸಲು ಟ್ಯಾಪ್ ಮಾಡಿ):',
    'cat_all': 'ಎಲ್ಲಾ',
    'cat_fever': 'ಜ್ವರ ಮತ್ತು ನೋವು',
    'cat_heart': 'ಹೃದಯ ಮತ್ತು ಬಿಪಿ',
    'cat_diabetes': 'ಮಧುಮೇಹ',
    'cat_abx': 'ಆಂಟಿಬಯೋಟಿಕ್ ಮತ್ತು ಜೀರ್ಣ',
    'confirm_title': 'ಔಷಧವನ್ನು ದೃಢೀಕರಿಸಿ',
    'search_query_label': 'ಹುಡುಕಾಟ: "{q}"',
    'back_to_search': 'ಹುಡುಕಾಟಕ್ಕೆ ಹಿಂತಿರುಗಿ',
    'match_pct': '{pct}% ಹೊಂದಾಣಿಕೆ',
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
    'mode_label': 'ಮೋಡ್: {mode}',
    'interaction_title': 'ಅಡ್ಡಪರಿಣಾಮಗಳು ಮತ್ತು ಪರಸ್ಪರ ಕ್ರಿಯೆ ಪರಿಶೀಲನೆ',
    'no_interactions_saved':
        'ನಿಮ್ಮ ಉಳಿಸಿದ ಔಷಧಿಗಳೊಂದಿಗೆ ಯಾವುದೇ ತಿಳಿದಿರುವ ಪರಸ್ಪರ ಕ್ರಿಯೆ ಕಂಡುಬಂದಿಲ್ಲ (60 ಜೋಡಿಗಳನ್ನು ಪರಿಶೀಲಿಸಲಾಗಿದೆ).',
    'no_saved_yet':
        'ಹೊಸ ಔಷಧಿಗಳನ್ನು ಪರಿಶೀಲಿಸಲು ನಿಮ್ಮ ಔಷಧಿಗಳನ್ನು ಪಟ್ಟಿಗೆ ಉಳಿಸಿ.',
    'speak_replay': 'ಆಲಿಸಿ / ಮರುಪ್ಲೇ',
    'speaking_now': 'ಮಾತನಾಡುತ್ತಿದೆ...',
    'stop_speaking': 'ನಿಲ್ಲಿಸಿ',
    'speech_rate': 'ಧ್ವನಿ ವೇಗ',
    'voice_label': 'ಧ್ವನಿ: {name}',
    'slow': 'ನಿಧಾನ',
    'normal': 'ಸಾಮಾನ್ಯ',
    'fast': 'ವೇಗ',
    'save_to_list': 'ನನ್ನ ಔಷಧಿಗಳಿಗೆ ಉಳಿಸಿ',
    'saved_in_list': 'ಪಟ್ಟಿಯಲ್ಲಿ ಉಳಿಸಲಾಗಿದೆ',
    'saved_snackbar': 'ನನ್ನ ಔಷಧ ಪಟ್ಟಿಗೆ ಉಳಿಸಲಾಗಿದೆ',
    'sources': 'ಮೂಲ',
    'source_label': 'ಮೂಲ: {id}',
    'source_ids_label': 'ಮೂಲ ಐಡಿಗಳು: {ids}',
    'close_btn': 'ಮುಚ್ಚಿ',
    'purpose': 'ಏಕೆ ತೆಗೆದುಕೊಳ್ಳಬೇಕು (ಉದ್ದೇಶ)',
    'timing': 'ಸೇವನೆ ಮತ್ತು ಸಮಯ',
    'precautions': 'ವೈಶಿಷ್ಟ್ಯಗಳು ಮತ್ತು ಮುನ್ನೆಚ್ಚರಿಕೆಗಳು',
    'warning_signs': 'ಎಚ್ಚರಿಕೆ ಚಿಹ್ನೆಗಳು ಮತ್ತು ಅಡ್ಡಪರಿಣಾಮಗಳು',
    'interactions_heading': 'ನಿಮ್ಮ ಔಷಧಿಗಳ ನಡುವಿನ ಪರಸ್ಪರ ಕ್ರಿಯೆ ಎಚ್ಚರಿಕೆಗಳು',
    'speak_interactions': 'ಎಚ್ಚರಿಕೆ ಆಲಿಸಿ',
    'saved_on_device': 'ಈ ಸಾಧನದಲ್ಲಿ ಮಾತ್ರ ಉಳಿಸಲಾಗಿದೆ (ಖಾಸಗಿ).',
    'add_two_prompt':
        'ಪರಸ್ಪರ ಕ್ರಿಯೆಗಳನ್ನು ಪರಿಶೀಲಿಸಲು 2 ಅಥವಾ ಹೆಚ್ಚು ಔಷಧಿಗಳನ್ನು ಉಳಿಸಿ.',
    'no_pair_interactions':
        'ನಿಮ್ಮ ಉಳಿಸಿದ ಔಷಧಿಗಳ ನಡುವೆ ಯಾವುದೇ ತಿಳಿದಿರುವ ಪರಸ್ಪರ ಕ್ರಿಯೆ ಕಂಡುಬಂದಿಲ್ಲ.',
    'add_together_title': 'ಒಟ್ಟಿಗೆ ತೆಗೆದುಕೊಳ್ಳುವ ಔಷಧಿಗಳನ್ನು ಸೇರಿಸಿ',
    'add_together_sub':
        'ಒಂದೊಂದಾಗಿ ಆಯ್ಕೆಮಾಡಿ ಅಥವಾ ಕಾಮಾದಿಂದ ಬೇರ್ಪಡಿಸಿ 2–4 ಔಷಧಿಗಳನ್ನು ಬರೆಯಿರಿ (ಉದಾ. "Ecosprin 75, Warfarin, Atorva").',
    'add_together_hint': 'ಉದಾ. Ecosprin 75, Warfarin, Atorva',
    'add_btn': 'ಸೇರಿಸಿ',
    'preset_2drug': '2-ಔಷಧಿ: Aspirin + Warfarin',
    'preset_3drug': '3-ಔಷಧಿ: Atorvastatin + Fluconazole + Colchicine',
    'preset_clear': '3-ಔಷಧಿ ಸುರಕ್ಷಿತ: Dolo 500 + PAN 40 + Metformin',
    'pairs_screened': '{n} ಔಷಧಿಗಳು • 60 ಜೋಡಿಗಳಲ್ಲಿ {pairs} ಜೋಡಿಗಳನ್ನು ಪರಿಶೀಲಿಸಲಾಗಿದೆ',
    'dup_ingredient':
        'ಒಂದೇ ಘಟಕಾಂಶ ಎಚ್ಚರಿಕೆ: {mol} ನಿಮ್ಮ ಪಟ್ಟಿಯ {count} ಔಷಧಿಗಳಲ್ಲಿ ಇದೆ. ಒಟ್ಟಿಗೆ ಸೇವಿಸಿದರೆ ಹೆಚ್ಚಿನ ಪ್ರಮಾಣವಾಗಬಹುದು.',
    'clear_all': 'ಎಲ್ಲವನ್ನೂ ತೆರವುಗೊಳಿಸಿ',
    'no_meds_added':
        'ಇನ್ನೂ ಯಾವುದೇ ಔಷಧಿಗಳನ್ನು ಸೇರಿಸಿಲ್ಲ. ಮೇಲೆ ಹೆಸರು ಬರೆಯಿರಿ ಅಥವಾ ಮಾದರಿ ಆಯ್ಕೆಮಾಡಿ.',
    'tab_meds': 'ಔಷಧಿಗಳು ({n})',
    'tab_inters': 'ಪರಸ್ಪರ ಕ್ರಿಯೆ ಜೋಡಿಗಳು ({n})',
    'sev_all': 'ಎಲ್ಲಾ',
    'sev_major': 'ಪ್ರಮುಖ',
    'sev_moderate': 'ಮಧ್ಯಮ',
    'filter_meds_hint':
        'ಬ್ರ್ಯಾಂಡ್, ಘಟಕಾಂಶ ಅಥವಾ ರೂಪದಿಂದ ಫಿಲ್ಟರ್ ಮಾಡಿ (ಉದಾ. Dolo, Paracetamol)...',
    'filter_inters_hint':
        'ಪರಸ್ಪರ ಕ್ರಿಯೆ ಫಿಲ್ಟರ್ ಮಾಡಿ (ಉದಾ. warfarin, aspirin)...',
    'showing_meds':
        '{total} ರಲ್ಲಿ {shown} ಔಷಧಿಗಳನ್ನು ತೋರಿಸಲಾಗುತ್ತಿದೆ (ಪೂರ್ಣ ಮಾಹಿತಿಗಾಗಿ ಟ್ಯಾಪ್ ಮಾಡಿ)',
    'showing_inters':
        '{total} ರಲ್ಲಿ {shown} ಪರಸ್ಪರ ಕ್ರಿಯೆ ಜೋಡಿಗಳನ್ನು ತೋರಿಸಲಾಗುತ್ತಿದೆ',
    'brands_prefix': 'ಬ್ರ್ಯಾಂಡ್‌ಗಳು: {brands}',
    'batch_eval': 'ಬ್ಯಾಚ್ ಮೌಲ್ಯಮಾಪನ',
  };
}
