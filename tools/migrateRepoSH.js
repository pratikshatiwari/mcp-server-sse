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
            content: [{ type: "text", text: "❌ Missing ADO_PAT or GITHUB_PAT in environment variables." }],
          });
        }

        const scriptPath = path.resolve("./scripts/Migrate-Repo.sh");

        // Use bash explicitly
        const cmd = `bash "${scriptPath}" -AdoOrg "${AdoOrg}" -AdoProject "${AdoProject}" -AdoRepo "${AdoRepo}" -GithubOwner "${GithubOwner}" -GithubRepo "${GithubRepo}" ${Public ? "-Public" : ""}`;

        exec(
          cmd,
          {
            env: process.env,
            maxBuffer: 1024 * 1024 * 20,
            timeout: 1000 * 60 * 10,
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
