const express = require('express');

function createApp() {
  const app = express();

  app.get('/health', (req, res) => {
    res.status(200).json({ status: 'ok' });
  });

  return app;
}

if (require.main === module) {
  const port = process.env.PORT || 3000;
  createApp().listen(port, () => {
    console.log(`archgovdemo-app listening on port ${port}`);
  });
}

module.exports = { createApp };
