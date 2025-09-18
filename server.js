// server.js
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { SSEServerTransport } from "@modelcontextprotocol/sdk/server/sse.js";
import express from "express";
import { migraterepo } from "./tools/migrateRepo.js";
//import { registerMigratePRTool } from "./tools/migratePR.js";
//import { get_ado_repo } from "./tools/AdoTools.js";
import gettime from "./tools/gettime.js";
import { sayHiTool } from "./tools/sayhitool.js";
import { getadoprojects } from "./tools/get-ado-projects_sh.js"

import "dotenv/config";


// Initialize server

const server = new McpServer({
  name: "ADO to GitHub Migration SSE Server",
  version: "1.0.0",
});

// Register migration tool
migraterepo(server);
//registerMigratePRTool(server);
// get_ado_repo(server);
gettime(server);
sayHiTool(server);
getadoprojects(server);


const app = express();
let transport;

// SSE endpoint
app.get("/sse", async (req, res) => {
  transport = new SSEServerTransport("/messages", res);
  await server.connect(transport);
});

// Message handler
app.post("/messages", async (req, res) => {
  await transport.handlePostMessage(req, res);
});

// Use PORT from environment (Azure injects PORT=8080)
const port = process.env.PORT || 8080;
app.listen(port, "0.0.0.0", () => {
  console.log(`✅ MCP SSE server running on http://0.0.0.0:${port}/sse`);
}); 