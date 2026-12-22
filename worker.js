export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    // Serve downloads from R2 (supports chunked files)
    if (url.pathname.startsWith('/downloads/')) {
      const key = url.pathname.slice('/downloads/'.length);
      if (key) {
        // Check if it's a chunked file
        const manifest = await env.FILES.get(key + '.manifest');
        if (manifest) {
          const text = await manifest.text();
          const chunks = JSON.parse(text);
          // Single chunk: serve it directly for speed.
          if (chunks.length === 1) {
            const obj = await env.FILES.get(chunks[0]);
            if (obj) {
              const headers = new Headers();
              obj.writeHttpMetadata(headers);
              headers.set('content-type', 'application/octet-stream');
              headers.set('content-disposition', 'attachment; filename="' + key + '"');
              headers.set('cache-control', 'public, max-age=31536000, immutable');
              if (obj.size != null) headers.set('content-length', String(obj.size));
              return new Response(obj.body, { headers });
            }
          }
          // Stream chunks, keeping the worker alive until done.
          const { readable, writable } = new TransformStream();
          const writer = writable.getWriter();
          const pump = (async () => {
            try {
              for (const chunkKey of chunks) {
                const obj = await env.FILES.get(chunkKey);
                if (obj) {
                  const reader = obj.body.getReader();
                  while (true) {
                    const { done, value } = await reader.read();
                    if (done) break;
                    await writer.write(value);
                  }
                }
              }
            } catch (err) {
              console.error('chunk stream error', err);
            } finally {
              try { await writer.close(); } catch (e) { /* ignore */ }
            }
          })();
          if (ctx && typeof ctx.waitUntil === 'function') ctx.waitUntil(pump);
          else pump; // best effort
          return new Response(readable, {
            headers: {
              'content-type': 'application/octet-stream',
              'content-disposition': 'attachment; filename="' + key + '"',
              'cache-control': 'public, max-age=31536000, immutable'
            }
          });
        }
        // Regular file
        const obj = await env.FILES.get(key);
        if (obj) {
          const headers = new Headers();
          obj.writeHttpMetadata(headers);
          headers.set('cache-control', 'public, max-age=31536000, immutable');
          headers.set('content-disposition', 'attachment; filename="' + key + '"');
          if (obj.size != null) headers.set('content-length', String(obj.size));
          return new Response(obj.body, { headers });
        }
        return new Response('Not found', { status: 404 });
      }
    }
    // Serve individual chunks
    if (url.pathname.startsWith('/chunk/')) {
      const chunkName = url.pathname.slice('/chunk/'.length);
      if (chunkName) {
        const obj = await env.FILES.get(chunkName);
        if (obj) {
          const h = { 'content-type': 'application/octet-stream', 'cache-control': 'public, max-age=31536000, immutable' };
          if (obj.size != null) h['content-length'] = String(obj.size);
          return new Response(obj.body, { headers: h });
        }
        return new Response('Not found', { status: 404 });
      }
    }
    // Upload chunk
    if (url.pathname === '/upload-chunk' && request.method === 'PUT') {
      const token = request.headers.get('x-upload-token');
      if (token !== 'recroomed-upload-2025') {
        return new Response('Unauthorized', { status: 401 });
      }
      const filename = url.searchParams.get('file');
      const chunkIndex = url.searchParams.get('index');
      if (!filename || chunkIndex === null) return new Response('Missing params', { status: 400 });
      const chunkKey = filename + '.chunk' + chunkIndex;
      await env.FILES.put(chunkKey, request.body);
      return new Response('OK', { status: 200 });
    }
    // Finalize upload
    if (url.pathname === '/finalize-upload' && request.method === 'POST') {
      const token = request.headers.get('x-upload-token');
      if (token !== 'recroomed-upload-2025') {
        return new Response('Unauthorized', { status: 401 });
      }
      const filename = url.searchParams.get('file');
      const totalChunks = parseInt(url.searchParams.get('chunks'));
      if (!filename || isNaN(totalChunks)) return new Response('Missing params', { status: 400 });
      const chunkKeys = [];
      for (let i = 0; i < totalChunks; i++) {
        chunkKeys.push(filename + '.chunk' + i);
      }
      await env.FILES.put(filename + '.manifest', JSON.stringify(chunkKeys));
      return new Response('OK', { status: 200 });
    }
    return env.ASSETS.fetch(request);
  }
};