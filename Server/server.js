const { WebSocketServer } = require('ws');

const host = process.env.MINICHAT_HOST || '127.0.0.1';
const port = 8080;
const server = new WebSocketServer({
  host,
  port,
  maxPayload: 64 * 1024,
  perMessageDeflate: false,
});

server.on('listening', () => {
  const address = host.includes(':') ? `[${host}]` : host;
  console.log(`MiniChat echo listening on ws://${address}:${port}`);
});

server.on('error', (error) => {
  console.error('WebSocket listener error:', error.code || error.name);
  process.exitCode = 1;
});

server.on('connection', (socket) => {
  socket.on('error', (error) => {
    console.error('WebSocket client error:', error.code || error.name);
  });

  socket.on('message', (data, isBinary) => {
    if (isBinary) {
      socket.close(1003, 'Text frames only');
      return;
    }

    socket.send(data, { binary: false });
  });
});

function stop() {
  server.close();
  for (const socket of server.clients) {
    socket.terminate();
  }
}

process.once('SIGINT', stop);
process.once('SIGTERM', stop);
