import chalk from "chalk";
import { Command } from "commander";

const program = new Command();
program.name("yarn-app").description("Test yarn install in sandbox");
console.log(chalk.green("ok"));
