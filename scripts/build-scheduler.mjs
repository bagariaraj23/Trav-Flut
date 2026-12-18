import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const scheduler = path.join(root, "scheduler");

function run(command, args, cwd) {
  const result = spawnSync(command, args, {
    cwd,
    stdio: "inherit",
    env: process.env,
  });
  if (result.status !== 0) {
    process.exit(result.status ?? 1);
  }
}

// typescript and prisma are scheduler devDependencies. Production installs omit them.
run(
  "npm",
  ["ci", "--include=dev", "--install-strategy=nested", "--ignore-scripts"],
  scheduler
);
run("npx", ["prisma", "generate", "--schema=../prisma/schema.prisma"], scheduler);
run("npx", ["tsc"], scheduler);

const entry = path.join(scheduler, "dist", "index.js");
if (!existsSync(entry)) {
  console.error(`scheduler build did not produce ${entry}`);
  process.exit(1);
}
