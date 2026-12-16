const http = require("http");
const port = process.env.PORT || 3000;
const envName = process.env.APP_ENV || "local";

const server = http.createServer((req, res) => {
  if (req.url === "/health") {
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ status: "ok", env: envName }));
    return;
  }
  res.writeHead(200, { "Content-Type": "application/json" });
  res.end(JSON.stringify({ service: "game-backend", env: envName }));
});

server.listen(port, () => {
  console.log(`game-backend listening on port ${port} (${envName})`);
});
