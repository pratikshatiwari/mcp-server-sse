// server.js
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { SSEServerTransport } from "@modelcontextprotocol/sdk/server/sse.js";
import express from "express";
import bodyParser from "body-parser";

import { registerMigrateRepoTool } from "./tools/migrateRepo.js";
import { registerMigratePRTool } from "./tools/migratePR.js";

// Initialize MCP server
const server = new McpServer({
  name: "ADO to GitHub Migration SSE Server",
  version: "1.0.0",
});

// Register migration tools
registerMigrateRepoTool(server);
registerMigratePRTool(server);

const app = express();
app.use(bodyParser.json());

let transport;

// SSE endpoint
app.get("/sse", async (req, res) => {
  res.set({
    "Content-Type": "text/event-stream",
    "Cache-Control": "no-cache",
    Connection: "keep-alive",
  });
  res.flushHeaders();

  transport = new SSEServerTransport("/messages", res);
  await server.connect(transport);

  // Keep connection alive
  const keepAlive = setInterval(() => {
    res.write(`: keep-alive\n\n`);
  }, 20000);

  req.on("close", () => clearInterval(keepAlive));
});

// Message handler
app.post("/messages", async (req, res) => {
  if (!transport) {
    return res.status(500).json({ error: "Transport not initialized" });
  }
  await transport.handlePostMessage(req, res);
});

// Use PORT from environment (Azure injects PORT=8080)
const port = process.env.PORT || 8080;
app.listen(port, "0.0.0.0", () => {
  console.log(`✅ MCP SSE server running on http://0.0.0.0:${port}/sse`);
});
