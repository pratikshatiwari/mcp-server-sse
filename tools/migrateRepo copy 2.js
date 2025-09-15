// tools/migrateRepo.js
import { z } from "zod";
import { exec } from "child_process";
import path from "path";
import which from "which"; // install with: npm install which

function getPowerShellCommand() {
  try {
    return which.sync("pwsh"); // PowerShell Core (Linux/Mac/Windows)
  } catch {
    return "powershell"; // fallback for Windows PowerShell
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
        const scriptPath = path.resolve("./Migrate-Repo.ps1");
        const shell = getPowerShellCommand();

        // For Windows PowerShell, add ExecutionPolicy Bypass
        const executionPolicy =
          shell.toLowerCase().includes("powershell") ? "-ExecutionPolicy Bypass" : "";

        const cmd = `${shell} ${executionPolicy} -File "${scriptPath}" -AdoOrg "${AdoOrg}" -AdoProject "${AdoProject}" -AdoRepo "${AdoRepo}" -GithubOwner "${GithubOwner}" -GithubRepo "${GithubRepo}" ${Public ? "-Public" : ""}`;

        exec(cmd, { env: process.env }, (error, stdout, stderr) => {
          if (error) {
            return reject(`❌ Migration failed: ${stderr || error.message}`);
          }
          resolve(`✅ Migration completed:\n${stdout}`);
        });
      });
    }
  );
}
