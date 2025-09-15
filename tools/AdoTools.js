import { z } from "zod";
import { exec } from "child_process";
import path from "path";

export function get_ado_repo(server) {
  server.tool("get-ado-repos", 
    {
    description: "Fetch list of Azure DevOps repositories",
    inputSchema: {
      type: "object",
      properties: {
        org: { type: "string", description: "Azure DevOps organization name" },
        project: { type: "string", description: "Azure DevOps project name" }
      },
      required: ["org", "project"]   // 👈 not required, so Inspector will ask if missing
    }
  }, async (input) => {
    // Prompt if not provided
    if (!input.org) {
      throw new Error("Please provide the Azure DevOps Organization (org).");
    }
    if (!input.project) {
      throw new Error("Please provide the Azure DevOps Project (project).");
    }

    const org = input.org;
    const project = input.project;

    return new Promise((resolve, reject) => {
      execFile("powershell.exe",
        ["-File", "C:\\learning\\GenAI\\SSE\\mcp-server-sse\\scripts\\GetAdoRepos.ps1", "-Org", org, "-Project", project],
        (error, stdout, stderr) => {
          if (error) {
            reject(error);
            return;
          }
          try {
            const repos = JSON.parse(stdout);
            resolve({
              content: [
                {
                  type: "text",
                  text: JSON.stringify(repos, null, 2)
                }
              ]
            });
          } catch (e) {
            reject(new Error(`Failed to parse PowerShell output: ${stdout}`));
          }
        }
      );
    });
  });
}
