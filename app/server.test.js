const test = require('node:test');
const assert = require('node:assert');
const http = require('node:http');
const { createApp } = require('./server');

test('GET /health returns 200 and status ok', async () => {
  const server = createApp().listen(0);
  const { port } = server.address();

  try {
    const body = await new Promise((resolve, reject) => {
      http.get(`http://127.0.0.1:${port}/health`, (res) => {
        assert.strictEqual(res.statusCode, 200);
        let data = '';
        res.on('data', (chunk) => { data += chunk; });
        res.on('end', () => resolve(JSON.parse(data)));
      }).on('error', reject);
    });

    assert.deepStrictEqual(body, { status: 'ok' });
  } finally {
    server.close();
  }
});
