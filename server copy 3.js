// server.js
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { SSEServerTransport } from "@modelcontextprotocol/sdk/server/sse.js";
import express from "express";
import { registerMigrateRepoTool } from "./tools/migrateRepo.js";
import { registerMigratePRTool } from "./tools/migratePR.js";

import fs from "fs";
import path from "path";
import { fileURLToPath } from "url";
import { spawn } from "child_process";
import { pathToFileURL } from "url";



// Path helpers
const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);


// Initialize server
const server = new McpServer({
  name: "ADO to GitHub Migration SSE Server",
  version: "1.0.0",
});


// -------------------------
// 🔧 Dynamic Tool Loader
// -------------------------
const toolsDir = path.join(__dirname, "tools");

fs.readdirSync(toolsDir).forEach((file) => {
  const fullPath = path.join(toolsDir, file);

  // JS tools
// JS tools
if (file.endsWith(".js")) {
  // Convert Windows path → file:// URL
  const fileUrl = pathToFileURL(fullPath).href;

  import(fileUrl).then((mod) => {
    if (typeof mod.default === "function") {
      mod.default(server); // register tool
      console.log(`✅ Loaded JS tool: ${file}`);
    } else {
      console.warn(`⚠️ Skipped ${file} (no default export function)`);
    }
  }).catch((err) => {
    console.error(`❌ Failed to load JS tool ${file}:`, err.message);
  });
}


  // PowerShell tools
// Register your PowerShell migration tool
server.tool("migrate-prs", {
  description: "Migrate PRs from ADO to GitHub using PowerShell script",
  inputSchema: {
    type: "object",
    properties: {
      AdoOrg: { type: "string" },
      AdoProject: { type: "string" },
      AdoRepo: { type: "string" },
      GithubOwner: { type: "string" },
      GithubRepo: { type: "string" },
    },
    required: ["AdoOrg", "AdoProject", "AdoRepo", "GithubOwner", "GithubRepo"],
  },
}, async (input) => {
  return new Promise((resolve, reject) => {
    const { AdoOrg, AdoProject, AdoRepo, GithubOwner, GithubRepo } = input;

    // Build PowerShell command
    const cmd = `pwsh ./tools/Migrate-Repo_PS.ps1 -AdoOrg "${AdoOrg}" -AdoProject "${AdoProject}" -AdoRepo "${AdoRepo}" -GithubOwner "${GithubOwner}" -GithubRepo "${GithubRepo}"`;

    exec(cmd, { shell: "powershell.exe" }, (error, stdout, stderr) => {
      if (error) {
        reject({ error: stderr || error.message });
      } else {
        resolve({
          content: [{ type: "text", text: stdout }],
        });
      }
    });
  });
});



// Register migration tool
registerMigrateRepoTool(server);
registerMigratePRTool(server);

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