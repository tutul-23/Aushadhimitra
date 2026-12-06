(function () {
  let cachedWorkerPromise = null;

  async function getOcrWorker() {
    if (!window.Tesseract) {
      throw new Error('Tesseract OCR engine not loaded.');
    }
    if (!cachedWorkerPromise) {
      cachedWorkerPromise = (async () => {
        const worker = await window.Tesseract.createWorker('eng', 1, {
          workerPath: '/ocr/worker.min.js',
          corePath: '/ocr/',
          langPath: '/ocr/',
          logger: (m) => {
            if (typeof window.__aushadhiOcrProgress === 'function' && m && m.status) {
              const pct = typeof m.progress === 'number' ? Math.round(m.progress * 100) : 0;
              window.__aushadhiOcrProgress(m.status, pct);
            }
          },
        });
        await worker.setParameters({
          tessedit_pageseg_mode: '11', // SPARSE_TEXT: best for medicine strips/bottles
        });
        return worker;
      })();
    }
    try {
      return await cachedWorkerPromise;
    } catch (err) {
      cachedWorkerPromise = null;
      throw err;
    }
  }

  // Normalize resolution, apply percentile contrast stretch (ignores metallic foil glare),
  // and crisp letter edges with a light sharpen kernel.
  function preprocessCanvas(sourceCanvas) {
    const maxDim = Math.max(sourceCanvas.width, sourceCanvas.height, 1);
    let scale = 1;
    if (maxDim < 1000) scale = Math.min(2.2, 1100 / maxDim);
    else if (maxDim > 1800) scale = 1600 / maxDim;

    const w = Math.max(1, Math.round(sourceCanvas.width * scale));
    const h = Math.max(1, Math.round(sourceCanvas.height * scale));
    const out = document.createElement('canvas');
    out.width = w;
    out.height = h;
    const ctx = out.getContext('2d', { willReadFrequently: true });
    ctx.drawImage(sourceCanvas, 0, 0, w, h);

    const imgData = ctx.getImageData(0, 0, w, h);
    const d = imgData.data;
    const hist = new Uint32Array(256);
    const lum = new Uint8Array(w * h);

    for (let i = 0, p = 0; i < d.length; i += 4, p++) {
      const y = Math.round(0.299 * d[i] + 0.587 * d[i + 1] + 0.114 * d[i + 2]);
      lum[p] = y;
      hist[y]++;
    }

    // 2nd and 98th percentile bounds ignore flash specular highlights on blister foil.
    const total = w * h;
    const lowCut = Math.floor(total * 0.02);
    const highCut = Math.floor(total * 0.98);
    let acc = 0;
    let pLow = 0;
    let pHigh = 255;
    for (let v = 0; v < 256; v++) {
      acc += hist[v];
      if (acc >= lowCut) {
        pLow = v;
        break;
      }
    }
    acc = 0;
    for (let v = 255; v >= 0; v--) {
      acc += hist[v];
      if (acc >= total - highCut) {
        pHigh = v;
        break;
      }
    }

    const span = Math.max(1, pHigh - pLow);
    const stretched = new Uint8Array(w * h);
    for (let p = 0; p < lum.length; p++) {
      let val = ((lum[p] - pLow) * 255) / span;
      val = Math.max(0, Math.min(255, Math.round(val)));
      stretched[p] = val;
    }

    // Light 3x3 sharpening to clarify printed medicine fonts.
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const p = y * w + x;
        let c = stretched[p];
        if (x > 0 && x < w - 1 && y > 0 && y < h - 1) {
          const lap =
            5 * stretched[p] -
            stretched[p - 1] -
            stretched[p + 1] -
            stretched[p - w] -
            stretched[p + w];
          c = Math.max(0, Math.min(255, lap));
        }
        const idx = p * 4;
        d[idx] = c;
        d[idx + 1] = c;
        d[idx + 2] = c;
      }
    }
    ctx.putImageData(imgData, 0, 0);
    return out;
  }

  // Prioritize large-font, high-confidence lines (the brand name is almost always the biggest text).
  function rankOcrText(data) {
    if (!data) return '';
    const lines = Array.isArray(data.lines) ? data.lines : [];
    const scoredLines = [];

    for (const line of lines) {
      const words = Array.isArray(line.words) ? line.words : [];
      const goodWords = words.filter(
        (w) => (w.confidence || 0) >= 35 && String(w.text || '').trim().length >= 2
      );
      if (!goodWords.length) continue;

      const text = goodWords.map((w) => w.text.trim()).join(' ');
      if (text.replace(/[^a-zA-Z0-9]/g, '').length < 3) continue;

      const bbox = line.bbox || {};
      const height = Math.max(10, (bbox.y1 || 0) - (bbox.y0 || 0));
      const avgConf =
        goodWords.reduce((s, w) => s + (w.confidence || 0), 0) / goodWords.length;
      const priority = height * 1.5 + avgConf * 0.6;
      scoredLines.push({ text, priority, avgConf });
    }

    if (scoredLines.length > 0) {
      scoredLines.sort((a, b) => b.priority - a.priority);
      return scoredLines.map((l) => l.text).join('\n');
    }
    return (data.text || '').trim();
  }

  async function runOcrOnCanvas(canvas) {
    const worker = await getOcrWorker();
    const processed = preprocessCanvas(canvas);
    const res1 = await worker.recognize(processed);
    const ranked1 = rankOcrText(res1 && res1.data);
    const conf1 = (res1 && res1.data && res1.data.confidence) || 0;

    // Fallback pass on original canvas if preprocessed confidence is low.
    if (conf1 < 55 || ranked1.length < 4) {
      const res2 = await worker.recognize(canvas);
      const ranked2 = rankOcrText(res2 && res2.data);
      const conf2 = (res2 && res2.data && res2.data.confidence) || 0;
      if (conf2 > conf1 && ranked2.length >= 3) {
        return ranked2;
      }
    }
    return ranked1;
  }

  function loadImageCanvasFromBlob(blob) {
    return new Promise((resolve, reject) => {
      const url = URL.createObjectURL(blob);
      const img = new Image();
      img.onload = () => {
        try {
          const canvas = document.createElement('canvas');
          canvas.width = img.naturalWidth || img.width;
          canvas.height = img.naturalHeight || img.height;
          const ctx = canvas.getContext('2d');
          ctx.drawImage(img, 0, 0);
          URL.revokeObjectURL(url);
          resolve(canvas);
        } catch (e) {
          URL.revokeObjectURL(url);
          reject(e);
        }
      };
      img.onerror = () => {
        URL.revokeObjectURL(url);
        reject(new Error('Could not decode selected image.'));
      };
      img.src = url;
    });
  }

  window.aushadhiRunOcrOnBytes = async function (uint8Array) {
    const blob = new Blob([uint8Array]);
    const canvas = await loadImageCanvasFromBlob(blob);
    return await runOcrOnCanvas(canvas);
  };

  window.aushadhiScanCamera = function () {
    return new Promise((resolve) => {
      let stream = null;
      const overlay = document.createElement('div');
      overlay.id = 'aushadhi-camera-modal';
      overlay.style.cssText = [
        'position:fixed',
        'inset:0',
        'z-index:99999',
        'background:rgba(10,20,18,0.82)',
        'backdrop-filter:blur(6px)',
        'display:flex',
        'align-items:center',
        'justify-content:center',
        'padding:16px',
        'font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif',
      ].join(';');

      const card = document.createElement('div');
      card.style.cssText = [
        'background:#ffffff',
        'border-radius:20px',
        'max-width:560px',
        'width:100%',
        'overflow:hidden',
        'box-shadow:0 24px 48px rgba(0,0,0,0.35)',
        'border:1px solid #d8e3e0',
      ].join(';');

      card.innerHTML = `
        <div style="display:flex;align-items:center;justify-content:space-between;padding:16px 20px;border-bottom:1px solid #e4ece9;background:#f4f7f6;">
          <div>
            <div style="font-size:18px;font-weight:700;color:#111c1a;">Scan Medicine Label</div>
            <div style="font-size:13px;color:#4f615e;">Photos stay on your device (private OCR)</div>
          </div>
          <button id="am-cam-close" style="border:1px solid #cfdcd8;background:#fff;border-radius:10px;padding:8px 14px;font-weight:600;cursor:pointer;color:#111c1a;">Close</button>
        </div>
        <div style="padding:16px 20px;">
          <div id="am-cam-stage" style="position:relative;background:#0e1715;border-radius:14px;overflow:hidden;min-height:280px;display:flex;align-items:center;justify-content:center;">
            <video id="am-cam-video" autoplay playsinline muted style="width:100%;max-height:360px;object-fit:cover;display:block;"></video>
            <div style="position:absolute;inset:14% 10%;border:2px dashed rgba(255,255,255,0.75);border-radius:12px;pointer-events:none;"></div>
          </div>
          <div id="am-cam-status" style="margin-top:12px;font-size:14px;color:#4f615e;text-align:center;">
            Align the medicine strip or label inside the frame, then click Capture & Scan.
          </div>
          <div style="display:flex;gap:10px;margin-top:14px;flex-wrap:wrap;">
            <button id="am-cam-capture" style="flex:1;min-width:160px;height:48px;border:none;border-radius:12px;background:#0b5d51;color:#fff;font-size:16px;font-weight:700;cursor:pointer;">Capture & Scan</button>
            <label style="flex:1;min-width:160px;height:48px;border:1.5px solid #cfdcd8;border-radius:12px;background:#fff;color:#0b5d51;font-size:15px;font-weight:700;cursor:pointer;display:flex;align-items:center;justify-content:center;box-sizing:border-box;">
              Upload Image Instead
              <input id="am-cam-file" type="file" accept="image/*" capture="environment" style="display:none;" />
            </label>
          </div>
        </div>
      `;

      overlay.appendChild(card);
      document.body.appendChild(overlay);

      const video = card.querySelector('#am-cam-video');
      const statusEl = card.querySelector('#am-cam-status');
      const captureBtn = card.querySelector('#am-cam-capture');
      const fileInput = card.querySelector('#am-cam-file');
      const closeBtn = card.querySelector('#am-cam-close');

      function cleanup(resultObj) {
        if (stream) {
          stream.getTracks().forEach((t) => t.stop());
          stream = null;
        }
        window.__aushadhiOcrProgress = null;
        if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
        resolve(JSON.stringify(resultObj));
      }

      closeBtn.addEventListener('click', () => cleanup({ cancelled: true }));

      window.__aushadhiOcrProgress = (status, pct) => {
        statusEl.textContent = `${status}... ${pct}%`;
      };

      captureBtn.addEventListener('click', async () => {
        if (!video.videoWidth || !video.videoHeight) {
          statusEl.textContent = 'Camera feed not ready. Use "Upload Image Instead".';
          return;
        }
        captureBtn.disabled = true;
        captureBtn.style.opacity = '0.6';
        statusEl.textContent = 'Pre-processing & reading text on-device...';
        try {
          const canvas = document.createElement('canvas');
          canvas.width = video.videoWidth;
          canvas.height = video.videoHeight;
          canvas.getContext('2d').drawImage(video, 0, 0);
          const text = await runOcrOnCanvas(canvas);
          cleanup({ text });
        } catch (err) {
          cleanup({ error: String(err && err.message ? err.message : err) });
        }
      });

      fileInput.addEventListener('change', async (e) => {
        const file = e.target.files && e.target.files[0];
        if (!file) return;
        captureBtn.disabled = true;
        statusEl.textContent = 'Pre-processing & reading uploaded photo...';
        try {
          const canvas = await loadImageCanvasFromBlob(file);
          const text = await runOcrOnCanvas(canvas);
          cleanup({ text });
        } catch (err) {
          cleanup({ error: String(err && err.message ? err.message : err) });
        }
      });

      if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
        captureBtn.style.display = 'none';
        statusEl.textContent =
          'Live camera is unavailable in this browser context. Click "Upload Image Instead" to scan a photo.';
      } else {
        navigator.mediaDevices
          .getUserMedia({
            video: { facingMode: { ideal: 'environment' }, width: { ideal: 1280 } },
            audio: false,
          })
          .then((s) => {
            stream = s;
            video.srcObject = s;
          })
          .catch(() => {
            captureBtn.style.display = 'none';
            statusEl.textContent =
              'Camera permission denied or no webcam found. Click "Upload Image Instead" to scan a strip photo.';
          });
      }
    });
  };
})();
