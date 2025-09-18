// Register a tool that calls Get-Time.ps1

import { exec } from "child_process";
import path from "path";
import { z } from "zod";

export default function gettime(server) {
server.tool(
  "get-current-time",
  {
    message: z.string().optional(), // allow passing a message
  },
  async ({ message }) => {
    return new Promise((resolve, reject) => {
      const scriptPath = path.join(__dirname, "./scripts/gettime.ps1");

      // Execute PowerShell script
      exec(`pwsh -ExecutionPolicy Bypass -File "${scriptPath}"`, (error, stdout, stderr) => {
        if (error) {
          return reject({ error: stderr || error.message });
        }
        resolve({
          content: [
            {
              type: "text",
              text: `${message ? message + " -> " : ""}${stdout.trim()}`,
            },
          ],
        });
      });
    });
  },
  {
    description: "Runs a PowerShell script (Get-Time.ps1) and returns current time",
  }
);
}