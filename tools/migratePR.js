import { z } from "zod";
import { exec } from "child_process";
import path from "path";
import which from "which"; // npm install which

function getPowerShellCommand() {
  try {
    return which.sync("pwsh"); // PowerShell Core (cross-platform)
  } catch {
    return "powershell"; // fallback for Windows PowerShell
  }
}

export function registerMigratePRTool(server) {
  server.tool(
    "registerMigratePRTool",
    {
      AdoOrg: z.string(),
      AdoProject: z.string(),
      AdoRepo: z.string(),
      GithubOwner: z.string(),
      GithubRepo: z.string(),
      DryRun: z.boolean().default(false),
    },
    async ({ AdoOrg, AdoProject, AdoRepo, GithubOwner, GithubRepo, DryRun }) => {
      return new Promise((resolve, reject) => {
        const scriptPath = path.resolve("./scripts/Migrate-PRs.ps1");
        const shell = getPowerShellCommand();

        const executionPolicy =
          shell.toLowerCase().includes("powershell") ? "-ExecutionPolicy Bypass" : "";

        const dryRunFlag = DryRun ? "-DryRun" : "";

        const cmd = `${shell} ${executionPolicy} -File "${scriptPath}" -AdoOrg "${AdoOrg}" -AdoProject "${AdoProject}" -AdoRepo "${AdoRepo}" -GithubOwner "${GithubOwner}" -GithubRepo "${GithubRepo}" ${dryRunFlag}`;

        exec(cmd, { env: process.env, maxBuffer: 1024 * 1024 * 20, timeout: 600000 }, (error, stdout, stderr) => {

          if (error) {
            return reject(`❌ PR  Migration failed: ${stderr || error.message}`);
          }
          resolve(`✅ PR Migration completed:\n${stdout}`);
        });
      });
    }
  );
}
