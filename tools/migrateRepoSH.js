import { z } from "zod";
import { exec } from "child_process";
import path from "path";

export function registerMigrateRepoToolsh(server) {
  server.tool(
    "migrate_repo_sh",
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
        if (!process.env.ADO_PAT || !process.env.GITHUB_PAT) {
          return reject({
            content: [{ type: "text", text: "❌ Missing ADO_PAT or GITHUB_PAT." }],
          });
        }

        const scriptPath = path.resolve("./scripts/Migrate-Repo.sh");
        const cmd = `bash "${scriptPath}" -AdoOrg "${AdoOrg}" -AdoProject "${AdoProject}" -AdoRepo "${AdoRepo}" -GithubOwner "${GithubOwner}" -GithubRepo "${GithubRepo}" ${Public ? "-Public" : ""}`;

        exec(cmd, { env: process.env, maxBuffer: 1024 * 1024 * 20 }, (err, stdout, stderr) => {
          if (err) return reject(`❌ Migration failed: ${stderr || err.message}`);
          resolve(`✅ Migration completed:\n${stdout}`);
        });
      });
    }
  );
}