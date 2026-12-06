(function () {
  let speechSessionId = 0;
  let voicesPromise = null;

  function loadVoices() {
    if (!('speechSynthesis' in window)) return Promise.resolve([]);
    const existing = window.speechSynthesis.getVoices();
    if (existing && existing.length > 0) return Promise.resolve(existing);
    if (!voicesPromise) {
      voicesPromise = new Promise((resolve) => {
        const timer = setTimeout(() => {
          resolve(window.speechSynthesis.getVoices() || []);
        }, 800);
        window.speechSynthesis.onvoiceschanged = () => {
          clearTimeout(timer);
          resolve(window.speechSynthesis.getVoices() || []);
        };
      });
    }
    return voicesPromise;
  }

  function scoreVoice(voice, targetLang) {
    const vLang = (voice.lang || '').toLowerCase();
    const name = (voice.name || '').toLowerCase();
    const targetPrefix = targetLang.toLowerCase().split('-')[0];
    if (!vLang.startsWith(targetPrefix)) {
      // Allow English fallback if target is en.
      return -1000;
    }

    let score = 0;
    if (vLang === targetLang.toLowerCase()) score += 45;
    else if (vLang.startsWith(targetPrefix)) score += 25;

    // Strongly prefer neural / natural / Google voices over legacy robotic voices.
    if (name.includes('natural')) score += 120;
    if (name.includes('online')) score += 90;
    if (name.includes('neural')) score += 90;
    if (name.includes('google')) score += 85;
    if (!voice.localService) score += 20;

    for (const preferred of [
      'neerja',
      'swara',
      'sapna',
      'aria',
      'jenny',
      'sonia',
      'libby',
      'raveena',
      'veena',
      'lekha',
      'samantha',
      'kalpana',
      'heera',
    ]) {
      if (name.includes(preferred)) score += 35;
    }

    for (const robotic of ['david', 'zira', 'mark', 'ravi', 'hemant', 'espeak']) {
      if (name.includes(robotic)) score -= 40;
    }
    return score;
  }

  async function pickBestVoice(langCode) {
    const localeMap = { en: 'en-IN', hi: 'hi-IN', kn: 'kn-IN' };
    const targetLocale = localeMap[langCode] || 'en-IN';
    const voices = await loadVoices();
    if (!voices.length) return { voice: null, locale: targetLocale };

    let best = null;
    let bestScore = -999;
    for (const v of voices) {
      const s = scoreVoice(v, targetLocale);
      if (s > bestScore) {
        bestScore = s;
        best = v;
      }
    }
    // If en-IN had no match, try general English.
    if ((!best || bestScore < 0) && langCode === 'en') {
      for (const v of voices) {
        if ((v.lang || '').toLowerCase().startsWith('en')) {
          const s = scoreVoice(v, 'en-US');
          if (s > bestScore) {
            bestScore = s;
            best = v;
          }
        }
      }
    }
    return {
      voice: bestScore > -500 ? best : null,
      locale: best && bestScore > -500 ? best.lang : targetLocale,
    };
  }

  function splitIntoNaturalChunks(text) {
    const cleaned = String(text || '').replace(/\s+/g, ' ').trim();
    if (!cleaned) return [];
    // Split on sentence boundaries (English period/question/exclamation and Devanagari danda '।').
    const rawParts = cleaned.split(/(?<=[.!?।])\s+/);
    const chunks = [];
    for (const part of rawParts) {
      const trimmed = part.trim();
      if (!trimmed) continue;
      if (trimmed.length <= 180) {
        chunks.push(trimmed);
      } else {
        // Break overly long clauses at commas/semicolons for smoother natural cadence.
        const sub = trimmed.split(/(?<=[,;])\s+/);
        let buf = '';
        for (const piece of sub) {
          if ((buf + ' ' + piece).trim().length <= 160) {
            buf = (buf + ' ' + piece).trim();
          } else {
            if (buf) chunks.push(buf);
            buf = piece.trim();
          }
        }
        if (buf) chunks.push(buf);
      }
    }
    return chunks;
  }

  window.aushadhiStopSpeech = function () {
    speechSessionId++;
    if ('speechSynthesis' in window) {
      window.speechSynthesis.cancel();
    }
  };

  window.aushadhiGetVoiceLabel = async function (langCode) {
    const { voice } = await pickBestVoice(langCode);
    return voice ? voice.name : 'System Default';
  };

  window.aushadhiSpeak = async function (text, langCode, normalizedRate) {
    if (!('speechSynthesis' in window)) return;
    window.aushadhiStopSpeech();
    const mySession = speechSessionId;

    // Map app rate (0.35 slow, 0.5 normal, 0.7 fast) to natural Web Speech rate.
    const webRate =
      normalizedRate <= 0.4
        ? 0.86
        : normalizedRate >= 0.65
          ? 1.12
          : 0.97;

    const { voice, locale } = await pickBestVoice(langCode);
    const chunks = splitIntoNaturalChunks(text);

    for (let i = 0; i < chunks.length; i++) {
      if (mySession !== speechSessionId) return;
      await new Promise((resolve) => {
        const utt = new SpeechSynthesisUtterance(chunks[i]);
        utt.lang = locale;
        if (voice) utt.voice = voice;
        utt.rate = webRate;
        utt.pitch = 1.03;
        utt.volume = 1.0;
        let settled = false;
        const done = () => {
          if (!settled) {
            settled = true;
            resolve();
          }
        };
        utt.onend = done;
        utt.onerror = done;
        window.speechSynthesis.speak(utt);
      });
      if (mySession !== speechSessionId) return;
      if (i + 1 < chunks.length) {
        await new Promise((r) => setTimeout(r, 240));
      }
    }
  };
})();
