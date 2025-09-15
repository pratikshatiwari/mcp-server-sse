import { execFile } from "child_process";

export function get_ado_repo(server) {
  server.tool(
    "get-ado-repos",
    {
      description: "Get list of Azure DevOps repos for a given org/project",
      inputSchema: {
        type: "object",
        properties: {
          AdoOrg: { type: "string" },
          AdoProject: { type: "string" },
          AdoPat: { type: "string" }
        },
        required: ["AdoOrg", "AdoProject", "AdoPat"]
      }
    },
    async (input) => {
      return new Promise((resolve) => {
        execFile(
          "powershell.exe",
          [
            "-ExecutionPolicy", "Bypass",
            "-File", "C:\\learning\\GenAI\\SSE\\mcp-server-sse\\scripts\\GetAdoRepos.ps1",
            "-AdoOrg", input.AdoOrg,
            "-AdoProject", input.AdoProject,
            "-AdoPat", input.AdoPat
          ],
          (error, stdout, stderr) => {
            if (error) {
              resolve({
                content: [
                  { type: "text", text: `Error: ${stderr || error.message}` }
                ]
              });
              return;
            }

            const output = stdout.trim();
            try {
              const parsed = JSON.parse(output);
              resolve({
                content: [
                  {
                    type: "text",
                    text: JSON.stringify(parsed, null, 2)
                  }
                ]
              });
            } catch {
              resolve({
                content: [{ type: "text", text: output }]
              });
            }
          }
        );
      });
    }
  );
}
