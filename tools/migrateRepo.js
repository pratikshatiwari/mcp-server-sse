import { z } from "zod";
import { exec } from "child_process";
import path from "path";
import which from "which"; // npm install which

function getPowerShellCommand() {
  try {
    return which.sync("pwsh"); // PowerShell Core
  } catch {
    return "powershell"; // Windows PowerShell fallback
  }
}

export function registerMigrateRepoTool(server) {
  server.tool(
    "migrate_repo",
    {
      AdoOrg: z.string(),
      AdoProject: z.string(),
      AdoRepo: z.string(),
      GithubOwner: z.string(),
      GithubRepo: z.string(),
      Public: z.boolean().optional(),
    },
    async ({ AdoOrg, AdoProject, AdoRepo, GithubOwner, GithubRepo, Public }) => {
      return new Promise((resolve, reject) => {
        // Ensure env vars exist
        if (!process.env.ADO_PAT || !process.env.GITHUB_PAT) {
          return reject({
            content: [
              {
                type: "text",
                text: "❌ Missing ADO_PAT or GITHUB_PAT in environment variables.",
              },
            ],
          });
        }

        const scriptPath = path.resolve("./scripts/Migrate-Repo.ps1");
        const shell = getPowerShellCommand();
        const executionPolicy =
          shell.toLowerCase().includes("powershell") ? "-ExecutionPolicy Bypass" : "";

        const cmd = `${shell} ${executionPolicy} -File "${scriptPath}" -AdoOrg "${AdoOrg}" -AdoProject "${AdoProject}" -AdoRepo "${AdoRepo}" -GithubOwner "${GithubOwner}" -GithubRepo "${GithubRepo}" ${Public ? "-Public" : ""}`;

        exec(
          cmd,
          {
            env: process.env,
            //maxBuffer: 1024 * 1024 * 10, // 10 MB buffer
            maxBuffer: 1024 * 1024 * 20, // 20 MB buffer
            timeout: 1000 * 60 * 10, // 10 minutes
          },
          (error, stdout, stderr) => {
          if (error) {
            return reject(`❌ Migration failed: ${stderr || error.message}`);
          }
          resolve(`✅ Migration completed:\n${stdout}`);
          }
        );
      });
    }
  );
}
