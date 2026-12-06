(function () {
  let speechSessionId = 0;
  let currentAudio = null;
  let currentAudioUrl = null;
  let voicesPromise = null;
  const audioCache = new Map();

  const NEURAL_LABELS = {
    en: 'Neerja Neural (Humanized English)',
    hi: 'Swara Neural (Humanized Hindi)',
    kn: 'Sapna Neural (Humanized Kannada)',
  };

  function loadVoices() {
    if (!('speechSynthesis' in window)) return Promise.resolve([]);
    const existing = window.speechSynthesis.getVoices();
    if (existing && existing.length > 0) return Promise.resolve(existing);
    if (!voicesPromise) {
      voicesPromise = new Promise((resolve) => {
        const timer = setTimeout(() => {
          resolve(window.speechSynthesis.getVoices() || []);
        }, 700);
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
    if (!vLang.startsWith(targetPrefix)) return -1000;

    let score = 0;
    if (vLang === targetLang.toLowerCase()) score += 45;
    else if (vLang.startsWith(targetPrefix)) score += 25;
    if (name.includes('natural')) score += 120;
    if (name.includes('online')) score += 90;
    if (name.includes('neural')) score += 90;
    if (name.includes('google')) score += 85;
    if (!voice.localService) score += 20;
    for (const p of ['neerja', 'swara', 'sapna', 'aria', 'jenny', 'raveena', 'veena', 'lekha', 'samantha']) {
      if (name.includes(p)) score += 35;
    }
    for (const bad of ['david', 'zira', 'mark', 'ravi', 'hemant', 'espeak']) {
      if (name.includes(bad)) score -= 40;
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
    return {
      voice: bestScore > -500 ? best : null,
      locale: best && bestScore > -500 ? best.lang : targetLocale,
    };
  }

  function splitIntoNaturalChunks(text) {
    const cleaned = String(text || '').replace(/\s+/g, ' ').trim();
    if (!cleaned) return [];
    const rawParts = cleaned.split(/(?<=[.!?।])\s+/);
    const chunks = [];
    for (const part of rawParts) {
      const trimmed = part.trim();
      if (!trimmed) continue;
      if (trimmed.length <= 180) {
        chunks.push(trimmed);
      } else {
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
    if (currentAudio) {
      try {
        currentAudio.pause();
        currentAudio.currentTime = 0;
      } catch (_) {}
      currentAudio = null;
    }
    if (currentAudioUrl) {
      try {
        URL.revokeObjectURL(currentAudioUrl);
      } catch (_) {}
      currentAudioUrl = null;
    }
    if ('speechSynthesis' in window) {
      window.speechSynthesis.cancel();
    }
  };

  window.aushadhiGetVoiceLabel = async function (langCode, hasBackend) {
    if (hasBackend) {
      return NEURAL_LABELS[langCode] || NEURAL_LABELS.en;
    }
    const { voice } = await pickBestVoice(langCode);
    return voice ? voice.name : 'System Default';
  };

  async function playBackendNeuralAudio(text, langCode, rate, backendUrl, mySession) {
    if (!backendUrl) return false;
    const cacheKey = `${langCode}|${rate}|${text}`;
    let blob = audioCache.get(cacheKey);
    if (!blob) {
      const controller = new AbortController();
      const timeout = setTimeout(() => controller.abort(), 14000);
      try {
        const resp = await fetch(`${backendUrl.replace(/\/$/, '')}/tts`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ text, lang: langCode, rate }),
          signal: controller.signal,
        });
        if (!resp.ok) return false;
        blob = await resp.blob();
        if (!blob || blob.size < 100) return false;
        if (audioCache.size > 20) audioCache.clear();
        audioCache.set(cacheKey, blob);
      } catch (_) {
        return false;
      } finally {
        clearTimeout(timeout);
      }
    }

    if (mySession !== speechSessionId) return true;
    const url = URL.createObjectURL(blob);
    currentAudioUrl = url;
    const audio = new Audio(url);
    currentAudio = audio;

    await new Promise((resolve) => {
      const finish = () => {
        if (currentAudio === audio) currentAudio = null;
        if (currentAudioUrl === url) {
          URL.revokeObjectURL(url);
          currentAudioUrl = null;
        }
        resolve();
      };
      audio.onended = finish;
      audio.onerror = finish;
      audio.play().catch(finish);
    });
    return true;
  }

  window.aushadhiSpeak = async function (text, langCode, normalizedRate, backendUrl) {
    window.aushadhiStopSpeech();
    const mySession = speechSessionId;

    // 1. Prefer studio-quality Neural TTS from backend (/tts) so Brave/all browsers get humanized voices.
    const playedNeural = await playBackendNeuralAudio(
      text,
      langCode,
      normalizedRate,
      backendUrl,
      mySession
    );
    if (playedNeural || mySession !== speechSessionId) return;

    // 2. Offline fallback: browser Web Speech API with best available local voice.
    if (!('speechSynthesis' in window)) return;
    const webRate =
      normalizedRate <= 0.4 ? 0.86 : normalizedRate >= 0.65 ? 1.12 : 0.97;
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
