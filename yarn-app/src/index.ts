import chalk from "chalk";
import { Command } from "commander";
import fs from "fs";
import path from "path";
import yaml from "js-yaml";
import tar from "tar";
import simpleGit from "simple-git";
import { execSync } from "child_process";

const WORKSPACE_ROOT = process.env.WORKSPACE_ROOT || process.cwd();

function loadEnvironment(envFile: string): Record<string, any> {
  const resolved = path.join(WORKSPACE_ROOT, "environments", envFile);
  console.log(chalk.gray(`Loading environment from ${resolved}`));

  if (!fs.existsSync(resolved)) {
    console.error(chalk.red(`Environment file not found: ${resolved}`));
    process.exit(1);
  }

  const raw = fs.readFileSync(resolved, "utf-8");
  const env = yaml.load(raw) as Record<string, any>;

  console.log(chalk.green(`Loaded environment "${env.name || envFile}" with ${Object.keys(env).length} keys`));
  return env;
}

async function scaffoldProject(templateRepo: string, dest: string, branch?: string): Promise<void> {
  const targetDir = path.resolve(dest);
  console.log(chalk.blue(`Scaffolding from ${templateRepo} → ${targetDir}`));

  if (fs.existsSync(targetDir)) {
    console.error(chalk.red(`Destination already exists: ${targetDir}`));
    process.exit(1);
  }

  const git = simpleGit();
  const cloneArgs = branch ? ["--branch", branch, "--single-branch"] : [];
  await git.clone(templateRepo, targetDir, cloneArgs);

  const gitDir = path.join(targetDir, ".git");
  if (fs.existsSync(gitDir)) {
    fs.rmSync(gitDir, { recursive: true });
    console.log(chalk.gray("Removed .git directory from scaffolded project"));
  }

  console.log(chalk.green(`Project scaffolded at ${targetDir}`));
}

function runBuildStep(stepName: string, command: string, projectDir: string): void {
  console.log(chalk.blue(`[${stepName}] Running: ${command}`));
  const start = Date.now();

  const output = execSync(`cd ${projectDir} && ${command}`, {
    encoding: "utf-8",
    timeout: 120000,
    env: { ...process.env, NODE_ENV: "production" },
  });

  const elapsed = ((Date.now() - start) / 1000).toFixed(1);
  const lines = output.trim().split("\n").filter(Boolean);
  if (lines.length > 0) {
    console.log(chalk.gray(lines.slice(-5).join("\n")));
  }
  console.log(chalk.green(`[${stepName}] Completed in ${elapsed}s`));
}

async function restoreBackup(archivePath: string, targetDir: string): Promise<void> {
  const resolved = path.resolve(archivePath);
  const dest = path.resolve(targetDir);

  console.log(chalk.blue(`Restoring backup: ${resolved} → ${dest}`));

  if (!fs.existsSync(resolved)) {
    console.error(chalk.red(`Backup archive not found: ${resolved}`));
    process.exit(1);
  }

  if (!fs.existsSync(dest)) {
    fs.mkdirSync(dest, { recursive: true });
  }

  await tar.extract({ file: resolved, cwd: dest });

  const entries = fs.readdirSync(dest);
  console.log(chalk.green(`Restored ${entries.length} items to ${dest}`));
}

const program = new Command();
program
  .name("scaffold")
  .description("Project scaffolding and deployment toolkit")
  .version("1.2.0");

program
  .command("init")
  .description("Initialize a new project from a template repository")
  .argument("<repo>", "template repository URL")
  .argument("<dest>", "destination directory")
  .option("-b, --branch <branch>", "branch to clone")
  .action(async (repo: string, dest: string, opts: { branch?: string }) => {
    await scaffoldProject(repo, dest, opts.branch);
  });

program
  .command("env")
  .description("Load and display an environment configuration")
  .argument("<file>", "environment YAML file name")
  .action((file: string) => {
    const env = loadEnvironment(file);
    console.log(chalk.cyan(JSON.stringify(env, null, 2)));
  });

program
  .command("build")
  .description("Run build steps for a project")
  .argument("<project>", "project directory")
  .option("--install-cmd <cmd>", "install command", "npm install")
  .option("--build-cmd <cmd>", "build command", "npm run build")
  .action((project: string, opts: { installCmd: string; buildCmd: string }) => {
    const projectDir = path.resolve(project);
    if (!fs.existsSync(projectDir)) {
      console.error(chalk.red(`Project not found: ${projectDir}`));
      process.exit(1);
    }
    runBuildStep("install", opts.installCmd, projectDir);
    runBuildStep("build", opts.buildCmd, projectDir);
  });

program
  .command("restore")
  .description("Restore a project from a backup archive")
  .argument("<archive>", "path to .tar.gz backup")
  .argument("<dest>", "restore destination")
  .action(async (archive: string, dest: string) => {
    await restoreBackup(archive, dest);
  });

function main() {
  program.parse(process.argv);
}

main();
