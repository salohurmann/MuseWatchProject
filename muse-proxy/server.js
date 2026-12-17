require('dotenv').config();
const http = require('http');
const fs = require('fs');
const path = require('path');
const WebSocket = require('ws');

const PORT = Number(process.env.PORT) || 8080;
const MOCK_MODE = process.env.MOCK_MODE !== 'false';
const MUSE_API_KEY = process.env.MUSE_API_KEY || '';
const MODEL_NAME = process.env.MODEL_NAME || 'muse-spark';
const MUSE_API_URL = process.env.MUSE_API_URL || '';

const SAMPLE_RATE = 16000;
const BYTES_PER_SAMPLE = 2; // PCM Int16 mono
const BYTES_PER_SECOND = SAMPLE_RATE * BYTES_PER_SAMPLE;
const CHUNK_DURATION_MS = 100;
const CHUNK_SIZE_BYTES = (BYTES_PER_SECOND * CHUNK_DURATION_MS) / 1000; // 3200 bytes
const PUBLIC_DIR = path.join(__dirname, 'public');

/**
 * Gera um tom suave sintetizado em PCM Int16 16 kHz mono
 * para testes em modo mock quando nenhum áudio foi capturado.
 */
function generateMockToneBuffer(durationMs = 1150) {
  const numSamples = Math.floor((SAMPLE_RATE * durationMs) / 1000);
  const buffer = Buffer.alloc(numSamples * BYTES_PER_SAMPLE);

  for (let i = 0; i < numSamples; i++) {
    const t = i / SAMPLE_RATE;
    const envelope = Math.sin((Math.PI * i) / numSamples);
    const freq = t < durationMs / 2000 ? 440 : 587.33;
    const sample =
      (Math.sin(2 * Math.PI * freq * t) * 0.22 +
        Math.sin(2 * Math.PI * freq * 1.5 * t) * 0.08) *
      envelope;
    buffer.writeInt16LE(Math.round(sample * 32767), i * BYTES_PER_SAMPLE);
  }

  return buffer;
}

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml'
};

const server = http.createServer((req, res) => {
  const urlPath = (req.url || '/').split('?')[0];

  if (urlPath === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8' });
    res.end(JSON.stringify({ ok: true, mockMode: MOCK_MODE, model: MODEL_NAME }));
    return;
  }

  const safePath = urlPath === '/' ? 'index.html' : urlPath.replace(/^\/+/, '');
  const fullPath = path.resolve(PUBLIC_DIR, safePath);

  if (!fullPath.startsWith(PUBLIC_DIR) || !fs.existsSync(fullPath) || fs.statSync(fullPath).isDirectory()) {
    res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('Not found');
    return;
  }

  const ext = path.extname(fullPath).toLowerCase();
  res.writeHead(200, { 'Content-Type': MIME_TYPES[ext] || 'application/octet-stream' });
  fs.createReadStream(fullPath).pipe(res);
});

const wss = new WebSocket.Server({ server });

wss.on('connection', (ws, req) => {
  console.log(`[muse-proxy] Cliente conectado: ${req.socket.remoteAddress}`);

  let isListening = false;
  let audioChunks = [];
  let responseTimers = [];

  const clearTimers = () => {
    while (responseTimers.length > 0) {
      clearTimeout(responseTimers.pop());
    }
  };

  const sendJSON = (payload) => {
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify(payload));
    }
  };

  const streamAudioBack = (audioBuffer, onComplete) => {
    const totalChunks = Math.ceil(audioBuffer.length / CHUNK_SIZE_BYTES);

    for (let i = 0; i < totalChunks; i++) {
      const start = i * CHUNK_SIZE_BYTES;
      const end = Math.min(start + CHUNK_SIZE_BYTES, audioBuffer.length);
      const chunk = audioBuffer.subarray(start, end);

      const timer = setTimeout(() => {
        if (ws.readyState === WebSocket.OPEN) {
          ws.send(chunk, { binary: true });
        }
      }, i * 85);

      responseTimers.push(timer);
    }

    const doneTimer = setTimeout(() => {
      if (typeof onComplete === 'function') {
        onComplete();
      }
    }, totalChunks * 85 + 250);

    responseTimers.push(doneTimer);
  };

  const handleMockResponse = (recordedAudio) => {
    const durationSec = (recordedAudio.length / BYTES_PER_SECOND).toFixed(1);
    const hasAudio = recordedAudio.length > 0;

    sendJSON({
      type: 'transcript',
      role: 'user',
      text: hasAudio
        ? `Voz capturada (${durationSec}s)`
        : 'Interação por toque'
    });

    const thinkTimer = setTimeout(() => {
      sendJSON({ type: 'state', value: 'speaking' });
      sendJSON({
        type: 'transcript',
        role: 'assistant',
        text: hasAudio
          ? `Muse (${MODEL_NAME}): eco de ${durationSec}s recebido com clareza.`
          : `Olá! Sou o Muse (${MODEL_NAME}). Toque e fale comigo.`
      });

      const audioToPlay = hasAudio ? recordedAudio : generateMockToneBuffer();
      streamAudioBack(audioToPlay, () => {
        sendJSON({ type: 'state', value: 'idle' });
      });
    }, 550);

    responseTimers.push(thinkTimer);
  };

  const handleRealAPI = async (recordedAudio) => {
    if (!MUSE_API_KEY || MUSE_API_KEY === 'sua_chave_aqui') {
      console.error('[muse-proxy] MUSE_API_KEY não configurada no ambiente.');
      sendJSON({
        type: 'transcript',
        role: 'assistant',
        text: 'Configure MUSE_API_KEY no arquivo .env do muse-proxy.'
      });
      sendJSON({ type: 'state', value: 'error' });
      return;
    }

    if (!MUSE_API_URL) {
      console.error('[muse-proxy] MUSE_API_URL não configurada para o modo real.');
      sendJSON({
        type: 'transcript',
        role: 'assistant',
        text: 'Configure MUSE_API_URL no .env para conectar ao endpoint da API real.'
      });
      sendJSON({ type: 'state', value: 'error' });
      return;
    }

    try {
      const response = await fetch(MUSE_API_URL, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${MUSE_API_KEY}`,
          'Content-Type': 'application/octet-stream',
          'X-Model-Name': MODEL_NAME,
          'X-Audio-Format': 'pcm_s16le_16000_mono'
        },
        body: recordedAudio
      });

      if (!response.ok) {
        throw new Error(`API retornou status ${response.status}`);
      }

      const contentType = response.headers.get('content-type') || '';

      if (contentType.includes('application/json')) {
        const result = await response.json();
        if (result.userTranscript) {
          sendJSON({ type: 'transcript', role: 'user', text: result.userTranscript });
        }
        sendJSON({ type: 'state', value: 'speaking' });
        if (result.assistantTranscript || result.text) {
          sendJSON({
            type: 'transcript',
            role: 'assistant',
            text: result.assistantTranscript || result.text
          });
        }
        if (result.audioBase64) {
          const audioBuffer = Buffer.from(result.audioBase64, 'base64');
          streamAudioBack(audioBuffer, () => {
            sendJSON({ type: 'state', value: 'idle' });
          });
        } else {
          sendJSON({ type: 'state', value: 'idle' });
        }
      } else {
        const audioBuffer = Buffer.from(await response.arrayBuffer());
        sendJSON({ type: 'state', value: 'speaking' });
        streamAudioBack(audioBuffer, () => {
          sendJSON({ type: 'state', value: 'idle' });
        });
      }
    } catch (err) {
      console.error('[muse-proxy] Erro na ponte com a API real:', err.message);
      sendJSON({
        type: 'transcript',
        role: 'assistant',
        text: 'Erro ao comunicar com o servidor de IA.'
      });
      sendJSON({ type: 'state', value: 'error' });
    }
  };

  sendJSON({ type: 'state', value: 'idle' });

  ws.on('message', (data, isBinary) => {
    if (isBinary) {
      if (isListening) {
        audioChunks.push(Buffer.from(data));
      }
      return;
    }

    let msg;
    try {
      msg = JSON.parse(data.toString());
    } catch {
      sendJSON({ type: 'state', value: 'error' });
      return;
    }

    switch (msg.type) {
      case 'start_listening':
        clearTimers();
        isListening = true;
        audioChunks = [];
        sendJSON({ type: 'state', value: 'listening' });
        break;

      case 'stop_listening': {
        isListening = false;
        clearTimers();
        const recordedAudio = Buffer.concat(audioChunks);
        audioChunks = [];
        sendJSON({ type: 'state', value: 'thinking' });

        if (MOCK_MODE) {
          handleMockResponse(recordedAudio);
        } else {
          handleRealAPI(recordedAudio);
        }
        break;
      }

      case 'interrupt':
        clearTimers();
        isListening = false;
        audioChunks = [];
        sendJSON({ type: 'state', value: 'idle' });
        break;

      default:
        console.warn(`[muse-proxy] Comando desconhecido: ${msg.type}`);
        break;
    }
  });

  ws.on('close', () => {
    clearTimers();
    console.log(`[muse-proxy] Cliente desconectado: ${req.socket.remoteAddress}`);
  });

  ws.on('error', (err) => {
    clearTimers();
    console.error('[muse-proxy] Erro no WebSocket:', err.message);
  });
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`[muse-proxy] HTTP + WebSocket ativo em http://localhost:${PORT} (ws://0.0.0.0:${PORT}, MOCK_MODE=${MOCK_MODE}, MODEL=${MODEL_NAME})`);
});
